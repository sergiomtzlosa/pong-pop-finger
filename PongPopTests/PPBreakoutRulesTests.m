#import "PPGameSessionTestSupport.h"

@interface PPBreakoutRulesTests : XCTestCase
@end

@implementation PPBreakoutRulesTests

#pragma mark - Bricks

- (void)testBrickDestroyAndComboScoring {
    PPGameSession *s = PPMakeBreakoutPlaying(51);
    PPInputState zero = PPInputStateZero();
    PPDrain(s);

    // Brick 0 sits at row 0, col 0: x 80..184.8, y 624..652, center (132.4, 638).
    PPParkBall(s, 132.4, 603.0, 0.0, 300.0);
    PPStepN(s, zero, 4);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.bricks[0].hp, 0);
    XCTAssertFalse(snap.bricks[0].alive);
    XCTAssertEqual(snap.score[0], 10);
    XCTAssertEqual(snap.score[1], 0);
    XCTAssertEqual(snap.combo, 2);
    XCTAssertEqual(snap.maxCombo, 2);
    XCTAssertLessThan(snap.balls[0].vy, 0.0, @"Ball rebounds off the brick underside");
    XCTAssertEqualWithAccuracy(snap.balls[0].vx, 0.0, 1e-12);

    NSArray<NSValue *> *ev = PPDrainEvents(s);
    NSInteger idx = PPIndexOfEvent(ev, PPGameEventBrickDestroyed);
    XCTAssertNotEqual(idx, NSNotFound);
    PPGameEvent destroyed = PPEventAt(ev, (NSUInteger)idx);
    XCTAssertEqual(destroyed.intValue, 0); // row 0
    XCTAssertEqualWithAccuracy(destroyed.value, 10.0, 1e-12); // 10 * hp(1) * combo(1)
    XCTAssertEqualWithAccuracy(destroyed.x, 132.4, 1e-9);
    XCTAssertEqualWithAccuracy(destroyed.y, 638.0, 1e-9);
    XCTAssertEqual(PPIndexOfEvent(ev, PPGameEventBrickCracked), NSNotFound);

    // Next brick (col 1, center x 245.2) is destroyed at combo 2: 10 * 2 = 20.
    PPParkBall(s, 245.2, 603.0, 0.0, 300.0);
    PPStepN(s, zero, 4);
    snap = [s snapshot];
    XCTAssertFalse(snap.bricks[1].alive);
    XCTAssertEqual(snap.score[0], 30);
    XCTAssertEqual(snap.combo, 3);
    XCTAssertEqual(snap.maxCombo, 3);
    ev = PPDrainEvents(s);
    idx = PPIndexOfEvent(ev, PPGameEventBrickDestroyed);
    XCTAssertNotEqual(idx, NSNotFound);
    destroyed = PPEventAt(ev, (NSUInteger)idx);
    XCTAssertEqual(destroyed.intValue, 0);
    XCTAssertEqualWithAccuracy(destroyed.value, 20.0, 1e-12);
    XCTAssertEqualWithAccuracy(destroyed.x, 245.2, 1e-9);
}

- (void)testTwoHitBrickCracksThenBreaksWithDoublePoints {
    PPGameSession *s = PPMakeBreakoutPlaying(52);
    PPInputState zero = PPInputStateZero();
    PPBrick *bricks = PP_bricks(s);
    bricks[0].hp = 2;
    bricks[0].maxHp = 2;
    PPDrain(s);

    // First hit: cracks and rebounds, no score or combo increment.
    PPParkBall(s, 132.4, 603.0, 0.0, 300.0);
    PPStepN(s, zero, 4);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertTrue(snap.bricks[0].alive);
    XCTAssertEqual(snap.bricks[0].hp, 1);
    XCTAssertEqual(snap.bricks[0].maxHp, 2);
    XCTAssertEqual(snap.score[0], 0);
    XCTAssertEqual(snap.combo, 1);
    XCTAssertEqual(snap.maxCombo, 1);
    XCTAssertLessThan(snap.balls[0].vy, 0.0);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    NSInteger crackIdx = PPIndexOfEvent(ev, PPGameEventBrickCracked);
    XCTAssertNotEqual(crackIdx, NSNotFound);
    PPGameEvent cracked = PPEventAt(ev, (NSUInteger)crackIdx);
    XCTAssertEqual(cracked.intValue, 0);
    XCTAssertEqualWithAccuracy(cracked.value, 1.0, 1e-12); // remaining hp
    XCTAssertEqual(PPIndexOfEvent(ev, PPGameEventBrickDestroyed), NSNotFound);

    // Second hit destroys it: 10 * maxHp(2) * combo(1) = 20.
    PPParkBall(s, 132.4, 603.0, 0.0, 300.0);
    PPStepN(s, zero, 4);
    snap = [s snapshot];
    XCTAssertFalse(snap.bricks[0].alive);
    XCTAssertEqual(snap.bricks[0].hp, 0);
    XCTAssertEqual(snap.score[0], 20);
    XCTAssertEqual(snap.combo, 2);
    XCTAssertEqual(snap.maxCombo, 2);
    ev = PPDrainEvents(s);
    NSInteger destroyedIdx = PPIndexOfEvent(ev, PPGameEventBrickDestroyed);
    XCTAssertNotEqual(destroyedIdx, NSNotFound);
    PPGameEvent destroyed = PPEventAt(ev, (NSUInteger)destroyedIdx);
    XCTAssertEqual(destroyed.intValue, 0);
    XCTAssertEqualWithAccuracy(destroyed.value, 20.0, 1e-12);
    XCTAssertEqual(PPIndexOfEvent(ev, PPGameEventBrickCracked), NSNotFound);
}

