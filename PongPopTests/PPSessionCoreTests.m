#import "PPGameSessionTestSupport.h"

/// Private emitter used to fill the bounded event queue deterministically.
@interface PPGameSession (PPEventInjection)
- (void)emitType:(PPGameEventType)type intValue:(int)intValue value:(double)value x:(double)x y:(double)y;
@end

static NSArray<NSValue *> *PPCollectEvents(PPGameSession *s) {
    return PPDrainEvents(s);
}

/// Field-by-field snapshot comparison. Raw memcmp is avoided because struct
/// padding bytes are unspecified after aggregate copies.
static BOOL PPEqualSnapshots(PPGameSnapshot a, PPGameSnapshot b) {
    if (a.mode != b.mode || a.opponent != b.opponent || a.difficulty != b.difficulty || a.state != b.state) return NO;
    if (a.score[0] != b.score[0] || a.score[1] != b.score[1]) return NO;
    if (a.lives != b.lives || a.level != b.level || a.combo != b.combo || a.maxCombo != b.maxCombo) return NO;
    if (a.rally != b.rally || a.bestRally != b.bestRally || a.winScore != b.winScore) return NO;
    if (a.timer != b.timer || a.readyTimer != b.readyTimer || a.transitionTimer != b.transitionTimer) return NO;
    if (a.attached != b.attached || a.wideActive != b.wideActive || a.wideTimer != b.wideTimer) return NO;
    if (a.activeBallCount != b.activeBallCount || a.ballSpeed != b.ballSpeed || a.aiTargetY != b.aiTargetY) return NO;
    if (a.paddleCount != b.paddleCount || a.ballCount != b.ballCount || a.brickCount != b.brickCount) return NO;
    if (a.targetCount != b.targetCount || a.pickupCount != b.pickupCount) return NO;
    if (a.paddleCount < 0 || a.paddleCount > 2 || a.ballCount < 0 || a.ballCount > PP_MAX_BALLS) return NO;
    if (a.brickCount < 0 || a.brickCount > PP_MAX_BRICKS || a.targetCount < 0 || a.targetCount > PP_BLITZ_TARGET_COUNT) return NO;
    if (a.pickupCount < 0 || a.pickupCount > PP_MAX_PICKUPS) return NO;
    for (int i = 0; i < a.paddleCount; i++) {
        const PPPaddle *pa = &a.paddles[i], *pb = &b.paddles[i];
        if (pa->x != pb->x || pa->y != pb->y || pa->w != pb->w || pa->h != pb->h) return NO;
        if (pa->vx != pb->vx || pa->vy != pb->vy || pa->prevX != pb->prevX || pa->prevY != pb->prevY) return NO;
        if (pa->horizontal != pb->horizontal) return NO;
    }
    for (int i = 0; i < a.ballCount; i++) {
        const PPBall *pa = &a.balls[i], *pb = &b.balls[i];
        if (pa->x != pb->x || pa->y != pb->y || pa->vx != pb->vx || pa->vy != pb->vy) return NO;
        if (pa->radius != pb->radius || pa->prevX != pb->prevX || pa->prevY != pb->prevY) return NO;
        if (pa->active != pb->active) return NO;
    }
    for (int i = 0; i < a.brickCount; i++) {
        const PPBrick *pa = &a.bricks[i], *pb = &b.bricks[i];
        if (pa->x != pb->x || pa->y != pb->y || pa->w != pb->w || pa->h != pb->h) return NO;
        if (pa->hp != pb->hp || pa->maxHp != pb->maxHp || pa->row != pb->row || pa->col != pb->col) return NO;
        if (pa->alive != pb->alive) return NO;
    }
    for (int i = 0; i < a.targetCount; i++) {
        const PPTarget *pa = &a.targets[i], *pb = &b.targets[i];
        if (pa->y != pb->y || pa->halfHeight != pb->halfHeight || pa->slot != pb->slot || pa->active != pb->active) return NO;
    }
    for (int i = 0; i < a.pickupCount; i++) {
        const PPPickup *pa = &a.pickups[i], *pb = &b.pickups[i];
        if (pa->x != pb->x || pa->y != pb->y || pa->vy != pb->vy || pa->prevX != pb->prevX || pa->prevY != pb->prevY) return NO;
        if (pa->type != pb->type || pa->active != pb->active) return NO;
    }
    return YES;
}

