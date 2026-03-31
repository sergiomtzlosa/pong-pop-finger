#import <Foundation/Foundation.h>
#include <stdint.h>
#include <stdbool.h>

NS_ASSUME_NONNULL_BEGIN

/// Music scenes. Each scene selects tempo, key, progression, grooves and mix.
typedef NS_ENUM(int, PPAudioScene) {
    PPAudioSceneMenu = 0,
    PPAudioSceneClassic = 1,
    PPAudioSceneBreakout = 2,
    PPAudioSceneBlitz = 3,
};

/// Adaptive layer intensity: Low = pad/bass/subtle arp, Medium = +arp/hats/
/// light kick, High = +lead/clap/open hats/brighter filters.
typedef NS_ENUM(int, PPAudioIntensity) {
    PPAudioIntensityLow = 0,
    PPAudioIntensityMedium = 1,
    PPAudioIntensityHigh = 2,
};

/// Synthesized sound effects. `param` is a normalized 0..1 variation value
/// (velocity, combo heat, etc.) interpreted per kind.
typedef NS_ENUM(int, PPAudioSfxKind) {
    PPAudioSfxUIHover = 0,
    PPAudioSfxUIClick = 1,
    PPAudioSfxPaddleHit = 2,
    PPAudioSfxWallHit = 3,
    PPAudioSfxBrickCrack = 4,
    PPAudioSfxBrickBreak = 5,
    PPAudioSfxPickupSpawn = 6,
    PPAudioSfxPickupCollect = 7,
    PPAudioSfxTargetHit = 8,
    PPAudioSfxScore = 9,
    PPAudioSfxLifeLost = 10,
    PPAudioSfxCountdownTick = 11,
    PPAudioSfxTimeWarning = 12,
    PPAudioSfxMatchWin = 13,
    PPAudioSfxMatchLose = 14,
    PPAudioSfxTimeUp = 15,
    PPAudioSfxPause = 16,
    PPAudioSfxResume = 17,
};

/// Opaque real-time synthesizer. Control setters use C11 atomics; the two
/// render functions are real-time safe (no locks, allocation, I/O or ObjC).
typedef struct PPAudioCore PPAudioCore;

/// Creates a core at the given sample rate (clamped to 8000..192000) using the
/// default deterministic master seed. Returns NULL on allocation failure.
PPAudioCore * _Nullable PPAudioCoreCreate(double sampleRate);

/// Same as PPAudioCoreCreate, with a caller-supplied master seed. Identical
/// seeds and command traces produce bit-identical audio.
PPAudioCore * _Nullable PPAudioCoreCreateWithSeed(double sampleRate, uint64_t seed);

void PPAudioCoreDestroy(PPAudioCore * _Nullable core);

/// Thread-safe request setters. Scene changes take effect, with a short
/// click-free fade, at the next bar boundary. Set functions are safe to call
/// from the main thread while audio renders.
void PPAudioCoreSetScene(PPAudioCore *core, int scene);
void PPAudioCoreSetIntensity(PPAudioCore *core, int intensity);
void PPAudioCoreSetPaused(PPAudioCore *core, bool paused);
/// Applied to both music and SFX output. 0 produces exact silence.
void PPAudioCoreSetMasterGain(PPAudioCore *core, float gain);

/// Enqueues a sound effect into the lock-free SPSC ring buffer (capacity 64).
/// Drops silently when full. Typically called from the main thread.
void PPAudioCorePushSfx(PPAudioCore *core, int kind, float param);

/// Renders stereo floating-point music into separate left/right buffers.
/// Both buffers must be valid and non-overlapping with `frames` samples each.
void PPAudioCoreRenderMusic(PPAudioCore *core, float *left, float *right, uint32_t frames);

/// Renders stereo floating-point SFX into separate left/right buffers.
void PPAudioCoreRenderSfx(PPAudioCore *core, float *left, float *right, uint32_t frames);

/// Diagnostics for tests and Settings.
uint32_t PPAudioCoreDroppedSfxCount(const PPAudioCore *core);
uint32_t PPAudioCorePendingSfxCount(const PPAudioCore *core);
int PPAudioCoreActiveScene(PPAudioCore *core);
double PPAudioCoreSampleRate(const PPAudioCore *core);

NS_ASSUME_NONNULL_END
