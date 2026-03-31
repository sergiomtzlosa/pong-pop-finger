#import "PPAudioCore.h"
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

// ============================================================================
// Pong Pop procedural audio core
//
// Pure C DSP behind an opaque handle. All memory is allocated in
// PPAudioCoreCreate; render functions use fixed pools, stack scratch buffers,
// C11 atomics and a lock-free SPSC ring buffer only. No ObjC, locks, I/O or
// allocation happens in the render path.
// ============================================================================

#define PP_AUDIO_PI 3.14159265358979323846
#define PP_AUDIO_MAX_VOICES 32
#define PP_AUDIO_SFX_VOICES 16
#define PP_AUDIO_QUEUE_CAP 64
#define PP_AUDIO_QUEUE_MASK (PP_AUDIO_QUEUE_CAP - 1)
#define PP_AUDIO_CHUNK 64
#define PP_AUDIO_CEILING 0.888f // safely below -1 dBFS (0.8913)

enum {
    PPWaveSine = 0,
    PPWaveTriangle = 1,
    PPWaveSaw = 2,
    PPWaveSquare = 3,
    PPWaveNoise = 4,
    PPWaveHighNoise = 5,
    PPWaveNone = -1,
};

enum {
    PPBusPad = 0,
    PPBusBass = 1,
    PPBusArp = 2,
    PPBusLead = 3,
    PPBusDrum = 4,
    PPBusCount = 5,
};

typedef struct {
    int kind;
    float param;
} PPSfxCommand;

typedef struct {
    int active;
    int wave;
    int bus;
    int stage; // 0 attack, 1 decay, 2 sustain, 3 release
    double phase;
    double freq;
    double freqEnd;
    double pitchDecay;
    double curFreq;
    double age;
    double amp;
    double vel;
    double sustain;
    double attackInc;
    double decayInc;
    double releaseRate;
    double gateRemaining;
    double gainL;
    double gainR;
    float hpPrevIn;
    float hpPrevOut;
} PPVoice;

typedef struct {
    int wave;       // PPWaveNone for pure noise
    float start;    // seconds
    float len;      // seconds
    float f0;
    float f1;
    float amp;
    float noiseMix;
    float decay;
} PPSfxNote;

typedef struct {
    int active;
    int kind;
    float param;
    float age;
    float duration;
    int noteCount;
    PPSfxNote notes[6];
    float hpPrevIn;
    float hpPrevOut;
    double gainL;
    double gainR;
} PPSfxVoice;

typedef struct {
    double ic1;
    double ic2;
} PPSVF;

typedef struct {
    double bpm;
    int root[4];        // bass-register MIDI roots for the 4-bar progression
    int minor[4];       // 1 = minor chord, 0 = major chord
    int tonicLead;      // MIDI tonic for the lead register
    int scaleMajor;     // 0 = natural minor, 1 = major
    float padGain;
    float bassGain;
    float arpGain;
    float leadGain;
    uint16_t kickMask;  // high-intensity kick steps (16 steps per bar)
    uint16_t clapMask;
    double filterBase;
    double arpDensity;
    uint64_t seed;
    int bassPat[16];
} PPSceneDef;

#define PP_REST (-128)

static const PPSceneDef kPPScenes[4] = {
    // Menu "Aurora": 96 BPM, Am - F - C - G, spacious pad + bass + sparse arp.
    {
        .bpm = 96.0,
        .root = { 45, 41, 48, 43 },
        .minor = { 1, 0, 0, 0 },
        .tonicLead = 69, .scaleMajor = 0,
        .padGain = 1.0f, .bassGain = 0.80f, .arpGain = 0.48f, .leadGain = 0.0f,
        .kickMask = (uint16_t)((1u << 0) | (1u << 8)),
        .clapMask = 0,
        .filterBase = 1250.0, .arpDensity = 0.40,
        .seed = 0xA11CE5EEDULL,
        .bassPat = { 0, PP_REST, PP_REST, PP_REST, PP_REST, PP_REST, 0, PP_REST,
                     12, PP_REST, PP_REST, PP_REST, 7, PP_REST, 0, PP_REST },
    },
    // Classic: 108 BPM, Am - F - G - Em.
    {
        .bpm = 108.0,
        .root = { 45, 41, 43, 40 },
        .minor = { 1, 0, 0, 1 },
        .tonicLead = 69, .scaleMajor = 0,
        .padGain = 0.86f, .bassGain = 0.90f, .arpGain = 0.64f, .leadGain = 0.60f,
        .kickMask = (uint16_t)((1u << 0) | (1u << 8) | (1u << 10)),
        .clapMask = (uint16_t)((1u << 4) | (1u << 12)),
        .filterBase = 1550.0, .arpDensity = 0.66,
        .seed = 0xC1A551C0ULL,
        .bassPat = { 0, PP_REST, 0, PP_REST, 12, PP_REST, 0, PP_REST,
                     0, PP_REST, 0, PP_REST, 12, PP_REST, 7, PP_REST },
    },
    // Brick Breaker: 116 BPM, C - G - Am - F (bright major key).
    {
        .bpm = 116.0,
        .root = { 48, 43, 45, 41 },
        .minor = { 0, 0, 1, 0 },
        .tonicLead = 72, .scaleMajor = 1,
        .padGain = 0.82f, .bassGain = 0.90f, .arpGain = 0.72f, .leadGain = 0.56f,
        .kickMask = (uint16_t)((1u << 0) | (1u << 4) | (1u << 8) | (1u << 12)),
        .clapMask = (uint16_t)((1u << 4) | (1u << 12)),
        .filterBase = 1700.0, .arpDensity = 0.74,
        .seed = 0xB21C4B4EULL,
        .bassPat = { 0, PP_REST, 12, PP_REST, 0, PP_REST, 12, PP_REST,
                     0, PP_REST, 12, PP_REST, 7, PP_REST, 12, PP_REST },
    },
    // Blitz: 124 BPM, Am - F - C - G, driving sixteenth bass and four-on-floor.
    {
        .bpm = 124.0,
        .root = { 45, 41, 48, 43 },
        .minor = { 1, 0, 0, 0 },
        .tonicLead = 69, .scaleMajor = 0,
        .padGain = 0.72f, .bassGain = 0.92f, .arpGain = 0.78f, .leadGain = 0.64f,
        .kickMask = (uint16_t)((1u << 0) | (1u << 4) | (1u << 8) | (1u << 12)),
        .clapMask = (uint16_t)((1u << 4) | (1u << 12)),
        .filterBase = 1950.0, .arpDensity = 0.86,
        .seed = 0xB1172B117ULL,
        .bassPat = { 0, 0, 12, 0, 0, 0, 12, 0,
                     0, 0, 12, 0, 7, 7, 12, 12 },
    },
};

struct PPAudioCore {
    double sr;
    uint64_t masterSeed;

    // Cross-thread requests.
    _Atomic int reqScene;
    _Atomic int activeSceneShared;
    _Atomic int reqIntensity;
    _Atomic int pausedFlag;
    _Atomic float masterGain;
    _Atomic uint32_t sfxHead;
    _Atomic uint32_t sfxTail;
    _Atomic uint32_t sfxDropped;
    PPSfxCommand sfxQueue[PP_AUDIO_QUEUE_CAP];

    // Sequencer.
    int activeScene;
    int pendingScene;
    int switching;
    double fadeGain;
    double samplesPerStep;
    double stepLenSec;
    double stepCountdown;
    int stepInBar;
    int barInPhrase;
    int phraseIndex;
    uint64_t composerRng;
    int arpMidi[64];
    float arpVel[64];
    int leadMidi[32];
    float leadVel[32];
    int arpIdx;
    int arpDir;