static PPGameEvent PPMakeEvent(PPGameEventType type, int intValue, double value, double x, double y) {
    PPGameEvent e;
    e.type = type;
    e.intValue = intValue;
    e.value = value;
    e.x = x;
    e.y = y;
    return e;
}

static BOOL PPEventsEqual(PPGameEvent a, PPGameEvent b) {
    return a.type == b.type && a.intValue == b.intValue &&
           a.value == b.value && a.x == b.x && a.y == b.y;
}

static PPInputState PPScriptedInput(NSUInteger frame) {
    PPInputState in = PPInputStateZero();
    in.targetDriven = YES;
    in.target01 = 0.5 + 0.45 * sin((double)frame * 0.055);
    return in;
}

@interface PPSessionCoreTests : XCTestCase
@end

@implementation PPSessionCoreTests

#pragma mark - Fixed-step accumulator and interpolation

- (void)testAccumulatorClampsNegativeNonFiniteAndOversizedDeltas {
    PPGameSession *s = PPMakeSession(PPGameModeClassic, PPDifficultyNormal, PPOpponentAI, 5);
    PPInputState zero = PPInputStateZero();

    // 0.004 s is just under half a fixed step: no simulation yet.
    [s advanceWithInput:zero frameDelta:0.004];
    XCTAssertEqual(s.state, PPGameStateReady);
    XCTAssertEqualWithAccuracy(s.snapshot.readyTimer, PP_READY_DURATION, 1e-12);
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.48, 1e-9);
    XCTAssertEqual([s pendingEventCount], 0u);

    // Another 0.004 s gives 0.008 s total, still below 1/120 (0.008333 s).
    [s advanceWithInput:zero frameDelta:0.004];
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.96, 1e-9);
    XCTAssertEqual([s pendingEventCount], 0u);
    XCTAssertEqualWithAccuracy(s.snapshot.readyTimer, PP_READY_DURATION, 1e-12);

    // 0.001 s more crosses the threshold and runs exactly one step.
    [s advanceWithInput:zero frameDelta:0.001];
    XCTAssertEqualWithAccuracy(s.snapshot.readyTimer, PP_READY_DURATION - PP_FIXED_DT, 1e-9);
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, (0.009 - PP_FIXED_DT) / PP_FIXED_DT, 1e-9);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    XCTAssertEqual(PPEventAt(ev, 0).type, PPGameEventCountdownTick);
    XCTAssertEqual(PPEventAt(ev, 0).intValue, 3);

    // Negative, NaN and infinite deltas count as zero and leave the accumulator
    // and simulation untouched.
    double alphaBefore = s.interpolationAlpha;
    double timerBefore = s.snapshot.readyTimer;
    [s advanceWithInput:zero frameDelta:-3.0];
    [s advanceWithInput:zero frameDelta:NAN];
    [s advanceWithInput:zero frameDelta:INFINITY];
    [s advanceWithInput:zero frameDelta:-INFINITY];
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, alphaBefore, 1e-12);
    XCTAssertEqualWithAccuracy(s.snapshot.readyTimer, timerBefore, 1e-12);
    XCTAssertEqual([s pendingEventCount], 0u);

    // Zero delta does nothing.
    [s advanceWithInput:zero frameDelta:0.0];
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, alphaBefore, 1e-12);

    // 0.5 s is clamped to 0.1 s: at most 8 steps run and the excess (which
    // would still fill another step) is dropped so the accumulator resets.
    NSUInteger stepsBefore = 1;
    [s advanceWithInput:zero frameDelta:0.5];
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(s.snapshot.readyTimer,
                               PP_READY_DURATION - (double)(stepsBefore + 8) * PP_FIXED_DT, 1e-9);
    // Eight more steps stay inside the "tick 3" third of the countdown.
    XCTAssertEqual([s pendingEventCount], 0u);
}

