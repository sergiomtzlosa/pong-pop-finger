#import "PPGameSessionTestSupport.h"

static int PPBlitzSlotForY(double y) {
    for (int slot = 0; slot < PP_BLITZ_TARGET_SLOTS; slot++) {
        double expected = PP_BLITZ_TARGET_MIN_CENTER + slot * PP_BLITZ_TARGET_SPACING;
        if (fabs(y - expected) < 1e-6) return slot;
    }
    return -1;
}

static void PPAssertValidBlitzTargets(PPGameSnapshot snap) {
    XCTAssertEqual(snap.targetCount, 3);
    BOOL seen[PP_BLITZ_TARGET_SLOTS] = { NO, NO, NO, NO, NO };
    for (int i = 0; i < 3; i++) {
        PPTarget t = snap.targets[i];
        XCTAssertTrue(t.active);
        XCTAssertEqual(t.slot >= 0 && t.slot < PP_BLITZ_TARGET_SLOTS, YES);
        int slot = PPBlitzSlotForY(t.y);
        XCTAssertEqual(slot, t.slot, @"Target y must match its slot");
        XCTAssertEqualWithAccuracy(t.halfHeight, PP_BLITZ_TARGET_HALF_HEIGHT, 1e-12);
        if (slot >= 0) {
            XCTAssertFalse(seen[slot], @"Two targets share slot %d", slot);
            seen[slot] = YES;
        }
    }
}

@interface PPBlitzSessionTests : XCTestCase
@end

@implementation PPBlitzSessionTests

#pragma mark - Ready and timer

- (void)testBlitzInitialSnapshotCountdownAndTimerStart {
    PPGameSession *s = PPMakeSession(PPGameModeBlitz, PPDifficultyNormal, PPOpponentLocal2P, 11);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.mode, PPGameModeBlitz);
    XCTAssertEqual(snap.opponent, PPOpponentAI);
    XCTAssertEqual(snap.state, PPGameStateReady);
    XCTAssertEqualWithAccuracy(snap.timer, 60.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.readyTimer, PP_READY_DURATION, 1e-12);
    XCTAssertEqual(snap.score[0], 0);
    XCTAssertEqual(snap.score[1], 0);
    XCTAssertEqual(snap.combo, 1);
    XCTAssertEqual(snap.maxCombo, 1);
    XCTAssertEqual(snap.rally, 0);
    XCTAssertEqual(snap.lives, 0);
    XCTAssertEqual(snap.paddleCount, 2);
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, PP_PONG_PADDLE_X_LEFT, 1e-12);
    XCTAssertEqualWithAccuracy(snap.paddles[1].x, PP_PONG_PADDLE_X_RIGHT, 1e-12);
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, 360.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.paddles[1].y, 360.0, 1e-12);
    XCTAssertEqual(snap.ballCount, 1);
    XCTAssertEqual(snap.activeBallCount, 0);
    XCTAssertEqualWithAccuracy(snap.balls[0].x, 640.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.balls[0].y, 360.0, 1e-12);
    XCTAssertFalse(snap.balls[0].active);

    XCTAssertEqual(snap.targetCount, 3);
    PPAssertValidBlitzTargets(snap);
    XCTAssertEqual(snap.targets[0].slot, 0);
    XCTAssertEqual(snap.targets[1].slot, 2);
    XCTAssertEqual(snap.targets[2].slot, 4);
    XCTAssertEqualWithAccuracy(snap.targets[0].y, 141.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.targets[1].y, 360.2, 1e-9);
    XCTAssertEqualWithAccuracy(snap.targets[2].y, 579.4, 1e-9);

    PPInputState zero = PPInputStateZero();
    // Timer does not tick during the Ready countdown.
    PPStepN(s, zero, 60); // 0.5 s
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateReady);
    XCTAssertEqualWithAccuracy(snap.timer, 60.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.readyTimer, 0.7, 1e-9);

    // Cross the 1.2 s mark: launch happens, then the timer starts running.
    PPStepN(s, zero, 90);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    XCTAssertEqual(snap.activeBallCount, 1);
    XCTAssertGreaterThan(snap.timer, 60.0 - 0.06);
    XCTAssertLessThan(snap.timer, 60.0);
    double elapsedPlaying = (60.0 - snap.timer) * 120.0;
    XCTAssertEqualWithAccuracy(elapsedPlaying, round(elapsedPlaying), 1e-6, @"Timer only advances on full Playing steps");
    XCTAssertEqualWithAccuracy(snap.timer, 60.0 - elapsedPlaying / 120.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.ballSpeed, 560.0, 1e-6);
    XCTAssertLessThan(snap.balls[0].vx, 0.0, @"Blitz serves toward the player's paddle");
    XCTAssertEqual(snap.targetCount, 3);

    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 4u);
    XCTAssertEqual(PPEventAt(ev, 0).type, PPGameEventCountdownTick);
    XCTAssertEqual(PPEventAt(ev, 0).intValue, 3);
    XCTAssertEqual(PPEventAt(ev, 1).type, PPGameEventCountdownTick);
    XCTAssertEqual(PPEventAt(ev, 1).intValue, 2);
    XCTAssertEqual(PPEventAt(ev, 2).type, PPGameEventCountdownTick);
    XCTAssertEqual(PPEventAt(ev, 2).intValue, 1);
    XCTAssertEqual(PPEventAt(ev, 3).type, PPGameEventBallLaunched);

    // Pause freezes the countdown timer.
    double before = snap.timer;
    [s pause];
    PPStepN(s, zero, 240); // 2 s
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePaused);
    XCTAssertEqualWithAccuracy(snap.timer, before, 1e-12);
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.0, 1e-12);
    XCTAssertEqual(PPDrainEvents(s).count, 0u);
    [s resume];
    PPStepN(s, zero, 12);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    XCTAssertEqualWithAccuracy(snap.timer, before - 0.1, 1e-9);
}

