#import "PPGameSessionTestSupport.h"

@interface PPClassicSessionTests : XCTestCase
@end

@implementation PPClassicSessionTests

#pragma mark - Setup and countdown

- (void)testClassicInitialStateAndConfigDefaults {
    PPGameConfig cfg = [PPGameSession configForMode:PPGameModeClassic
                                         difficulty:PPDifficultyHard
                                           opponent:PPOpponentLocal2P
                                               seed:42];
    XCTAssertEqual(cfg.mode, PPGameModeClassic);
    XCTAssertEqual(cfg.difficulty, PPDifficultyHard);
    XCTAssertEqual(cfg.opponent, PPOpponentLocal2P);
    XCTAssertEqual(cfg.seed, 42u);
    XCTAssertEqual(cfg.winScore, PP_CLASSIC_WIN_SCORE);
    XCTAssertEqualWithAccuracy(cfg.blitzDuration, PP_BLITZ_DURATION, 1e-12);

    // Non-Classic modes always play against the AI, even if 2P was requested.
    PPGameConfig br = [PPGameSession configForMode:PPGameModeBreakout difficulty:PPDifficultyEasy opponent:PPOpponentLocal2P seed:1];
    XCTAssertEqual(br.opponent, PPOpponentAI);
    PPGameConfig bz = [PPGameSession configForMode:PPGameModeBlitz difficulty:PPDifficultyNormal opponent:PPOpponentLocal2P seed:1];
    XCTAssertEqual(bz.opponent, PPOpponentAI);

    // A zeroed config falls back to sensible defaults.
    PPGameConfig zero;
    memset(&zero, 0, sizeof(zero));
    zero.mode = PPGameModeClassic;
    PPGameSession *s = [[PPGameSession alloc] initWithConfig:zero];
    XCTAssertEqual(s.config.winScore, PP_CLASSIC_WIN_SCORE);
    XCTAssertEqualWithAccuracy(s.config.blitzDuration, PP_BLITZ_DURATION, 1e-12);
    XCTAssertEqual(s.state, PPGameStateReady);
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.0, 1e-12);

    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.mode, PPGameModeClassic);
    XCTAssertEqual(snap.state, PPGameStateReady);
    XCTAssertEqual(snap.winScore, 7);
    XCTAssertEqual(snap.score[0], 0);
    XCTAssertEqual(snap.score[1], 0);
    XCTAssertEqual(snap.paddleCount, 2);
    XCTAssertEqual(snap.ballCount, 1);
    XCTAssertEqual(snap.activeBallCount, 0);
    XCTAssertEqual(snap.brickCount, 0);
    XCTAssertEqual(snap.targetCount, 0);
    XCTAssertEqual(snap.pickupCount, 0);
    XCTAssertEqual(snap.lives, 0);
    XCTAssertEqual(snap.combo, 1);
    XCTAssertEqual(snap.maxCombo, 1);
    XCTAssertEqual(snap.rally, 0);
    XCTAssertEqualWithAccuracy(snap.readyTimer, PP_READY_DURATION, 1e-12);
    XCTAssertFalse(snap.attached);
    XCTAssertEqualWithAccuracy(snap.paddles[0].x, PP_PONG_PADDLE_X_LEFT, 1e-12);
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, 360.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.paddles[0].w, PP_PONG_PADDLE_W, 1e-12);
    XCTAssertEqualWithAccuracy(snap.paddles[0].h, PP_PONG_PADDLE_H, 1e-12);
    XCTAssertEqualWithAccuracy(snap.paddles[1].x, PP_PONG_PADDLE_X_RIGHT, 1e-12);
    XCTAssertEqualWithAccuracy(snap.balls[0].x, 640.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.balls[0].y, 360.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.balls[0].radius, PP_BALL_RADIUS, 1e-12);
    XCTAssertFalse(snap.balls[0].active);

    // Custom win score is preserved.
    PPGameConfig custom = cfg;
    custom.winScore = 3;
    PPGameSession *s3 = [[PPGameSession alloc] initWithConfig:custom];
    XCTAssertEqual(s3.snapshot.winScore, 3);
    XCTAssertEqual(s3.config.opponent, PPOpponentLocal2P);
}