- (void)testAccumulatorRunsUpToEightStepsAndKeepsSmallRemainder {
    PPGameSession *s = PPMakeSession(PPGameModeClassic, PPDifficultyNormal, PPOpponentAI, 6);
    PPInputState zero = PPInputStateZero();

    // 0.05 s = 6 fixed steps with no remainder.
    [s advanceWithInput:zero frameDelta:0.05];
    XCTAssertEqualWithAccuracy(s.snapshot.readyTimer, PP_READY_DURATION - 6.0 * PP_FIXED_DT, 1e-9);
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.0, 1e-9);

    // 0.0700 s = 8 steps (0.06667 s) + 0.00333 s remainder (< 1 step) kept.
    [s advanceWithInput:zero frameDelta:0.07];
    XCTAssertEqualWithAccuracy(s.snapshot.readyTimer, PP_READY_DURATION - 14.0 * PP_FIXED_DT, 1e-9);
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, (0.07 - 8.0 * PP_FIXED_DT) / PP_FIXED_DT, 1e-9);

    // 0.1 s exactly = 8 steps + a full step remainder, dropped to zero.
    [s advanceWithInput:zero frameDelta:0.1];
    XCTAssertEqualWithAccuracy(s.snapshot.readyTimer, PP_READY_DURATION - 22.0 * PP_FIXED_DT, 1e-9);
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.0, 1e-12);

    // Sub-step deltas accumulate across many frames: 120 frames of 1/240 s
    // must produce exactly 60 steps.
    PPGameSession *p = PPMakeSession(PPGameModeClassic, PPDifficultyNormal, PPOpponentAI, 6);
    for (int i = 0; i < 120; i++) {
        [p advanceWithInput:zero frameDelta:1.0 / 240.0];
    }
    XCTAssertEqualWithAccuracy(p.snapshot.readyTimer, PP_READY_DURATION - 60.0 * PP_FIXED_DT, 1e-9);
    XCTAssertEqualWithAccuracy(p.interpolationAlpha, 0.0, 1e-9);
}

- (void)testInterpolationAlphaIsZeroWhenPausedOrGameOver {
    PPGameSession *s = PPMakeClassicPlaying(PPDifficultyNormal, PPOpponentAI, 7);
    PPInputState zero = PPInputStateZero();

    [s advanceWithInput:zero frameDelta:0.004];
    XCTAssertGreaterThan(s.interpolationAlpha, 0.4);
    [s pause];
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.0, 1e-12);
    [s advanceWithInput:zero frameDelta:0.004];
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.0, 1e-12);
    XCTAssertEqual(s.state, PPGameStatePaused);
    [s resume];
    [s advanceWithInput:zero frameDelta:0.004];
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.48, 1e-9);

    // Reaching game over from a mid-step frame drops the accumulator.
    PPGameConfig cfg = [PPGameSession configForMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI seed:8];
    cfg.winScore = 1;
    PPGameSession *m = [[PPGameSession alloc] initWithConfig:cfg];
    [m launchNow];
    PPParkBall(m, 30.0, 300.0, -500.0, 0.0);
    PPDrain(m);
    [m advanceWithInput:zero frameDelta:0.004];
    XCTAssertGreaterThan(m.interpolationAlpha, 0.4);
    [m advanceWithInput:zero frameDelta:0.03]; // 0.034 s = 4 steps; step 3 crosses the miss line
    XCTAssertEqual(m.state, PPGameStateGameOver);
    XCTAssertEqualWithAccuracy(m.interpolationAlpha, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy([m snapshot].transitionTimer, 0.0, 1e-12);

    // Paused and game-over sessions never queue events from further frames.
    XCTAssertEqual([m pendingEventCount], 2u);
    PPDrainEvents(m);
    [m advanceWithInput:zero frameDelta:0.05];
    XCTAssertEqual([m pendingEventCount], 0u);
}

#pragma mark - Bounded event queue

