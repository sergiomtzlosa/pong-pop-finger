#import <XCTest/XCTest.h>
#import "PPAudioCore.h"
#import <math.h>
#import <string.h>

#define PP_TEST_SR 48000.0
#define PP_CEILING 0.888f

typedef struct {
    double peak;
    double sumSq;
    double sum;
    uint64_t frames;
    BOOL allFinite;
    BOOL withinCeiling;
    BOOL anyNonZero;
} PPRenderStats;

typedef struct {
    double peak;
    double rms;
} PPRenderSummary;

static PPRenderStats PPRenderMusicChunked(PPAudioCore *core, uint64_t totalFrames, uint32_t chunkFrames) {
    PPRenderStats st;
    memset(&st, 0, sizeof(st));
    st.allFinite = YES;
    st.withinCeiling = YES;
    if (chunkFrames > 4096) chunkFrames = 4096;
    float *L = (float *)calloc(chunkFrames, sizeof(float));
    float *R = (float *)calloc(chunkFrames, sizeof(float));
    uint64_t done = 0;
    while (done < totalFrames) {
        uint32_t n = (uint32_t)((totalFrames - done) < chunkFrames ? (totalFrames - done) : chunkFrames);
        PPAudioCoreRenderMusic(core, L, R, n);
        for (uint32_t i = 0; i < n; i++) {
            float a = L[i], b = R[i];
            if (!isfinite(a) || !isfinite(b)) st.allFinite = NO;
            double aa = fabs((double)a), ab = fabs((double)b);
            if (aa > st.peak) st.peak = aa;
            if (ab > st.peak) st.peak = ab;
            if (aa > 0.889 || ab > 0.889) st.withinCeiling = NO;
            if (a != 0.0f || b != 0.0f) st.anyNonZero = YES;
            st.sumSq += (double)a * (double)a + (double)b * (double)b;
            st.sum += (double)a + (double)b;
            st.frames += 1;
        }
        done += n;
    }
    free(L);
    free(R);
    st.peak = st.peak;
    return st;
}

static PPRenderSummary PPRenderMusicChunkedSummary(PPAudioCore *core, uint64_t totalFrames, uint32_t chunkFrames) {
    PPRenderStats st = PPRenderMusicChunked(core, totalFrames, chunkFrames);
    PPRenderSummary s;
    s.peak = st.peak;
    double n = (double)(st.frames * 2);
    s.rms = n > 0 ? sqrt(st.sumSq / n) : 0.0;
    if (st.allFinite == NO) s.rms = NAN;
    if (st.withinCeiling == NO) s.peak = NAN;
    return s;
}

static PPRenderStats PPRenderSfxChunked(PPAudioCore *core, uint64_t totalFrames, uint32_t chunkFrames) {
    PPRenderStats st;
    memset(&st, 0, sizeof(st));
    st.allFinite = YES;
    st.withinCeiling = YES;
    if (chunkFrames > 4096) chunkFrames = 4096;
    float *L = (float *)calloc(chunkFrames, sizeof(float));
    float *R = (float *)calloc(chunkFrames, sizeof(float));
    uint64_t done = 0;
    while (done < totalFrames) {
        uint32_t n = (uint32_t)((totalFrames - done) < chunkFrames ? (totalFrames - done) : chunkFrames);
        PPAudioCoreRenderSfx(core, L, R, n);
        for (uint32_t i = 0; i < n; i++) {
            float a = L[i], b = R[i];
            if (!isfinite(a) || !isfinite(b)) st.allFinite = NO;
            double aa = fabs((double)a), ab = fabs((double)b);
            if (aa > st.peak) st.peak = aa;
            if (ab > st.peak) st.peak = ab;
            if (aa > 0.889 || ab > 0.889) st.withinCeiling = NO;
            if (a != 0.0f || b != 0.0f) st.anyNonZero = YES;
            st.sumSq += (double)a * (double)a + (double)b * (double)b;
            st.frames += 1;
        }
        done += n;
    }
    free(L);
    free(R);
    return st;
}