- (void)testBlitzTimeWarningsAtTenAndFinalFiveSecondsThenTimeUp {
    PPGameSession *s = PPMakeBlitzPlaying(12);
    PPInputState zero = PPInputStateZero();
    PP_IVAR(s, double, _timer) = 10.5;
    PP_IVAR(s, int, _lastWarningSecond) = -1;
    PP_IVAR(s, int, _score) = 0;
    PP_scores(s)[0] = 0;
    PPDrain(s);

    PPStepN(s, zero, 1240); // 10.333 s -> timer ~0.1667 s
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    XCTAssertEqualWithAccuracy(snap.timer, 10.5 - 1240.0 / 120.0, 1e-6);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    const int expected[6] = { 10, 5, 4, 3, 2, 1 };
    XCTAssertEqual(ev.count, 6u);
    for (NSUInteger i = 0; i < ev.count && i < 6; i++) {
        PPGameEvent e = PPEventAt(ev, i);
        XCTAssertEqual(e.type, PPGameEventTimeWarning);
        XCTAssertEqual(e.intValue, expected[i]);
        XCTAssertEqualWithAccuracy(e.x, 640.0, 1e-12);
        XCTAssertEqualWithAccuracy(e.y, 360.0, 1e-12);
    }

    // Let the clock hit zero: TimeUp ends the round.
    PPStepN(s, zero, 30);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateGameOver);
    XCTAssertEqualWithAccuracy(snap.timer, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.0, 1e-12);
    ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    PPGameEvent e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventTimeUp);
    XCTAssertEqual(e.intValue, 0);
    XCTAssertEqualWithAccuracy(e.value, 0.0, 1e-12);

    PPStepN(s, zero, 60);
    XCTAssertEqual(s.state, PPGameStateGameOver);
    XCTAssertEqualWithAccuracy([s snapshot].timer, 0.0, 1e-12);
    XCTAssertEqual(PPDrainEvents(s).count, 0u);
}