- (void)testEventQueuePartialDrainOrderAndGuards {
    PPGameSession *s = PPMakeSession(PPGameModeClassic, PPDifficultyNormal, PPOpponentAI, 9);
    PPInputState zero = PPInputStateZero();

    // Countdown naturally produces ticks 3, 2, 1 followed by BallLaunched.
    // Step one fixed step per frame; stop shortly after launch.
    for (int i = 0; i < 150 && s.state == PPGameStateReady; i++) {
        [s advanceWithInput:zero frameDelta:PP_FIXED_DT];
    }
    for (int i = 0; i < 4; i++) {
        [s advanceWithInput:zero frameDelta:PP_FIXED_DT];
    }
    XCTAssertEqual(s.state, PPGameStatePlaying);
    XCTAssertEqual([s pendingEventCount], 4u);

    PPGameEvent buf[4];
    memset(buf, 0xAB, sizeof(buf));

    // NULL buffer or zero capacity copy nothing and leave the queue intact.
    XCTAssertEqual([s copyEvents:NULL maxCount:4], 0u);
    XCTAssertEqual([s copyEvents:buf maxCount:0], 0u);
    XCTAssertEqual([s pendingEventCount], 4u);

    // Partial drain of two preserves order and leaves the rest queued.
    XCTAssertEqual([s copyEvents:buf maxCount:2], 2u);
    XCTAssertEqual(buf[0].type, PPGameEventCountdownTick);
    XCTAssertEqual(buf[0].intValue, 3);
    XCTAssertEqual(buf[1].type, PPGameEventCountdownTick);
    XCTAssertEqual(buf[1].intValue, 2);
    XCTAssertEqual([s pendingEventCount], 2u);

    // Requesting more than pending copies only what exists.
    PPGameEvent big[8];
    memset(big, 0xCD, sizeof(big));
    XCTAssertEqual([s copyEvents:big maxCount:8], 2u);
    XCTAssertEqual(big[0].type, PPGameEventCountdownTick);
    XCTAssertEqual(big[0].intValue, 1);
    XCTAssertEqual(big[1].type, PPGameEventBallLaunched);
    XCTAssertEqual(big[1].intValue, 0);
    XCTAssertEqual((uint32_t)big[2].type, 0xCDCDCDCDu); // untouched sentinel
    XCTAssertEqual([s pendingEventCount], 0u);
    XCTAssertEqual([s copyEvents:buf maxCount:4], 0u, @"Draining an empty queue is a no-op");
}

- (void)testEventQueueCapsAtMaxEventsAndDropsExcess {
    PPGameSession *s = PPMakeSession(PPGameModeClassic, PPDifficultyNormal, PPOpponentAI, 10);
    XCTAssertEqual(PP_MAX_EVENTS, 160);

    for (int i = 0; i < PP_MAX_EVENTS + 25; i++) {
        [s emitType:PPGameEventScore intValue:i value:(double)i x:1.0 y:2.0];
    }
    XCTAssertEqual([s pendingEventCount], (NSUInteger)PP_MAX_EVENTS);

    // Drain first five, then refill: room is available again and order holds.
    PPGameEvent head[5];
    XCTAssertEqual([s copyEvents:head maxCount:5], 5u);
    for (int i = 0; i < 5; i++) {
        XCTAssertEqual(head[i].type, PPGameEventScore);
        XCTAssertEqual(head[i].intValue, i);
        XCTAssertEqualWithAccuracy(head[i].value, (double)i, 1e-12);
    }
    XCTAssertEqual([s pendingEventCount], (NSUInteger)PP_MAX_EVENTS - 5u);

    [s emitType:PPGameEventScore intValue:500 value:500.0 x:3.0 y:4.0];
    [s emitType:PPGameEventScore intValue:501 value:501.0 x:3.0 y:4.0];
    XCTAssertEqual([s pendingEventCount], (NSUInteger)PP_MAX_EVENTS - 3u, @"Only the five drained slots are reusable");

    // Drain in awkward chunk sizes and verify every item is in FIFO order.
    NSMutableArray<NSNumber *> *seen = [NSMutableArray array];
    NSMutableArray<NSNumber *> *thoseExtra = [NSMutableArray array];
    PPGameEvent chunk[7];
    NSUInteger n;
    NSUInteger calls = 0;
    while ((n = [s copyEvents:chunk maxCount:(calls++ % 2 == 0) ? 7 : 3]) > 0) {
        for (NSUInteger i = 0; i < n; i++) {
            [seen addObject:@(chunk[i].intValue)];
            if (chunk[i].intValue == 500) [thoseExtra addObject:@(chunk[i].value)];
            if (chunk[i].intValue == 501) [thoseExtra addObject:@(chunk[i].value)];
            XCTAssertEqualWithAccuracy(chunk[i].value, (double)chunk[i].intValue, 1e-12);
            XCTAssertEqualWithAccuracy(chunk[i].x, (chunk[i].intValue >= 500) ? 3.0 : 1.0, 1e-12);
            XCTAssertEqualWithAccuracy(chunk[i].y, (chunk[i].intValue >= 500) ? 4.0 : 2.0, 1e-12);
        }
    }
    XCTAssertEqual(seen.count, (NSUInteger)PP_MAX_EVENTS - 3u);
    XCTAssertEqual(seen[0].intValue, 5);
    XCTAssertEqual(seen[seen.count - 1].intValue, 501);
    for (NSUInteger i = 0; i < seen.count; i++) {
        int expected = (i < (NSUInteger)PP_MAX_EVENTS - 5u) ? (int)i + 5 : (i == (NSUInteger)PP_MAX_EVENTS - 5u ? 500 : 501);
        XCTAssertEqual(seen[i].intValue, expected, @"FIFO order violated at %lu", (unsigned long)i);
    }
    XCTAssertEqual(thoseExtra.count, 2u);
    XCTAssertEqual([s pendingEventCount], 0u);
}