- (void)testClassicReadyCountdownTicksPauseResumeAndLaunch {
    PPGameSession *s = PPMakeSession(PPGameModeClassic, PPDifficultyNormal, PPOpponentAI, 7);
    PPInputState zero = PPInputStateZero();

    // First step emits tick 3.
    PPStepN(s, zero, 1);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    PPGameEvent e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventCountdownTick);
    XCTAssertEqual(e.intValue, 3);

    // Half a second in: tick 2 has fired, ball is still waiting.
    PPStepN(s, zero, 59);
    ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventCountdownTick);
    XCTAssertEqual(e.intValue, 2);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateReady);
    XCTAssertEqual(snap.activeBallCount, 0);
    XCTAssertEqualWithAccuracy(snap.readyTimer, 0.7, 1e-9);

    // Pause freezes the countdown and suppresses events/alpha.
    [s pause];
    [s pause]; // idempotent
    XCTAssertEqual(s.state, PPGameStatePaused);
    XCTAssertEqualWithAccuracy(s.interpolationAlpha, 0.0, 1e-12);
    PPStepN(s, zero, 360);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePaused);
    XCTAssertEqualWithAccuracy(snap.readyTimer, 0.7, 1e-9);
    XCTAssertEqual(PPDrainEvents(s).count, 0u);

    [s resume];
    [s resume]; // idempotent
    XCTAssertEqual(s.state, PPGameStateReady);
    XCTAssertEqualWithAccuracy(s.snapshot.readyTimer, 0.7, 1e-9);

    // Advance past the tick-1 boundary but stop short of launch.
    PPStepN(s, zero, 78); // 0.65 s, total 0.7 s after resume -> 0.00833 s left
    ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventCountdownTick);
    XCTAssertEqual(e.intValue, 1);
    XCTAssertEqual(s.state, PPGameStateReady);
    XCTAssertEqualWithAccuracy(s.snapshot.readyTimer, 0.05, 1e-9);

    // Remaining 0.05 s launches the ball.
    PPStepN(s, zero, 12);
    ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventBallLaunched);
    XCTAssertEqual(e.intValue, 0);
    XCTAssertEqualWithAccuracy(e.value, PP_CLASSIC_BALL_SPEED, 1e-9);
    XCTAssertEqualWithAccuracy(e.x, 640.0, 1e-9);
    XCTAssertEqualWithAccuracy(e.y, 360.0, 1e-9);

    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    XCTAssertEqual(snap.activeBallCount, 1);
    XCTAssertFalse(snap.attached);
    XCTAssertEqualWithAccuracy(snap.balls[0].radius, PP_BALL_RADIUS, 1e-12);
    double speed = hypot(snap.balls[0].vx, snap.balls[0].vy);
    XCTAssertEqualWithAccuracy(speed, PP_CLASSIC_BALL_SPEED, 1e-6);
    // Serve angle lies within +/-0.42 rad (and at least 0.12 rad off center).
    double angle = atan2(fabs(snap.balls[0].vy), fabs(snap.balls[0].vx));
    XCTAssertGreaterThanOrEqual(angle, 0.12 - 1e-9);
    XCTAssertLessThanOrEqual(angle, 0.42 + 1e-9);
    XCTAssertGreaterThan(fabs(snap.balls[0].vx), 0.0);
    XCTAssertEqualWithAccuracy(sin(angle) * speed, fabs(snap.balls[0].vy), 1e-9);
    XCTAssertEqualWithAccuracy(snap.readyTimer, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.ballSpeed, PP_CLASSIC_BALL_SPEED, 1e-6);
}