- (void)testBlitzTimeoutWhilePlayingEndsRoundWithCurrentScore {
    PPGameSession *s = PPMakeBlitzPlaying(15);
    PPInputState zero = PPInputStateZero();
    PP_IVAR(s, double, _timer) = 0.02;
    PP_scores(s)[0] = 123;
    PPDrain(s);

    PPStepN(s, zero, 6); // 0.05 s > 0.02 s
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateGameOver);
    XCTAssertEqualWithAccuracy(snap.timer, 0.0, 1e-12);
    XCTAssertEqual(snap.score[0], 123);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    // The final second emits a TimeWarning before the clock expires.
    XCTAssertEqual(ev.count, 2u);
    PPGameEvent warn = PPEventAt(ev, 0);
    XCTAssertEqual(warn.type, PPGameEventTimeWarning);
    XCTAssertEqual(warn.intValue, 1);
    XCTAssertEqualWithAccuracy(warn.value, 0.02 - 1.0 / 120.0, 1e-9);
    PPGameEvent e = PPEventAt(ev, 1);
    XCTAssertEqual(e.type, PPGameEventTimeUp);
    XCTAssertEqual(e.intValue, 0);
    XCTAssertEqualWithAccuracy(e.value, 123.0, 1e-12);

    PPStepN(s, zero, 120);
    XCTAssertEqual(s.state, PPGameStateGameOver);
    XCTAssertEqual(PPDrainEvents(s).count, 0u);
}

#pragma mark - Misses

- (void)testBlitzMissPenalizesThreeSecondsResetsComboAndReserves {
    PPGameSession *s = PPMakeBlitzPlaying(13);
    PPInputState zero = PPInputStateZero();
    PP_IVAR(s, double, _timer) = 20.0;
    PP_IVAR(s, int, _combo) = 3;
    PP_IVAR(s, int, _maxCombo) = 5;
    PP_IVAR(s, int, _rally) = 4;
    PP_scores(s)[0] = 350;
    PPParkBall(s, 25.0, 300.0, -500.0, 0.0);
    PPDrain(s);

    // One step is not enough to fall past x = 20.
    PPStepN(s, zero, 1);
    XCTAssertEqual(s.state, PPGameStatePlaying);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.timer, 20.0 - 1.0 / 120.0, 1e-9);
    XCTAssertEqual(snap.combo, 3);
    XCTAssertEqual(PPDrainEvents(s).count, 0u);

    // Second step crosses x = 20: miss costs 3 seconds and the combo.
    PPStepN(s, zero, 1);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateTransition);
    XCTAssertEqualWithAccuracy(snap.timer, 20.0 - 2.0 / 120.0 - 3.0, 1e-9);
    XCTAssertEqual(snap.score[0], 350);
    XCTAssertEqual(snap.score[1], 0);
    XCTAssertEqual(snap.combo, 1);
    XCTAssertEqual(snap.maxCombo, 5);
    XCTAssertEqual(snap.rally, 0);
    XCTAssertEqual(snap.activeBallCount, 0);
    XCTAssertEqual(snap.ballCount, 1);
    XCTAssertEqualWithAccuracy(snap.transitionTimer, 0.45, 1e-9);

    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    PPGameEvent e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventPlayerMiss);
    XCTAssertEqual(e.intValue, 0);
    XCTAssertEqualWithAccuracy(e.value, 3.0, 1e-12);
    XCTAssertEqualWithAccuracy(e.x, 25.0 - 2.0 * 500.0 / 120.0, 1e-9);
    XCTAssertEqualWithAccuracy(e.y, 300.0, 1e-9);

    // Short transition (0.45 s) then a fresh 1.2 s Ready countdown; timer waits.
    double afterMiss = snap.timer;
    PPStepN(s, zero, 60); // 0.5 s = 54 transition steps + 6 Ready steps
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateReady);
    XCTAssertEqualWithAccuracy(snap.timer, afterMiss, 1e-9);
    XCTAssertEqual(snap.activeBallCount, 0);
    XCTAssertFalse(snap.balls[0].active);
    XCTAssertEqualWithAccuracy(snap.balls[0].x, 640.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.balls[0].y, 360.0, 1e-12);
    XCTAssertGreaterThan(snap.readyTimer, 1.1);
    XCTAssertLessThanOrEqual(snap.readyTimer, PP_READY_DURATION);
    ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u, @"The fresh countdown opens with tick 3");
    XCTAssertEqual(PPEventAt(ev, 0).type, PPGameEventCountdownTick);
    XCTAssertEqual(PPEventAt(ev, 0).intValue, 3);

    PPStepN(s, zero, 140);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    double playingSeconds = afterMiss - snap.timer;
    XCTAssertGreaterThan(playingSeconds, 0.0);
    XCTAssertLessThan(playingSeconds, 0.03);
    XCTAssertEqualWithAccuracy(playingSeconds * 120.0, round(playingSeconds * 120.0), 1e-6);
    XCTAssertEqual(snap.combo, 1);
    XCTAssertLessThan(snap.balls[0].vx, 0.0, @"Blitz always re-serves toward the player");
    ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 3u); // remaining ticks 2, 1 + launch
    XCTAssertEqual(PPEventAt(ev, 0).type, PPGameEventCountdownTick);
    XCTAssertEqual(PPEventAt(ev, 0).intValue, 2);
    XCTAssertEqual(PPEventAt(ev, 1).type, PPGameEventCountdownTick);
    XCTAssertEqual(PPEventAt(ev, 1).intValue, 1);
    XCTAssertEqual(PPEventAt(ev, 2).type, PPGameEventBallLaunched);
}