- (void)testEventStructCarriesFullPayload {
    PPGameSession *s = PPMakeSession(PPGameModeBreakout, PPDifficultyNormal, PPOpponentAI, 11);
    PPGameEvent e = PPMakeEvent(PPGameEventBrickDestroyed, 42, 13.5, 100.25, 200.75);
    [s emitType:e.type intValue:e.intValue value:e.value x:e.x y:e.y];
    PPGameEvent out[1];
    XCTAssertEqual([s copyEvents:out maxCount:1], 1u);
    XCTAssertTrue(PPEventsEqual(out[0], e));
}

#pragma mark - Determinism

- (void)testSameSeedSameScriptIsDeterministicAcrossModes {
    const PPGameMode modes[3] = { PPGameModeClassic, PPGameModeBreakout, PPGameModeBlitz };
    for (int m = 0; m < 3; m++) {
        PPGameMode mode = modes[m];
        PPDifficulty diff = (PPDifficulty)(m == 1 ? PPDifficultyHard : PPDifficultyNormal);
        PPOpponent opp = PPOpponentAI;
        PPGameSession *a = PPMakeSession(mode, diff, opp, 0xC0FFEE + (uint64_t)m);
        PPGameSession *b = PPMakeSession(mode, diff, opp, 0xC0FFEE + (uint64_t)m);

        NSMutableArray<NSValue *> *eventsA = [NSMutableArray array];
        NSMutableArray<NSValue *> *eventsB = [NSMutableArray array];
        const NSUInteger frames = 1200; // 20 s at 60 Hz
        for (NSUInteger f = 0; f < frames; f++) {
            PPInputState in = PPScriptedInput(f);
            [a advanceWithInput:in frameDelta:1.0 / 60.0];
            [b advanceWithInput:in frameDelta:1.0 / 60.0];
            [eventsA addObjectsFromArray:PPCollectEvents(a)];
            [eventsB addObjectsFromArray:PPCollectEvents(b)];
            if (f % 97 == 0) {
                XCTAssertTrue(PPEqualSnapshots([a snapshot], [b snapshot]),
                              @"Snapshots diverged mid-run (mode %d frame %lu)", (int)mode, (unsigned long)f);
            }
        }
        XCTAssertTrue(PPEqualSnapshots([a snapshot], [b snapshot]), @"Final snapshot mismatch for mode %d", (int)mode);
        XCTAssertEqual(eventsA.count, eventsB.count, @"Event count mismatch for mode %d", (int)mode);
        NSUInteger checked = MIN(eventsA.count, eventsB.count);
        for (NSUInteger i = 0; i < checked; i++) {
            PPGameEvent ea = PPEventAt(eventsA, i);
            PPGameEvent eb = PPEventAt(eventsB, i);
            XCTAssertTrue(PPEventsEqual(ea, eb), @"Event %lu differs for mode %d", (unsigned long)i, (int)mode);
        }
        XCTAssertGreaterThan(eventsA.count, 4u, @"Mode %d should have produced gameplay events", (int)mode);
        XCTAssertEqualWithAccuracy(a.interpolationAlpha, b.interpolationAlpha, 1e-12);
    }
}