- (void)testPausePreservesTransitionAndSkipsFreshCountdown {
    PPGameSession *s = PPMakeClassicPlaying(PPDifficultyNormal, PPOpponentAI, 101);
    PPInputState zero = PPInputStateZero();

    // Send the ball out on the left edge; AI scores.
    PPParkBall(s, 21.0, 300.0, -600.0, 0.0);
    PPStepN(s, zero, 3);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    PPGameEvent e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventScore);
    XCTAssertEqual(e.intValue, 1);
    XCTAssertEqualWithAccuracy(e.value, 1.0, 1e-12);

    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateTransition);
    XCTAssertEqual(snap.score[0], 0);
    XCTAssertEqual(snap.score[1], 1);
    XCTAssertEqual(snap.activeBallCount, 0);
    // The miss step enters the transition; steps 2 and 3 tick it down twice.
    XCTAssertEqualWithAccuracy(snap.transitionTimer, PP_TRANSITION_DURATION - 2.0 / 120.0, 1e-9);

    // Pause mid-transition.
    [s pause];
    XCTAssertEqual(s.state, PPGameStatePaused);
    PPStepN(s, zero, 240);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePaused);
    XCTAssertEqualWithAccuracy(snap.transitionTimer, PP_TRANSITION_DURATION - 2.0 / 120.0, 1e-9);
    XCTAssertEqual(snap.score[1], 1);
    XCTAssertEqual(PPDrainEvents(s).count, 0u);

    [s resume];
    XCTAssertEqual(s.state, PPGameStateTransition);
    // 70 more steps finish the 0.55 s transition and take a few Ready steps,
    // which starts the fresh countdown at tick 3.
    PPStepN(s, zero, 70);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateReady);
    XCTAssertEqual(snap.activeBallCount, 0);
    XCTAssertEqual(snap.score[1], 1);
    XCTAssertGreaterThan(snap.readyTimer, 1.0);
    XCTAssertLessThanOrEqual(snap.readyTimer, PP_READY_DURATION);
    XCTAssertEqual(snap.balls[0].active, NO);
    XCTAssertEqualWithAccuracy(snap.balls[0].x, 640.0, 1e-12);
    XCTAssertEqualWithAccuracy(snap.balls[0].y, 360.0, 1e-12);
    ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventCountdownTick);
    XCTAssertEqual(e.intValue, 3);

    // Serve direction after conceding on the left points left.
    PPStepN(s, zero, 150);
    snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    XCTAssertLessThan(snap.balls[0].vx, 0.0);
    XCTAssertEqual(snap.score[1], 1);
}

#pragma mark - Input

- (void)testClassicTwoPlayerKeyboardAndPointerControls {
    PPInputState in = PPInputStateZero();
    PPGameSession *s = PPMakeClassicPlaying(PPDifficultyNormal, PPOpponentLocal2P, 55);

    // W/S moves P1 up, arrows move P2 down.
    in.targetDriven = NO; in.target2Driven = NO;
    in.axisDirection = 1.0; in.axisDirection2 = -1.0;
    PPStepN(s, in, 120); // 1 s
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, PP_PONG_PADDLE_MAX_Y, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[1].y, PP_PONG_PADDLE_MIN_Y, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, 619.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[1].y, 101.0, 1e-9);

    // Out-of-range directions clamp to full speed in the opposite direction.
    in.axisDirection = -5.0; in.axisDirection2 = 0.25;
    PPStepN(s, in, 30); // 0.25 s -> 300 px
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, 319.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[1].y, 176.0, 1e-9); // 101 + 75

    // Non-finite axis direction counts as zero, while the other paddle responds.
    in.axisDirection = NAN; in.axisDirection2 = 0.0;
    PPStepN(s, in, 12);
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, 319.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[1].y, 176.0, 1e-9);

    // Pointer targets map 0 -> bottom, 1 -> top.
    in.axisDirection = 0.0; in.axisDirection2 = 0.0;
    in.targetDriven = YES; in.target01 = 1.0;
    in.target2Driven = YES; in.target2_01 = 0.0;
    PPStepN(s, in, 24); // 0.2 s at 2600 px/s = 520 px > 259 px
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, 619.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[1].y, 101.0, 1e-9);

    // Target 0.5 centers both; out-of-range targets clamp; NaN falls back to 0.5.
    in.target01 = 0.5; in.target2_01 = 0.5;
    PPStepN(s, in, 30);
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, 360.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[1].y, 360.0, 1e-9);

    in.target01 = NAN; in.target2_01 = 9.0;
    PPStepN(s, in, 30);
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, 360.0, 1e-9); // NaN -> 0.5
    XCTAssertEqualWithAccuracy(snap.paddles[1].y, 619.0, 1e-9); // 9 -> 1.0

    in.target01 = -3.0; in.target2_01 = 0.0;
    PPStepN(s, in, 30);
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, 101.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[1].y, 101.0, 1e-9);

    // targetDriven=NO ignores target01 and uses only the axis direction.
    in.targetDriven = NO; in.target2Driven = NO;
    in.target01 = 1.0; in.target2_01 = 1.0;
    in.axisDirection = 1.0; in.axisDirection2 = 0.0;
    PPStepN(s, in, 60); // 0.5 s -> +600 from 101, clamped at 619
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, 619.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[1].y, 101.0, 1e-9);
    XCTAssertEqual(snap.score[0], 0);
    XCTAssertEqual(snap.score[1], 0);
}

