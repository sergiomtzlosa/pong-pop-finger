#import "PPGameSessionTestSupport.h"

@interface PPBreakoutSessionTests : XCTestCase
@end

@implementation PPBreakoutSessionTests

#pragma mark - Initial state and layouts

- (void)testBreakoutInitialSnapshotAndLevelLayouts {
    PPGameSession *s = PPMakeSession(PPGameModeBreakout, PPDifficultyNormal, PPOpponentAI, 5);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.mode, PPGameModeBreakout);
    XCTAssertEqual(snap.opponent, PPOpponentAI);
    XCTAssertEqual(snap.state, PPGameStateReady);
    XCTAssertEqual(snap.lives, 3);
    XCTAssertEqual(snap.level, 1);
    XCTAssertEqual(snap.score[0], 0);
    XCTAssertEqual(snap.score[1], 0);
    XCTAssertEqual(snap.combo, 1);
    XCTAssertEqual(snap.maxCombo, 1);
    XCTAssertEqual(snap.brickCount, 48);
    XCTAssertEqual(snap.paddleCount, 1);
    XCTAssertEqual(snap.ballCount, 1);
    XCTAssertEqual(snap.activeBallCount, 1);
    XCTAssertEqual(snap.pickupCount, 0);
    XCTAssertEqual(snap.targetCount, 0);
    XCTAssertTrue(snap.attached);
    XCTAssertTrue(snap.wideActive == NO);
    XCTAssertEqualWithAccuracy(snap.wideTimer, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.readyTimer, PP_BREAKOUT_AUTOLAUNCH_DELAY, 1e-12);
    XCTAssertEqualWithAccuracy(snap.timer, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.ballSpeed, 0.0, 1e-12);

    XCTAssertEqualWithAccuracy(snap.paddles[0].x, 640.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, PP_BREAKOUT_PADDLE_Y, 1e-12);
    XCTAssertEqualWithAccuracy(snap.paddles[0].w, PP_BREAKOUT_PADDLE_W, 1e-12);
    XCTAssertEqualWithAccuracy(snap.paddles[0].h, PP_BREAKOUT_PADDLE_H, 1e-12);
    XCTAssertEqualWithAccuracy(snap.balls[0].x, 640.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.balls[0].y, PP_BREAKOUT_PADDLE_Y + PP_BREAKOUT_PADDLE_H * 0.5 + PP_BALL_RADIUS, 1e-12);
    XCTAssertTrue(snap.balls[0].active);
    XCTAssertEqualWithAccuracy(snap.balls[0].vx, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.balls[0].vy, 0.0, 1e-12);

    // Top-left brick geometry.
    XCTAssertTrue(snap.bricks[0].alive);
    XCTAssertEqual(snap.bricks[0].hp, 1);
    XCTAssertEqual(snap.bricks[0].maxHp, 1);
    XCTAssertEqual(snap.bricks[0].row, 0);
    XCTAssertEqual(snap.bricks[0].col, 0);
    XCTAssertEqualWithAccuracy(snap.bricks[0].x, 80.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.bricks[0].y, 624.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.bricks[0].w, 104.8, 1e-9);
    XCTAssertEqualWithAccuracy(snap.bricks[0].h, 28.0, 1e-9);

    // Bottom row is centered: row 5 holds cols 3..6 in level 1.
    BOOL foundBottom = NO;
    for (int i = 0; i < snap.brickCount; i++) {
        if (snap.bricks[i].row == 5 && snap.bricks[i].col == 6) {
            foundBottom = YES;
            XCTAssertEqualWithAccuracy(snap.bricks[i].x, 80.0 + 6 * 112.8, 1e-9);
            XCTAssertEqualWithAccuracy(snap.bricks[i].y, 624.0 - 5 * 38.0, 1e-9);
        }
    }
    XCTAssertTrue(foundBottom);

    // Dynamic totals and 2-HP brick counts for each layout.
    const NSUInteger expected[3] = { 48, 54, 56 };
    const int expectedTwoHp[3] = { 0, 12, 19 };
    for (int level = 1; level <= 3; level++) {
        [s buildBricksForLevel:level];
        snap = [s snapshot];
        XCTAssertEqual(snap.brickCount, expected[level - 1], @"level %d total", level);
        int ones = 0, twos = 0;
        for (int i = 0; i < snap.brickCount; i++) {
            if (snap.bricks[i].maxHp == 1) ones++;
            else if (snap.bricks[i].maxHp == 2) twos++;
            XCTAssertEqual(snap.bricks[i].hp, snap.bricks[i].maxHp);
            XCTAssertTrue(snap.bricks[i].alive);
        }
        XCTAssertEqual(twos, expectedTwoHp[level - 1], @"level %d two-hp bricks", level);
        XCTAssertEqual(ones + twos, (int)expected[level - 1]);
    }

    // Out-of-range levels clamp to 1 and 3.
    [s buildBricksForLevel:0];
    XCTAssertEqual([s snapshot].brickCount, 48u);
    [s buildBricksForLevel:99];
    XCTAssertEqual([s snapshot].brickCount, 56u);
}