    // Smoothed bus parameters.
    int curIntensity;
    double padCut, bassCut, arpCut, leadCut, duckGain;
    double delaySamples;

    // Voices and buses.
    PPVoice voices[PP_AUDIO_MAX_VOICES];
    int voiceSteal;
    uint64_t noiseRng;
    PPSVF svfPad[2];
    PPSVF svfBass[2];
    PPSVF svfArp[2];
    PPSVF svfLead[2];

    // Music effects.
    float *delayL;
    float *delayR;
    int delayLen;
    int delayIdx;
    double delayTimeSamples;
    float *combBuf[2][4];
    int combLen[2][4];
    int combIdx[2][4];
    float combFilt[2][4];
    float *apBuf[2][2];
    int apLen[2][2];
    int apIdx[2][2];
    float dcPrevInL, dcPrevOutL, dcPrevInR, dcPrevOutR;

    // SFX.
    PPSfxVoice sfx[PP_AUDIO_SFX_VOICES];
    int sfxSteal;
    uint64_t sfxNoiseRng;
};

#pragma mark - Small helpers

static inline double ppClamp(double v, double lo, double hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

static inline double ppMidiToFreq(double midi) {
    return 440.0 * pow(2.0, (midi - 69.0) / 12.0);
}

static inline uint32_t ppNextU32(uint64_t *state) {
    uint64_t z = (*state += 0x9E3779B97F4A7C15ULL);
    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
    z ^= z >> 31;
    return (uint32_t)(z >> 32);
}

static inline double ppNext01(uint64_t *state) {
    return (double)(ppNextU32(state) >> 8) * (1.0 / 16777216.0);
}

static inline double ppSoftClip(double x) {
    return (double)PP_AUDIO_CEILING * tanh(x * 1.05);
}

#pragma mark - Filters

static inline void ppSVFCoeffs(double cutoff, double q, double sr,
                               double *a1, double *a2, double *a3) {
    if (cutoff < 30.0) cutoff = 30.0;
    if (cutoff > sr * 0.42) cutoff = sr * 0.42;
    double g = tan(PP_AUDIO_PI * cutoff / sr);
    double k = 1.0 / (q > 0.1 ? q : 0.1);
    double A1 = 1.0 / (1.0 + g * (g + k));
    *a1 = A1;
    *a2 = g * A1;
    *a3 = g * (*a2);
}

static inline double ppSVFProcess(PPSVF *s, double in, double a1, double a2, double a3) {
    double v3 = in - s->ic2;
    double v1 = a1 * s->ic1 + a2 * v3;
    double v2 = s->ic2 + a2 * s->ic1 + a3 * v3;
    s->ic1 = 2.0 * v1 - s->ic1;
    s->ic2 = 2.0 * v2 - s->ic2;
    return v2;
}

#pragma mark - Oscillators

static inline double ppPolyBlep(double t, double dt) {
    if (dt <= 0.0) return 0.0;
    if (t < dt) {
        t /= dt;
        return t + t - t * t - 1.0;
    }
    if (t > 1.0 - dt) {
        t = (t - 1.0) / dt;
        return t * t + t + t + 1.0;
    }
    return 0.0;
}

static inline double ppWaveform(int wave, double phase, double dt) {
    switch (wave) {
        case PPWaveSine:
            return sin(phase * 2.0 * PP_AUDIO_PI);
        case PPWaveTriangle: {
            double p = phase < 0.5 ? phase * 2.0 : (1.0 - phase) * 2.0;
            return p * 2.0 - 1.0;
        }
        case PPWaveSaw:
            return 2.0 * phase - 1.0 - ppPolyBlep(phase, dt);
        case PPWaveSquare: {
            double p2 = phase + 0.5;
            if (p2 >= 1.0) p2 -= 1.0;
            double s = (phase < 0.5 ? 1.0 : -1.0) + ppPolyBlep(phase, dt) - ppPolyBlep(p2, dt);
            return s * 0.72;
        }
        default:
            return 0.0;
    }
}

static inline double ppNextNoise(uint64_t *state) {
    uint32_t x = ppNextU32(state);
    return (double)(int32_t)x * (1.0 / 2147483648.0);
}

#pragma mark - Voice pool

static PPVoice *ppAllocVoice(PPAudioCore *c) {
    for (int i = 0; i < PP_AUDIO_MAX_VOICES; i++) {
        if (!c->voices[i].active) return &c->voices[i];
    }
    int idx = (c->voiceSteal++) & (PP_AUDIO_MAX_VOICES - 1);
    PPVoice *v = &c->voices[idx];
    memset(v, 0, sizeof(*v));
    return v;
}

static PPVoice *ppTriggerVoice(PPAudioCore *c, int wave, int bus, double freq,
                               double vel, double pan, double attack, double decay,
                               double sustain, double release, double gateSec,
                               double freqEnd, double pitchDecay) {
    PPVoice *v = ppAllocVoice(c);
    v->active = 1;
    v->wave = wave;
    v->bus = bus;
    v->stage = 0;
    v->phase = 0.0;
    v->freq = freq;
    v->freqEnd = (freqEnd > 0.0) ? freqEnd : freq;
    v->pitchDecay = pitchDecay;
    v->curFreq = freq;
    v->age = 0.0;
    v->amp = 0.0;
    v->vel = vel;
    v->sustain = ppClamp(sustain, 0.0, 1.0);
    double sr = c->sr;
    double at = attack > 0.0005 ? attack : 0.0005;
    double dc = decay > 0.004 ? decay : 0.004;
    double rl = release > 0.004 ? release : 0.004;
    v->attackInc = 1.0 / (at * sr);
    v->decayInc = (1.0 - v->sustain) / (dc * sr);
    v->releaseRate = (1.0 - v->sustain) / (rl * sr);
    if (v->decayInc < 1e-9) v->decayInc = 1e-9;
    if (v->releaseRate < 1e-9) v->releaseRate = 1e-9;
    v->gateRemaining = gateSec;
    double angle = (ppClamp(pan, -1.0, 1.0) + 1.0) * (PP_AUDIO_PI * 0.25);
    v->gainL = cos(angle) * 1.41421356237;
    v->gainR = sin(angle) * 1.41421356237;
    v->hpPrevIn = 0.0f;
    v->hpPrevOut = 0.0f;
    return v;
}

#pragma mark - Rule-based composer

/// Motif transformations: 0 repeat, 1 transpose up two scale degrees,
/// 2 invert around the middle degree, 3 retrograde, 4 rhythm displacement.
static void ppTransformMotif(const int *in, int *out, int mode) {
    for (int i = 0; i < 16; i++) {
        int d = in[i];
        if (d < 0) { out[i] = -1; continue; }
        switch (mode) {
            case 1: out[i] = (int)ppClamp((double)(d + 2), 0.0, 9.0); break;
            case 2: out[i] = (int)ppClamp(9.0 - (double)d, 0.0, 9.0); break;
            case 3: out[i] = (int)ppClamp((double)in[15 - i], 0.0, 9.0); if (in[15 - i] < 0) out[i] = -1; break;
            case 4: out[i] = (i < 15) ? (int)ppClamp((double)in[i + 1], 0.0, 9.0) : -1;
                    if (i < 15 && in[i + 1] < 0) out[i] = -1;
                    if (i == 15) out[i] = (in[0] >= 0) ? in[0] : 4;
                    break;
            default: out[i] = d; break;
        }
    }
}

static void ppComposePhrase(PPAudioCore *c) {
    const PPSceneDef *d = &kPPScenes[c->activeScene];

    // ---- Arpeggio pattern: 4 bars of sixteenth-note chord-tone motion ----
    c->arpIdx = 0;
    c->arpDir = 1;
    for (int s = 0; s < 64; s++) {
        int bar = s >> 4;
        int step = s & 15;
        int third = d->minor[bar] ? 3 : 4;
        int tones[6] = { 0, third, 7, 12, 12 + third, 19 };
        double p = d->arpDensity;
        BOOL play;
        if (step % 4 == 0) play = YES;
        else if (step % 2 == 0) play = ppNext01(&c->composerRng) < (0.60 + p * 0.35);
        else play = ppNext01(&c->composerRng) < (p * 0.72);
        if (play) {
            int idx = c->arpIdx;
            bool skip = (step % 4 != 0) && (ppNext01(&c->composerRng) < 0.12);
            if (skip) {
                c->arpMidi[s] = -1;
                continue;
            }
            c->arpMidi[s] = d->root[bar] + 12 + tones[idx];
            c->arpVel[s] = (step % 4 == 0) ? 1.0f : (step % 2 == 0 ? 0.82f : 0.68f);
            c->arpIdx += c->arpDir;
            if (c->arpIdx >= 6) { c->arpIdx = 4; c->arpDir = -1; }
            else if (c->arpIdx < 0) { c->arpIdx = 1; c->arpDir = 1; }
        } else {
            c->arpMidi[s] = -1;
            c->arpVel[s] = 0.0f;
        }
    }

    // ---- Base lead motif: 2 bars on an eighth-note grid (16 slots) ----
    static const int kMinorScale[7] = { 0, 2, 3, 5, 7, 8, 10 };
    static const int kMajorScale[7] = { 0, 2, 4, 5, 7, 9, 11 };
    const int *scale = d->scaleMajor ? kMajorScale : kMinorScale;
    static const int kDeltas[7] = { -2, -1, -1, 1, 1, 2, 3 };

    int base[16];
    int deg = 3 + (int)(ppNext01(&c->composerRng) * 3.0);
    for (int i = 0; i < 16; i++) {
        double prob = 0.64;
        if (i == 0) prob = 1.0;
        if (i == 15) prob = 1.0;
        if (ppNext01(&c->composerRng) < prob) {
            if (i > 0) {
                int delta = kDeltas[ppNextU32(&c->composerRng) % 7];
                deg = (int)ppClamp((double)(deg + delta), 0.0, 8.0);
            }
            base[i] = deg;
        } else {
            base[i] = -1;
        }
    }

    // ---- Four-bar phrase: two transformed halves + phrase-end fill ----
    int modeA = c->phraseIndex % 4;
    int modeB = (c->phraseIndex + 1 + ((c->phraseIndex / 4) % 2)) % 4;
    if (modeB == modeA) modeB = (modeA + 1) % 4;
    int first[16], second[16], degs[32];
    ppTransformMotif(base, first, modeA);
    ppTransformMotif(base, second, modeB);
    memcpy(degs, first, sizeof(first));
    memcpy(degs + 16, second, sizeof(second));

    if (ppNext01(&c->composerRng) < 0.85) {
        int dir = ppNext01(&c->composerRng) < 0.5 ? 1 : -1;
        int start = 3 + (int)(ppNext01(&c->composerRng) * 4.0);
        degs[30] = (int)ppClamp((double)start, 0.0, 9.0);
        degs[31] = (int)ppClamp((double)(start + dir), 0.0, 9.0);
    }

    for (int k = 0; k < 32; k++) {
        int dg = degs[k];
        if (dg < 0) {
            c->leadMidi[k] = -1;
            c->leadVel[k] = 0.0f;
            continue;
        }
        dg = (int)ppClamp((double)dg, 0.0, 9.0);
        c->leadMidi[k] = d->tonicLead + scale[dg % 7] + 12 * (dg / 7);
        double accent = (k % 4 == 0) ? 1.0 : ((k % 2 == 0) ? 0.86 : 0.74);
        c->leadVel[k] = (float)(accent * (0.88 + 0.12 * ppNext01(&c->composerRng)));
    }
}

static void ppTriggerStep(PPAudioCore *c) {
    const PPSceneDef *d = &kPPScenes[c->activeScene];
    int step = c->stepInBar;
    int bar = c->barInPhrase;
    int phraseStep = bar * 16 + step;
    if (phraseStep == 0) ppComposePhrase(c);

    int intensity = atomic_load_explicit(&c->reqIntensity, memory_order_relaxed);
    if (intensity < 0) intensity = 0;
    if (intensity > 2) intensity = 2;
    double stepSec = c->stepLenSec;

    // Pad chord at the top of every bar.
    if (step == 0) {
        int root = d->root[bar];
        int third = d->minor[bar] ? 3 : 4;
        int seventh = d->minor[bar] ? 10 : 11;
        int notes[4] = { root + 12, root + 12 + third, root + 12 + seventh, root + 24 };
        double pans[4] = { -0.55, -0.18, 0.18, 0.55 };
        double gate = 16.0 * stepSec * 1.02;
        for (int i = 0; i < 4; i++) {
            ppTriggerVoice(c, PPWaveSaw, PPBusPad, ppMidiToFreq(notes[i]),
                           d->padGain * 0.125, pans[i], 0.50, 1.0, 0.72, 1.0, gate, 0.0, 0.0);
        }
    }

    // Bass: octave/fifth pattern plus a quiet sub sine.
    int off = d->bassPat[step];
    if (off != PP_REST) {
        double gate = stepSec * 0.86;
        if (d->bpm > 120.0) gate = stepSec * 0.80;
        int note = d->root[bar] + off;
        ppTriggerVoice(c, PPWaveSaw, PPBusBass, ppMidiToFreq(note),
                       d->bassGain * 0.30, 0.0, 0.006, 0.18, 0.55, 0.06, gate, 0.0, 0.0);
        ppTriggerVoice(c, PPWaveSine, PPBusBass, ppMidiToFreq(note - 12),
                       d->bassGain * 0.22, 0.0, 0.008, 0.22, 0.70, 0.06, gate, 0.0, 0.0);
    }

    // Arpeggio layer (Low keeps only sparse notes).
    int midi = c->arpMidi[phraseStep];
    if (midi >= 0) {
        BOOL play = YES;
        double vscale = 1.0;
        if (intensity == PPAudioIntensityLow) {
            if (c->activeScene == PPAudioSceneMenu) {
                play = (step % 2 == 0);
                vscale = 0.80;
            } else {
                play = (step % 4 == 0);
                vscale = 0.72;
            }
        }
        if (play) {
            double vel = d->arpGain * 0.165 * c->arpVel[phraseStep] * vscale;
            double pan = (phraseStep & 1) ? 0.34 : -0.34;
            ppTriggerVoice(c, PPWaveSquare, PPBusArp, ppMidiToFreq(midi),
                           vel, pan, 0.003, 0.09, 0.22, 0.08, stepSec * 1.55, 0.0, 0.0);
        }
    }

    // Lead joins only at High intensity.
    if (intensity == PPAudioIntensityHigh && d->leadGain > 0.0f && (step & 1) == 0) {
        int slot = phraseStep >> 1;
        int lm = c->leadMidi[slot];
        if (lm >= 0) {
            double gate = stepSec * 3.1;
            if (slot % 8 == 7) gate = stepSec * 1.8;
            double vel = d->leadGain * 0.235 * c->leadVel[slot];
            ppTriggerVoice(c, PPWaveSaw, PPBusLead, ppMidiToFreq(lm),
                           vel, (slot & 2) ? 0.12 : -0.12, 0.012, 0.22, 0.62, 0.20, gate, 0.0, 0.0);
        }
    }

    // Drums: Medium adds light kick + closed hats; High adds full groove.
    if (intensity >= PPAudioIntensityMedium) {
        BOOL high = (intensity == PPAudioIntensityHigh);
        uint16_t bit = (uint16_t)(1u << step);
        if (step == 0 || step == 8 || (high && (d->kickMask & bit))) {
            ppTriggerVoice(c, PPWaveSine, PPBusDrum, 150.0, 0.50, 0.0,
                           0.001, 0.20, 0.0, 0.05, 0.3, 43.0, 30.0);
        }
        if (high && (d->clapMask & bit)) {
            ppTriggerVoice(c, PPWaveNoise, PPBusDrum, 400.0, 0.185, 0.05,
                           0.001, 0.145, 0.0, 0.04, 0.3, 0.0, 0.0);
            ppTriggerVoice(c, PPWaveSine, PPBusDrum, 185.0, 0.085, 0.0,
                           0.001, 0.075, 0.0, 0.04, 0.2, 135.0, 18.0);
        }
        if ((step & 1) == 0) {
            double hvel = high ? 0.042 : 0.030;
            ppTriggerVoice(c, PPWaveHighNoise, PPBusDrum, 400.0, hvel, (step & 2) ? 0.25 : -0.20,
                           0.001, 0.030, 0.0, 0.02, 0.2, 0.0, 0.0);
        }
        if (high && (step & 3) == 2) {
            ppTriggerVoice(c, PPWaveHighNoise, PPBusDrum, 400.0, 0.050, (step & 4) ? 0.30 : -0.30,
                           0.002, 0.16, 0.0, 0.04, 0.3, 0.0, 0.0);
        }
    }

    c->stepInBar++;
    if (c->stepInBar >= 16) {
        c->stepInBar = 0;
        c->barInPhrase++;
        if (c->barInPhrase >= 4) {
            c->barInPhrase = 0;
            c->phraseIndex++;
        }
    }
}

#pragma mark - Scene setup and render parameters

static void ppTargetParams(PPAudioCore *c, int intensity, int paused,
                           double *pad, double *bass, double *arp, double *lead, double *duck) {
    const PPSceneDef *d = &kPPScenes[c->activeScene];
    double bright = intensity <= 0 ? 0.72 : (intensity == 1 ? 1.0 : 1.38);
    double p = paused ? 0.30 : 1.0;
    double base = d->filterBase;
    *pad = ppClamp(base * 0.78 * bright * p, 120.0, 7000.0);
    *bass = ppClamp(440.0 * (intensity >= 2 ? 1.18 : 1.0) * (paused ? 0.62 : 1.0), 90.0, 1200.0);
    *arp = ppClamp(base * 1.70 * bright * p, 180.0, 8000.0);
    *lead = ppClamp(base * 2.05 * (intensity >= 2 ? 1.22 : 1.0) * p, 200.0, 9000.0);
    *duck = paused ? 0.36 : 1.0;
}

static void ppClearMusicBuffers(PPAudioCore *c) {
    if (c->delayL) memset(c->delayL, 0, sizeof(float) * (size_t)c->delayLen);
    if (c->delayR) memset(c->delayR, 0, sizeof(float) * (size_t)c->delayLen);
    c->delayIdx = 0;
    for (int ch = 0; ch < 2; ch++) {
        for (int k = 0; k < 4; k++) {
            if (c->combBuf[ch][k]) memset(c->combBuf[ch][k], 0, sizeof(float) * (size_t)c->combLen[ch][k]);
            c->combIdx[ch][k] = 0;
            c->combFilt[ch][k] = 0.0f;
        }
        for (int k = 0; k < 2; k++) {
            if (c->apBuf[ch][k]) memset(c->apBuf[ch][k], 0, sizeof(float) * (size_t)c->apLen[ch][k]);
            c->apIdx[ch][k] = 0;
        }
        memset(&c->svfPad[ch], 0, sizeof(PPSVF));
        memset(&c->svfBass[ch], 0, sizeof(PPSVF));
        memset(&c->svfArp[ch], 0, sizeof(PPSVF));
        memset(&c->svfLead[ch], 0, sizeof(PPSVF));
    }
    c->dcPrevInL = c->dcPrevOutL = c->dcPrevInR = c->dcPrevOutR = 0.0f;
    memset(c->voices, 0, sizeof(c->voices));
    c->voiceSteal = 0;
}

static void ppApplyScene(PPAudioCore *c, int scene) {
    if (scene < 0) scene = 0;
    if (scene > 3) scene = 3;
    c->activeScene = scene;
    c->pendingScene = scene;
    atomic_store_explicit(&c->activeSceneShared, scene, memory_order_relaxed);
    const PPSceneDef *d = &kPPScenes[scene];
    c->samplesPerStep = c->sr * 60.0 / d->bpm / 4.0;
    c->stepLenSec = 60.0 / d->bpm / 4.0;
    c->stepCountdown = 0.0;
    c->stepInBar = 0;
    c->barInPhrase = 0;
    c->phraseIndex = 0;
    c->arpIdx = 0;
    c->arpDir = 1;
    c->composerRng = c->masterSeed ^ d->seed ^ 0x243F6A8885A308D3ULL;
    if (c->composerRng == 0) c->composerRng = 0x9E3779B97F4A7C15ULL;
    c->noiseRng = c->masterSeed ^ d->seed ^ 0xD1B54A32D192ED03ULL;
    if (c->noiseRng == 0) c->noiseRng = 0x94D049BB133111EBULL;
    memset(c->arpMidi, 0xFF, sizeof(c->arpMidi));
    memset(c->arpVel, 0, sizeof(c->arpVel));
    memset(c->leadMidi, 0xFF, sizeof(c->leadMidi));
    memset(c->leadVel, 0, sizeof(c->leadVel));

    double delaySec = 0.75 * 60.0 / d->bpm; // dotted eighth
    int ds = (int)(delaySec * c->sr);
    if (ds < 1) ds = 1;
    if (ds > c->delayLen - 2) ds = c->delayLen - 2;
    c->delaySamples = (double)ds;

    int intensity = atomic_load_explicit(&c->reqIntensity, memory_order_relaxed);
    if (intensity < 0) intensity = 0;
    if (intensity > 2) intensity = 2;
    int paused = atomic_load_explicit(&c->pausedFlag, memory_order_relaxed) ? 1 : 0;
    c->curIntensity = intensity;
    ppTargetParams(c, intensity, paused, &c->padCut, &c->bassCut, &c->arpCut, &c->leadCut, &c->duckGain);
    ppClearMusicBuffers(c);
}

#pragma mark - Music renderer

void PPAudioCoreRenderMusic(PPAudioCore *c, float *left, float *right, uint32_t frames) {
    if (!c || !left || !right || frames == 0) return;

    const double sr = c->sr;
    const double invSr = 1.0 / sr;
    const double dt = invSr;

    uint32_t remaining = frames;
    uint32_t pos = 0;

    while (remaining > 0) {
        uint32_t chunk = remaining < PP_AUDIO_CHUNK ? remaining : PP_AUDIO_CHUNK;

        int reqIntensity = atomic_load_explicit(&c->reqIntensity, memory_order_relaxed);
        if (reqIntensity < 0) reqIntensity = 0;
        if (reqIntensity > 2) reqIntensity = 2;
        int paused = atomic_load_explicit(&c->pausedFlag, memory_order_relaxed) ? 1 : 0;
        double masterGain = (double)atomic_load_explicit(&c->masterGain, memory_order_relaxed);
        if (masterGain < 0.0) masterGain = 0.0;
        if (masterGain > 2.0) masterGain = 2.0;

        if (!c->switching) {
            int reqScene = atomic_load_explicit(&c->reqScene, memory_order_relaxed);
            if (reqScene < 0) reqScene = 0;
            if (reqScene > 3) reqScene = 3;
            c->pendingScene = reqScene;
        }

        // Bar-quantized, click-free scene switching.
        if (c->switching) {
            c->fadeGain -= (double)chunk / (sr * 0.020);
            if (c->fadeGain <= 0.0) {
                c->fadeGain = 0.0;
                int next = c->pendingScene;
                ppApplyScene(c, next);
                c->switching = 0;
            }
        } else {
            if (c->pendingScene != c->activeScene && c->stepInBar == 0 &&
                c->stepCountdown < (double)chunk) {
                c->switching = 1;
                c->fadeGain = 1.0;
            } else {
                int guard = 0;
                while (c->stepCountdown < (double)chunk && guard++ < 4) {
                    ppTriggerStep(c);
                    c->stepCountdown += c->samplesPerStep;
                }
            }
        }
        if (!c->switching && c->fadeGain < 1.0) {
            c->fadeGain += (double)chunk / (sr * 0.030);
            if (c->fadeGain > 1.0) c->fadeGain = 1.0;
        }

        // Fixed-size per-bus accumulation buffers.
        float busL[PPBusCount][PP_AUDIO_CHUNK];
        float busR[PPBusCount][PP_AUDIO_CHUNK];
        memset(busL, 0, sizeof(busL));
        memset(busR, 0, sizeof(busR));

        // Voices.
        for (int vi = 0; vi < PP_AUDIO_MAX_VOICES; vi++) {
            PPVoice *v = &c->voices[vi];
            if (!v->active) continue;
            float *bl = busL[v->bus];
            float *br = busR[v->bus];
            for (uint32_t i = 0; i < chunk; i++) {
                if (v->gateRemaining > 0.0) {
                    v->gateRemaining -= dt;
                    if (v->gateRemaining <= 0.0 && v->stage < 3) v->stage = 3;
                }
                switch (v->stage) {
                    case 0:
                        v->amp += v->attackInc;
                        if (v->amp >= 1.0) { v->amp = 1.0; v->stage = 1; }
                        break;
                    case 1:
                        v->amp -= v->decayInc;
                        if (v->amp <= v->sustain) {
                            v->amp = v->sustain;
                            if (v->amp <= 1e-5) { v->amp = 0.0; v->active = 0; }
                            else v->stage = 2;
                        }
                        break;
                    case 2:
                        if (v->gateRemaining <= 0.0) v->stage = 3;
                        break;
                    case 3:
                    default:
                        v->amp -= v->releaseRate;
                        if (v->amp <= 0.0) { v->amp = 0.0; v->active = 0; }
                        break;
                }
                if (!v->active) break;

                double curFreq;
                if (v->pitchDecay > 0.0) {
                    curFreq = v->freqEnd + (v->freq - v->freqEnd) * exp(-v->age * v->pitchDecay);
                } else {
                    curFreq = v->freq;
                }
                double stepPhase = curFreq * invSr;
                double s;
                if (v->wave == PPWaveNoise) {
                    s = ppNextNoise(&c->noiseRng);
                } else if (v->wave == PPWaveHighNoise) {
                    double n = ppNextNoise(&c->noiseRng);
                    float hp = 0.86f * (v->hpPrevOut + (float)n - v->hpPrevIn);
                    v->hpPrevIn = (float)n;
                    v->hpPrevOut = hp;
                    s = (double)hp * 1.9;
                } else {
                    s = ppWaveform(v->wave, v->phase, stepPhase);
                }
                double out = s * v->amp * v->vel;
                bl[i] += (float)(out * v->gainL);
                br[i] += (float)(out * v->gainR);

                v->phase += stepPhase;
                if (v->phase >= 1.0) v->phase -= floor(v->phase);
                v->age += dt;
            }
        }

        // Smoothed filter / duck targets.
        double tPad, tBass, tArp, tLead, tDuck;
        ppTargetParams(c, reqIntensity, paused, &tPad, &tBass, &tArp, &tLead, &tDuck);
        c->padCut += (tPad - c->padCut) * 0.08;
        c->bassCut += (tBass - c->bassCut) * 0.08;
        c->arpCut += (tArp - c->arpCut) * 0.08;
        c->leadCut += (tLead - c->leadCut) * 0.08;
        c->duckGain += (tDuck - c->duckGain) * 0.10;
        c->curIntensity = reqIntensity;

        double pA1, pA2, pA3, bA1, bA2, bA3, aA1, aA2, aA3, lA1, lA2, lA3;
        ppSVFCoeffs(c->padCut, 0.90, sr, &pA1, &pA2, &pA3);
        ppSVFCoeffs(c->bassCut, 1.10, sr, &bA1, &bA2, &bA3);
        ppSVFCoeffs(c->arpCut, 1.15, sr, &aA1, &aA2, &aA3);
        ppSVFCoeffs(c->leadCut, 1.35, sr, &lA1, &lA2, &lA3);

        int dSamples = (int)c->delaySamples;
        if (dSamples < 1) dSamples = 1;
        if (dSamples > c->delayLen - 2) dSamples = c->delayLen - 2;

        for (uint32_t i = 0; i < chunk; i++) {
            double padL = ppSVFProcess(&c->svfPad[0], busL[PPBusPad][i], pA1, pA2, pA3);
            double padR = ppSVFProcess(&c->svfPad[1], busR[PPBusPad][i], pA1, pA2, pA3);
            double bassL = ppSVFProcess(&c->svfBass[0], busL[PPBusBass][i], bA1, bA2, bA3);
            double bassR = ppSVFProcess(&c->svfBass[1], busR[PPBusBass][i], bA1, bA2, bA3);
            double arpL = ppSVFProcess(&c->svfArp[0], busL[PPBusArp][i], aA1, aA2, aA3);
            double arpR = ppSVFProcess(&c->svfArp[1], busR[PPBusArp][i], aA1, aA2, aA3);
            double leadL = ppSVFProcess(&c->svfLead[0], busL[PPBusLead][i], lA1, lA2, lA3);
            double leadR = ppSVFProcess(&c->svfLead[1], busR[PPBusLead][i], lA1, lA2, lA3);
            double drumL = busL[PPBusDrum][i];
            double drumR = busR[PPBusDrum][i];

            double dryL = padL + bassL + arpL + leadL + drumL;
            double dryR = padR + bassR + arpR + leadR + drumR;

            // Tempo-synced stereo ping-pong delay.
            int rIdx = c->delayIdx - dSamples;
            if (rIdx < 0) rIdx += c->delayLen;
            double dl = (double)c->delayL[rIdx];
            double dr = (double)c->delayR[rIdx];
            double dSend = (arpL + arpR) * 0.30 + (leadL + leadR) * 0.32 + (padL + padR) * 0.05;
            c->delayL[c->delayIdx] = (float)(dSend + dr * 0.40);
            c->delayR[c->delayIdx] = (float)(dl * 0.40);
            c->delayIdx++;
            if (c->delayIdx >= c->delayLen) c->delayIdx = 0;
            double wetL = dl * 0.36;
            double wetR = dr * 0.36;

            // Compact Schroeder reverb (4 combs + 2 allpasses per channel).
            double revOut[2];
            double revIn[2] = { dryL + wetL * 0.7, dryR + wetR * 0.7 };
            for (int ch = 0; ch < 2; ch++) {
                double in = revIn[ch];
                double sum = 0.0;
                for (int k = 0; k < 4; k++) {
                    int idx = c->combIdx[ch][k];
                    double out = c->combBuf[ch][k][idx];
                    float filt = (float)(out * 0.72 + c->combFilt[ch][k] * 0.28);
                    c->combFilt[ch][k] = filt;
                    c->combBuf[ch][k][idx] = (float)(in + filt * 0.78);
                    idx++;
                    if (idx >= c->combLen[ch][k]) idx = 0;
                    c->combIdx[ch][k] = idx;
                    sum += out;
                }
                double apIn = sum * 0.25;
                for (int k = 0; k < 2; k++) {
                    int idx = c->apIdx[ch][k];
                    double out = c->apBuf[ch][k][idx];
                    c->apBuf[ch][k][idx] = (float)(apIn + out * 0.5);
                    apIn = out - apIn * 0.5;
                    idx++;
                    if (idx >= c->apLen[ch][k]) idx = 0;
                    c->apIdx[ch][k] = idx;
                }
                revOut[ch] = apIn;
            }

            double mixL = dryL + wetL + revOut[0] * 0.20;
            double mixR = dryR + wetR + revOut[1] * 0.20;

            // DC blockers.
            double dcL = mixL - (double)c->dcPrevInL + 0.995 * (double)c->dcPrevOutL;
            c->dcPrevInL = (float)mixL;
            c->dcPrevOutL = (float)dcL;
            double dcR = mixR - (double)c->dcPrevInR + 0.995 * (double)c->dcPrevOutR;
            c->dcPrevInR = (float)mixR;
            c->dcPrevOutR = (float)dcR;

            double g = c->fadeGain * c->duckGain * masterGain;
            double outL = ppSoftClip(dcL * g);
            double outR = ppSoftClip(dcR * g);
            if (masterGain <= 0.0) { outL = 0.0; outR = 0.0; }
            left[pos + i] = (float)outL;
            right[pos + i] = (float)outR;
        }

        c->stepCountdown -= (double)chunk;
        pos += chunk;
        remaining -= chunk;
    }
}

#pragma mark - SFX voices and patterns

static void ppSfxAdd(PPSfxVoice *v, int wave, float start, float len,
                     float f0, float f1, float amp, float noiseMix, float decay) {
    if (v->noteCount >= 6) return;
    PPSfxNote *n = &v->notes[v->noteCount++];
    n->wave = wave;
    n->start = start;
    n->len = len;
    n->f0 = f0;
    n->f1 = (f1 > 0.0f) ? f1 : f0;
    n->amp = amp;
    n->noiseMix = noiseMix;
    n->decay = decay;
    float end = start + len;
    if (end > v->duration) v->duration = end;
}

static void ppSfxStart(PPAudioCore *c, int kind, float param) {
    // NaN fails both comparisons, so normalize non-finite values first.
    if (!isfinite(param)) param = 0.0f;
    if (param < 0.0f) param = 0.0f;
    if (param > 1.0f) param = 1.0f;

    PPSfxVoice *v = NULL;
    for (int i = 0; i < PP_AUDIO_SFX_VOICES; i++) {
        if (!c->sfx[i].active) { v = &c->sfx[i]; break; }
    }
    if (!v) {
        int idx = (c->sfxSteal++) & (PP_AUDIO_SFX_VOICES - 1);
        v = &c->sfx[idx];
    }
    memset(v, 0, sizeof(*v));
    v->active = 1;
    v->kind = kind;
    v->param = param;
    v->age = 0.0f;
    v->duration = 0.0f;
    v->noteCount = 0;
    v->gainL = 1.0;
    v->gainR = 1.0;

    switch (kind) {
        case PPAudioSfxUIHover:
            ppSfxAdd(v, PPWaveSine, 0.0f, 0.035f, 1500.0f, 1200.0f, 0.07f, 0.0f, 28.0f);
            break;
        case PPAudioSfxUIClick:
            ppSfxAdd(v, PPWaveSquare, 0.0f, 0.05f, 880.0f, 1320.0f, 0.20f, 0.0f, 20.0f);
            ppSfxAdd(v, PPWaveSine, 0.015f, 0.06f, 1320.0f, 1320.0f, 0.10f, 0.0f, 22.0f);
            break;
        case PPAudioSfxPaddleHit: {
            float f0 = 250.0f + 180.0f * param;
            float f1 = 380.0f + 260.0f * param;
            ppSfxAdd(v, PPWaveSquare, 0.0f, 0.08f, f0, f1, 0.34f, 0.0f, 24.0f);
            ppSfxAdd(v, PPWaveSine, 0.0f, 0.10f, f0 * 0.5f, f1 * 0.5f, 0.20f, 0.0f, 18.0f);
            ppSfxAdd(v, PPWaveNone, 0.0f, 0.025f, 0.0f, 0.0f, 0.10f, 1.0f, 90.0f);
            break;
        }
        case PPAudioSfxWallHit:
            ppSfxAdd(v, PPWaveSine, 0.0f, 0.06f, 380.0f, 320.0f, 0.17f, 0.15f, 32.0f);
            break;
        case PPAudioSfxBrickCrack: {
            float f0 = 300.0f + 120.0f * param;
            ppSfxAdd(v, PPWaveSquare, 0.0f, 0.055f, f0, f0 * 1.18f, 0.25f, 0.0f, 26.0f);
            ppSfxAdd(v, PPWaveNone, 0.0f, 0.025f, 0.0f, 0.0f, 0.09f, 1.0f, 90.0f);
            break;
        }
        case PPAudioSfxBrickBreak: {
            float f0 = 420.0f + 140.0f * param;
            ppSfxAdd(v, PPWaveSquare, 0.0f, 0.11f, f0, f0 * 2.1f, 0.25f, 0.0f, 16.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.01f, 0.13f, f0 * 2.0f, f0 * 2.6f, 0.13f, 0.0f, 14.0f);
            ppSfxAdd(v, PPWaveNone, 0.0f, 0.06f, 0.0f, 0.0f, 0.14f, 1.0f, 45.0f);
            break;
        }
        case PPAudioSfxPickupSpawn:
            ppSfxAdd(v, PPWaveSine, 0.0f, 0.07f, 880.0f, 880.0f, 0.15f, 0.0f, 10.0f);
            ppSfxAdd(v, PPWaveSine, 0.06f, 0.09f, 1175.0f, 1319.0f, 0.17f, 0.0f, 10.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.06f, 0.08f, 2350.0f, 2350.0f, 0.05f, 0.0f, 14.0f);
            break;
        case PPAudioSfxPickupCollect:
            ppSfxAdd(v, PPWaveTriangle, 0.0f, 0.085f, 659.0f, 659.0f, 0.20f, 0.0f, 8.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.055f, 0.085f, 880.0f, 880.0f, 0.20f, 0.0f, 8.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.11f, 0.085f, 1319.0f, 1319.0f, 0.20f, 0.0f, 8.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.165f, 0.22f, 1760.0f, 1760.0f, 0.24f, 0.0f, 8.0f);
            ppSfxAdd(v, PPWaveSine, 0.165f, 0.22f, 880.0f, 880.0f, 0.10f, 0.0f, 8.0f);
            break;
        case PPAudioSfxTargetHit: {
            float f0 = 880.0f + 140.0f * param;
            ppSfxAdd(v, PPWaveTriangle, 0.0f, 0.10f, f0, f0, 0.20f, 0.0f, 10.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.04f, 0.10f, f0 * 1.25f, f0 * 1.25f, 0.20f, 0.0f, 10.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.08f, 0.11f, f0 * 1.5f, f0 * 1.5f, 0.21f, 0.0f, 10.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.12f, 0.22f, f0 * 2.0f, f0 * 2.0f, 0.24f, 0.0f, 9.0f);
            ppSfxAdd(v, PPWaveSquare, 0.12f, 0.16f, f0 * 2.0f, f0 * 2.0f, 0.06f, 0.0f, 12.0f);
            break;
        }
        case PPAudioSfxScore:
            ppSfxAdd(v, PPWaveTriangle, 0.0f, 0.11f, 392.0f, 392.0f, 0.21f, 0.0f, 7.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.08f, 0.11f, 523.0f, 523.0f, 0.21f, 0.0f, 7.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.16f, 0.22f, 659.0f, 659.0f, 0.22f, 0.0f, 6.0f);
            ppSfxAdd(v, PPWaveSquare, 0.16f, 0.16f, 659.0f, 659.0f, 0.05f, 0.0f, 9.0f);
            break;
        case PPAudioSfxLifeLost:
            ppSfxAdd(v, PPWaveSaw, 0.0f, 0.55f, 280.0f, 85.0f, 0.26f, 0.0f, 4.5f);
            ppSfxAdd(v, PPWaveSine, 0.0f, 0.55f, 150.0f, 55.0f, 0.22f, 0.0f, 4.0f);
            ppSfxAdd(v, PPWaveNone, 0.0f, 0.06f, 0.0f, 0.0f, 0.10f, 1.0f, 60.0f);
            break;
        case PPAudioSfxCountdownTick:
            ppSfxAdd(v, PPWaveSquare, 0.0f, 0.09f, 660.0f, 660.0f, 0.24f, 0.0f, 16.0f);
            ppSfxAdd(v, PPWaveSine, 0.0f, 0.10f, 330.0f, 330.0f, 0.16f, 0.0f, 14.0f);
            break;
        case PPAudioSfxTimeWarning:
            ppSfxAdd(v, PPWaveSquare, 0.0f, 0.11f, 880.0f, 880.0f, 0.22f, 0.0f, 12.0f);
            ppSfxAdd(v, PPWaveSquare, 0.13f, 0.11f, 880.0f, 880.0f, 0.19f, 0.0f, 12.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.0f, 0.22f, 440.0f, 440.0f, 0.10f, 0.0f, 8.0f);
            break;
        case PPAudioSfxMatchWin:
            ppSfxAdd(v, PPWaveTriangle, 0.0f, 0.22f, 523.25f, 523.25f, 0.22f, 0.0f, 5.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.11f, 0.22f, 659.25f, 659.25f, 0.22f, 0.0f, 5.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.22f, 0.22f, 783.99f, 783.99f, 0.23f, 0.0f, 5.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.33f, 0.26f, 1046.50f, 1046.50f, 0.23f, 0.0f, 5.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.48f, 0.50f, 1318.50f, 1318.50f, 0.25f, 0.0f, 4.0f);
            ppSfxAdd(v, PPWaveSquare, 0.48f, 0.40f, 1318.50f, 1318.50f, 0.06f, 0.0f, 6.0f);
            break;
        case PPAudioSfxMatchLose:
            ppSfxAdd(v, PPWaveSaw, 0.0f, 0.32f, 392.0f, 392.0f, 0.20f, 0.0f, 4.5f);
            ppSfxAdd(v, PPWaveSaw, 0.14f, 0.32f, 329.63f, 329.63f, 0.20f, 0.0f, 4.5f);
            ppSfxAdd(v, PPWaveSaw, 0.28f, 0.32f, 261.63f, 261.63f, 0.21f, 0.0f, 4.5f);
            ppSfxAdd(v, PPWaveSaw, 0.44f, 0.55f, 196.0f, 185.0f, 0.23f, 0.0f, 4.0f);
            ppSfxAdd(v, PPWaveSine, 0.44f, 0.55f, 98.0f, 92.5f, 0.17f, 0.0f, 3.5f);
            break;
        case PPAudioSfxTimeUp:
            ppSfxAdd(v, PPWaveTriangle, 0.0f, 0.13f, 783.99f, 783.99f, 0.21f, 0.0f, 7.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.09f, 0.13f, 659.25f, 659.25f, 0.21f, 0.0f, 7.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.18f, 0.16f, 783.99f, 783.99f, 0.22f, 0.0f, 7.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.27f, 0.18f, 1046.50f, 1046.50f, 0.22f, 0.0f, 6.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.40f, 0.42f, 1318.50f, 1318.50f, 0.24f, 0.0f, 5.0f);
            ppSfxAdd(v, PPWaveSquare, 0.40f, 0.34f, 1318.50f, 1318.50f, 0.055f, 0.0f, 7.0f);
            break;
        case PPAudioSfxPause:
            ppSfxAdd(v, PPWaveTriangle, 0.0f, 0.08f, 440.0f, 440.0f, 0.19f, 0.0f, 10.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.07f, 0.12f, 330.0f, 330.0f, 0.19f, 0.0f, 8.0f);
            break;
        case PPAudioSfxResume:
            ppSfxAdd(v, PPWaveTriangle, 0.0f, 0.08f, 330.0f, 330.0f, 0.19f, 0.0f, 10.0f);
            ppSfxAdd(v, PPWaveTriangle, 0.07f, 0.12f, 440.0f, 440.0f, 0.19f, 0.0f, 8.0f);
            break;
        default:
            v->active = 0;
            break;
    }
}

void PPAudioCoreRenderSfx(PPAudioCore *c, float *left, float *right, uint32_t frames) {
    if (!c || !left || !right || frames == 0) return;
    memset(left, 0, sizeof(float) * frames);
    memset(right, 0, sizeof(float) * frames);

    double masterGain = (double)atomic_load_explicit(&c->masterGain, memory_order_relaxed);
    if (masterGain < 0.0) masterGain = 0.0;
    if (masterGain > 2.0) masterGain = 2.0;
    if (masterGain <= 0.0) return;

    const double sr = c->sr;
    const double dt = 1.0 / sr;
    uint32_t remaining = frames;
    uint32_t pos = 0;

    while (remaining > 0) {
        uint32_t chunk = remaining < PP_AUDIO_CHUNK ? remaining : PP_AUDIO_CHUNK;

        // Pop a bounded number of queued effects per chunk.
        for (int popped = 0; popped < 4; popped++) {
            uint32_t tail = atomic_load_explicit(&c->sfxTail, memory_order_relaxed);
            uint32_t head = atomic_load_explicit(&c->sfxHead, memory_order_acquire);
            if (tail == head) break;
            PPSfxCommand cmd = c->sfxQueue[tail & PP_AUDIO_QUEUE_MASK];
            atomic_store_explicit(&c->sfxTail, tail + 1, memory_order_release);
            ppSfxStart(c, cmd.kind, cmd.param);
        }

        double accL[PP_AUDIO_CHUNK];
        double accR[PP_AUDIO_CHUNK];
        for (uint32_t i = 0; i < chunk; i++) { accL[i] = 0.0; accR[i] = 0.0; }

        for (int vi = 0; vi < PP_AUDIO_SFX_VOICES; vi++) {
            PPSfxVoice *v = &c->sfx[vi];
            if (!v->active) continue;
            float localAge = v->age;
            for (uint32_t i = 0; i < chunk; i++) {
                if (localAge >= v->duration) { v->active = 0; break; }
                double sum = 0.0;
                for (int ni = 0; ni < v->noteCount; ni++) {
                    const PPSfxNote *n = &v->notes[ni];
                    double t = (double)localAge - (double)n->start;
                    if (t < 0.0 || t >= (double)n->len) continue;
                    double frac = t / (double)n->len;
                    double freq = (double)n->f0 + ((double)n->f1 - (double)n->f0) * frac;
                    double sig = 0.0;
                    if (n->wave != PPWaveNone) {
                        double ph = t * freq;
                        ph -= floor(ph);
                        sig = ppWaveform(n->wave, ph, freq / sr);
                    }
                    if (n->noiseMix > 0.0f) {
                        double ns = ppNextNoise(&c->sfxNoiseRng);
                        sig = sig * (1.0 - (double)n->noiseMix) + ns * (double)n->noiseMix;
                    }
                    double att = t * 400.0;
                    if (att > 1.0) att = 1.0;
                    double tail = ((double)n->len - t) / ((double)n->len * 0.18 + 1e-6);
                    if (tail > 1.0) tail = 1.0;
                    double env = att * tail * expf(-(float)((double)n->decay * t));
                    sum += sig * env * (double)n->amp;
                }
                accL[i] += sum * v->gainL;
                accR[i] += sum * v->gainR;
                localAge += (float)dt;
            }
            v->age = localAge;
            if (v->age >= v->duration) v->active = 0;
        }

        for (uint32_t i = 0; i < chunk; i++) {
            left[pos + i] = (float)ppSoftClip(accL[i] * masterGain);
            right[pos + i] = (float)ppSoftClip(accR[i] * masterGain);
        }
        pos += chunk;
        remaining -= chunk;
    }
}

#pragma mark - SPSC SFX queue

static inline bool ppSfxQueuePush(PPAudioCore *c, int kind, float param) {
    uint32_t head = atomic_load_explicit(&c->sfxHead, memory_order_relaxed);
    uint32_t tail = atomic_load_explicit(&c->sfxTail, memory_order_acquire);
    if (head - tail >= (uint32_t)PP_AUDIO_QUEUE_CAP) {
        atomic_fetch_add_explicit(&c->sfxDropped, 1u, memory_order_relaxed);
        return false;
    }
    c->sfxQueue[head & PP_AUDIO_QUEUE_MASK].kind = kind;
    c->sfxQueue[head & PP_AUDIO_QUEUE_MASK].param = param;
    atomic_store_explicit(&c->sfxHead, head + 1u, memory_order_release);
    return true;
}

#pragma mark - Public API

#define PP_AUDIO_DEFAULT_SEED 0x504F4E47504F50ULL

PPAudioCore *PPAudioCoreCreateWithSeed(double sampleRate, uint64_t seed) {
    if (!isfinite(sampleRate)) sampleRate = 48000.0;
    if (sampleRate < 8000.0) sampleRate = 8000.0;
    if (sampleRate > 192000.0) sampleRate = 192000.0;

    PPAudioCore *c = (PPAudioCore *)calloc(1, sizeof(PPAudioCore));
    if (!c) return NULL;
    c->sr = sampleRate;
    c->masterSeed = seed;
    atomic_init(&c->reqScene, PPAudioSceneMenu);
    atomic_init(&c->activeSceneShared, PPAudioSceneMenu);
    atomic_init(&c->reqIntensity, PPAudioIntensityLow);
    atomic_init(&c->pausedFlag, 0);
    atomic_init(&c->masterGain, 1.0f);
    atomic_init(&c->sfxHead, 0u);
    atomic_init(&c->sfxTail, 0u);
    atomic_init(&c->sfxDropped, 0u);

    c->delayLen = (int)(sampleRate * 1.8) + 8;
    c->delayL = (float *)calloc((size_t)c->delayLen, sizeof(float));
    c->delayR = (float *)calloc((size_t)c->delayLen, sizeof(float));
    if (!c->delayL || !c->delayR) { PPAudioCoreDestroy(c); return NULL; }

    static const double kCombSec[2][4] = {
        { 0.0297, 0.0371, 0.0411, 0.0437 },
        { 0.0311, 0.0383, 0.0423, 0.0451 },
    };
    static const double kAllpassSec[2][2] = {
        { 0.0051, 0.0017 },
        { 0.0053, 0.0019 },
    };
    for (int ch = 0; ch < 2; ch++) {
        for (int k = 0; k < 4; k++) {
            int len = (int)(sampleRate * kCombSec[ch][k]) + 2;
            c->combLen[ch][k] = len;
            c->combBuf[ch][k] = (float *)calloc((size_t)len, sizeof(float));
            if (!c->combBuf[ch][k]) { PPAudioCoreDestroy(c); return NULL; }
        }
        for (int k = 0; k < 2; k++) {
            int len = (int)(sampleRate * kAllpassSec[ch][k]) + 2;
            c->apLen[ch][k] = len;
            c->apBuf[ch][k] = (float *)calloc((size_t)len, sizeof(float));
            if (!c->apBuf[ch][k]) { PPAudioCoreDestroy(c); return NULL; }
        }
    }
    c->sfxNoiseRng = seed ^ 0x5DEECE66D1234567ULL;
    if (c->sfxNoiseRng == 0) c->sfxNoiseRng = 0xB5297A4D3C6EF372ULL;
    c->fadeGain = 1.0;
    c->switching = 0;
    c->curIntensity = -1;
    ppApplyScene(c, PPAudioSceneMenu);
    c->fadeGain = 1.0;
    return c;
}

PPAudioCore *PPAudioCoreCreate(double sampleRate) {
    return PPAudioCoreCreateWithSeed(sampleRate, PP_AUDIO_DEFAULT_SEED);
}

void PPAudioCoreDestroy(PPAudioCore *c) {
    if (!c) return;
    free(c->delayL);
    free(c->delayR);
    for (int ch = 0; ch < 2; ch++) {
        for (int k = 0; k < 4; k++) free(c->combBuf[ch][k]);
        for (int k = 0; k < 2; k++) free(c->apBuf[ch][k]);
    }
    free(c);
}

void PPAudioCoreReset(PPAudioCore *c) {
    if (!c) return;
    int scene = atomic_load_explicit(&c->reqScene, memory_order_relaxed);
    if (scene < 0) scene = 0;
    if (scene > 3) scene = 3;
    c->switching = 0;
    ppApplyScene(c, scene);
    c->fadeGain = 1.0;
    memset(c->sfx, 0, sizeof(c->sfx));
    c->sfxSteal = 0;
    c->sfxNoiseRng = c->masterSeed ^ 0x5DEECE66D1234567ULL;
    if (c->sfxNoiseRng == 0) c->sfxNoiseRng = 0xB5297A4D3C6EF372ULL;
}

void PPAudioCoreSetScene(PPAudioCore *c, int scene) {
    if (!c) return;
    if (scene < 0) scene = 0;
    if (scene > 3) scene = 3;
    atomic_store_explicit(&c->reqScene, scene, memory_order_relaxed);
}

void PPAudioCoreSetIntensity(PPAudioCore *c, int intensity) {
    if (!c) return;
    if (intensity < 0) intensity = 0;
    if (intensity > 2) intensity = 2;
    atomic_store_explicit(&c->reqIntensity, intensity, memory_order_relaxed);
}

void PPAudioCoreSetPaused(PPAudioCore *c, bool paused) {
    if (!c) return;
    atomic_store_explicit(&c->pausedFlag, paused ? 1 : 0, memory_order_relaxed);
}

void PPAudioCoreSetMasterGain(PPAudioCore *c, float gain) {
    if (!c) return;
    if (!isfinite(gain)) gain = 0.0f;
    if (gain < 0.0f) gain = 0.0f;
    if (gain > 2.0f) gain = 2.0f;
    atomic_store_explicit(&c->masterGain, gain, memory_order_relaxed);
}

void PPAudioCorePushSfx(PPAudioCore *c, int kind, float param) {
    if (!c) return;
    ppSfxQueuePush(c, kind, param);
}

uint32_t PPAudioCoreDroppedSfxCount(const PPAudioCore *c) {
    if (!c) return 0;
    return atomic_load_explicit((_Atomic uint32_t *)&c->sfxDropped, memory_order_relaxed);
}

uint32_t PPAudioCorePendingSfxCount(const PPAudioCore *c) {
    if (!c) return 0;
    uint32_t head = atomic_load_explicit((_Atomic uint32_t *)&c->sfxHead, memory_order_acquire);
    uint32_t tail = atomic_load_explicit((_Atomic uint32_t *)&c->sfxTail, memory_order_acquire);
    return head - tail;
}

int PPAudioCoreActiveScene(PPAudioCore *c) {
    if (!c) return 0;
    return atomic_load_explicit(&c->activeSceneShared, memory_order_relaxed);
}

double PPAudioCoreSampleRate(const PPAudioCore *c) {
    if (!c) return 0.0;
    return c->sr;
}