- (void)testClassicAIModeIgnoresSecondPlayerInputAndAIRespondsToBall {
    // In 1P mode the input's second axis must not move the AI paddle.
    PPGameSession *s = PPMakeClassicPlaying(PPDifficultyHard, PPOpponentAI, 77);
    PPInputState in = PPInputStateZero();
    in.axisDirection = 0.0;
    in.axisDirection2 = -1.0;
    PPStepN(s, in, 60);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.paddles[0].y, 360.0, 1e-9);
    XCTAssertEqualWithAccuracy(snap.paddles[1].y, 360.0, 1e-9);
    XCTAssertEqual(snap.rally, 0);

    // Ball approaching the AI paddle pulls it upward from center.
    PPParkBall(s, 900.0, 520.0, 560.0, 0.0);
    PPStepN(s, PPInputStateZero(), 30); // 0.25 s
    snap = [s snapshot];
    XCTAssertGreaterThan(snap.aiTargetY, 450.0);
    XCTAssertGreaterThan(snap.paddles[1].y, 400.0);
    XCTAssertLessThanOrEqual(snap.paddles[1].y, PP_PONG_PADDLE_MAX_Y);
    XCTAssertEqual(snap.activeBallCount, 1);
    XCTAssertEqual(snap.score[0], 0);
    XCTAssertEqual(snap.score[1], 0);
}

- (void)testAIDifficultyTuningValues {
    PPGameSession *easy = PPMakeSession(PPGameModeClassic, PPDifficultyEasy, PPOpponentAI, 1);
    PPGameSession *normal = PPMakeSession(PPGameModeClassic, PPDifficultyNormal, PPOpponentAI, 1);
    PPGameSession *hard = PPMakeSession(PPGameModeClassic, PPDifficultyHard, PPOpponentAI, 1);
    XCTAssertEqualWithAccuracy([easy aiReactionTime], 0.30, 1e-12);
    XCTAssertEqualWithAccuracy([normal aiReactionTime], 0.20, 1e-12);
    XCTAssertEqualWithAccuracy([hard aiReactionTime], 0.12, 1e-12);
    XCTAssertEqualWithAccuracy([easy aiMaxSpeed], 540.0, 1e-12);
    XCTAssertEqualWithAccuracy([normal aiMaxSpeed], 760.0, 1e-12);
    XCTAssertEqualWithAccuracy([hard aiMaxSpeed], 980.0, 1e-12);
    XCTAssertEqualWithAccuracy([easy aiErrorDistance], 72.0, 1e-12);
    XCTAssertEqualWithAccuracy([normal aiErrorDistance], 40.0, 1e-12);
    XCTAssertEqualWithAccuracy([hard aiErrorDistance], 18.0, 1e-12);

    // Blitz AI is slightly slower and less accurate.
    PPGameSession *bzEasy = PPMakeSession(PPGameModeBlitz, PPDifficultyEasy, PPOpponentAI, 1);
    PPGameSession *bzNormal = PPMakeSession(PPGameModeBlitz, PPDifficultyNormal, PPOpponentAI, 1);
    PPGameSession *bzHard = PPMakeSession(PPGameModeBlitz, PPDifficultyHard, PPOpponentAI, 1);
    XCTAssertEqualWithAccuracy([bzEasy aiMaxSpeed], 540.0 * 0.92, 1e-9);
    XCTAssertEqualWithAccuracy([bzNormal aiMaxSpeed], 760.0 * 0.92, 1e-9);
    XCTAssertEqualWithAccuracy([bzHard aiMaxSpeed], 980.0 * 0.92, 1e-9);
    XCTAssertEqualWithAccuracy([bzEasy aiErrorDistance], 84.0, 1e-12);
    XCTAssertEqualWithAccuracy([bzNormal aiErrorDistance], 52.0, 1e-12);
    XCTAssertEqualWithAccuracy([bzHard aiErrorDistance], 30.0, 1e-12);
    XCTAssertEqualWithAccuracy([bzHard aiReactionTime], 0.12, 1e-12);
}

#pragma mark - Collisions and scoring