#pragma mark - Ready state

- (void)testBreakoutReadyBallStaysAttachedAndAutoLaunchesAtTwoSeconds {
    PPGameSession *s = PPMakeSession(PPGameModeBreakout, PPDifficultyNormal, PPOpponentAI, 3);
    PPInputState zero = PPInputStateZero();
    PPInputState in = PPInputStateZero();

    // Pointer drags the paddle right; the ball follows exactly.
    in.targetDriven = YES; in.target01 = 1.0;
    PPStepN(s, in, 1);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, 640.0 + 2800.0 / 120.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.balls[0].x, snap.paddles[0].x, 1e-12);
    XCTAssertEqualWithAccuracy(snap.balls[0].y, 103.0, 1e-12);
    XCTAssertTrue(snap.attached);
    XCTAssertEqual(snap.state, PPGameStateReady);
    XCTAssertEqualWithAccuracy(snap.readyTimer, PP_BREAKOUT_AUTOLAUNCH_DELAY - 1.0 / 120.0, 1e-9);
    XCTAssertEqual(PPDrainEvents(s).count, 0u, @"Breakout does not emit countdown ticks");

    // Drag to the left clamp; still attached with time remaining.
    in.target01 = 0.0;
    PPStepN(s, in, 180); // 1.5 s
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, PP_BREAKOUT_MIN_X, 1e-9);
    XCTAssertEqualWithAccuracy(snap.balls[0].x, PP_BREAKOUT_MIN_X, 1e-12);
    XCTAssertEqualWithAccuracy(snap.balls[0].y, 103.0, 1e-12);
    XCTAssertTrue(snap.attached);
    XCTAssertEqual(snap.state, PPGameStateReady);
    XCTAssertEqualWithAccuracy(snap.readyTimer, 2.0 - 181.0 / 120.0, 1e-9);

    // 0.6 s more crosses the 2 s mark and launches at ~0.55 rad.
    PPStepN(s, zero, 72);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    XCTAssertFalse(snap.attached);
    XCTAssertEqualWithAccuracy(snap.readyTimer, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.balls[0].vx, sin(0.55) * 540.0 * (snap.balls[0].vx > 0 ? 1.0 : -1.0), 1e-6);
    XCTAssertEqualWithAccuracy(snap.balls[0].vy, cos(0.55) * 540.0, 1e-6);
    XCTAssertEqualWithAccuracy(snap.ballSpeed, 540.0, 1e-6);
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, PP_BREAKOUT_MIN_X, 1e-9);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    PPGameEvent e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventBallLaunched);
    XCTAssertEqualWithAccuracy(e.value, 540.0, 1e-9);
}