- (void)testBlitzMissWithThreeSecondsOrLessEndsRound {
    PPGameSession *s = PPMakeBlitzPlaying(14);
    PPInputState zero = PPInputStateZero();
    PP_IVAR(s, double, _timer) = 2.5;
    PP_IVAR(s, int, _combo) = 4;
    PP_IVAR(s, int, _maxCombo) = 4;
    PP_IVAR(s, int, _rally) = 3;
    PP_scores(s)[0] = 777;
    PPParkBall(s, 18.0, 300.0, -500.0, 0.0);
    PPDrain(s);

    PPStepN(s, zero, 1);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateGameOver);
    XCTAssertEqualWithAccuracy(snap.timer, 0.0, 1e-12);
    XCTAssertEqual(snap.score[0], 777);
    XCTAssertEqual(snap.combo, 1);
    XCTAssertEqual(snap.maxCombo, 4);
    XCTAssertEqual(snap.rally, 0);
    XCTAssertEqual(snap.activeBallCount, 0);
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.0, 1e-12);

    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 3u);
    PPGameEvent warn = PPEventAt(ev, 0);
    XCTAssertEqual(warn.type, PPGameEventTimeWarning);
    XCTAssertEqual(warn.intValue, 3, @"Entering the final five seconds triggers a warning");
    XCTAssertEqualWithAccuracy(warn.value, 2.5 - 1.0 / 120.0, 1e-9);
    PPGameEvent miss = PPEventAt(ev, 1);
    XCTAssertEqual(miss.type, PPGameEventPlayerMiss);
    XCTAssertEqualWithAccuracy(miss.value, 3.0, 1e-12);
    PPGameEvent up = PPEventAt(ev, 2);
    XCTAssertEqual(up.type, PPGameEventTimeUp);
    XCTAssertEqual(up.intValue, 1);
    XCTAssertEqualWithAccuracy(up.value, 777.0, 1e-12);

    PPStepN(s, zero, 120);
    XCTAssertEqual(s.state, PPGameStateGameOver);
    XCTAssertEqual([s snapshot].score[0], 777);
    XCTAssertEqual(PPDrainEvents(s).count, 0u);
}

#pragma mark - Targets