- (void)testClassicPaddleBounceAngleSpeedupRallyAndSpeedCap {
    PPGameSession *s = PPMakeClassicPlaying(PPDifficultyNormal, PPOpponentAI, 31);
    PPInputState zero = PPInputStateZero();
    PPBall *b = PP_balls(s);

    // Straight hit on the center of the left paddle.
    PPParkBall(s, 121.0, 360.0, -560.0, 0.0);
    PPStepN(s, zero, 6); // 0.05 s
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.rally, 1);
    XCTAssertEqual(snap.bestRally, 1);
    XCTAssertEqualWithAccuracy(snap.ballSpeed, 560.0 * 1.04, 1e-6);
    XCTAssertGreaterThan(snap.balls[0].vx, 0.0);
    XCTAssertEqualWithAccuracy(snap.balls[0].vx, 560.0 * 1.04, 1e-6);
    XCTAssertEqualWithAccuracy(snap.balls[0].vy, 0.0, 1e-9);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    NSInteger hitIdx = PPIndexOfEvent(ev, PPGameEventPaddleHit);
    XCTAssertNotEqual(hitIdx, NSNotFound);
    PPGameEvent hit = PPEventAt(ev, (NSUInteger)hitIdx);
    XCTAssertEqual(hit.intValue, 0);
    XCTAssertEqualWithAccuracy(hit.value, 0.0, 1e-9);

    // Hitting at half paddle offset produces a 30 degree return angle.
    PPParkBall(s, 121.0, 360.0 + 32.5, -560.0, 0.0);
    PPStepN(s, zero, 6);
    snap = [s snapshot];
    XCTAssertEqual(snap.rally, 2);
    XCTAssertEqual(snap.bestRally, 2);
    XCTAssertGreaterThan(snap.balls[0].vy, 0.0);
    XCTAssertEqualWithAccuracy(snap.ballSpeed, 560.0 * 1.04, 1e-6);
    XCTAssertEqualWithAccuracy(atan2(snap.balls[0].vy, snap.balls[0].vx), M_PI / 6.0, 1e-9);

    // Negative offset mirrors the angle downward.
    PPParkBall(s, 121.0, 360.0 - 32.5, -560.0, 0.0);
    PPStepN(s, zero, 6);
    snap = [s snapshot];
    XCTAssertEqual(snap.rally, 3);
    XCTAssertLessThan(snap.balls[0].vy, 0.0);
    XCTAssertEqualWithAccuracy(atan2(snap.balls[0].vy, snap.balls[0].vx), -M_PI / 6.0, 1e-9);

    // Speed-up is capped at the maximum.
    PPParkBall(s, 121.0, 360.0, -1290.0, 0.0);
    PPStepN(s, zero, 2);
    snap = [s snapshot];
    XCTAssertEqual(snap.rally, 4);
    XCTAssertEqualWithAccuracy(snap.ballSpeed, PP_CLASSIC_BALL_SPEED_MAX, 1e-6);
    XCTAssertEqualWithAccuracy(snap.balls[0].vx, PP_CLASSIC_BALL_SPEED_MAX, 1e-6);
    XCTAssertEqualWithAccuracy(snap.balls[0].vy, 0.0, 1e-9);

    // A bounce on the AI paddle sends the ball back toward the player and
    // increases the rally count as well.
    b[0].active = YES;
    PPParkBall(s, 1150.0, 360.0, 560.0, 0.0);
    PP_IVAR(s, double, _aiTimer) = 10.0;
    PP_IVAR(s, double, _aiTarget) = 360.0;
    PPDrain(s);
    PPStepN(s, zero, 6);
    snap = [s snapshot];
    XCTAssertLessThan(snap.balls[0].vx, 0.0);
    XCTAssertEqual(snap.rally, 5);
    XCTAssertEqual(snap.bestRally, 5);
    XCTAssertEqualWithAccuracy(snap.ballSpeed, 560.0 * 1.04, 1e-6);
    ev = PPDrainEvents(s);
    hitIdx = PPIndexOfEvent(ev, PPGameEventPaddleHit);
    XCTAssertNotEqual(hitIdx, NSNotFound);
    XCTAssertEqual(PPEventAt(ev, (NSUInteger)hitIdx).intValue, 1);
}