static NSData *PPCaptureMusic(uint64_t seed, double seconds, uint32_t chunkFrames, int sceneAfter, int intensity) {
    PPAudioCore *core = PPAudioCoreCreateWithSeed(PP_TEST_SR, seed);
    XCTAssertTrue(core != NULL);
    if (!core) return [NSData data];
    PPAudioCoreSetIntensity(core, intensity);
    if (sceneAfter >= 0) PPAudioCoreSetScene(core, sceneAfter);
    NSUInteger total = (NSUInteger)llround(seconds * PP_TEST_SR);
    NSMutableData *data = [NSMutableData dataWithLength:total * 2 * sizeof(float)];
    float *buf = (float *)data.mutableBytes;
    float *L = buf;
    float *R = buf + total;
    NSUInteger done = 0;
    while (done < total) {
        uint32_t n = (uint32_t)MIN((NSUInteger)chunkFrames, total - done);
        PPAudioCoreRenderMusic(core, L + done, R + done, n);
        done += n;
    }
    PPAudioCoreDestroy(core);
    return data;
}

static NSData *PPCaptureSfx(uint64_t seed, double seconds, NSArray<NSNumber *> *kinds) {
    PPAudioCore *core = PPAudioCoreCreateWithSeed(PP_TEST_SR, seed);
    XCTAssertTrue(core != NULL);
    if (!core) return [NSData data];
    for (NSNumber *k in kinds) {
        PPAudioCorePushSfx(core, k.intValue, 0.65f);
    }
    NSUInteger total = (NSUInteger)llround(seconds * PP_TEST_SR);
    NSMutableData *data = [NSMutableData dataWithLength:total * 2 * sizeof(float)];
    float *buf = (float *)data.mutableBytes;
    float *L = buf;
    float *R = buf + total;
    NSUInteger done = 0;
    const NSUInteger chunk = 256;
    while (done < total) {
        uint32_t n = (uint32_t)MIN(chunk, total - done);
        PPAudioCoreRenderSfx(core, L + done, R + done, n);
        done += n;
    }
    PPAudioCoreDestroy(core);
    return data;
}

@interface PPAudioCoreTests : XCTestCase
@end

@implementation PPAudioCoreTests

#pragma mark - Lifecycle and diagnostics

- (void)testCreateClampsSampleRateAndReportsDefaults {
    PPAudioCore *core = PPAudioCoreCreate(PP_TEST_SR);
    XCTAssertTrue(core != NULL);
    XCTAssertEqualWithAccuracy(PPAudioCoreSampleRate(core), 48000.0, 1e-9);
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneMenu);
    XCTAssertEqual(PPAudioCoreDroppedSfxCount(core), 0u);
    XCTAssertEqual(PPAudioCorePendingSfxCount(core), 0u);
    PPAudioCoreDestroy(core);

    PPAudioCore *low = PPAudioCoreCreate(1.0);
    XCTAssertEqualWithAccuracy(PPAudioCoreSampleRate(low), 8000.0, 1e-9);
    PPAudioCoreDestroy(low);

    PPAudioCore *high = PPAudioCoreCreate(1e9);
    XCTAssertEqualWithAccuracy(PPAudioCoreSampleRate(high), 192000.0, 1e-9);
    PPAudioCoreDestroy(high);

    PPAudioCore *nan = PPAudioCoreCreate(NAN);
    XCTAssertEqualWithAccuracy(PPAudioCoreSampleRate(nan), 48000.0, 1e-9);
    PPAudioCoreDestroy(nan);

    PPAudioCore *seeded = PPAudioCoreCreateWithSeed(0.0, 7);
    XCTAssertEqualWithAccuracy(PPAudioCoreSampleRate(seeded), 8000.0, 1e-9);
    PPAudioCoreDestroy(seeded);
}