- (void)testBrickComboCapsAtNinetyNineAndSideWallsBounce {
    PPGameSession *s = PPMakeBreakoutPlaying(53);
    PPInputState zero = PPInputStateZero();
    PP_IVAR(s, int, _combo) = 99;
    PP_IVAR(s, int, _maxCombo) = 99;
    PPDrain(s);

    PPParkBall(s, 132.4, 603.0, 0.0, 300.0);
    PPStepN(s, zero, 4);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.score[0], 990); // 10 * 1 * 99
    XCTAssertEqual(snap.combo, 99, @"Combo is capped at 99 after incrementing");
    XCTAssertEqual(snap.maxCombo, 99);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    NSInteger idx = PPIndexOfEvent(ev, PPGameEventBrickDestroyed);
    XCTAssertNotEqual(idx, NSNotFound);
    XCTAssertEqualWithAccuracy(PPEventAt(ev, (NSUInteger)idx).value, 990.0, 1e-12);

    // Left wall at x = 48 + 11 = 59; choose y clear of bricks and paddle.
    PPGameSession *w = PPMakeBreakoutPlaying(54);
    PPParkBall(w, 70.0, 300.0, -500.0, 0.0);
    PPStepN(w, zero, 6); // 0.05 s -> reaches 59 after 11 px (0.022 s)
    snap = [w snapshot];
    XCTAssertGreaterThan(snap.balls[0].vx, 0.0);
    XCTAssertGreaterThanOrEqual(snap.balls[0].x, PP_FIELD_LEFT + PP_BALL_RADIUS - 1e-9);
    ev = PPDrainEvents(w);
    XCTAssertNotEqual(PPIndexOfEvent(ev, PPGameEventWallHit), NSNotFound);
    XCTAssertEqual(snap.score[0], 0);

    // Right wall at x = 1232 - 11 = 1221; y=300 is below the brick field.
    PPGameSession *r = PPMakeBreakoutPlaying(55);
    PPParkBall(r, 1210.0, 300.0, 500.0, 0.0);
    PPStepN(r, zero, 6);
    snap = [r snapshot];
    XCTAssertLessThan(snap.balls[0].vx, 0.0);
    XCTAssertLessThanOrEqual(snap.balls[0].x, PP_FIELD_RIGHT - PP_BALL_RADIUS + 1e-9);
    ev = PPDrainEvents(r);
    XCTAssertNotEqual(PPIndexOfEvent(ev, PPGameEventWallHit), NSNotFound);

    // Top wall above the bricks at y = 684 - 11 = 673.
    PPGameSession *t = PPMakeBreakoutPlaying(56);
    PPParkBall(t, 1200.0, 660.0, 0.0, 400.0);
    PPStepN(t, zero, 6);
    snap = [t snapshot];
    XCTAssertLessThan(snap.balls[0].vy, 0.0);
    XCTAssertLessThanOrEqual(snap.balls[0].y, PP_FIELD_TOP - PP_BALL_RADIUS + 1e-9);
    ev = PPDrainEvents(t);
    XCTAssertNotEqual(PPIndexOfEvent(ev, PPGameEventWallHit), NSNotFound);
}

#pragma mark - Lives