- (void)testClassicTopAndBottomWallBounce {
    PPGameSession *s = PPMakeClassicPlaying(PPDifficultyNormal, PPOpponentAI, 41);
    PPInputState zero = PPInputStateZero();

    // Top wall at y = 684 - radius = 673.
    PPParkBall(s, 640.0, 665.0, 0.0, 300.0);
    PPStepN(s, zero, 6);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.balls[0].vy, -300.0, 1e-9);
    XCTAssertLessThanOrEqual(snap.balls[0].y, PP_FIELD_TOP - PP_BALL_RADIUS + 1e-9);
    // Wall bounce nudges 0.01 px inside the limit before reflecting.
    XCTAssertEqualWithAccuracy(snap.balls[0].y, (PP_FIELD_TOP - PP_BALL_RADIUS - 0.01) - 300.0 * (0.05 - 8.0 / 300.0), 1e-6);
    XCTAssertEqualWithAccuracy(snap.balls[0].y, 665.99, 1e-6);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    NSInteger idx = PPIndexOfEvent(ev, PPGameEventWallHit);
    XCTAssertNotEqual(idx, NSNotFound);
    XCTAssertEqual(snap.score[0] + snap.score[1], 0);

    // Bottom wall at y = 36 + radius = 47.
    PPParkBall(s, 640.0, 60.0, 0.0, -300.0);
    PPStepN(s, zero, 6);
    snap = [s snapshot];
    XCTAssertEqualWithAccuracy(snap.balls[0].vy, 300.0, 1e-9);
    XCTAssertGreaterThanOrEqual(snap.balls[0].y, PP_FIELD_BOTTOM + PP_BALL_RADIUS - 1e-9);
    ev = PPDrainEvents(s);
    XCTAssertNotEqual(PPIndexOfEvent(ev, PPGameEventWallHit), NSNotFound);
    XCTAssertEqual(snap.score[0] + snap.score[1], 0);
}