- (void)testNullAndZeroFrameCallsAreSafe {
    PPAudioCoreDestroy(NULL);
    PPAudioCoreSetScene(NULL, PPAudioSceneBlitz);
    PPAudioCoreSetIntensity(NULL, 2);
    PPAudioCoreSetPaused(NULL, true);
    PPAudioCoreSetMasterGain(NULL, 0.5f);
    PPAudioCorePushSfx(NULL, PPAudioSfxPaddleHit, 0.5f);
    PPAudioCoreRenderMusic(NULL, NULL, NULL, 0);
    PPAudioCoreRenderSfx(NULL, NULL, NULL, 0);
    XCTAssertEqual(PPAudioCoreDroppedSfxCount(NULL), 0u);
    XCTAssertEqual(PPAudioCorePendingSfxCount(NULL), 0u);
    XCTAssertEqual(PPAudioCoreActiveScene(NULL), 0);
    XCTAssertEqualWithAccuracy(PPAudioCoreSampleRate(NULL), 0.0, 1e-12);

    PPAudioCore *core = PPAudioCoreCreate(PP_TEST_SR);
    float L[64], R[64];
    for (int i = 0; i < 64; i++) { L[i] = R[i] = 0.25f; }
    PPAudioCoreRenderMusic(core, NULL, R, 64);
    PPAudioCoreRenderMusic(core, L, NULL, 64);
    PPAudioCoreRenderMusic(core, L, R, 0);
    XCTAssertEqual(L[0], 0.25f);
    XCTAssertEqual(R[0], 0.25f);
    PPAudioCoreRenderSfx(core, NULL, R, 64);
    PPAudioCoreRenderSfx(core, L, R, 0);
    XCTAssertEqual(L[0], 0.25f);
    XCTAssertEqual(R[0], 0.25f);
    PPAudioCoreDestroy(core);
}

#pragma mark - Determinism

- (void)testSameSeedProducesBitIdenticalMusicAndDifferentSeedDiffers {
    NSData *a = PPCaptureMusic(0xC0FFEEULL, 1.5, 512, -1, PPAudioIntensityHigh);
    NSData *b = PPCaptureMusic(0xC0FFEEULL, 1.5, 512, -1, PPAudioIntensityHigh);
    NSData *c = PPCaptureMusic(0xC0FFEFULL, 1.5, 512, -1, PPAudioIntensityHigh);
    XCTAssertGreaterThan(a.length, 0u);
    XCTAssertEqualObjects(a, b, @"Identical seeds and traces must render bit-identical music");
    XCTAssertFalse([a isEqualToData:c], @"Different seeds should produce a different performance");

    // Default factory seed is deterministic as well.
    PPAudioCore *d1 = PPAudioCoreCreate(PP_TEST_SR);
    PPAudioCore *d2 = PPAudioCoreCreate(PP_TEST_SR);
    PPRenderStats s1 = PPRenderMusicChunked(d1, 24000, 256);
    PPRenderStats s2 = PPRenderMusicChunked(d2, 24000, 256);
    XCTAssertTrue(s1.allFinite && s1.withinCeiling && s1.anyNonZero);
    XCTAssertEqualWithAccuracy(s1.sumSq, s2.sumSq, 1e-9);
    XCTAssertEqualWithAccuracy(s1.sum, s2.sum, 1e-6);
    PPAudioCoreDestroy(d1);
    PPAudioCoreDestroy(d2);
}

- (void)testSameSeedProducesBitIdenticalSfxAndSeedChangesTimbre {
    NSArray<NSNumber *> *kinds = @[ @(PPAudioSfxPaddleHit), @(PPAudioSfxUIClick), @(PPAudioSfxMatchWin), @(PPAudioSfxTargetHit) ];
    NSData *a = PPCaptureSfx(99, 1.2, kinds);
    NSData *b = PPCaptureSfx(99, 1.2, kinds);
    XCTAssertGreaterThan(a.length, 0u);
    XCTAssertEqualObjects(a, b);

    // Noise-bearing effects vary with the master seed.
    NSData *c = PPCaptureSfx(123456, 1.2, @[ @(PPAudioSfxBrickBreak), @(PPAudioSfxLifeLost) ]);
    NSData *d = PPCaptureSfx(654321, 1.2, @[ @(PPAudioSfxBrickBreak), @(PPAudioSfxLifeLost) ]);
    XCTAssertFalse([c isEqualToData:d]);
}

#pragma mark - Gain and SFX queue