- (void)testClassicScriptedMatchProgressesWithHitsAndScores {
    PPGameSession *a = PPMakeSession(PPGameModeClassic, PPDifficultyEasy, PPOpponentAI, 4242);
    NSMutableArray<NSValue *> *events = [NSMutableArray array];
    for (NSUInteger f = 0; f < 1200; f++) {
        [a advanceWithInput:PPScriptedInput(f) frameDelta:1.0 / 60.0];
        [events addObjectsFromArray:PPCollectEvents(a)];
    }
    NSInteger hits = PPIndexOfEvent(events, PPGameEventPaddleHit);
    NSInteger scores = PPIndexOfEvent(events, PPGameEventScore);
    XCTAssertNotEqual(hits, NSNotFound, @"Scripted play should hit the player's paddle");
    XCTAssertNotEqual(scores, NSNotFound, @"Scripted play should yield at least one point");
    PPGameSnapshot snap = [a snapshot];
    XCTAssertGreaterThanOrEqual(snap.score[0] + snap.score[1], 1);
    XCTAssertGreaterThan(snap.bestRally, 0);
    XCTAssertTrue(isfinite(snap.balls[0].x) && isfinite(snap.balls[0].y));
    XCTAssertTrue(snap.balls[0].x >= PP_SIDE_MISS_LEFT && snap.balls[0].x <= PP_SIDE_MISS_RIGHT);
}

- (void)testDifferentSeedDiverges {
    PPGameSession *a = PPMakeSession(PPGameModeClassic, PPDifficultyNormal, PPOpponentAI, 1001);
    PPGameSession *b = PPMakeSession(PPGameModeClassic, PPDifficultyNormal, PPOpponentAI, 1002);
    PPInputState zero = PPInputStateZero();
    // Launch immediately so the serve angle (RNG driven) differs right away.
    [a launchNow];
    [b launchNow];
    PPDrainEvents(a);
    PPDrainEvents(b);
    XCTAssertFalse(PPEqualSnapshots([a snapshot], [b snapshot]),
                   @"Different seeds should choose different serve trajectories");
    [a advanceWithInput:zero frameDelta:PP_FIXED_DT];
    [b advanceWithInput:zero frameDelta:PP_FIXED_DT];

    NSMutableArray<NSValue *> *ea = [NSMutableArray array];
    NSMutableArray<NSValue *> *eb = [NSMutableArray array];
    for (NSUInteger f = 0; f < 1200; f++) {
        [a advanceWithInput:PPScriptedInput(f) frameDelta:1.0 / 60.0];
        [b advanceWithInput:PPScriptedInput(f) frameDelta:1.0 / 60.0];
        [ea addObjectsFromArray:PPCollectEvents(a)];
        [eb addObjectsFromArray:PPCollectEvents(b)];
    }
    XCTAssertFalse(PPEqualSnapshots([a snapshot], [b snapshot]));

    // Breakout and Blitz seed differences as well (launch reveal the RNG angle).
    PPGameSession *ba = PPMakeSession(PPGameModeBreakout, PPDifficultyNormal, PPOpponentAI, 7);
    PPGameSession *bb = PPMakeSession(PPGameModeBreakout, PPDifficultyNormal, PPOpponentAI, 8);
    [ba launchNow];
    [bb launchNow];
    PPDrainEvents(ba);
    PPDrainEvents(bb);
    XCTAssertFalse(PPEqualSnapshots([ba snapshot], [bb snapshot]));

    PPGameSession *za = PPMakeSession(PPGameModeBlitz, PPDifficultyNormal, PPOpponentAI, 7);
    PPGameSession *zb = PPMakeSession(PPGameModeBlitz, PPDifficultyNormal, PPOpponentAI, 8);
    [za launchNow];
    [zb launchNow];
    PPDrainEvents(za);
    PPDrainEvents(zb);
    XCTAssertFalse(PPEqualSnapshots([za snapshot], [zb snapshot]));
}