- (void)testBreakoutLaunchNowStartsImmediately {
    PPGameSession *s = PPMakeSession(PPGameModeBreakout, PPDifficultyEasy, PPOpponentAI, 8);
    XCTAssertEqual(s.state, PPGameStateReady);
    [s launchNow];
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    XCTAssertFalse(snap.attached);
    XCTAssertEqualWithAccuracy(snap.readyTimer, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.ballSpeed, 540.0, 1e-6);
    XCTAssertEqualWithAccuracy(snap.balls[0].y, PP_BREAKOUT_PADDLE_Y + PP_BREAKOUT_PADDLE_H * 0.5 + PP_BALL_RADIUS, 1e-9);
    XCTAssertEqualWithAccuracy(fabs(snap.balls[0].vx), sin(0.55) * 540.0, 1e-6);
    XCTAssertGreaterThan(snap.balls[0].vy, 0.0);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    XCTAssertEqual(PPEventAt(ev, 0).type, PPGameEventBallLaunched);

    // Calling launchNow while already Playing does nothing.
    PPStepN(s, PPInputStateZero(), 10);
    [s launchNow];
    XCTAssertEqual(PPDrainEvents(s).count, 0u);
}

#pragma mark - Horizontal controls and paddle bounce

- (void)testBreakoutHorizontalKeyboardAndPointerControls {
    PPGameSession *s = PPMakeBreakoutPlaying(31);
    PPInputState in = PPInputStateZero();

    // Arrow/W-S axis moves horizontally at 1400 px/s.
    in.axisDirection = 1.0;
    PPStepN(s, in, 12); // 0.1 s -> +140
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, 780.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, PP_BREAKOUT_PADDLE_Y, 1e-12);

    in.axisDirection = -1.0;
    PPStepN(s, in, 24); // 0.2 s -> -280
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, 500.0, 1e-9);

    // Pointer target 1.0 heads for the right limit 1147 (1232 - 85).
    in.axisDirection = 0.0;
    in.targetDriven = YES; in.target01 = 1.0;
    PPStepN(s, in, 24); // +560 -> 1060
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, 1060.0, 1e-9);
    PPStepN(s, in, 6); // +140 -> clamps at 1147
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, PP_BREAKOUT_MAX_X, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, 1147.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.balls[0].x, 640.0, 1e-12); // detached ball unaffected

    // Pointer target 0 heads for the left limit 133.
    in.target01 = 0.0;
    PPStepN(s, in, 60); // 0.5 s capacity 1300 px > 1014 px
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, PP_BREAKOUT_MIN_X, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, 133.0, 1e-9);

    // NaN target behaves like the midpoint 640.
    in.target01 = NAN;
    PPStepN(s, in, 30);
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, 640.0, 1e-9);

    // Keyboard mode ignores pointer target; NaN keyboard direction moves nothing.
    in.targetDriven = NO; in.target01 = 1.0; in.axisDirection = NAN;
    PPStepN(s, in, 12);
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, 640.0, 1e-9);

    // Out-of-range axes clamp to full speed.
    in.axisDirection = 10.0;
    PPStepN(s, in, 6); // 0.05 s -> +70
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, 710.0, 1e-9);
}

- (void)testBreakoutPaddleBounceResetsComboAndSpeedsUp {
    PPGameSession *s = PPMakeBreakoutPlaying(32);
    PP_IVAR(s, int, _combo) = 7;
    PP_IVAR(s, int, _maxCombo) = 7;
    PPDrain(s);

    // Drop onto the paddle center from 15 px above the contact point.
    PPParkBall(s, 640.0, 118.0, 0.0, -400.0);
    PPStepN(s, PPInputStateZero(), 12); // 0.1 s
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    XCTAssertGreaterThan(snap.balls[0].vy, 0.0, @"Ball should bounce upward");
    XCTAssertEqualWithAccuracy(snap.balls[0].vx, 0.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.ballSpeed, 400.0 * 1.025, 1e-6);
    XCTAssertGreaterThanOrEqual(snap.balls[0].y, 103.0);
    XCTAssertEqual(snap.combo, 1, @"Breakout paddle contact resets the brick combo");
    XCTAssertEqual(snap.maxCombo, 7, @"Max combo is historical");
    XCTAssertEqual(snap.score[0], 0);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u, @"Paddle bounce alone should not destroy or spawn anything");
    PPGameEvent e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventPaddleHit);
    XCTAssertEqual(e.intValue, 0);

    // Off-center contact angles the ball sideways.
    PPGameSession *a = PPMakeBreakoutPlaying(33);
    PPParkBall(a, 640.0 + 40.0, 118.0, 0.0, -400.0);
    PPStepN(a, PPInputStateZero(), 12);
    snap = [a snapshot];
    XCTAssertGreaterThan(snap.balls[0].vx, 0.0);
    XCTAssertGreaterThan(snap.balls[0].vy, 0.0);
    XCTAssertEqualWithAccuracy(snap.ballSpeed, 410.0, 1e-6);
    XCTAssertEqualWithAccuracy(atan2(snap.balls[0].vx, snap.balls[0].vy), (40.0 / 85.0) * 1.05, 1e-6);

    // Speed cap 1100 is respected on fast returns.
    PPGameSession *f = PPMakeBreakoutPlaying(34);
    PPParkBall(f, 640.0, 118.0, 0.0, -1090.0);
    PPStepN(f, PPInputStateZero(), 2);
    snap = [f snapshot];
    XCTAssertEqualWithAccuracy(snap.ballSpeed, PP_BREAKOUT_BALL_SPEED_MAX, 1e-6);
    XCTAssertEqualWithAccuracy(snap.balls[0].vy, PP_BREAKOUT_BALL_SPEED_MAX, 1e-6);
}

