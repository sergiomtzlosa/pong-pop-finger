#import <XCTest/XCTest.h>
#import "PPGameSession.h"
#import <math.h>
#import <objc/runtime.h>
#import <string.h>

/// White-box access to PPGameSession internals. Declarations mirror the
/// private methods and ivars in PPGameSession.m so tests can set up targeted
/// scenarios without running long, brittle play sessions.
@interface PPGameSession (PPWhiteBox)
- (void)buildBricksForLevel:(int)level;
- (void)resetBreakoutForServe;
- (void)spawnPickupType:(int)type x:(double)x y:(double)y;
- (void)applyPickupType:(int)type;
- (void)relocateTargetAtIndex:(int)index;
- (int)activeBallCount;
- (int)activePickupCount;
- (double)aiReactionTime;
- (double)aiMaxSpeed;
- (double)aiErrorDistance;
@end

static inline void *PPIvarPtr(PPGameSession *session, const char *name) {
    Ivar ivar = class_getInstanceVariable([PPGameSession class], name);
    NSCAssert(ivar != NULL, @"Missing PPGameSession ivar %s", name);
    return (uint8_t *)(__bridge void *)session + ivar_getOffset(ivar);
}

#define PP_IVAR(s, type, name) (*(type *)PPIvarPtr((s), #name))

static inline int *PP_scores(PPGameSession *s) { return (int *)PPIvarPtr(s, "_score"); }
static inline PPPaddle *PP_paddles(PPGameSession *s) { return (PPPaddle *)PPIvarPtr(s, "_paddles"); }
static inline PPBall *PP_balls(PPGameSession *s) { return (PPBall *)PPIvarPtr(s, "_balls"); }
static inline PPBrick *PP_bricks(PPGameSession *s) { return (PPBrick *)PPIvarPtr(s, "_bricks"); }
static inline PPTarget *PP_targets(PPGameSession *s) { return (PPTarget *)PPIvarPtr(s, "_targets"); }
static inline PPPickup *PP_pickups(PPGameSession *s) { return (PPPickup *)PPIvarPtr(s, "_pickups"); }


static void PPDrain(PPGameSession *s) {
    PPGameEvent ev[64];
    while ([s copyEvents:ev maxCount:64] > 0) {}
}

static NSArray<NSValue *> *PPDrainEvents(PPGameSession *s) {
    NSMutableArray<NSValue *> *out = [NSMutableArray array];
    PPGameEvent ev[64];
    NSUInteger n;
    while ((n = [s copyEvents:ev maxCount:64]) > 0) {
        for (NSUInteger i = 0; i < n; i++) {
            [out addObject:[NSValue valueWithBytes:&ev[i] objCType:@encode(PPGameEvent)]];
        }
    }
    return out;
}

static PPGameEvent PPEventAt(NSArray<NSValue *> *events, NSUInteger index) {
    PPGameEvent e;
    memset(&e, 0, sizeof(e));
    [events[index] getValue:&e size:sizeof(e)];
    return e;
}

static NSInteger PPIndexOfEvent(NSArray<NSValue *> *events, PPGameEventType type) {
    for (NSUInteger i = 0; i < events.count; i++) {
        if (PPEventAt(events, i).type == type) return (NSInteger)i;
    }
    return NSNotFound;
}

static void PPStepN(PPGameSession *s, PPInputState input, int steps) {
    for (int i = 0; i < steps; i++) {
        [s advanceWithInput:input frameDelta:PP_FIXED_DT];
    }
}

#pragma mark - Session factories

static PPGameSession *PPMakeSession(PPGameMode mode, PPDifficulty difficulty, PPOpponent opponent, uint64_t seed) {
    return [[PPGameSession alloc] initWithConfig:[PPGameSession configForMode:mode difficulty:difficulty opponent:opponent seed:seed]];
}

static void PPParkBall(PPGameSession *s, double x, double y, double vx, double vy) {
    PPBall *b = PP_balls(s);
    int count = PP_IVAR(s, int, _ballCount);
    for (int i = 1; i < count; i++) b[i].active = NO;
    b[0].x = x; b[0].y = y;
    b[0].vx = vx; b[0].vy = vy;
    b[0].radius = PP_BALL_RADIUS;
    b[0].prevX = x; b[0].prevY = y;
    b[0].active = YES;
    PP_IVAR(s, BOOL, _attached) = NO;
}

/// Classic session already in Playing with a stationary ball parked at center
/// so paddle and collision tests are not disturbed by a live rally.
static PPGameSession *PPMakeClassicPlaying(PPDifficulty difficulty, PPOpponent opponent, uint64_t seed) {
    PPGameSession *s = PPMakeSession(PPGameModeClassic, difficulty, opponent, seed);
    [s launchNow];
    NSCAssert(s.state == PPGameStatePlaying, @"Classic launchNow should start play");
    PPParkBall(s, 640.0, 360.0, 0.0, 0.0);
    PPDrain(s);
    return s;
}

/// Breakout session already in Playing with a stationary ball parked at center
/// and the default level layout.
static PPGameSession *PPMakeBreakoutPlaying(uint64_t seed) {
    PPGameSession *s = PPMakeSession(PPGameModeBreakout, PPDifficultyNormal, PPOpponentAI, seed);
    [s launchNow];
    NSCAssert(s.state == PPGameStatePlaying, @"Breakout launchNow should start play");
    PPParkBall(s, 640.0, 360.0, 0.0, 0.0);
    PPDrain(s);
    return s;
}

/// Blitz session already in Playing with a stationary ball parked at center.
static PPGameSession *PPMakeBlitzPlaying(uint64_t seed) {
    PPGameSession *s = PPMakeSession(PPGameModeBlitz, PPDifficultyNormal, PPOpponentAI, seed);
    [s launchNow];
    NSCAssert(s.state == PPGameStatePlaying, @"Blitz launchNow should start play");
    PPParkBall(s, 640.0, 360.0, 0.0, 0.0);
    PPDrain(s);
    return s;
}

static uint64_t PPNextLcg(uint64_t *state) {
    *state = *state * 6364136223846793005ULL + 1442695040888963407ULL;
    return *state;
}