- (void)testClassicPointScoringTransitionsAndMatchEnd {
    PPInputState zero = PPInputStateZero();

    // Conceding on the left gives the AI a point and resets the rally.
    PPGameSession *s = PPMakeClassicPlaying(PPDifficultyNormal, PPOpponentAI, 61);
    PP_IVAR(s, int, _rally) = 4;
    PP_IVAR(s, int, _bestRally) = 4;
    PPParkBall(s, 30.0, 300.0, -500.0, 0.0);
    PPStepN(s, zero, 2);
    XCTAssertEqual(s.state, PPGameStatePlaying);
    XCTAssertEqual([s snapshot].score[1], 0);
    PPStepN(s, zero, 1);
    PPGameSnapshot snap = [s snapshot];
    XCTAssertEqual(snap.state, PPGameStateTransition);
    XCTAssertEqual(snap.score[0], 0);
    XCTAssertEqual(snap.score[1], 1);
    XCTAssertEqual(snap.rally, 0);
    XCTAssertEqual(snap.bestRally, 4);
    XCTAssertEqual(snap.activeBallCount, 0);
    NSArray<NSValue *> *ev = PPDrainEvents(s);
    XCTAssertEqual(ev.count, 1u);
    PPGameEvent e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventScore);
    XCTAssertEqual(e.intValue, 1);
    XCTAssertEqualWithAccuracy(e.value, 1.0, 1e-12);
    XCTAssertLessThan(e.x, 20.0);

    // Conceding on the right gives the player a point and flips serve right.
    PPGameSession *p = PPMakeClassicPlaying(PPDifficultyNormal, PPOpponentAI, 62);
    PPParkBall(p, 1258.0, 300.0, 500.0, 0.0);
    PPStepN(p, zero, 1);
    snap = [p snapshot];
    XCTAssertEqual(snap.state, PPGameStateTransition);
    XCTAssertEqual(snap.score[0], 1);
    XCTAssertEqual(snap.score[1], 0);
    ev = PPDrainEvents(p);
    XCTAssertEqual(ev.count, 1u);
    e = PPEventAt(ev, 0);
    XCTAssertEqual(e.type, PPGameEventScore);
    XCTAssertEqual(e.intValue, 0);
    XCTAssertEqualWithAccuracy(e.value, 1.0, 1e-12);
    XCTAssertGreaterThan(e.x, PP_SIDE_MISS_RIGHT);
    PPStepN(p, zero, 80);  // finish transition and enter Ready
    PPStepN(p, zero, 150); // full countdown, then launch
    snap = [p snapshot];
    XCTAssertEqual(snap.state, PPGameStatePlaying);
    XCTAssertGreaterThan(snap.balls[0].vx, 0.0, @"After the player scores, serve heads right");

    // AI reaches winScore first -> MatchLost; GameOver is terminal.
    PPGameConfig cfg = [PPGameSession configForMode:PPGameModeClassic
                                          difficulty:PPDifficultyEasy
                                            opponent:PPOpponentAI
                                                seed:63];
    cfg.winScore = 3;
    PPGameSession *m = [[PPGameSession alloc] initWithConfig:cfg];
    [m launchNow];
    PPParkBall(m, 30.0, 300.0, -500.0, 0.0);
    PP_scores(m)[0] = 1;
    PP_scores(m)[1] = 2;
    PPDrain(m);
    PPStepN(m, zero, 3);
    snap = [m snapshot];
    XCTAssertEqual(snap.state, PPGameStateGameOver);
    XCTAssertEqual(snap.score[0], 1);
    XCTAssertEqual(snap.score[1], 3);
    XCTAssertEqual(snap.activeBallCount, 0);
    XCTAssertEqualWithAccuracy(m.interpolationAlpha, 0.0, 1e-12);
    ev = PPDrainEvents(m);
    XCTAssertEqual(ev.count, 2u);
    XCTAssertEqual(PPEventAt(ev, 0).type, PPGameEventScore);
    XCTAssertEqual(PPEventAt(ev, 0).intValue, 1);
    XCTAssertEqualWithAccuracy(PPEventAt(ev, 0).value, 3.0, 1e-12);
    XCTAssertEqual(PPEventAt(ev, 1).type, PPGameEventMatchLost);
    XCTAssertEqual(PPEventAt(ev, 1).intValue, 1);
    XCTAssertEqualWithAccuracy(PPEventAt(ev, 1).value, 3.0, 1e-12);
    XCTAssertEqualWithAccuracy(PPEventAt(ev, 1).x, 640.0, 1e-12);
    XCTAssertEqualWithAccuracy(PPEventAt(ev, 1).y, 360.0, 1e-12);

    PPStepN(m, zero, 120);
    [m pause];
    [m resume];
    XCTAssertEqual(m.state, PPGameStateGameOver);
    XCTAssertEqual([m snapshot].score[1], 3);
    XCTAssertEqual(PPDrainEvents(m).count, 0u);

    // Restart clears scores, timers and pending events.
    [m restartWithSeed:99];
    XCTAssertEqual(m.state, PPGameStateReady);
    snap = [m snapshot];
    XCTAssertEqual(snap.score[0], 0);
    XCTAssertEqual(snap.score[1], 0);
    XCTAssertEqual(snap.rally, 0);
    XCTAssertEqual(snap.bestRally, 0);
    XCTAssertEqualWithAccuracy(snap.readyTimer, PP_READY_DURATION, 1e-12);
    XCTAssertEqual(m.config.seed, 99u);
    XCTAssertEqual([m pendingEventCount], 0u);

    // Player reaches winScore first -> MatchWon.
    PPGameSession *w = [[PPGameSession alloc] initWithConfig:cfg];
    [w launchNow];
    PPParkBall(w, 1258.0, 300.0, 500.0, 0.0);
    PP_scores(w)[0] = 2;
    PP_scores(w)[1] = 1;
    PPDrain(w);
    PPStepN(w, zero, 1);
    snap = [w snapshot];
    XCTAssertEqual(snap.state, PPGameStateGameOver);
    XCTAssertEqual(snap.score[0], 3);
    XCTAssertEqual(snap.score[1], 1);
    ev = PPDrainEvents(w);
    XCTAssertEqual(ev.count, 2u);
    XCTAssertEqual(PPEventAt(ev, 0).type, PPGameEventScore);
    XCTAssertEqual(PPEventAt(ev, 0).intValue, 0);
    XCTAssertEqualWithAccuracy(PPEventAt(ev, 0).value, 3.0, 1e-12);
    XCTAssertEqual(PPEventAt(ev, 1).type, PPGameEventMatchWon);
    XCTAssertEqual(PPEventAt(ev, 1).intValue, 0);
    XCTAssertEqualWithAccuracy(PPEventAt(ev, 1).value, 3.0, 1e-12);
}

@end