- (void)testRestartWithSeedReproducesFreshTrajectory {
    // Reference fresh session with seed 777.
    PPGameSession *fresh = PPMakeSession(PPGameModeClassic, PPDifficultyNormal, PPOpponentAI, 777);
    NSMutableArray<NSValue *> *expectedEvents = [NSMutableArray array];
    PPGameSnapshot expectedAt5s = [fresh snapshot];
    BOOL captured5s = NO;
    for (NSUInteger f = 0; f < 600; f++) { // 10 s at 60 Hz
        [fresh advanceWithInput:PPScriptedInput(f) frameDelta:1.0 / 60.0];
        [expectedEvents addObjectsFromArray:PPCollectEvents(fresh)];
        if (f == 299) { expectedAt5s = [fresh snapshot]; captured5s = YES; }
    }
    PPGameSnapshot expectedAt10s = [fresh snapshot];
    XCTAssertTrue(captured5s);

    // A different session is dirtied, paused, then restarted with seed 777.
    PPGameSession *dirty = PPMakeSession(PPGameModeClassic, PPDifficultyNormal, PPOpponentAI, 999);
    [dirty launchNow];
    for (NSUInteger f = 0; f < 240; f++) {
        [dirty advanceWithInput:PPScriptedInput(f + 500) frameDelta:1.0 / 60.0];
    }
    (void)PPDrainEvents(dirty);
    [dirty pause];
    XCTAssertEqual(dirty.state, PPGameStatePaused);
    [dirty emitType:PPGameEventScore intValue:9 value:9.0 x:0.0 y:0.0];

    [dirty restartWithSeed:777];
    XCTAssertEqual(dirty.state, PPGameStateReady);
    XCTAssertEqual(dirty.config.seed, 777u);
    XCTAssertEqual([dirty pendingEventCount], 0u, @"Restart clears queued events");
    XCTAssertEqualWithAccuracy(dirty.interpolationAlpha, 0.0, 1e-12);

    PPGameSession *clean = PPMakeSession(PPGameModeClassic, PPDifficultyNormal, PPOpponentAI, 777);
    XCTAssertTrue(PPEqualSnapshots([dirty snapshot], [clean snapshot]), @"Restart snapshot equals a fresh session");
    PPGameSnapshot snap = [dirty snapshot];
    XCTAssertEqual(snap.score[0], 0);
    XCTAssertEqual(snap.score[1], 0);
    XCTAssertEqualWithAccuracy(snap.readyTimer, PP_READY_DURATION, 1e-12);
    XCTAssertEqual(snap.bestRally, 0);
    XCTAssertEqual(snap.rally, 0);

    // Replaying the same 10 s script reproduces the exact snapshots and events.
    NSMutableArray<NSValue *> *replayEvents = [NSMutableArray array];
    PPGameSnapshot replayAt5s = [dirty snapshot];
    for (NSUInteger f = 0; f < 600; f++) {
        [dirty advanceWithInput:PPScriptedInput(f) frameDelta:1.0 / 60.0];
        [replayEvents addObjectsFromArray:PPCollectEvents(dirty)];
        if (f == 299) replayAt5s = [dirty snapshot];
    }
    XCTAssertTrue(PPEqualSnapshots(replayAt5s, expectedAt5s));
    XCTAssertTrue(PPEqualSnapshots([dirty snapshot], expectedAt10s));
    XCTAssertEqual(replayEvents.count, expectedEvents.count);
    for (NSUInteger i = 0; i < MIN(replayEvents.count, expectedEvents.count); i++) {
        XCTAssertTrue(PPEventsEqual(PPEventAt(replayEvents, i), PPEventAt(expectedEvents, i)),
                      @"Replayed event %lu differs", (unsigned long)i);
    }
    XCTAssertGreaterThan(expectedEvents.count, 4u);
}

- (void)testRestartFromGameOverAndSeedZeroFallback {
    PPGameConfig cfg = [PPGameSession configForMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI seed:0];
    cfg.winScore = 1;
    PPGameSession *s = [[PPGameSession alloc] initWithConfig:cfg];
    XCTAssertEqual(s.config.seed, 0u);
    XCTAssertEqual(s.state, PPGameStateReady);

    // Seed 0 still simulates (internally falls back to a non-zero RNG seed).
    [s launchNow];
    PPParkBall(s, 30.0, 300.0, -500.0, 0.0);
    PPStepN(s, PPInputStateZero(), 3);
    XCTAssertEqual(s.state, PPGameStateGameOver);
    [s restartWithSeed:0];
    XCTAssertEqual(s.state, PPGameStateReady);
    XCTAssertEqual(s.config.seed, 0u);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.score[0] + snap.score[1], 0);
    XCTAssertEqual(snap.activeBallCount, 0);
    XCTAssertEqual(snap.ballCount, 1);
    XCTAssertEqualWithAccuracy(snap.balls[0].x, 640.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.balls[0].y, 360.0, 1e-12);
    [s launchNow];
    XCTAssertEqual(s.state, PPGameStatePlaying);
    XCTAssertGreaterThan(hypot(s.snapshot.balls[0].vx, s.snapshot.balls[0].vy), 100.0);
}

@end