#pragma mark - Pickups

- (void)testBreakoutWidePickupCollectClampAndExpiry {
    PPGameSession *s = PPMakeBreakoutPlaying(41);
    PPInputState zero = PPInputStateZero();

    [s spawnPickupType:(int)PPPickupWide x:640.0 y:150.0];
    PPDrain(s);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.pickupCount, 1);
    XCTAssertEqual(snap.pickups[0].type, PPPickupWide);
    XCTAssertTrue(snap.pickups[0].active);
    XCTAssertEqualWithAccuracy(snap.pickups[0].vy, -PP_PICKUP_FALL_SPEED, 1e-12);
    XCTAssertFalse(snap.wideActive);

    // Falls 220 px/s; collected on step 27 when y reaches 100.5 (within 20 px of paddle).
    PPStepN(s, zero, 26);
    snap = [s snapshot];
    XCTAssertTrue(snap.pickups[0].active);
    XCTAssertFalse(snap.wideActive);
    XCTAssertEqual(PPDrainEvents(s).count, 0u);

    PPStepN(s, zero, 1);
    snap = [s snapshot];
    XCTAssertFalse(snap.pickups[0].active);
    XCTAssertTrue(snap.wideActive);
    XCTAssertEqualWithAccuracy(snap.wideTimer, PP_WIDE_SECONDS, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[0].w, PP_BREAKOUT_PADDLE_W * PP_WIDE_SCALE, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[0].w, 272.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, 640.0, 1e-9);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    PPGameEvent e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventPickupCollected);
    XCTAssertEqual(e.intValue, PPPickupWide);

    // Timer ticks down while active; pointer can use the wider travel range.
    PPStepN(s, zero, 9);
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.wideTimer, 12.0 - 9.0 / 120.0, 1e-9);
    PPInputState in = PPInputStateZero();
    in.targetDriven = YES; in.target01 = 0.0;
    PPStepN(s, in, 24); // 0.2 s -> 520 px, stops at the wide left limit 48 + 136 = 184
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, PP_FIELD_LEFT + 136.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, 184.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[0].w, 272.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.wideTimer, 12.0 - 33.0 / 120.0, 1e-9);

    // After expiry the paddle returns to base width and is re-clamped.
    PPStepN(s, zero, 1440); // 12 s
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    XCTAssertFalse(snap.wideActive);
    XCTAssertEqualWithAccuracy(snap.wideTimer, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.paddles[0].w, PP_BREAKOUT_PADDLE_W, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, 184.0, 1e-9);
    XCTAssertEqual(snap.lives, 3);
    XCTAssertEqual(snap.score[0], 0);
    XCTAssertEqual(PPDrainEvents(s).count, 0u);
}