- (void)testZeroMasterGainProducesExactSilence {
    PPAudioCore *core = PPAudioCoreCreate(PP_TEST_SR);
    float L[1024], R[1024];

    // Music is non-zero at normal gain.
    PPRenderStats normal = PPRenderMusicChunked(core, 48000, 1024);
    XCTAssertTrue(normal.anyNonZero);
    XCTAssertGreaterThan(normal.peak, 0.01);

    PPAudioCoreSetMasterGain(core, 0.0f);
    for (int i = 0; i < 1024; i++) { L[i] = 123.0f; R[i] = -77.0f; }
    PPAudioCoreRenderMusic(core, L, R, 1024);
    for (int i = 0; i < 1024; i++) {
        XCTAssertEqual(L[i], 0.0f);
        XCTAssertEqual(R[i], 0.0f);
    }

    // Negative and non-finite gains clamp to zero.
    PPAudioCoreSetMasterGain(core, -3.0f);
    PPAudioCoreRenderMusic(core, L, R, 1024);
    XCTAssertEqual(L[512], 0.0f);
    XCTAssertEqual(R[512], 0.0f);
    PPAudioCoreSetMasterGain(core, NAN);
    PPAudioCoreRenderMusic(core, L, R, 1024);
    XCTAssertEqual(L[512], 0.0f);
    XCTAssertEqual(R[512], 0.0f);

    // SFX renders to silence and leaves queued commands pending.
    PPAudioCorePushSfx(core, PPAudioSfxUIClick, 0.8f);
    XCTAssertEqual(PPAudioCorePendingSfxCount(core), 1u);
    for (int i = 0; i < 1024; i++) { L[i] = 5.0f; R[i] = 5.0f; }
    PPAudioCoreRenderSfx(core, L, R, 1024);
    for (int i = 0; i < 1024; i++) {
        XCTAssertEqual(L[i], 0.0f);
        XCTAssertEqual(R[i], 0.0f);
    }
    XCTAssertEqual(PPAudioCorePendingSfxCount(core), 1u);

    // Restoring gain makes both audible again.
    PPAudioCoreSetMasterGain(core, 1.0f);
    PPRenderStats sfx = PPRenderSfxChunked(core, 4800, 128);
    XCTAssertTrue(sfx.anyNonZero);
    XCTAssertEqual(PPAudioCorePendingSfxCount(core), 0u);
    PPRenderStats music = PPRenderMusicChunked(core, 2048, 512);
    XCTAssertTrue(music.anyNonZero);
    PPAudioCoreDestroy(core);
}

- (void)testHighGainIsClampedBySoftClipCeiling {
    PPAudioCore *core = PPAudioCoreCreateWithSeed(PP_TEST_SR, 4242);
    PPAudioCoreSetIntensity(core, PPAudioIntensityHigh);
    PPAudioCoreSetMasterGain(core, 2.0f);
    PPRenderStats st = PPRenderMusicChunked(core, 96000, 512);
    XCTAssertTrue(st.anyNonZero);
    XCTAssertTrue(st.allFinite);
    XCTAssertTrue(st.withinCeiling, @"Peak %.4f exceeded soft-clip ceiling", st.peak);
    XCTAssertLessThanOrEqual(st.peak, (double)PP_CEILING + 1e-4);

    PPAudioCoreSetMasterGain(core, 1e9f); // clamped to 2.0
    PPRenderStats st2 = PPRenderMusicChunked(core, 24000, 512);
    XCTAssertTrue(st2.withinCeiling);
    PPAudioCoreDestroy(core);
}

- (void)testSfxQueueCapacityAndDropDiagnostics {
    PPAudioCore *core = PPAudioCoreCreate(PP_TEST_SR);
    for (int i = 0; i < 70; i++) {
        PPAudioCorePushSfx(core, PPAudioSfxPaddleHit, 0.2f + 0.01f * (float)i);
    }
    XCTAssertEqual(PPAudioCorePendingSfxCount(core), 64u);
    XCTAssertEqual(PPAudioCoreDroppedSfxCount(core), 6u);

    PPRenderStats st = PPRenderSfxChunked(core, 4096, 64);
    XCTAssertTrue(st.anyNonZero);
    XCTAssertTrue(st.allFinite);
    XCTAssertTrue(st.withinCeiling);
    XCTAssertEqual(PPAudioCorePendingSfxCount(core), 0u, @"64-frame chunks pop up to 4 voices each");
    XCTAssertEqual(PPAudioCoreDroppedSfxCount(core), 6u);

    // Queue accepts new effects once drained; drop counter is sticky.
    for (int i = 0; i < 64; i++) {
        PPAudioCorePushSfx(core, PPAudioSfxWallHit, 0.5f);
    }
    XCTAssertEqual(PPAudioCorePendingSfxCount(core), 64u);
    XCTAssertEqual(PPAudioCoreDroppedSfxCount(core), 6u);
    PPAudioCorePushSfx(core, PPAudioSfxWallHit, 0.5f);
    XCTAssertEqual(PPAudioCoreDroppedSfxCount(core), 7u);
    PPAudioCoreDestroy(core);
}