- (void)testBlitzTargetHitsScoreWithComboAndRelocate {
    PPGameSession *s = PPMakeBlitzPlaying(16);
    PPInputState zero = PPInputStateZero();
    PP_IVAR(s, double, _timer) = 60.0;
    PP_IVAR(s, int, _combo) = 1;
    PP_IVAR(s, int, _maxCombo) = 1;
    PP_scores(s)[0] = 0;
    PPDrain(s);

    // Hit the right wall inside target 0 (centered at y = 141, half height 46).
    PPParkBall(s, 1201.0, 141.0, 500.0, 0.0);
    PPStepN(s, zero, 6); // 0.05 s; wall at x = 1221 reached at 0.04 s
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    XCTAssertEqual(snap.score[0], 100); // 100 * combo(1)
    XCTAssertEqual(snap.score[1], 0);
    XCTAssertEqual(snap.combo, 2);
    XCTAssertEqual(snap.maxCombo, 2);
    XCTAssertEqualWithAccuracy(snap.timer, 60.0 - 6.0 / 120.0, 1e-9);
    XCTAssertLessThan(snap.balls[0].vx, 0.0, @"Target hit rebounds the ball");
    XCTAssertEqualWithAccuracy(snap.balls[0].vx, -500.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.balls[0].vy, 0.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.balls[0].x, 1220.99 - 500.0 * (0.05 - 0.04), 1e-6);
    XCTAssertEqual(snap.activeBallCount, 1);

    PPAssertValidBlitzTargets(snap);
    int movedSlot = PPBlitzSlotForY(snap.targets[0].y);
    XCTAssertNotEqual(movedSlot, 0, @"Target 0 must move to a new slot");
    XCTAssertNotEqual(movedSlot, 2);
    XCTAssertNotEqual(movedSlot, 4);
    XCTAssertEqualWithAccuracy(snap.targets[1].y, 360.2, 1e-9);
    XCTAssertEqualWithAccuracy(snap.targets[2].y, 579.4, 1e-9);

    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    PPGameEvent e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventTargetHit);
    XCTAssertEqual(e.intValue, 2); // combo after increment
    XCTAssertEqualWithAccuracy(e.value, 100.0, 1e-12);
    XCTAssertEqualWithAccuracy(e.x, 1221.0, 1e-9);
    XCTAssertEqualWithAccuracy(e.y, 141.0, 1e-9);

    // Target 1 (center band) is normally covered by a centered AI paddle, so
    // park the AI paddle at the bottom and pause its reaction timer for the
    // remaining shots.
    PP_paddles(s)[1].y = PP_PONG_PADDLE_MIN_Y;
    PP_IVAR(s, double, _aiTarget) = PP_PONG_PADDLE_MIN_Y;
    PP_IVAR(s, double, _aiTimer) = 10.0;

    // Hit target 1 next: 100 * combo(2) = 200 points.
    PPParkBall(s, 1215.0, 360.2, 500.0, 0.0);
    PPStepN(s, zero, 3);
    snap = [s snapshot];
    XCTAssertEqual(snap.score[0], 300);
    XCTAssertEqual(snap.combo, 3);
    XCTAssertEqual(snap.maxCombo, 3);
    XCTAssertLessThan(snap.balls[0].vx, 0.0);
    XCTAssertEqualWithAccuracy(snap.balls[0].vy, 0.0, 1e-9);
    PPAssertValidBlitzTargets(snap);
    XCTAssertNotEqual(PPBlitzSlotForY(snap.targets[1].y), 2, @"Target 1 must move to a new slot");
    ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventTargetHit);
    XCTAssertEqual(e.intValue, 3);
    XCTAssertEqualWithAccuracy(e.value, 200.0, 1e-12);
    XCTAssertEqualWithAccuracy(e.x, 1221.0, 1e-9);
    XCTAssertEqualWithAccuracy(e.y, 360.2, 1e-9);

    // Third hit at combo 3: 300 points, combo 4.
    int idx = 2;
    PPParkBall(s, 1215.0, 579.4, 500.0, 0.0);
    PPStepN(s, zero, 3);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    XCTAssertEqual(snap.score[0], 600);
    XCTAssertEqual(snap.combo, 4);
    XCTAssertEqual(snap.maxCombo, 4);
    XCTAssertLessThan(snap.balls[0].vx, 0.0);
    PPAssertValidBlitzTargets(snap);
    ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventTargetHit);
    XCTAssertEqual(e.intValue, 4);
    XCTAssertEqualWithAccuracy(e.value, 300.0, 1e-12);
    XCTAssertEqualWithAccuracy(e.x, 1221.0, 1e-9);
    XCTAssertEqualWithAccuracy(e.y, 579.4, 1e-9);
    XCTAssertNotEqual(PPBlitzSlotForY(snap.targets[idx].y), 4);
}