- (void)testLifeLostResetsWidePickupsAndComboThenRespawnsAttached {
    PPGameSession *s = PPMakeBreakoutPlaying(57);
    PPInputState zero = PPInputStateZero();
    PP_IVAR(s, int, _combo) = 5;
    PP_IVAR(s, int, _maxCombo) = 5;
    PP_scores(s)[0] = 120;
    [s applyPickupType:(int)PPPickupWide];
    [s spawnPickupType:(int)PPPickupWide x:400.0 y:200.0];
    PPDrain(s);

    // Ball slips below y = 9 (y + radius < 20).
    PPParkBall(s, 640.0, 8.0, 0.0, -100.0);
    PPStepN(s, zero, 1);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateTransition);
    XCTAssertEqual(snap.lives, 2);
    XCTAssertEqual(snap.level, 1);
    XCTAssertEqual(snap.score[0], 120);
    XCTAssertEqual(snap.combo, 1);
    XCTAssertEqual(snap.maxCombo, 5);
    XCTAssertFalse(snap.wideActive);
    XCTAssertEqualWithAccuracy(snap.wideTimer, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.paddles[0].w, PP_BREAKOUT_PADDLE_W, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, 640.0, 1e-9);
    XCTAssertFalse(snap.attached);
    XCTAssertEqual(snap.activeBallCount, 0);
    XCTAssertFalse(snap.pickups[0].active);
    XCTAssertEqualWithAccuracy(snap.transitionTimer, PP_BREAKOUT_LIFE_LOST_TRANSITION, 1e-9);

    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    PPGameEvent e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventLifeLost);
    XCTAssertEqual(e.intValue, 2);
    XCTAssertEqualWithAccuracy(e.value, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(e.x, 640.0, 1e-12);
    XCTAssertEqualWithAccuracy(e.y, PP_BREAKOUT_PADDLE_Y, 1e-12);

    // After the 0.6 s transition a fresh attached ball waits for the 2 s auto-launch.
    PPStepN(s, zero, 73);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateReady);
    XCTAssertTrue(snap.attached);
    XCTAssertEqual(snap.lives, 2);
    XCTAssertEqual(snap.level, 1);
    XCTAssertEqual(snap.score[0], 120);
    XCTAssertEqual(snap.combo, 1);
    XCTAssertEqual(snap.maxCombo, 5);
    XCTAssertEqual(snap.activeBallCount, 1);
    XCTAssertEqual(snap.brickCount, 48);
    int alive = 0;
    for (int i = 0; i < snap.brickCount; i++) if (snap.bricks[i].alive) alive++;
    XCTAssertEqual(alive, 48, @"Bricks survive a lost life");
    XCTAssertEqualWithAccuracy(snap.balls[0].x, snap.paddles[0].x, 1e-12);
    XCTAssertEqualWithAccuracy(snap.balls[0].y, 103.0, 1e-12);
    XCTAssertGreaterThan(snap.readyTimer, 1.9);
    XCTAssertLessThanOrEqual(snap.readyTimer, PP_BREAKOUT_AUTOLAUNCH_DELAY);
    XCTAssertEqual(PPDrainEvents(s).count, 0u);

    PPStepN(s, zero, 250); // > 2 s
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    XCTAssertFalse(snap.attached);
    XCTAssertEqual(snap.activeBallCount, 1);
    XCTAssertEqual(snap.lives, 2);
    XCTAssertEqual(snap.score[0], 120);
    XCTAssertEqual(snap.level, 1);
}

- (void)testLosingLastLifeEndsBreakoutMatch {
    PPGameSession *s = PPMakeBreakoutPlaying(58);
    PPInputState zero = PPInputStateZero();
    PP_IVAR(s, int, _lives) = 1;
    PP_IVAR(s, int, _level) = 2;
    PP_scores(s)[0] = 555;
    PPDrain(s);

    PPParkBall(s, 640.0, 8.0, 0.0, -100.0);
    PPStepN(s, zero, 1);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateGameOver);
    XCTAssertEqual(snap.lives, 0);
    XCTAssertEqual(snap.score[0], 555);
    XCTAssertEqual(snap.activeBallCount, 0);
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.0, 1e-12);

    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 2u);
    PPGameEvent e0 = PPEventAt(ev, 0);
    XCTAssertEqual(e0.type, PPGameEventLifeLost);
    XCTAssertEqual(e0.intValue, 0);
    PPGameEvent e1 = PPEventAt(ev, 1);
    XCTAssertEqual(e1.type, PPGameEventMatchLost);
    XCTAssertEqual(e1.intValue, 0);
    XCTAssertEqualWithAccuracy(e1.value, 555.0, 1e-12);
    XCTAssertEqualWithAccuracy(e1.x, 640.0, 1e-12);
    XCTAssertEqualWithAccuracy(e1.y, 360.0, 1e-12);

    PPStepN(s, zero, 600);
    [s pause];
    [s resume];
    XCTAssertEqual(s.state, PPGameStateGameOver);
    XCTAssertEqual([s snapshot].lives, 0);
    XCTAssertEqual(PPDrainEvents(s).count, 0u);
}