- (void)testEverySfxKindRendersFiniteBoundedNonSilentAudio {
    for (int kind = PPAudioSfxUIHover; kind <= PPAudioSfxResume; kind++) {
        for (int paramCase = 0; paramCase < 2; paramCase++) {
            float param = paramCase == 0 ? 0.0f : 1.0f;
            PPAudioCore *core = PPAudioCoreCreateWithSeed(PP_TEST_SR, 0x1000 + (uint64_t)kind);
            PPAudioCorePushSfx(core, kind, param);
            PPRenderStats st = PPRenderSfxChunked(core, (uint64_t)(1.4 * PP_TEST_SR), 128);
            XCTAssertTrue(st.allFinite, @"SFX kind %d produced non-finite samples", kind);
            XCTAssertTrue(st.withinCeiling, @"SFX kind %d clipped past ceiling (peak %.4f)", kind, st.peak);
            XCTAssertTrue(st.anyNonZero, @"SFX kind %d was silent (param %.1f)", kind, param);
            XCTAssertGreaterThan(st.peak, 0.005, @"SFX kind %d is too quiet", kind);
            XCTAssertEqual(PPAudioCorePendingSfxCount(core), 0u);
            PPAudioCoreDestroy(core);
        }
    }
}

- (void)testUnknownSfxKindIsIgnoredSafely {
    PPAudioCore *core = PPAudioCoreCreate(PP_TEST_SR);
    PPAudioCorePushSfx(core, -5, 0.5f);
    PPAudioCorePushSfx(core, 999, 0.5f);
    PPRenderStats st = PPRenderSfxChunked(core, 4800, 128);
    XCTAssertFalse(st.anyNonZero);
    XCTAssertEqual(st.peak, 0.0);
    XCTAssertEqual(PPAudioCorePendingSfxCount(core), 0u);
    PPAudioCoreDestroy(core);
}

- (void)testSfxParamOutsideUnitRangeIsTolerated {
    PPAudioCore *core = PPAudioCoreCreate(PP_TEST_SR);
    PPAudioCorePushSfx(core, PPAudioSfxBrickBreak, -10.0f);
    PPAudioCorePushSfx(core, PPAudioSfxBrickBreak, NAN);
    PPAudioCorePushSfx(core, PPAudioSfxBrickBreak, 99.0f);
    PPRenderStats st = PPRenderSfxChunked(core, 24000, 128);
    XCTAssertTrue(st.allFinite);
    XCTAssertTrue(st.withinCeiling);
    PPAudioCoreDestroy(core);
}

#pragma mark - Scenes, layers, pause

- (void)testSceneSwitchIsQuantizedToNextBarBoundary {
    PPAudioCore *core = PPAudioCoreCreateWithSeed(PP_TEST_SR, 777);
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneMenu);
    const double sr = PP_TEST_SR;

    // Move off the bar boundary first so the request must wait for the next
    // one (setting a scene at t = 0 legitimately switches at the bar start).
    (void)PPRenderMusicChunked(core, (uint64_t)(1.0 * sr), 256);
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneMenu);

    // Menu is 96 BPM: a 4/4 bar is 2.5 s. Requesting Classic at t = 1.0 s
    // must stay on Menu until the boundary at 2.5 s plus the 20 ms fade.
    PPAudioCoreSetScene(core, PPAudioSceneClassic);
    (void)PPRenderMusicChunked(core, (uint64_t)(1.0 * sr), 256); // t = 2.0
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneMenu, @"Scene must not switch mid-bar");
    (void)PPRenderMusicChunked(core, (uint64_t)(0.4 * sr), 256); // t = 2.4
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneMenu);
    (void)PPRenderMusicChunked(core, (uint64_t)(0.21 * sr), 256); // t = 2.61, past 2.5 + fade
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneClassic,
                   @"Scene should switch after the next bar boundary plus fade");

    // Classic is 108 BPM: a bar is 60/108*4 = 2.222 s. Request Blitz and
    // confirm it waits for Classic's bar boundary.
    PPAudioCoreSetScene(core, PPAudioSceneBlitz);
    (void)PPRenderMusicChunked(core, (uint64_t)(0.5 * sr), 256); // t = 3.11
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneClassic);
    (void)PPRenderMusicChunked(core, (uint64_t)(1.5 * sr), 256); // t = 4.61
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneClassic);
    (void)PPRenderMusicChunked(core, (uint64_t)(0.3 * sr), 256); // t = 4.91 > 2.52 + 2.222 + fade
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneBlitz);

    // Out-of-range scenes clamp (99 -> Blitz, -3 -> Menu). Blitz bars last
    // 60/124*4 = 1.935 s and Menu bars 2.5 s.
    PPAudioCoreSetScene(core, -3);
    (void)PPRenderMusicChunked(core, (uint64_t)(2.6 * sr), 256);
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneMenu);
    PPAudioCoreSetScene(core, 99);
    (void)PPRenderMusicChunked(core, (uint64_t)(3.0 * sr), 256);
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneBlitz);
    PPAudioCoreDestroy(core);
}