- (void)testBlitzRightWallGapOnlyBouncesAndTargetsStayPut {
    PPGameSession *s = PPMakeBlitzPlaying(17);
    PPInputState zero = PPInputStateZero();
    PPGameSnapshot before = [s snapshot];
    PPDrain(s);

    // y = 70 lies below every target band (lowest spans 95..187).
    PPParkBall(s, 1201.0, 70.0, 500.0, 0.0);
    PPStepN(s, zero, 6);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.score[0], 0);
    XCTAssertEqual(snap.combo, 1);
    XCTAssertEqual(snap.maxCombo, 1);
    XCTAssertEqualWithAccuracy(snap.balls[0].vx, -500.0, 1e-9);
    XCTAssertLessThan(snap.balls[0].x, 1221.0);
    for (int i = 0; i < 3; i++) {
        XCTAssertEqual(snap.targets[i].slot, before.targets[i].slot);
        XCTAssertEqualWithAccuracy(snap.targets[i].y, before.targets[i].y, 1e-12);
    }
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    XCTAssertEqual(PPEventAt(ev, 0).type, PPGameEventWallHit);
    XCTAssertEqual(PPEventAt(ev, 0).intValue, 0);
    XCTAssertEqual(PPIndexOfEvent(ev, PPGameEventTargetHit), NSNotFound);
}

- (void)testBlitzTargetRelocationInvariants {
    PPGameSession *s = PPMakeBlitzPlaying(18);
    PPParkBall(s, 640.0, 360.0, 0.0, 0.0);
    PPTarget *targets = PP_targets(s);

    for (int iter = 0; iter < 90; iter++) {
        int idx = iter % 3;
        double oldY = targets[idx].y;
        int oldSlot = targets[idx].slot;
        [s relocateTargetAtIndex:idx];
        XCTAssertNotEqual(targets[idx].slot, oldSlot, @"Relocated target must change slots (iter %d)", iter);
        XCTAssertNotEqualWithAccuracy(targets[idx].y, oldY, 1e-9);
        PPAssertValidBlitzTargets([s snapshot]);
    }

    PPGameSnapshot before = [s snapshot];
    [s relocateTargetAtIndex:-1];
    [s relocateTargetAtIndex:3];
    [s relocateTargetAtIndex:999];
    PPGameSnapshot after = [s snapshot];
    for (int i = 0; i < 3; i++) {
        XCTAssertEqual(after.targets[i].slot, before.targets[i].slot);
        XCTAssertEqualWithAccuracy(after.targets[i].y, before.targets[i].y, 1e-12);
    }
}

#pragma mark - Paddle controls

- (void)testBlitzVerticalControlsAndPaddleBounceRally {
    PPGameSession *s = PPMakeBlitzPlaying(19);
    PPInputState in = PPInputStateZero();
    in.axisDirection = 1.0;
    PPStepN(s, in, 12); // 0.1 s at 1200 px/s
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, 360.0 + 120.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[1].y, 360.0, 1e-9, @"AI stays centered for a parked ball");
    in.targetDriven = YES; in.axisDirection = 0.0; in.target01 = 0.0;
    PPStepN(s, in, 30); // 0.25 s -> clamp at bottom 101
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, PP_PONG_PADDLE_MIN_Y, 1e-9);
    XCTAssertEqual(snap.score[0], 0);

    // Bounce off a centered paddle: rally increments and ball speeds up.
    PPGameSession *b = PPMakeBlitzPlaying(20);
    PPInputState zero = PPInputStateZero();
    PPParkBall(b, 121.0, 360.0, -560.0, 0.0);
    PPDrain(b);
    PPStepN(b, zero, 6);
    snap = [b snapshot];
    XCTAssertGreaterThan(snap.balls[0].vx, 0.0);
    XCTAssertEqualWithAccuracy(snap.balls[0].vy, 0.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.ballSpeed, 560.0 * 1.04, 1e-6);
    XCTAssertEqual(snap.rally, 1);
    XCTAssertEqual(snap.bestRally, 1);
    XCTAssertEqual(snap.score[0], 0);
    XCTAssertEqual(snap.combo, 1);
    NSArray<NSValue *> *ev = PPDrainEvents(b);
    NSInteger hitIdx = PPIndexOfEvent(ev, PPGameEventPaddleHit);
    XCTAssertNotEqual(hitIdx, NSNotFound);
    XCTAssertEqual(PPEventAt(ev, (NSUInteger)hitIdx).intValue, 0);
    PPAssertValidBlitzTargets(snap);
}

@end