#pragma mark - Levels

static void PPAssertEventOrder(NSArray<NSValue *> *ev, NSArray<NSNumber *> *requiredTypes, NSString *context) {
    NSInteger last = -1;
    for (NSNumber *typeNumber in requiredTypes) {
        PPGameEventType type = (PPGameEventType)typeNumber.integerValue;
        NSInteger idx = PPIndexOfEvent(ev, type);
        XCTAssertNotEqual(idx, NSNotFound, @"Missing event %@ in %@", typeNumber, context);
        if (idx != NSNotFound) {
            XCTAssertGreaterThan(idx, last, @"Event %@ out of order in %@", typeNumber, context);
            last = idx;
        }
    }
}

- (void)testLevelClearProgressionAndReadyReset {
    PPGameSession *s = PPMakeBreakoutPlaying(59);
    PPInputState zero = PPInputStateZero();
    PPBrick *bricks = PP_bricks(s);
    int count = PP_IVAR(s, int, _brickCount);
    XCTAssertEqual(count, 48);
    for (int i = 0; i < count; i++) bricks[i].alive = (i == 5);
    bricks[5].alive = YES; bricks[5].hp = 1; bricks[5].maxHp = 1;
    PP_scores(s)[0] = 0;
    PPDrain(s);

    // Brick 5 is row 0, col 5: center (696.4, 638), bottom 624.
    PPParkBall(s, 696.4, 605.0, 0.0, 300.0);
    PPStepN(s, zero, 4);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateTransition);
    XCTAssertEqual(snap.level, 1);
    XCTAssertEqual(snap.score[0], 260); // 10 for the brick + 250 * level 1
    XCTAssertEqual(snap.score[1], 0);
    XCTAssertFalse(snap.bricks[5].alive);
    XCTAssertEqual(snap.activeBallCount, 0);
    XCTAssertFalse(snap.attached);
    XCTAssertEqualWithAccuracy(snap.transitionTimer, PP_BREAKOUT_LEVEL_CLEAR_TRANSITION, 1e-9);
    XCTAssertEqual([s activePickupCount], 0, @"Any drop is cleared on level clear");

    NSArray<NSValue *> *ev = PPDrainEvents(s);
    PPAssertEventOrder(ev, @[ @(PPGameEventBrickDestroyed), @(PPGameEventLevelCleared) ], @"level 1 clear");
    PPGameEvent destroyed = PPEventAt(ev, (NSUInteger)PPIndexOfEvent(ev, PPGameEventBrickDestroyed));
    XCTAssertEqual(destroyed.intValue, 0);
    XCTAssertEqualWithAccuracy(destroyed.value, 10.0, 1e-12);
    PPGameEvent cleared = PPEventAt(ev, (NSUInteger)PPIndexOfEvent(ev, PPGameEventLevelCleared));
    XCTAssertEqual(cleared.intValue, 1);
    XCTAssertEqualWithAccuracy(cleared.value, 250.0, 1e-12);
    XCTAssertEqualWithAccuracy(cleared.x, 696.4, 1e-9);
    XCTAssertEqualWithAccuracy(cleared.y, 624.0 - PP_BALL_RADIUS - 0.02, 1e-9);

    // Transition (1.1 s) builds level 2 and resets the ball to attached Ready.
    PPStepN(s, zero, 134);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateReady);
    XCTAssertEqual(snap.level, 2);
    XCTAssertEqual(snap.brickCount, 54);
    XCTAssertEqual(snap.lives, 3);
    XCTAssertEqual(snap.score[0], 260);
    XCTAssertTrue(snap.attached);
    XCTAssertEqual(snap.combo, 1);
    XCTAssertEqual(snap.maxCombo, 2, @"Historical max combo survives trips through Ready");
    XCTAssertEqual(snap.activeBallCount, 1);
    XCTAssertEqualWithAccuracy(snap.balls[0].x, 640.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.balls[0].y, 103.0, 1e-9);
    XCTAssertGreaterThan(snap.readyTimer, 1.9);
    XCTAssertLessThanOrEqual(snap.readyTimer, PP_BREAKOUT_AUTOLAUNCH_DELAY);
    int twos = 0;
    for (int i = 0; i < snap.brickCount; i++) {
        if (snap.bricks[i].maxHp == 2) twos++;
        XCTAssertTrue(snap.bricks[i].alive);
    }
    XCTAssertEqual(twos, 12);
    XCTAssertEqual(PPDrainEvents(s).count, 0u);

    // Level 2 auto-launches and can be cleared the same way for a 500 bonus.
    PPStepN(s, zero, 250);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    XCTAssertEqual(snap.level, 2);

    PPBrick *b2 = PP_bricks(s);
    int count2 = PP_IVAR(s, int, _brickCount);
    XCTAssertEqual(count2, 54);
    for (int i = 0; i < count2; i++) b2[i].alive = (i == 0);
    b2[0].alive = YES; b2[0].hp = 1; b2[0].maxHp = 1;
    PP_scores(s)[0] = 1000;
    PPDrain(s);
    PPParkBall(s, 132.4, 603.0, 0.0, 300.0);
    PPStepN(s, zero, 4);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateTransition);
    XCTAssertEqual(snap.level, 2);
    XCTAssertEqual(snap.score[0], 1510); // 1000 + 10 + 250 * 2
    ev = PPDrainEvents(s);
    PPAssertEventOrder(ev, @[ @(PPGameEventBrickDestroyed), @(PPGameEventLevelCleared) ], @"level 2 clear");
    cleared = PPEventAt(ev, (NSUInteger)PPIndexOfEvent(ev, PPGameEventLevelCleared));
    XCTAssertEqual(cleared.intValue, 2);
    XCTAssertEqualWithAccuracy(cleared.value, 500.0, 1e-12);

    PPStepN(s, zero, 134);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateReady);
    XCTAssertEqual(snap.level, 3);
    XCTAssertEqual(snap.brickCount, 56);
    XCTAssertEqual(snap.score[0], 1510);
    XCTAssertTrue(snap.attached);
    XCTAssertGreaterThan(snap.readyTimer, 1.9);
}