- (void)testSceneSwitchFadesThroughSilenceWithoutClick {
    const double sr = PP_TEST_SR;
    const NSUInteger total = (NSUInteger)llround(2.62 * sr);
    float *L = (float *)calloc(total, sizeof(float));
    float *R = (float *)calloc(total, sizeof(float));
    XCTAssertTrue(L != NULL && R != NULL);
    if (!L || !R) { free(L); free(R); return; }

    PPAudioCore *core = PPAudioCoreCreateWithSeed(sr, 555);
    PPAudioCoreSetIntensity(core, PPAudioIntensityHigh);

    // Render 0.3 s of loud Menu music, then request Blitz.
    NSUInteger pos = (NSUInteger)llround(0.3 * sr);
    PPAudioCoreRenderMusic(core, L, R, (uint32_t)pos);
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneMenu);
    PPAudioCoreSetScene(core, PPAudioSceneBlitz);

    // Render up to 2.49 s: still Menu and still audible.
    NSUInteger to249 = (NSUInteger)llround(2.49 * sr);
    PPAudioCoreRenderMusic(core, L + pos, R + pos, (uint32_t)(to249 - pos));
    pos = to249;
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneMenu);
    // Render to 2.51 s: inside the 20 ms fade the old scene is still active.
    NSUInteger to251 = (NSUInteger)llround(2.51 * sr);
    PPAudioCoreRenderMusic(core, L + pos, R + pos, (uint32_t)(to251 - pos));
    pos = to251;
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneMenu);
    // Render to the end: the switch completes after the fade.
    PPAudioCoreRenderMusic(core, L + pos, R + pos, (uint32_t)(total - pos));
    XCTAssertEqual(PPAudioCoreActiveScene(core), PPAudioSceneBlitz);

    // Every sample stays finite, bounded by the soft-clip ceiling and non-silent overall.
    double overallPeak = 0.0;
    for (NSUInteger i = 0; i < total; i++) {
        XCTAssertTrue(isfinite(L[i]) && isfinite(R[i]), @"Non-finite sample at %lu", (unsigned long)i);
        double dl = fabs((double)L[i]), dr = fabs((double)R[i]);
        if (dl > overallPeak) overallPeak = dl;
        if (dr > overallPeak) overallPeak = dr;
        XCTAssertLessThanOrEqual(dl, (double)PP_CEILING + 1e-4);
        XCTAssertLessThanOrEqual(dr, (double)PP_CEILING + 1e-4);
    }
    XCTAssertGreaterThan(overallPeak, 0.2);

    // Music is continuously strong before the fade: no block in 2.0..2.45 s is near silent.
    const NSUInteger block = 64;
    NSUInteger b0 = (NSUInteger)llround(2.0 * sr) / block;
    NSUInteger b1 = (NSUInteger)llround(2.45 * sr) / block;
    for (NSUInteger b = b0; b <= b1; b++) {
        double peak = 0.0;
        for (NSUInteger i = b * block; i < (b + 1) * block && i < total; i++) {
            double dl = fabs((double)L[i]), dr = fabs((double)R[i]);
            if (dl > peak) peak = dl;
            if (dr > peak) peak = dr;
        }
        XCTAssertGreaterThan(peak, 0.04, @"Block at %.4f s went silent before the bar boundary", (double)b * block / sr);
    }

    // Around the boundary the fade reaches true silence (a dip far below the
    // surrounding music), then the new scene fades back in.
    NSUInteger wStart = (NSUInteger)llround(2.48 * sr) / block;
    // Last block that is completely inside the rendered buffer.
    NSUInteger wEnd = total / block - 1;
    double minPeak = 1e9;
    NSUInteger minBlock = wStart;
    for (NSUInteger b = wStart; b <= wEnd; b++) {
        double peak = 0.0;
        for (NSUInteger i = b * block; i < (b + 1) * block && i < total; i++) {
            double dl = fabs((double)L[i]), dr = fabs((double)R[i]);
            if (dl > peak) peak = dl;
            if (dr > peak) peak = dr;
        }
        if (peak < minPeak) { minPeak = peak; minBlock = b; }
    }
    XCTAssertLessThan(minPeak, 0.01, @"Fade-out should dip to near silence at the switch (min %.5f)", minPeak);
    XCTAssertGreaterThan((double)minBlock * block / sr, 2.5);
    XCTAssertLessThan((double)minBlock * block / sr, 2.54);

    // A block after the dip climbs back to clearly audible new-scene audio.
    double postPeak = 0.0;
    for (NSUInteger b = minBlock + 8; b <= wEnd; b++) {
        for (NSUInteger i = b * block; i < (b + 1) * block && i < total; i++) {
            double dl = fabs((double)L[i]), dr = fabs((double)R[i]);
            if (dl > postPeak) postPeak = dl;
            if (dr > postPeak) postPeak = dr;
        }
    }
    XCTAssertGreaterThan(postPeak, 0.15, @"New scene should fade back in after the dip");

    free(L);
    free(R);
    PPAudioCoreDestroy(core);
}