- (void)testBreakoutMultiBallPickupCapsAtThreeActiveBalls {
    PPGameSession *s = PPMakeBreakoutPlaying(42);
    PPInputState zero = PPInputStateZero();
    PPParkBall(s, 640.0, 360.0, 200.0, 0.0);
    PPDrain(s);

    [s spawnPickupType:(int)PPPickupMultiBall x:640.0 y:150.0];
    PPDrain(s);
    PPStepN(s, zero, 27);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.activeBallCount, 3);
    XCTAssertEqual(snap.ballCount, 3);
    XCTAssertTrue(snap.balls[0].active && snap.balls[1].active && snap.balls[2].active);
    XCTAssertEqualWithAccuracy(snap.ballSpeed, 200.0, 1e-9);
    double c = cos(0.45), s45 = sin(0.45);
    XCTAssertEqualWithAccuracy(snap.balls[0].vx, 200.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.balls[0].vy, 0.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.balls[1].vx, 200.0 * c, 1e-9);
    XCTAssertEqualWithAccuracy(snap.balls[1].vy, 200.0 * s45, 1e-9);
    XCTAssertEqualWithAccuracy(snap.balls[2].vx, 200.0 * c, 1e-9);
    XCTAssertEqualWithAccuracy(snap.balls[2].vy, -200.0 * s45, 1e-9);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    XCTAssertEqual(PPEventAt(ev, 0).type, PPGameEventPickupCollected);
    XCTAssertEqual(PPEventAt(ev, 0).intValue, PPPickupMultiBall);

    // A second multi-ball pickup never exceeds the cap of three active balls.
    [s spawnPickupType:(int)PPPickupMultiBall x:640.0 y:150.0];
    PPDrain(s);
    PPStepN(s, zero, 27);
    snap = [s snapshot];
    XCTAssertEqual(snap.activeBallCount, 3);
    XCTAssertEqual(snap.ballCount, 3);
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    XCTAssertEqual(PPEventAt(ev, 0).type, PPGameEventPickupCollected);

    // With no active ball the pickup effect is a no-op.
    PPGameSession *none = PPMakeBreakoutPlaying(43);
    PPParkBall(none, 640.0, 360.0, 0.0, 0.0);
    PP_balls(none)[0].active = NO;
    [none applyPickupType:(int)PPPickupMultiBall];
    XCTAssertEqual([none snapshot].activeBallCount, 0);
    XCTAssertEqual([none snapshot].ballCount, 1);
}

- (void)testBreakoutPickupMissAndSlotCapacity {
    PPGameSession *s = PPMakeBreakoutPlaying(44);
    PPInputState zero = PPInputStateZero();

    // Far from the paddle, the pickup falls off the bottom and expires.
    [s spawnPickupType:(int)PPPickupWide x:100.0 y:30.0];
    PPDrain(s);
    PPStepN(s, zero, 4);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.pickupCount, 1);
    XCTAssertFalse(snap.pickups[0].active);
    XCTAssertFalse(snap.wideActive);
    XCTAssertEqual(PPDrainEvents(s).count, 0u, @"Missed pickups emit no collect event");
    XCTAssertEqual([s activePickupCount], 0);

    // At most PP_MAX_PICKUPS (4) slots are tracked; extra spawns are ignored.
    for (int i = 0; i < 4; i++) {
        [s spawnPickupType:(int)PPPickupWide x:300.0 + 100.0 * i y:150.0];
    }
    XCTAssertEqual([s activePickupCount], 4);
    XCTAssertEqual([s snapshot].pickupCount, 4);
    [s spawnPickupType:(int)PPPickupMultiBall x:750.0 y:150.0];
    XCTAssertEqual([s activePickupCount], 4);
    XCTAssertEqual([s snapshot].pickupCount, 4);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 4u, @"Fifth spawn must not emit");
    for (NSUInteger i = 0; i < ev.count; i++) {
        XCTAssertEqual(PPEventAt(ev, i).type, PPGameEventPickupSpawned);
    }
    // The first free slot (0) was reused for the first new pickup.
    XCTAssertTrue(PP_pickups(s)[0].active);
    XCTAssertEqualWithAccuracy(PP_pickups(s)[0].x, 300.0, 1e-12);
}

@end