- (void)testClearingFinalLevelWinsBreakoutMatch {
    PPGameSession *s = PPMakeBreakoutPlaying(60);
    PPInputState zero = PPInputStateZero();
    PP_IVAR(s, int, _level) = 3;
    [s buildBricksForLevel:3];
    PPBrick *bricks = PP_bricks(s);
    int count = PP_IVAR(s, int, _brickCount);
    XCTAssertEqual(count, 56);
    int twos = 0;
    for (int i = 0; i < count; i++) {
        if (bricks[i].maxHp == 2) twos++;
        bricks[i].alive = (i == 0);
    }
    XCTAssertEqual(twos, 19);
    bricks[0].alive = YES; bricks[0].hp = 1; bricks[0].maxHp = 1;
    PP_scores(s)[0] = 500;
    PPDrain(s);

    // Destroy the last brick on level 3.
    PPParkBall(s, 132.4, 603.0, 0.0, 300.0);
    PPStepN(s, zero, 4);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateGameOver);
    XCTAssertEqual(snap.level, 3);
    XCTAssertEqual(snap.score[0], 1260); // 500 + 10 + 750
    XCTAssertEqual(snap.score[1], 0);
    XCTAssertEqual(snap.activeBallCount, 0);
    XCTAssertFalse(snap.attached);
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.0, 1e-12);
    XCTAssertFalse(snap.bricks[0].alive);

    NSArray<NSValue *> *ev = PPDrainEvents(s);
    PPAssertEventOrder(ev, @[ @(PPGameEventBrickDestroyed), @(PPGameEventLevelCleared), @(PPGameEventMatchWon) ], @"level 3 clear");
    PPGameEvent cleared = PPEventAt(ev, (NSUInteger)PPIndexOfEvent(ev, PPGameEventLevelCleared));
    XCTAssertEqual(cleared.intValue, 3);
    XCTAssertEqualWithAccuracy(cleared.value, 750.0, 1e-12);
    PPGameEvent won = PPEventAt(ev, (NSUInteger)PPIndexOfEvent(ev, PPGameEventMatchWon));
    XCTAssertEqual(won.intValue, 1);
    XCTAssertEqualWithAccuracy(won.value, 1260.0, 1e-12);
    XCTAssertEqualWithAccuracy(won.x, 640.0, 1e-12);
    XCTAssertEqualWithAccuracy(won.y, 360.0, 1e-12);
    XCTAssertEqual(PPIndexOfEvent(ev, PPGameEventMatchLost), NSNotFound);

    // GameOver is terminal: no further ticks or transitions.
    PPStepN(s, zero, 300);
    [s pause];
    [s resume];
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateGameOver);
    XCTAssertEqual(snap.score[0], 1260);
    XCTAssertEqual(snap.level, 3);
    XCTAssertEqual(PPDrainEvents(s).count, 0u);
}

@end