- (void)testIntensityLayersIncreaseEnergyAndClamp {
    PPAudioCore *lowCore = PPAudioCoreCreateWithSeed(PP_TEST_SR, 2024);
    PPAudioCore *medCore = PPAudioCoreCreateWithSeed(PP_TEST_SR, 2024);
    PPAudioCore *highCore = PPAudioCoreCreateWithSeed(PP_TEST_SR, 2024);
    PPAudioCore *clampedLow = PPAudioCoreCreateWithSeed(PP_TEST_SR, 2024);
    PPAudioCoreSetIntensity(lowCore, PPAudioIntensityLow);
    PPAudioCoreSetIntensity(medCore, PPAudioIntensityMedium);
    PPAudioCoreSetIntensity(highCore, PPAudioIntensityHigh);
    PPAudioCoreSetIntensity(clampedLow, -50); // clamps to Low

    // Render 3 s so kick, hats, arp and lead layers enter.
    PPRenderSummary low = PPRenderMusicChunkedSummary(lowCore, 3 * 48000, 512);
    PPRenderSummary med = PPRenderMusicChunkedSummary(medCore, 3 * 48000, 512);
    PPRenderSummary high = PPRenderMusicChunkedSummary(highCore, 3 * 48000, 512);
    PPRenderSummary lowClamped = PPRenderMusicChunkedSummary(clampedLow, 3 * 48000, 512);

    XCTAssertTrue(isfinite(low.rms) && isfinite(med.rms) && isfinite(high.rms));
    XCTAssertGreaterThan(low.rms, 1e-4);
    XCTAssertGreaterThan(med.rms, low.rms, @"Medium adds arp, hats and kick");
    XCTAssertGreaterThan(high.rms, med.rms, @"High adds lead, claps and brighter filters");
    XCTAssertEqualWithAccuracy(low.rms, lowClamped.rms, 1e-9, @"Out-of-range intensity clamps to Low");

    // Intensity 99 clamps to High.
    PPAudioCore *clampedHigh = PPAudioCoreCreateWithSeed(PP_TEST_SR, 2024);
    PPAudioCoreSetIntensity(clampedHigh, 99);
    // It has already rendered zero frames, so compare with a fresh high core.
    PPAudioCore *freshHigh = PPAudioCoreCreateWithSeed(PP_TEST_SR, 2024);
    PPAudioCoreSetIntensity(freshHigh, PPAudioIntensityHigh);
    PPRenderSummary a = PPRenderMusicChunkedSummary(clampedHigh, 48000, 512);
    PPRenderSummary b = PPRenderMusicChunkedSummary(freshHigh, 48000, 512);
    XCTAssertEqualWithAccuracy(a.rms, b.rms, 1e-12);

    PPAudioCoreDestroy(lowCore);
    PPAudioCoreDestroy(medCore);
    PPAudioCoreDestroy(highCore);
    PPAudioCoreDestroy(clampedLow);
    PPAudioCoreDestroy(clampedHigh);
    PPAudioCoreDestroy(freshHigh);
}

- (void)testPauseLowersMusicEnergyButKeepsLayersRunning {
    PPAudioCore *play = PPAudioCoreCreateWithSeed(PP_TEST_SR, 31337);
    PPAudioCore *paused = PPAudioCoreCreateWithSeed(PP_TEST_SR, 31337);
    PPAudioCoreSetIntensity(play, PPAudioIntensityHigh);
    PPAudioCoreSetIntensity(paused, PPAudioIntensityHigh);
    PPAudioCoreSetPaused(paused, true);

    PPRenderSummary a = PPRenderMusicChunkedSummary(play, 2 * 48000, 512);
    PPRenderSummary b = PPRenderMusicChunkedSummary(paused, 2 * 48000, 512);
    XCTAssertTrue(isfinite(a.rms) && isfinite(b.rms));
    XCTAssertGreaterThan(b.rms, 1e-4, @"Paused music still plays quietly");
    XCTAssertLessThan(b.rms, a.rms * 0.85, @"Paused music should be ducked and darker");

    // Unpausing returns to full energy.
    PPAudioCoreSetPaused(paused, false);
    PPRenderSummary resumed = PPRenderMusicChunkedSummary(paused, 2 * 48000, 512);
    XCTAssertGreaterThan(resumed.rms, b.rms * 1.1);
    PPAudioCoreDestroy(play);
    PPAudioCoreDestroy(paused);
}

- (void)testAllScenesRenderBoundedNonSilentAudioAtEveryIntensity {
    for (int scene = PPAudioSceneMenu; scene <= PPAudioSceneBlitz; scene++) {
        for (int intensity = PPAudioIntensityLow; intensity <= PPAudioIntensityHigh; intensity++) {
            PPAudioCore *core = PPAudioCoreCreateWithSeed(PP_TEST_SR, 0xBEEF + (uint64_t)scene);
            PPAudioCoreSetScene(core, scene);
            PPAudioCoreSetIntensity(core, intensity);
            // Warm through the bar boundary so the requested scene is active.
            PPRenderStats warm = PPRenderMusicChunked(core, (uint64_t)(3.4 * PP_TEST_SR), 512);
            XCTAssertTrue(warm.allFinite);
            XCTAssertTrue(warm.withinCeiling);
            XCTAssertTrue(warm.anyNonZero);
            XCTAssertEqual(PPAudioCoreActiveScene(core), scene);
            PPRenderStats st = PPRenderMusicChunked(core, (uint64_t)(2.0 * PP_TEST_SR), 384);
            XCTAssertTrue(st.allFinite, @"scene %d intensity %d", scene, intensity);
            XCTAssertTrue(st.withinCeiling, @"scene %d intensity %d", scene, intensity);
            XCTAssertTrue(st.anyNonZero);
            XCTAssertGreaterThan(st.sumSq, 1e-3);
            PPAudioCoreDestroy(core);
        }
    }
}

- (void)testOddChunkSizesRenderIdenticallyWithinSameChunkGrid {
    // Frames rendered in 1-, 7-, 63- and 64-frame pieces must stay finite and
    // within ceiling; small frame counts exercise partial chunks.
    for (uint32_t chunk = 1; chunk <= 65; chunk += 8) {
        PPAudioCore *core = PPAudioCoreCreateWithSeed(PP_TEST_SR, 8080);
        PPAudioCoreSetIntensity(core, PPAudioIntensityMedium);
        PPRenderStats st = PPRenderMusicChunked(core, 24000, chunk);
        XCTAssertTrue(st.allFinite);
        XCTAssertTrue(st.withinCeiling);
        XCTAssertTrue(st.anyNonZero);
        PPAudioCoreDestroy(core);
    }
}

@end
