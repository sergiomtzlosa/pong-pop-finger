#import "PPAppTestSupport.h"
#import "PPGameViewController.h"
#import "PPGameView.h"
#import "PPGameChrome.h"
#import "PPGameSession.h"
#import "PPInputManager.h"
#import "PPCameraHandTracker.h"
#import "PPControls.h"
#import "PPTheme.h"
#import "PPViewport.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <objc/runtime.h>

#pragma mark - Test hooks

@interface PPGameViewController (PPGameTestHooks)
- (void)handleKeyEvent:(NSEvent *)event;
- (void)gameView:(PPGameView *)view didTickWithDelta:(double)delta timestamp:(double)timestamp;
- (void)gameView:(PPGameView *)view keyDown:(NSEvent *)event;
- (void)gameView:(PPGameView *)view keyUp:(NSEvent *)event;
- (void)gameView:(PPGameView *)view mouseMovedToWorldPoint:(CGPoint)worldPoint;
- (void)gameViewMouseDown:(PPGameView *)view;
- (void)gameViewMouseExited:(PPGameView *)view;
- (void)attemptResume;
- (void)pauseGameWithMessage:(nullable NSString *)message handLost:(BOOL)handLost;
- (void)requestExitToMenu;
- (void)requestChangeMode;
- (void)requestOpenSettings;
- (void)handleWindowInactive;
- (void)drainEvents;
- (void)handleEvent:(PPGameEvent)e;
- (void)commitRecordsAndShowGameOver;
- (void)syncOverlays;
- (void)refreshHUD;
- (void)refreshHUDForce:(BOOL)force;
- (void)refreshCameraPill;
- (void)showCameraNoticeWithMessage:(NSString *)message;
- (void)hideNotice;
- (void)applyAudioState;
- (void)configureStaticHUD;
- (void)refreshMuteButtonForce:(BOOL)force;
- (PPControlSource)effectiveControlSource;
- (void)installWindowObservers;
- (void)removeWindowObservers;
- (void)announce:(NSString *)text;
- (void)storeDidChange:(NSNotification *)note;
- (void)inputManagerDidUpdateState:(PPInputManager *)manager;
- (void)inputManagerDidDetectHandLoss:(PPInputManager *)manager;
- (void)inputManagerDidReacquireHand:(PPInputManager *)manager;
- (void)inputManager:(PPInputManager *)manager
    didUpdateCameraPreviewLayer:(nullable AVCaptureVideoPreviewLayer *)previewLayer;
- (void)inputManager:(PPInputManager *)manager didReceiveHandSample:(PPHandSample)sample;
- (void)inputManager:(PPInputManager *)manager didFallbackWithMessage:(NSString *)message;
@end

@interface PPInputManager (PPGameTestHooks)
- (void)cameraTracker:(PPCameraHandTracker *)tracker
      didUpdateStatus:(PPCameraTrackerStatus)status
              message:(nullable NSString *)message;
- (void)cameraTracker:(PPCameraHandTracker *)tracker didProduceSample:(PPHandSample)sample;
- (void)cameraTracker:(PPCameraHandTracker *)tracker
    didUpdatePreviewLayer:(nullable AVCaptureVideoPreviewLayer *)previewLayer;
@end

#pragma mark - Camera start failure stub

@interface PPCameraHandTracker (PPGameStartFailureStub)
- (void)pptest_startReportingNoCamera;
@end

@implementation PPCameraHandTracker (PPGameStartFailureStub)
- (void)pptest_startReportingNoCamera {
    // Mirrors the synchronous NoCamera status a real tracker reports when
    // resolution fails inside -start, without touching real capture.
    id<PPCameraHandTrackerDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(cameraTracker:didUpdateStatus:message:)]) {
        [delegate cameraTracker:self
                didUpdateStatus:PPCameraTrackerStatusNoCamera
                        message:@"No camera found. Connect a camera or use Keyboard / Mouse controls."];
    }
}
@end

#pragma mark - Recording helpers

@interface PPGameRecordingAudioEngine : PPAudioEngine
@property (nonatomic, strong) NSMutableArray<NSNumber *> *sfxKinds;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *sfxParams;
- (void)resetRecordedSFX;
@end

@implementation PPGameRecordingAudioEngine

- (void)playSFX:(PPAudioSfxKind)kind param:(float)param {
    if (!self.sfxKinds) {
        self.sfxKinds = [NSMutableArray array];
        self.sfxParams = [NSMutableArray array];
    }
    [self.sfxKinds addObject:@(kind)];
    [self.sfxParams addObject:@(param)];
    [super playSFX:kind param:param];
}

- (void)resetRecordedSFX {
    [self.sfxKinds removeAllObjects];
    [self.sfxParams removeAllObjects];
}

@end

@interface PPGameRecordingViewController : PPGameViewController
@property (nonatomic, strong) NSMutableArray<NSString *> *announcements;
- (void)resetAnnouncements;
@end

@implementation PPGameRecordingViewController

- (void)announce:(NSString *)text {
    if (!self.announcements) self.announcements = [NSMutableArray array];
    if (text) [self.announcements addObject:[text copy]];
    [super announce:text];
}

- (void)resetAnnouncements {
    [self.announcements removeAllObjects];
}

@end

#pragma mark - Tests

@interface PPGameViewControllerTests : PPAppTestCase
@end

@implementation PPGameViewControllerTests

#pragma mark - Helpers

- (PPGameRecordingViewController *)makeGameMode:(PPGameMode)mode
                                      difficulty:(PPDifficulty)difficulty
                                        opponent:(PPOpponent)opponent
                                           audio:(PPAudioEngine *)audio {
    PPGameRecordingViewController *game =
        [[PPGameRecordingViewController alloc] initWithStore:self.store
                                                       audio:(audio ?: self.audio)
                                                        mode:mode
                                                  difficulty:difficulty
                                                    opponent:opponent];
    [self makeTestWindowWithController:game size:NSMakeSize(1280.0, 820.0)];
    PPGameView *view = PP_APP_OBJ(game, PPGameView *, _gameView);
    [view stopDisplayLink];
    [self addCleanupBlock:^{ [game shutdown]; }];
    return game;
}

- (PPGameSession *)sessionOfGame:(PPGameViewController *)game {
    return PP_APP_OBJ(game, PPGameSession *, _session);
}

- (PPInputManager *)inputOfGame:(PPGameViewController *)game {
    return PP_APP_OBJ(game, PPInputManager *, _input);
}

- (PPGameView *)viewOfGame:(PPGameViewController *)game {
    return PP_APP_OBJ(game, PPGameView *, _gameView);
}

- (PPGameSnapshot *)snapOfGame:(PPGameViewController *)game {
    return (PPGameSnapshot *)PPAppIvarPtr(game, "_snap");
}

- (PPGameSnapshot *)sessionSnap:(PPGameSession *)session {
    return (PPGameSnapshot *)PPAppIvarPtr(session, "_snap");
}

- (int *)scoresOfSession:(PPGameSession *)session {
    return (int *)PPAppIvarPtr(session, "_score");
}

- (PPBall *)ballsOfSession:(PPGameSession *)session {
    return (PPBall *)PPAppIvarPtr(session, "_balls");
}

- (void)setSession:(PPGameSession *)session state:(PPGameState)state {
    *(PPGameState *)PPAppIvarPtr(session, "_state") = state;
}

- (void)tickGame:(PPGameViewController *)game dt:(double)dt {
    PPGameView *view = [self viewOfGame:game];
    [game gameView:view didTickWithDelta:dt timestamp:0.0];
}

- (void)pressKey:(unsigned short)code
         game:(PPGameViewController *)game
      modifiers:(NSEventModifierFlags)modifiers {
    NSEvent *event = [self keyDownEventWithKeyCode:code characters:@"" modifiers:modifiers];
    [game handleKeyEvent:event];
}

- (void)pressRepeatKey:(unsigned short)code
                  game:(PPGameViewController *)game
             modifiers:(NSEventModifierFlags)modifiers {
    NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                      location:NSZeroPoint
                                 modifierFlags:modifiers
                                     timestamp:0.0
                                  windowNumber:game.view.window.windowNumber
                                       context:nil
                                    characters:@""
                   charactersIgnoringModifiers:@""
                                     isARepeat:YES
                                       keyCode:code];
    [game handleKeyEvent:event];
}

- (void)sendEvent:(PPGameEventType)type
          intValue:(int)intValue
             value:(double)value
            toGame:(PPGameViewController *)game {
    PPGameEvent event;
    memset(&event, 0, sizeof(event));
    event.type = type;
    event.intValue = intValue;
    event.value = value;
    [game handleEvent:event];
}

- (void)assertLastSFXKind:(PPAudioSfxKind)kind
                    param:(float)param
                    audio:(PPGameRecordingAudioEngine *)audio
                    count:(NSUInteger)count
                    line:(unsigned int)line {
    XCTAssertEqual(audio.sfxKinds.count, count, @"line %u", line);
    XCTAssertEqualObjects(audio.sfxKinds.lastObject, @(kind), @"line %u", line);
    XCTAssertEqualWithAccuracy(audio.sfxParams.lastObject.floatValue, param, 1e-4, @"line %u", line);
}

#define PP_ASSERT_LAST_SFX(rec, kind, val, n) \
    [self assertLastSFXKind:(kind) param:(val) audio:(rec) count:(n) line:__LINE__]

- (void)startPlayingForSession:(PPGameSession *)session {
    [session launchNow];
}

#pragma mark - Initial HUD

- (void)testInitialHUDAndChromeForClassicAI {
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];

    XCTAssertEqual(game.store, self.store);
    XCTAssertEqual(game.audio, self.audio);
    XCTAssertEqual(game.mode, PPGameModeClassic);
    XCTAssertEqual(game.difficulty, PPDifficultyNormal);
    XCTAssertEqual(game.opponent, PPOpponentAI);

    PPGameSession *session = [self sessionOfGame:game];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertEqual(session.config.mode, PPGameModeClassic);
    XCTAssertEqual(session.config.winScore, 7);

    NSTextField *modeLabel = PP_APP_OBJ(game, NSTextField *, _modeLabel);
    NSTextField *modeSubLabel = PP_APP_OBJ(game, NSTextField *, _modeSubLabel);
    NSTextField *primary = PP_APP_OBJ(game, NSTextField *, _primaryLabel);
    NSTextField *secondary = PP_APP_OBJ(game, NSTextField *, _secondaryLabel);
    XCTAssertEqualObjects(modeLabel.stringValue, @"Classic Pong");
    XCTAssertEqualObjects(modeSubLabel.stringValue, @"VS AI  ·  NORMAL");
    XCTAssertEqualObjects(primary.stringValue, @"0  –  0");
    XCTAssertEqualObjects(secondary.stringValue, @"FIRST TO 7  ·  RALLY 0  ·  BEST 0");
    XCTAssertTrue([primary.textColor isEqual:[PPTheme textPrimary]]);
    XCTAssertTrue([secondary.textColor isEqual:[PPTheme textMuted]]);

    PPGameView *view = [self viewOfGame:game];
    XCTAssertEqualObjects(view.accessibilityLabel, @"0  –  0. FIRST TO 7  ·  RALLY 0  ·  BEST 0");
    XCTAssertEqual(view.accessibilityRole, NSAccessibilityGroupRole);
    XCTAssertFalse(view.pointerTrackingActive);

    PPButton *back = PP_APP_OBJ(game, PPButton *, _backButton);
    PPButton *pause = PP_APP_OBJ(game, PPButton *, _pauseButton);
    PPButton *mute = PP_APP_OBJ(game, PPButton *, _muteButton);
    XCTAssertEqualObjects(back.title, @"Menu");
    XCTAssertEqual(back.icon, PPIconBack);
    XCTAssertTrue(back.hasIcon);
    XCTAssertTrue(back.compact);
    XCTAssertEqual(back.style, PPButtonStyleGhost);
    XCTAssertEqualObjects([back accessibilityLabel], @"Back to Menu");
    XCTAssertEqualObjects(pause.title, @"Pause");
    XCTAssertEqual(pause.icon, PPIconPause);
    XCTAssertEqual(pause.style, PPButtonStyleSecondary);
    XCTAssertTrue(pause.compact);
    XCTAssertEqualObjects([mute accessibilityLabel], @"Mute sound");
    XCTAssertEqualObjects([mute accessibilityHelp], @"Toggle all game audio (M)");
    XCTAssertEqual(mute.icon, PPIconSpeakerOn);

    PPStatusPillView *pill = PP_APP_OBJ(game, PPStatusPillView *, _cameraPill);
    XCTAssertNotNil(pill);
    XCTAssertTrue(pill.hidden);
    XCTAssertTrue(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay).hidden);
    XCTAssertTrue(PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay).hidden);
    XCTAssertTrue(PP_APP_OBJ(game, NSView *, _notice).hidden);

    // HUD is 56 pt tall and the arena fills everything below it.
    NSView *hudBar = PP_APP_OBJ(game, PPHudBarView *, _hudBar);
    XCTAssertNotNil(hudBar);
    XCTAssertEqualWithAccuracy(NSWidth(game.view.bounds), 1280.0, 0.5);
    XCTAssertEqualWithAccuracy(NSHeight(game.view.bounds), 820.0, 0.5);
    XCTAssertEqualWithAccuracy(NSHeight(hudBar.frame), 56.0, 0.5);
    XCTAssertEqualWithAccuracy(NSMinX(view.frame), 0.0, 0.5);
    XCTAssertEqualWithAccuracy(NSMinY(view.frame), 0.0, 0.5);
    XCTAssertEqualWithAccuracy(NSWidth(view.frame), 1280.0, 0.5);
    XCTAssertEqualWithAccuracy(NSHeight(view.frame), 764.0, 0.5);

    XCTAssertEqual(self.audio.scene, PPAudioSceneClassic);
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityLow);
    XCTAssertFalse(self.audio.paused);
}

- (void)testInitialHUDVariantsFor2PBreakoutAndBlitz {
    // Classic local 2P.
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyHard opponent:PPOpponentLocal2P audio:self.audio];
    XCTAssertEqual(game.opponent, PPOpponentLocal2P);
    NSTextField *modeSubLabel = PP_APP_OBJ(game, NSTextField *, _modeSubLabel);
    NSTextField *primary = PP_APP_OBJ(game, NSTextField *, _primaryLabel);
    NSTextField *secondary = PP_APP_OBJ(game, NSTextField *, _secondaryLabel);
    XCTAssertEqualObjects(modeSubLabel.stringValue, @"LOCAL 2P  ·  KEYBOARD");
    XCTAssertEqualObjects(primary.stringValue, @"P1 0  ·  0 P2");
    XCTAssertEqualObjects(secondary.stringValue, @"FIRST TO 7  ·  RALLY 0  ·  BEST 0");
    XCTAssertTrue([primary.textColor isEqual:[PPTheme textPrimary]]);
    XCTAssertTrue([self inputOfGame:game].isLocal2P);
    XCTAssertEqual([self inputOfGame:game].activeSource, PPControlSourceKeyboard);
    [game shutdown];

    // Breakout forces the AI opponent and uses comma-formatted score/timer HUD.
    game = [self makeGameMode:PPGameModeBreakout difficulty:PPDifficultyHard opponent:PPOpponentLocal2P audio:self.audio];
    XCTAssertEqual(game.opponent, PPOpponentAI);
    modeSubLabel = PP_APP_OBJ(game, NSTextField *, _modeSubLabel);
    primary = PP_APP_OBJ(game, NSTextField *, _primaryLabel);
    secondary = PP_APP_OBJ(game, NSTextField *, _secondaryLabel);
    XCTAssertEqualObjects(PP_APP_OBJ(game, NSTextField *, _modeLabel).stringValue, @"Brick Breaker");
    XCTAssertEqualObjects(modeSubLabel.stringValue, @"SOLO  ·  LEVEL 1");
    XCTAssertEqualObjects(primary.stringValue, @"0");
    XCTAssertEqualObjects(secondary.stringValue, @"LEVEL 1/3  ·  3 LIVES  ·  COMBO ×1");
    XCTAssertTrue([primary.textColor isEqual:[PPTheme textPrimary]]);
    XCTAssertTrue([secondary.textColor isEqual:[PPTheme textMuted]]);
    XCTAssertTrue([self inputOfGame:game].usesHorizontalAxis);
    XCTAssertEqual(self.audio.scene, PPAudioSceneBreakout);
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityLow);
    XCTAssertTrue([self snapOfGame:game]->balls[0].active);
    XCTAssertEqual([self snapOfGame:game]->lives, 3);
    XCTAssertEqual([self snapOfGame:game]->level, 1);
    [game shutdown];

    // Blitz Easy.
    game = [self makeGameMode:PPGameModeBlitz difficulty:PPDifficultyEasy opponent:PPOpponentLocal2P audio:self.audio];
    XCTAssertEqual(game.opponent, PPOpponentAI);
    XCTAssertEqualObjects(PP_APP_OBJ(game, NSTextField *, _modeLabel).stringValue, @"Blitz");
    XCTAssertEqualObjects(PP_APP_OBJ(game, NSTextField *, _modeSubLabel).stringValue, @"VS AI  ·  EASY");
    XCTAssertEqualObjects(PP_APP_OBJ(game, NSTextField *, _primaryLabel).stringValue, @"1:00.0");
    XCTAssertEqualObjects(PP_APP_OBJ(game, NSTextField *, _secondaryLabel).stringValue,
                          @"SCORE 0  ·  COMBO ×1  ·  BEST 0");
    XCTAssertTrue([PP_APP_OBJ(game, NSTextField *, _primaryLabel).textColor isEqual:[PPTheme textPrimary]]);
    XCTAssertEqual(self.audio.scene, PPAudioSceneBlitz);
    XCTAssertFalse([self inputOfGame:game].usesHorizontalAxis);
    [game shutdown];
}

- (void)testHUDRefreshColorsScoresWideAndTimers {
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameSnapshot *snap = [self snapOfGame:game];
    NSTextField *modeSubLabel = PP_APP_OBJ(game, NSTextField *, _modeSubLabel);
    NSTextField *primary = PP_APP_OBJ(game, NSTextField *, _primaryLabel);
    NSTextField *secondary = PP_APP_OBJ(game, NSTextField *, _secondaryLabel);

    snap->score[0] = 3;
    snap->score[1] = 2;
    snap->rally = 8;
    snap->bestRally = 12;
    snap->winScore = 0; // Falls back to 7.
    [game refreshHUDForce:YES];
    XCTAssertEqualObjects(primary.stringValue, @"3  –  2");
    XCTAssertTrue([primary.textColor isEqual:[PPTheme cyan]]);
    XCTAssertEqualObjects(secondary.stringValue, @"FIRST TO 7  ·  RALLY 8  ·  BEST 12");

    snap->score[0] = 2;
    snap->score[1] = 3;
    [game refreshHUDForce:NO];
    XCTAssertEqualObjects(primary.stringValue, @"2  –  3");
    XCTAssertTrue([primary.textColor isEqual:[PPTheme magenta]]);

    snap->score[0] = 2;
    snap->score[1] = 2;
    [game refreshHUDForce:NO];
    XCTAssertTrue([primary.textColor isEqual:[PPTheme textPrimary]]);
    [game shutdown];

    // Classic 2P HUD keeps a neutral primary color.
    game = [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentLocal2P audio:self.audio];
    snap = [self snapOfGame:game];
    snap->score[0] = 5;
    snap->score[1] = 7;
    [game refreshHUDForce:YES];
    primary = PP_APP_OBJ(game, NSTextField *, _primaryLabel);
    XCTAssertEqualObjects(primary.stringValue, @"P1 5  ·  7 P2");
    XCTAssertTrue([primary.textColor isEqual:[PPTheme textPrimary]]);
    XCTAssertEqualObjects(PP_APP_OBJ(game, NSTextField *, _secondaryLabel).stringValue,
                          @"FIRST TO 7  ·  RALLY 0  ·  BEST 0");
    [game shutdown];

    // Breakout: comma score, combo color tag, level/lives/combo/wide suffix.
    game = [self makeGameMode:PPGameModeBreakout difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    snap = [self snapOfGame:game];
    modeSubLabel = PP_APP_OBJ(game, NSTextField *, _modeSubLabel);
    primary = PP_APP_OBJ(game, NSTextField *, _primaryLabel);
    secondary = PP_APP_OBJ(game, NSTextField *, _secondaryLabel);
    snap->score[0] = 1234;
    snap->level = 2;
    snap->lives = 2;
    snap->combo = 4;
    snap->wideActive = YES;
    snap->wideTimer = 2.2;
    [game refreshHUDForce:NO];
    XCTAssertEqualObjects(primary.stringValue, @"1,234");
    XCTAssertTrue([primary.textColor isEqual:[PPTheme amber]]);
    XCTAssertEqualObjects(secondary.stringValue, @"LEVEL 2/3  ·  2 LIVES  ·  COMBO ×4  ·  WIDE 3s");
    XCTAssertEqualObjects(modeSubLabel.stringValue, @"SOLO  ·  LEVEL 2");

    snap->combo = 1;
    snap->lives = 0;
    snap->level = 9; // Clamped to the three authored levels.
    snap->wideActive = YES;
    snap->wideTimer = 0.0; // Expired wide timer hides the suffix.
    snap->score[0] = 999999;
    [game refreshHUDForce:NO];
    XCTAssertEqualObjects(primary.stringValue, @"999,999");
    XCTAssertTrue([primary.textColor isEqual:[PPTheme textPrimary]]);
    XCTAssertEqualObjects(secondary.stringValue, @"LEVEL 3/3  ·  0 LIVES  ·  COMBO ×1");
    XCTAssertEqualObjects(modeSubLabel.stringValue, @"SOLO  ·  LEVEL 3");
    [game shutdown];

    // Blitz: tenths timer colors and combo-colored secondary line.
    game = [self makeGameMode:PPGameModeBlitz difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    snap = [self snapOfGame:game];
    primary = PP_APP_OBJ(game, NSTextField *, _primaryLabel);
    secondary = PP_APP_OBJ(game, NSTextField *, _secondaryLabel);
    snap->timer = 9.2;
    snap->score[0] = 12345;
    snap->combo = 5;
    snap->bestRally = 777;
    [game refreshHUDForce:YES];
    XCTAssertEqualObjects(primary.stringValue, @"0:09.2");
    XCTAssertTrue([primary.textColor isEqual:[PPTheme amber]]);
    XCTAssertEqualObjects(secondary.stringValue, @"SCORE 12,345  ·  COMBO ×5  ·  BEST 777");
    XCTAssertTrue([secondary.textColor isEqual:[PPTheme amber]]);

    snap->timer = 4.0;
    [game refreshHUDForce:NO];
    XCTAssertEqualObjects(primary.stringValue, @"0:04.0");
    XCTAssertTrue([primary.textColor isEqual:[PPTheme danger]]);
    XCTAssertTrue([secondary.textColor isEqual:[PPTheme amber]]);

    snap->timer = 12.0;
    snap->combo = 2;
    snap->score[0] = 9001;
    [game refreshHUDForce:NO];
    XCTAssertEqualObjects(primary.stringValue, @"0:12.0");
    XCTAssertTrue([primary.textColor isEqual:[PPTheme textPrimary]]);
    XCTAssertEqualObjects(secondary.stringValue, @"SCORE 9,001  ·  COMBO ×2  ·  BEST 777");
    XCTAssertTrue([secondary.textColor isEqual:[PPTheme textMuted]]);
    [game shutdown];
}

#pragma mark - Pause overlay

- (void)testPauseOverlayContentsResumeButtonSpaceAndRestartButton {
    PPGameRecordingAudioEngine *audio = [[PPGameRecordingAudioEngine alloc] init];
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:audio];
    PPGameSession *session = [self sessionOfGame:game];
    PPGameView *view = [self viewOfGame:game];
    NSWindow *window = game.view.window;

    // Esc pauses from Ready.
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePaused);
    PPPauseOverlayView *pause = PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay);
    XCTAssertFalse(pause.hidden);
    XCTAssertTrue(PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay).hidden);
    XCTAssertEqualObjects(pause.accessibilityLabel, @"Pause menu");
    XCTAssertEqualWithAccuracy(pause.panel.frame.size.width, 464.0, 0.5);
    XCTAssertEqualWithAccuracy(pause.contentWidth, 392.0, 0.5);
    XCTAssertEqualObjects(PP_APP_OBJ(pause, NSTextField *, _subtitleLabel).stringValue,
                          @"Classic Pong  ·  vs AI  ·  Normal");
    XCTAssertTrue(PP_APP_OBJ(pause, NSTextField *, _messageLabel).hidden);
    XCTAssertEqualObjects(PP_APP_OBJ(pause, NSTextField *, _messageLabel).stringValue, @"");
    XCTAssertEqualObjects(PP_APP_OBJ(pause, NSTextField *, _controlsLabel).stringValue,
                          @"W / S or ↑ / ↓: move   ·   Space: serve   ·   Esc / P: pause   ·   R: restart   ·   M: mute");
    XCTAssertNotNil(PPAppLabelWithString(pause, @"Esc / P resume  ·  R restart  ·  M mute"));
    XCTAssertNotNil(PPAppLabelWithString(pause, @"PAUSED"));

    XCTAssertEqualObjects(pause.resumeButton.title, @"Resume");
    XCTAssertEqual(pause.resumeButton.style, PPButtonStylePrimary);
    XCTAssertTrue(pause.resumeButton.hero);
    XCTAssertEqual(pause.resumeButton.icon, PPIconPlay);
    XCTAssertEqualObjects(pause.restartButton.title, @"Restart Match");
    XCTAssertEqual(pause.restartButton.style, PPButtonStyleSecondary);
    XCTAssertEqual(pause.restartButton.icon, PPIconRestart);
    XCTAssertEqualObjects(pause.settingsButton.title, @"Settings");
    XCTAssertEqual(pause.settingsButton.style, PPButtonStyleGhost);
    XCTAssertEqual(pause.settingsButton.icon, PPIconGear);
    XCTAssertEqualObjects(pause.quitButton.title, @"Quit to Menu");
    XCTAssertEqual(pause.quitButton.style, PPButtonStyleGhost);
    XCTAssertEqual(pause.quitButton.icon, PPIconBack);

    XCTAssertTrue(audio.paused);
    XCTAssertEqual(audio.intensity, PPAudioIntensityLow);
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxPause, 0.55f, 1);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Paused");

    // The Resume button leaves the pause state, restores audio and focus.
    [pause.resumeButton performPress];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertTrue(pause.hidden);
    XCTAssertFalse(audio.paused);
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxResume, 0.55f, 2);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Resumed");
    XCTAssertTrue(window.firstResponder == view);

    // P pauses, and changing score before restarting proves the restart resets it.
    [self pressKey:PPKeyP game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePaused);
    XCTAssertFalse(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay).hidden);
    [self scoresOfSession:session][0] = 4;
    pause = PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay);
    [pause.restartButton performPress];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertEqual([self scoresOfSession:session][0], 0);
    XCTAssertTrue(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay).hidden);
    XCTAssertEqualObjects(PP_APP_OBJ(game, NSTextField *, _primaryLabel).stringValue, @"0  –  0");
    XCTAssertFalse(audio.paused);
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxResume, 0.50f, 4);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Match restarted");

    // Space resumes from Pause; the HUD pause button toggles pause and Esc resumes.
    [self pressKey:PPKeyP game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePaused);
    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertFalse(audio.paused);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Resumed");

    PPButton *hudPause = PP_APP_OBJ(game, PPButton *, _pauseButton);
    [hudPause performPress];
    XCTAssertEqual(session.state, PPGameStatePaused);
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Resumed");
}

- (void)testPauseOverlaySummariesForInputSources {
    NSString *keyboardVertical =
        @"W / S or ↑ / ↓: move   ·   Space: serve   ·   Esc / P: pause   ·   R: restart   ·   M: mute";
    NSString *keyboardHorizontal =
        @"A / D or ← / →: move   ·   Space: launch   ·   Esc / P: pause   ·   R: restart   ·   M: mute";
    NSString *mouseVertical =
        @"Move the mouse up / down inside the arena   ·   Click / Space: serve   ·   Esc / P: pause   ·   R: restart";
    NSString *mouseHorizontal =
        @"Move the mouse left / right inside the arena   ·   Click / Space: launch   ·   Esc / P: pause   ·   R: restart";
    NSString *cameraVertical =
        @"Move your whole hand up / down   ·   Space: serve   ·   Camera loss auto-pauses   ·   Esc / P: pause";
    NSString *cameraHorizontal =
        @"Move your whole hand left / right   ·   Space: launch   ·   Camera loss auto-pauses   ·   Esc / P: pause";
    NSString *twoPlayer =
        @"Player 1: W / S   ·   Player 2: ↑ / ↓   ·   Space: serve   ·   Esc / P: pause   ·   R: restart   ·   M: mute";

    // Classic local 2P.
    self.store.controlSource = PPControlSourceKeyboard;
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentLocal2P audio:self.audio];
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertNotNil(PPAppLabelWithString(game.view, twoPlayer));
    XCTAssertEqualObjects(PP_APP_OBJ(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay), NSTextField *, _subtitleLabel).stringValue,
                          @"Classic Pong  ·  Local 2P  ·  Keyboard");
    [game shutdown];

    // Keyboard Blitz uses the vertical keyboard summary.
    self.store.controlSource = PPControlSourceKeyboard;
    game = [self makeGameMode:PPGameModeBlitz difficulty:PPDifficultyHard opponent:PPOpponentAI audio:self.audio];
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertNotNil(PPAppLabelWithString(game.view, keyboardVertical));
    XCTAssertEqualObjects(PP_APP_OBJ(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay), NSTextField *, _subtitleLabel).stringValue,
                          @"Blitz  ·  vs AI  ·  Hard");
    [game shutdown];

    // Keyboard Breakout uses the horizontal keyboard summary.
    game = [self makeGameMode:PPGameModeBreakout difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertNotNil(PPAppLabelWithString(game.view, keyboardHorizontal));
    XCTAssertEqualObjects(PP_APP_OBJ(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay), NSTextField *, _subtitleLabel).stringValue,
                          @"Brick Breaker  ·  Solo  ·  Level 1");
    [game shutdown];

    // Mouse vertical (Classic) and horizontal (Breakout).
    self.store.controlSource = PPControlSourceMouse;
    game = [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertNotNil(PPAppLabelWithString(game.view, mouseVertical));
    [game shutdown];
    game = [self makeGameMode:PPGameModeBreakout difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertNotNil(PPAppLabelWithString(game.view, mouseHorizontal));
    [game shutdown];

    // Camera vertical (Classic) and horizontal (Breakout).
    self.store.controlSource = PPControlSourceCamera;
    game = [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertNotNil(PPAppLabelWithString(game.view, cameraVertical));
    XCTAssertEqualObjects(PP_APP_OBJ(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay), NSTextField *, _subtitleLabel).stringValue,
                          @"Classic Pong  ·  vs AI  ·  Normal");
    [game shutdown];
    game = [self makeGameMode:PPGameModeBreakout difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertNotNil(PPAppLabelWithString(game.view, cameraHorizontal));
    [game shutdown];
}

- (void)testPauseOverlaySettingsQuitAndHudPauseButtonCallbacks {
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    __block int settingsOpened = 0;
    __block int exitToMenu = 0;
    __block int changedMode = 0;
    game.onOpenSettings = ^{ settingsOpened++; };
    game.onExitToMenu = ^{ exitToMenu++; };
    game.onChangeMode = ^{ changedMode++; };

    PPButton *hudPause = PP_APP_OBJ(game, PPButton *, _pauseButton);
    [hudPause performPress];
    XCTAssertEqual([self sessionOfGame:game].state, PPGameStatePaused);

    PPPauseOverlayView *pause = PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay);
    [pause.settingsButton performPress];
    XCTAssertEqual(settingsOpened, 1);
    XCTAssertEqual(exitToMenu, 0);
    XCTAssertEqual(changedMode, 0);
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _shutdown));
    XCTAssertEqual(self.audio.scene, PPAudioSceneMenu);
    XCTAssertFalse(self.audio.paused);
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityLow);
    // Commands after shutdown are ignored.
    [game togglePause];
    XCTAssertEqual(settingsOpened, 1);
    [game shutdown];

    game = [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    __block int secondExit = 0;
    game.onExitToMenu = ^{ secondExit++; };
    [self pressKey:PPKeyEscape game:game modifiers:0];
    pause = PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay);
    [pause.quitButton performPress];
    XCTAssertEqual(secondExit, 1);
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _shutdown));
}

#pragma mark - Keyboard and mouse

- (void)testKeyboardShortcutsLaunchRestartMuteAndSettings {
    PPGameRecordingAudioEngine *audio = [[PPGameRecordingAudioEngine alloc] init];
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:audio];
    PPGameSession *session = [self sessionOfGame:game];
    PPInputManager *input = [self inputOfGame:game];

    // Space launches from Ready.
    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePlaying);
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxWallHit, 0.55f, 1);
    XCTAssertEqual(game.announcements.count, 0);

    // Movement keys are consumed by the input manager while playing.
    [self pressKey:PPKeyW game:game modifiers:0];
    BOOL *held = (BOOL *)PPAppIvarPtr(input, "_held");
    XCTAssertTrue(held[PPKeyW]);
    XCTAssertEqual(session.state, PPGameStatePlaying);

    // R is ignored mid-rally.
    [self pressKey:PPKeyR game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePlaying);
    XCTAssertEqual(audio.sfxKinds.count, 1);

    // Esc pauses; R restarts back to Ready and resets score/audio.
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePaused);
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxPause, 0.55f, 2);
    [self scoresOfSession:session][0] = 3;
    [self pressKey:PPKeyR game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertEqual([self scoresOfSession:session][0], 0);
    XCTAssertFalse(audio.paused);
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxResume, 0.50f, 3);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Match restarted");
    XCTAssertTrue(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay).hidden);

    // M mutes silently and plays the click only when unmuting.
    PPButton *mute = PP_APP_OBJ(game, PPButton *, _muteButton);
    [self pressKey:PPKeyM game:game modifiers:0];
    XCTAssertTrue(self.store.muted);
    XCTAssertEqual(mute.icon, PPIconSpeakerOff);
    XCTAssertEqualObjects([mute accessibilityLabel], @"Unmute sound");
    XCTAssertEqual(audio.sfxKinds.count, 3);
    [self pressKey:PPKeyM game:game modifiers:0];
    XCTAssertFalse(self.store.muted);
    XCTAssertEqual(mute.icon, PPIconSpeakerOn);
    XCTAssertEqualObjects([mute accessibilityLabel], @"Mute sound");
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxUIClick, 0.50f, 4);

    // Cmd+, opens Settings once, shuts the game down and ignores later keys.
    __block int opened = 0;
    game.onOpenSettings = ^{ opened++; };
    [self pressKey:43 game:game modifiers:NSEventModifierFlagCommand];
    XCTAssertEqual(opened, 1);
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _shutdown));
    XCTAssertEqual(self.audio.scene, PPAudioSceneMenu);
    XCTAssertFalse(self.audio.paused);
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityLow);
    [self pressKey:43 game:game modifiers:NSEventModifierFlagCommand];
    XCTAssertEqual(opened, 1);
    XCTAssertEqual(audio.sfxKinds.count, 4);
    XCTAssertNil(input.delegate);
    XCTAssertTrue([self viewOfGame:game].delegate == nil);
}

- (void)testGameOverOverlayButtonsReturnAndKeyboardNavigation {
    PPGameRecordingAudioEngine *audio = [[PPGameRecordingAudioEngine alloc] init];
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:audio];
    PPGameSession *session = [self sessionOfGame:game];
    __block int changedMode = 0;
    game.onChangeMode = ^{ changedMode++; };

    [self scoresOfSession:session][0] = 7;
    [self scoresOfSession:session][1] = 1;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];

    PPGameOverOverlayView *over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    XCTAssertFalse(over.hidden);
    XCTAssertTrue(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay).hidden);
    XCTAssertEqualObjects(over.playAgainButton.title, @"Play Again");
    XCTAssertEqual(over.playAgainButton.style, PPButtonStylePrimary);
    XCTAssertTrue(over.playAgainButton.hero);
    XCTAssertEqual(over.playAgainButton.icon, PPIconRestart);
    XCTAssertEqualObjects(over.changeModeButton.title, @"Change Mode");
    XCTAssertEqual(over.changeModeButton.style, PPButtonStyleSecondary);
    XCTAssertEqual(over.changeModeButton.icon, PPIconArrowRight);
    XCTAssertNotNil(PPAppLabelWithString(over, @"Return play again  ·  Esc change mode"));
    XCTAssertNotNil(PPAppLabelWithString(over, @"VICTORY"));

    // Play Again restarts with a fresh match.
    [over.playAgainButton performPress];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertTrue(PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay).hidden);
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _committedRecord));
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxResume, 0.50f, 1);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Match restarted");

    // Return does nothing on the result screen; Space restarts the match.
    [self scoresOfSession:session][0] = 7;
    [self scoresOfSession:session][1] = 2;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];
    NSUInteger announcementsAtOver = game.announcements.count;
    [self pressKey:36 game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStateGameOver);
    XCTAssertEqual(game.announcements.count, announcementsAtOver);
    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Match restarted");

    // Esc on the result screen changes mode and shuts the game down.
    [self scoresOfSession:session][0] = 7;
    [self scoresOfSession:session][1] = 3;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertEqual(changedMode, 1);
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _shutdown));
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertEqual(changedMode, 1);
    [game shutdown];

    // The Change Mode button does the same via its callback.
    game = [self makeGameMode:PPGameModeBreakout difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    session = [self sessionOfGame:game];
    __block int secondChange = 0;
    game.onChangeMode = ^{ secondChange++; };
    [self scoresOfSession:session][0] = 10;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];
    over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    [over.changeModeButton performPress];
    XCTAssertEqual(secondChange, 1);
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _shutdown));
}

- (void)testMousePointerTrackingClickResumeAndExit {
    self.store.controlSource = PPControlSourceMouse;
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];
    PPGameView *view = [self viewOfGame:game];
    PPInputManager *input = [self inputOfGame:game];
    XCTAssertEqual(input.activeSource, PPControlSourceMouse);
    XCTAssertEqual(input.effectiveSource, PPControlSourceMouse);

    // Ticking while live lets the pointer drive the paddle.
    [self tickGame:game dt:0.0];
    XCTAssertTrue(view.pointerTrackingActive);
    [game gameView:view mouseMovedToWorldPoint:CGPointMake(640.0, 500.0)];
    XCTAssertTrue(input.hasPointer);
    PPInputState state = [input currentInputState];
    XCTAssertTrue(state.targetDriven);
    XCTAssertEqualWithAccuracy(state.target01, (500.0 - 36.0) / (684.0 - 36.0), 1e-6);

    // Clicking launches from Ready.
    [game gameViewMouseDown:view];
    XCTAssertEqual(session.state, PPGameStatePlaying);

    // Pausing releases pointer tracking immediately and stays released while frozen.
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePaused);
    XCTAssertFalse(view.pointerTrackingActive);
    [self tickGame:game dt:0.0];
    XCTAssertFalse(view.pointerTrackingActive);

    // Clicking on the pause overlay resumes.
    [game gameViewMouseDown:view];
    XCTAssertEqual(session.state, PPGameStatePlaying);
    XCTAssertTrue(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay).hidden);
    [self tickGame:game dt:0.0];
    XCTAssertTrue(view.pointerTrackingActive);

    // Mouse exit is safe, and forwarded key up/down events reach the input manager.
    [game gameViewMouseExited:view];
    NSEvent *down = [self keyDownEventWithKeyCode:PPKeyW characters:@"w" modifiers:0];
    NSEvent *up = [self keyUpEventWithKeyCode:PPKeyW characters:@"w" modifiers:0];
    [game gameView:view keyDown:down];
    BOOL *held = (BOOL *)PPAppIvarPtr(input, "_held");
    XCTAssertTrue(held[PPKeyW]);
    [game gameView:view keyUp:up];
    XCTAssertFalse(held[PPKeyW]);
    [game keyUp:up];
    XCTAssertFalse(held[PPKeyW]);

    // With a keyboard source, the pointer never hides the cursor.
    [game shutdown];
    self.store.controlSource = PPControlSourceKeyboard;
    game = [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    view = [self viewOfGame:game];
    [self tickGame:game dt:0.0];
    XCTAssertFalse(view.pointerTrackingActive);
}

#pragma mark - Camera

- (void)testCameraPillTrackingFallbackNoticeAndDismiss {
    self.store.controlSource = PPControlSourceCamera;
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPInputManager *input = [self inputOfGame:game];
    PPStatusPillView *pill = PP_APP_OBJ(game, PPStatusPillView *, _cameraPill);

    XCTAssertEqual(input.activeSource, PPControlSourceCamera);
    XCTAssertEqual(input.effectiveSource, PPControlSourceCamera);
    XCTAssertTrue(input.cameraActive);
    XCTAssertFalse(input.cameraFallbackActive);
    PPCameraHandTracker *tracker = input.cameraTracker;
    XCTAssertNotNil(tracker);
    XCTAssertTrue(tracker.isSynthetic);
    XCTAssertTrue(tracker.isRunning);
    XCTAssertEqualObjects(tracker.deviceID, @"synthetic-camera");
    XCTAssertEqualObjects(tracker.deviceName, @"Synthetic Camera (Debug)");
    XCTAssertEqualObjects(tracker.statusMessage, @"Synthetic camera · Debug");

    XCTAssertFalse(pill.hidden);
    XCTAssertEqualObjects(pill.title, @"Camera · Tracking");
    XCTAssertTrue([pill.accent isEqual:[PPTheme cyan]]);
    XCTAssertEqualObjects([pill accessibilityLabel], @"Camera · Tracking");

    // Permission denial falls back to keyboard, shows the notice and rebuilds the pause overlay.
    NSString *message = @"Camera permission denied for test.";
    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusPermissionDenied message:message];
    XCTAssertTrue(input.cameraFallbackActive);
    XCTAssertFalse(input.cameraActive);
    XCTAssertEqual(input.effectiveSource, PPControlSourceKeyboard);
    XCTAssertEqual(input.cameraStatus, PPCameraTrackerStatusPermissionDenied);
    XCTAssertEqualObjects(input.cameraStatusMessage, message);
    XCTAssertEqual(input.pillStyle, PPCameraPillFallback);
    XCTAssertEqualObjects(input.pillText, @"Keyboard fallback");

    XCTAssertFalse(pill.hidden);
    XCTAssertEqualObjects(pill.title, @"Keyboard fallback");
    XCTAssertTrue([pill.accent isEqual:[PPTheme textMuted]]);

    NSView *notice = PP_APP_OBJ(game, NSView *, _notice);
    XCTAssertFalse(notice.hidden);
    XCTAssertEqualObjects([notice accessibilityLabel], message);
    XCTAssertNotNil(PPAppLabelWithString(notice, message));
    PPButton *action = PPAppButtonWithTitle(notice, @"Open Privacy Settings");
    XCTAssertNotNil(action);
    XCTAssertFalse(action.hidden);
    XCTAssertEqual(action.icon, PPIconGear);
    PPButton *dismiss = PPAppButtonWithTitle(notice, @"Dismiss");
    XCTAssertNotNil(dismiss);
    XCTAssertFalse(dismiss.hidden);
    XCTAssertEqualObjects([dismiss accessibilityLabel], @"Dismiss");
    XCTAssertEqualObjects(game.announcements.lastObject, message);

    // The pause overlay was rebuilt with the fallback summary.
    XCTAssertNotNil(PPAppLabelWithString(game.view,
        @"W / S or ↑ / ↓: move   ·   Space: serve   ·   Esc / P: pause   ·   R: restart   ·   M: mute"));

    // Subsequent failures do not re-notify or replace the banner.
    NSUInteger announcementCount = game.announcements.count;
    NSString *later = @"Camera capture stopped unexpectedly.";
    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusFailed message:later];
    XCTAssertEqual(input.cameraStatus, PPCameraTrackerStatusFailed);
    XCTAssertEqual(game.announcements.count, announcementCount);
    XCTAssertNotNil(PPAppLabelWithString(notice, message));
    XCTAssertNil(PPAppLabelWithString(notice, later));
    XCTAssertTrue(pill.hidden == NO);
    XCTAssertEqualObjects(pill.title, @"Keyboard fallback");

    // Dismiss hides the banner without touching privacy settings.
    [dismiss performPress];
    XCTAssertTrue(notice.hidden);
    XCTAssertEqual(game.announcements.count, announcementCount);
}

- (void)testCameraHandLossAutoPauseReacquireAndResume {
    self.store.controlSource = PPControlSourceCamera;
    PPGameRecordingAudioEngine *audio = [[PPGameRecordingAudioEngine alloc] init];
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:audio];
    PPGameSession *session = [self sessionOfGame:game];
    PPInputManager *input = [self inputOfGame:game];
    PPGameView *view = [self viewOfGame:game];
    PPCameraHandTracker *tracker = input.cameraTracker;
    PPStatusPillView *pill = PP_APP_OBJ(game, PPStatusPillView *, _cameraPill);
    XCTAssertNotNil(tracker);
    XCTAssertTrue(tracker.isRunning);

    // Hold Ready so the match does not auto-launch during two seconds of ticks.
    *(double *)PPAppIvarPtr(session, "_readyTimer") = 10000.0;

    // One fresh tracked tick establishes tracking.
    [self tickGame:game dt:0.05];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertEqual(input.handLossStatus, PPHandLossStatusActive);
    XCTAssertTrue(input.handTracked);
    XCTAssertEqualObjects(pill.title, @"Camera · Tracking");
    // Any countdown tick from app startup happened before this point.
    [audio resetRecordedSFX];

    // Untracked frames for 0.25 s remain Active; the next tick enters Warning.
    PPHandSample untracked;
    memset(&untracked, 0, sizeof(untracked));
    untracked.x = 0.5;
    untracked.y = 0.5;
    untracked.confidence = 0.0;
    untracked.timestamp = CACurrentMediaTime();
    untracked.tracked = NO;
    [input cameraTracker:tracker didProduceSample:untracked];
    for (int i = 0; i < 5; i++) [self tickGame:game dt:0.05];
    XCTAssertEqual(input.handLossStatus, PPHandLossStatusActive);
    XCTAssertEqual(session.state, PPGameStateReady);
    [self tickGame:game dt:0.05];
    XCTAssertEqual(input.handLossStatus, PPHandLossStatusWarning);
    XCTAssertFalse(input.handTracked);
    XCTAssertEqual(input.pillStyle, PPCameraPillWarning);
    XCTAssertEqualObjects(input.pillText, @"Show your hand");
    XCTAssertEqualObjects(pill.title, @"Show your hand");
    XCTAssertTrue([pill.accent isEqual:[PPTheme amber]]);
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertFalse([self inputOfGame:game].handTracked);

    // Up to 1.95 s total stays in Warning; the 40th 0.05 s tick crosses 2.0 s -> Lost.
    for (int i = 0; i < 33; i++) [self tickGame:game dt:0.05];
    XCTAssertEqual(input.handLossStatus, PPHandLossStatusWarning);
    XCTAssertEqual(session.state, PPGameStateReady);
    [self tickGame:game dt:0.05];
    XCTAssertEqual(input.handLossStatus, PPHandLossStatusLost);
    XCTAssertEqual(session.state, PPGameStatePaused);
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _pausedForHandLoss));
    NSString *lostMessage = @"Hand lost. Show your hand to the camera, then press Resume or Space.";
    XCTAssertEqualObjects(PP_APP_OBJ(game, NSString *, _pauseMessage), lostMessage);
    PPPauseOverlayView *pause = PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay);
    XCTAssertFalse(pause.hidden);
    NSTextField *messageLabel = PP_APP_OBJ(pause, NSTextField *, _messageLabel);
    XCTAssertFalse(messageLabel.hidden);
    XCTAssertEqualObjects(messageLabel.stringValue, lostMessage);
    XCTAssertEqualObjects(pill.title, @"Hand lost");
    XCTAssertEqual(input.pillStyle, PPCameraPillWarning);
    XCTAssertTrue(audio.paused);
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxPause, 0.55f, 1);
    XCTAssertEqualObjects(game.announcements.lastObject, lostMessage);

    NSView *notice = PP_APP_OBJ(game, NSView *, _notice);
    XCTAssertFalse(notice.hidden);
    XCTAssertEqualObjects([notice accessibilityLabel], lostMessage);
    XCTAssertNotNil(PPAppButtonWithTitle(notice, @"Camera Settings"));
    XCTAssertTrue(PPAppButtonWithTitle(notice, @"Camera Settings").hidden);
    XCTAssertNotNil(PPAppButtonWithTitle(notice, @"Dismiss"));

    // Trying to resume without a hand keeps the game paused and re-prompts.
    NSUInteger announcementsBeforeResume = game.announcements.count;
    [game attemptResume];
    XCTAssertEqual(session.state, PPGameStatePaused);
    XCTAssertEqual(game.announcements.count, announcementsBeforeResume);
    XCTAssertEqualObjects(PP_APP_OBJ(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay), NSTextField *, _messageLabel).stringValue,
                          @"Show your hand to the camera, then press Resume or Space.");

    // A fresh tracked sample reacquires on the next tick while still paused.
    PPHandSample tracked;
    memset(&tracked, 0, sizeof(tracked));
    tracked.x = 0.8;
    tracked.y = 0.6;
    tracked.confidence = 0.95;
    tracked.timestamp = CACurrentMediaTime();
    tracked.tracked = YES;
    [input cameraTracker:tracker didProduceSample:tracked];
    [self tickGame:game dt:0.05];
    XCTAssertEqual(input.handLossStatus, PPHandLossStatusActive);
    XCTAssertTrue(input.handTracked);
    XCTAssertEqual(session.state, PPGameStatePaused);
    XCTAssertEqualObjects(pill.title, @"Camera · Tracking");
    pause = PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay);
    messageLabel = PP_APP_OBJ(pause, NSTextField *, _messageLabel);
    XCTAssertFalse(messageLabel.hidden);
    XCTAssertEqualObjects(messageLabel.stringValue, @"Hand detected. Press Resume or Space to continue.");
    XCTAssertEqualObjects(game.announcements.lastObject, @"Hand detected. Ready to resume.");
    XCTAssertEqualWithAccuracy(input.cameraTarget01, (0.6 - 0.15) / (0.85 - 0.15), 1e-6);

    // Space now resumes, hides the notice/overlay and restores audio.
    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _pausedForHandLoss));
    XCTAssertTrue(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay).hidden);
    XCTAssertTrue(PP_APP_OBJ(game, NSView *, _notice).hidden);
    XCTAssertFalse(audio.paused);
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxResume, 0.55f, 2);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Resumed");
    XCTAssertTrue(game.view.window.firstResponder == view);

    // Shutdown clears the notice generation, stops the tracker and detaches views.
    [game shutdown];
    XCTAssertFalse(tracker.isRunning);
    XCTAssertEqual(tracker.status, PPCameraTrackerStatusIdle);
    XCTAssertNil(tracker.delegate);
    XCTAssertNil(input.cameraTracker);
    XCTAssertNil(view.delegate);
}

- (void)testCameraRequestingPermissionSkipsWindowInactivePause {
    self.store.controlSource = PPControlSourceCamera;
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];
    PPInputManager *input = [self inputOfGame:game];
    PPCameraHandTracker *tracker = input.cameraTracker;
    PPStatusPillView *pill = PP_APP_OBJ(game, PPStatusPillView *, _cameraPill);

    // Permission prompt and capture warm-up must not self-pause the game.
    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusRequestingPermission
                 message:@"Waiting for camera permission…"];
    XCTAssertEqualObjects(pill.title, @"Camera permission…");
    XCTAssertTrue([pill.accent isEqual:[PPTheme cyan]]);
    [game handleWindowInactive];
    XCTAssertEqual(session.state, PPGameStateReady);

    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusStarting message:@"Starting camera…"];
    XCTAssertEqualObjects(pill.title, @"Camera starting…");
    [game handleWindowInactive];
    XCTAssertEqual(session.state, PPGameStateReady);

    // Once the camera is running, losing window focus pauses normally.
    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusRunning message:@"Tracking"];
    [game handleWindowInactive];
    XCTAssertEqual(session.state, PPGameStatePaused);
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _pausedForHandLoss));
    XCTAssertTrue(PP_APP_OBJ(game, NSString *, _pauseMessage) == nil);
    XCTAssertTrue(PP_APP_OBJ(game, NSView *, _notice).hidden);
    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStateReady);

    [game shutdown];

    // Keyboard games pause on window inactivity unless already over/paused.
    self.store.controlSource = PPControlSourceKeyboard;
    game = [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    session = [self sessionOfGame:game];
    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePlaying);
    [game handleWindowInactive];
    XCTAssertEqual(session.state, PPGameStatePaused);
    [game handleWindowInactive];
    XCTAssertEqual(session.state, PPGameStatePaused);
}

- (void)testCameraPreviewLayerVisibilityLayoutAndStoreUpdates {
    self.store.controlSource = PPControlSourceCamera;
    self.store.showTrackingPreview = YES;
    self.store.reduceMotionMode = 2; // Off overrides the system setting.
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameView *view = [self viewOfGame:game];
    PPInputManager *input = [self inputOfGame:game];
    XCTAssertFalse(view.renderer.reduceMotion);

    AVCaptureVideoPreviewLayer *layer = [[AVCaptureVideoPreviewLayer alloc] init];
    XCTAssertNotNil(layer);
    [game inputManager:input didUpdateCameraPreviewLayer:layer];
    XCTAssertTrue(view.previewLayer == layer);
    XCTAssertTrue(layer.superlayer == view.layer);
    XCTAssertEqualWithAccuracy(layer.cornerRadius, 10.0, 0.01);
    XCTAssertTrue(layer.masksToBounds);
    XCTAssertEqualWithAccuracy(layer.borderWidth, 1.5, 0.01);
    XCTAssertEqualObjects(layer.videoGravity, AVLayerVideoGravityResizeAspectFill);
    XCTAssertTrue(view.previewVisible);
    XCTAssertFalse(layer.hidden);

    [self tickGame:game dt:0.0];
    XCTAssertTrue(view.previewVisible);
    XCTAssertEqualWithAccuracy(layer.frame.origin.x, 1064.0, 0.5);
    XCTAssertEqualWithAccuracy(layer.frame.origin.y, 16.0, 0.5);
    XCTAssertEqualWithAccuracy(layer.frame.size.width, 200.0, 0.5);
    XCTAssertEqualWithAccuracy(layer.frame.size.height, 150.0, 0.5);

    [view setFrameSize:NSMakeSize(500.0, 400.0)];
    XCTAssertFalse(layer.hidden);
    XCTAssertEqualWithAccuracy(layer.frame.origin.x, 364.0, 0.5);
    XCTAssertEqualWithAccuracy(layer.frame.origin.y, 16.0, 0.5);
    XCTAssertEqualWithAccuracy(layer.frame.size.width, 120.0, 0.5);
    XCTAssertEqualWithAccuracy(layer.frame.size.height, 90.0, 0.5);

    [view setFrameSize:NSMakeSize(400.0, 300.0)];
    XCTAssertFalse(layer.hidden);
    XCTAssertEqualWithAccuracy(layer.frame.origin.x, 288.0, 0.5);
    XCTAssertEqualWithAccuracy(layer.frame.size.width, 96.0, 0.5);
    XCTAssertEqualWithAccuracy(layer.frame.size.height, 72.0, 0.5);

    [view setFrameSize:NSMakeSize(360.0, 300.0)];
    XCTAssertTrue(layer.hidden);
    [view setFrameSize:NSMakeSize(1280.0, 764.0)];
    XCTAssertFalse(layer.hidden);

    // Store changes update preview visibility and reduce-motion live.
    self.store.showTrackingPreview = NO;
    XCTAssertFalse(view.previewVisible);
    XCTAssertTrue(layer.hidden);
    self.store.showTrackingPreview = YES;
    XCTAssertTrue(view.previewVisible);
    XCTAssertFalse(layer.hidden);

    self.store.reduceMotionMode = 1; // Always On.
    XCTAssertTrue(view.renderer.reduceMotion);
    self.store.reduceMotionMode = 2; // Off.
    XCTAssertFalse(view.renderer.reduceMotion);

    // Shutdown removes the preview layer and stops further ticks.
    [game shutdown];
    XCTAssertNil(view.previewLayer);
    XCTAssertNil(layer.superlayer);
    XCTAssertNil(input.cameraTracker);
    XCTAssertTrue(view.delegate == nil);
    XCTAssertTrue(input.delegate == nil);
    PPGameSession *session = [self sessionOfGame:game];
    NSUInteger announcements = game.announcements.count;
    [self tickGame:game dt:0.1];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertEqual(game.announcements.count, announcements);
    XCTAssertEqual(self.audio.scene, PPAudioSceneMenu);
}

#pragma mark - Camera and input regressions

- (void)testSynchronousCameraStartFailureFallsBackToKeyboard {
    self.store.controlSource = PPControlSourceCamera;
    Method original = class_getInstanceMethod([PPCameraHandTracker class], @selector(start));
    Method stub = class_getInstanceMethod([PPCameraHandTracker class], @selector(pptest_startReportingNoCamera));
    XCTAssertTrue(original != NULL && stub != NULL);
    method_exchangeImplementations(original, stub);
    [self addCleanupBlock:^{
        method_exchangeImplementations(original, stub);
    }];

    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];
    PPInputManager *input = [self inputOfGame:game];
    PPStatusPillView *pill = PP_APP_OBJ(game, PPStatusPillView *, _cameraPill);
    NSString *message = @"No camera found. Connect a camera or use Keyboard / Mouse controls.";

    // The tracker failed synchronously inside beginGameWithConfig:.
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertEqual(input.activeSource, PPControlSourceCamera);
    XCTAssertTrue(input.cameraFallbackActive);
    XCTAssertFalse(input.cameraActive);
    XCTAssertEqual(input.effectiveSource, PPControlSourceKeyboard);
    XCTAssertEqual(input.cameraStatus, PPCameraTrackerStatusNoCamera);
    XCTAssertEqualObjects(input.cameraStatusMessage, message);
    XCTAssertEqual(input.pillStyle, PPCameraPillFallback);
    XCTAssertEqualObjects(input.pillText, @"Keyboard fallback");
    XCTAssertEqual([game effectiveControlSource], PPControlSourceKeyboard);

    // The synchronous fallback must not be overwritten when -start returns.
    XCTAssertFalse(pill.hidden);
    XCTAssertEqualObjects(pill.title, @"Keyboard fallback");
    XCTAssertTrue([pill.accent isEqual:[PPTheme textMuted]]);
    XCTAssertEqualObjects([pill accessibilityLabel], @"Keyboard fallback");

    NSView *notice = PP_APP_OBJ(game, NSView *, _notice);
    XCTAssertFalse(notice.hidden);
    XCTAssertEqualObjects([notice accessibilityLabel], message);
    XCTAssertNotNil(PPAppLabelWithString(notice, message));
    PPButton *action = PPAppButtonWithTitle(notice, @"Camera Settings");
    XCTAssertNotNil(action);
    XCTAssertTrue(action.hidden, @"NoCamera fallback has no privacy-settings action");
    XCTAssertEqualObjects(game.announcements.lastObject, message);

    // The pause overlay and summary were rebuilt for the keyboard fallback.
    XCTAssertNotNil(PPAppLabelWithString(game.view,
        @"W / S or ↑ / ↓: move   ·   Space: serve   ·   Esc / P: pause   ·   R: restart   ·   M: mute"));
    XCTAssertNil(PPAppLabelWithString(game.view,
        @"Move your whole hand up / down   ·   Space: serve   ·   Camera loss auto-pauses   ·   Esc / P: pause"));

    [self tickGame:game dt:0.0];
    XCTAssertEqual(input.effectiveSource, PPControlSourceKeyboard);
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertEqualObjects(pill.title, @"Keyboard fallback");
}

- (void)testMovementKeyRepeatRearmsHeldKeyAfterPauseClearsIt {
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];
    PPInputManager *input = [self inputOfGame:game];
    BOOL *held = (BOOL *)PPAppIvarPtr(input, "_held");

    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePlaying);
    [self pressKey:PPKeyW game:game modifiers:0];
    XCTAssertTrue(held[PPKeyW]);

    // Pausing clears held keys so the paddle stops behind the overlay.
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePaused);
    XCTAssertFalse(held[PPKeyW]);

    // Auto-repeat while paused must not re-arm movement.
    [self pressRepeatKey:PPKeyW game:game modifiers:0];
    XCTAssertFalse(held[PPKeyW]);
    XCTAssertEqual(session.state, PPGameStatePaused);

    // Resume; a still-held key only sends repeats (no fresh key-down) and
    // must re-arm held movement while live.
    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePlaying);
    XCTAssertFalse(held[PPKeyW]);
    [self pressRepeatKey:PPKeyW game:game modifiers:0];
    XCTAssertTrue(held[PPKeyW]);
    XCTAssertEqual(session.state, PPGameStatePlaying);
}

- (void)testRepeatCommandKeysAreIgnored {
    PPGameRecordingAudioEngine *audio = [[PPGameRecordingAudioEngine alloc] init];
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:audio];
    PPGameSession *session = [self sessionOfGame:game];
    __block int settingsOpened = 0;
    game.onOpenSettings = ^{ settingsOpened++; };

    // Ready: auto-repeat of launch/pause/mute/settings keys does nothing.
    [self pressRepeatKey:PPKeySpace game:game modifiers:0];
    [self pressRepeatKey:36 game:game modifiers:0];
    [self pressRepeatKey:76 game:game modifiers:0];
    [self pressRepeatKey:PPKeyEscape game:game modifiers:0];
    [self pressRepeatKey:PPKeyP game:game modifiers:0];
    [self pressRepeatKey:PPKeyM game:game modifiers:0];
    [self pressRepeatKey:43 game:game modifiers:NSEventModifierFlagCommand];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertFalse(self.store.muted);
    XCTAssertEqual(settingsOpened, 0);
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _shutdown));
    XCTAssertEqual(audio.sfxKinds.count, 0);

    // Launch normally, then pause.
    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePlaying);
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePaused);
    NSUInteger announcementsAtPause = game.announcements.count;
    NSUInteger sfxAtPause = audio.sfxKinds.count;

    // Repeats of Space/Return/Enter/Esc/P/R/M/Cmd+, do nothing while paused.
    [self pressRepeatKey:PPKeySpace game:game modifiers:0];
    [self pressRepeatKey:36 game:game modifiers:0];
    [self pressRepeatKey:76 game:game modifiers:0];
    [self pressRepeatKey:PPKeyEscape game:game modifiers:0];
    [self pressRepeatKey:PPKeyP game:game modifiers:0];
    [self pressRepeatKey:PPKeyR game:game modifiers:0];
    [self pressRepeatKey:PPKeyM game:game modifiers:0];
    [self pressRepeatKey:43 game:game modifiers:NSEventModifierFlagCommand];
    XCTAssertEqual(session.state, PPGameStatePaused);
    XCTAssertEqual(game.announcements.count, announcementsAtPause);
    XCTAssertEqual(audio.sfxKinds.count, sfxAtPause);
    XCTAssertFalse(self.store.muted);
    XCTAssertEqual(settingsOpened, 0);
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _shutdown));

    // Fresh presses still work once each.
    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePlaying);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Resumed");
    [self pressKey:PPKeyM game:game modifiers:0];
    XCTAssertTrue(self.store.muted);
    [self pressKey:PPKeyM game:game modifiers:0];
    XCTAssertFalse(self.store.muted);

    // Game over: repeats must not restart or leave the result screen.
    [self scoresOfSession:session][0] = 7;
    [self scoresOfSession:session][1] = 0;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];
    XCTAssertEqual(session.state, PPGameStateGameOver);
    NSUInteger announcementsAtOver = game.announcements.count;
    [self pressRepeatKey:PPKeySpace game:game modifiers:0];
    [self pressRepeatKey:PPKeyR game:game modifiers:0];
    [self pressRepeatKey:PPKeyEscape game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStateGameOver);
    XCTAssertEqual(game.announcements.count, announcementsAtOver);

    // Repeat Cmd+, is still ignored; a fresh press opens Settings once.
    [self pressRepeatKey:43 game:game modifiers:NSEventModifierFlagCommand];
    XCTAssertEqual(settingsOpened, 0);
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _shutdown));
    [self pressKey:43 game:game modifiers:NSEventModifierFlagCommand];
    XCTAssertEqual(settingsOpened, 1);
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _shutdown));
}

- (void)testHudPauseButtonTitleIconAndAccessibilityMirrorPauseState {
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];
    PPButton *hudPause = PP_APP_OBJ(game, PPButton *, _pauseButton);
    XCTAssertEqualObjects(hudPause.title, @"Pause");
    XCTAssertEqual(hudPause.icon, PPIconPause);
    XCTAssertTrue(hudPause.hasIcon);
    XCTAssertEqualObjects([hudPause accessibilityLabel], @"Pause");

    [self tickGame:game dt:0.0];
    XCTAssertEqualObjects([hudPause accessibilityHelp], @"Pause the match (Esc or P)");

    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePaused);
    XCTAssertEqualObjects(hudPause.title, @"Resume");
    XCTAssertEqual(hudPause.icon, PPIconPlay);
    XCTAssertTrue(hudPause.hasIcon);
    XCTAssertEqualObjects([hudPause accessibilityLabel], @"Resume");
    XCTAssertEqualObjects([hudPause accessibilityHelp], @"Resume the paused match (Esc or P)");

    // Pressing the HUD Resume button resumes and flips the button back.
    [hudPause performPress];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertEqualObjects(hudPause.title, @"Pause");
    XCTAssertEqual(hudPause.icon, PPIconPause);
    XCTAssertEqualObjects([hudPause accessibilityLabel], @"Pause");
    XCTAssertEqualObjects([hudPause accessibilityHelp], @"Pause the match (Esc or P)");

    // Pause via P, restart via R -> button returns to Pause each transition.
    [self pressKey:PPKeyP game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePaused);
    XCTAssertEqualObjects(hudPause.title, @"Resume");
    XCTAssertEqual(hudPause.icon, PPIconPlay);
    [self pressKey:PPKeyR game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertEqualObjects(hudPause.title, @"Pause");
    XCTAssertEqual(hudPause.icon, PPIconPause);
    XCTAssertEqualObjects([hudPause accessibilityHelp], @"Pause the match (Esc or P)");

    // Game over is owned by the result overlay, so the HUD button says Pause.
    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePlaying);
    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePaused);
    XCTAssertEqualObjects(hudPause.title, @"Resume");
    [self scoresOfSession:session][0] = 7;
    [self scoresOfSession:session][1] = 0;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];
    XCTAssertEqualObjects(hudPause.title, @"Pause");
    XCTAssertEqual(hudPause.icon, PPIconPause);
    XCTAssertEqualObjects([hudPause accessibilityLabel], @"Pause");
    XCTAssertEqualObjects([hudPause accessibilityHelp], @"Pause the match (Esc or P)");
}

- (void)testCameraPausedHandLossPromptTracksReacquireRelossAndFallback {
    self.store.controlSource = PPControlSourceCamera;
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];
    PPInputManager *input = [self inputOfGame:game];
    PPCameraHandTracker *tracker = input.cameraTracker;
    PPPauseOverlayView *pause = PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay);
    NSTextField *messageLabel = PP_APP_OBJ(pause, NSTextField *, _messageLabel);
    XCTAssertNotNil(tracker);
    XCTAssertTrue(tracker.isRunning);
    *(double *)PPAppIvarPtr(session, "_readyTimer") = 10000.0;

    // Establish tracking, then lose the hand for 2 s -> auto-pause + full prompt.
    [self tickGame:game dt:0.05];
    XCTAssertTrue(input.handTracked);
    PPHandSample untracked;
    memset(&untracked, 0, sizeof(untracked));
    untracked.x = 0.5;
    untracked.y = 0.5;
    untracked.confidence = 0.0;
    untracked.timestamp = CACurrentMediaTime();
    untracked.tracked = NO;
    [input cameraTracker:tracker didProduceSample:untracked];
    for (int i = 0; i < 45; i++) [self tickGame:game dt:0.05];
    XCTAssertEqual(input.handLossStatus, PPHandLossStatusLost);
    XCTAssertEqual(session.state, PPGameStatePaused);
    NSString *lostMessage = @"Hand lost. Show your hand to the camera, then press Resume or Space.";
    XCTAssertEqualObjects(messageLabel.stringValue, lostMessage);

    // Failed resume shows the short prompt and it persists across ticks.
    [game attemptResume];
    NSString *shortMessage = @"Show your hand to the camera, then press Resume or Space.";
    XCTAssertEqualObjects(messageLabel.stringValue, shortMessage);
    for (int i = 0; i < 3; i++) [self tickGame:game dt:0.05];
    XCTAssertEqualObjects(messageLabel.stringValue, shortMessage);
    XCTAssertEqual(session.state, PPGameStatePaused);

    // Reacquiring while paused replaces it with the hand-ready prompt.
    PPHandSample tracked;
    memset(&tracked, 0, sizeof(tracked));
    tracked.x = 0.6;
    tracked.y = 0.7;
    tracked.confidence = 0.95;
    tracked.timestamp = CACurrentMediaTime();
    tracked.tracked = YES;
    [input cameraTracker:tracker didProduceSample:tracked];
    [self tickGame:game dt:0.05];
    NSString *readyMessage = @"Hand detected. Press Resume or Space to continue.";
    XCTAssertEqualObjects(messageLabel.stringValue, readyMessage);

    // Losing the hand again while paused restores the full lost prompt.
    [input cameraTracker:tracker didProduceSample:untracked];
    for (int i = 0; i < 45; i++) [self tickGame:game dt:0.05];
    XCTAssertEqual(input.handLossStatus, PPHandLossStatusLost);
    XCTAssertFalse(input.handTracked);
    XCTAssertEqualObjects(messageLabel.stringValue, lostMessage);
    XCTAssertEqualObjects(PP_APP_OBJ(pause, NSTextField *, _messageLabel).stringValue, lostMessage);

    // Failed resume shortens it again; then camera fallback swaps in keyboard guidance.
    [game attemptResume];
    XCTAssertEqualObjects(messageLabel.stringValue, shortMessage);
    NSString *noticeMessage = @"Camera permission denied for test.";
    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusPermissionDenied message:noticeMessage];
    [self tickGame:game dt:0.05];
    XCTAssertTrue(input.cameraFallbackActive);
    XCTAssertFalse(input.cameraActive);
    XCTAssertEqual(input.effectiveSource, PPControlSourceKeyboard);
    pause = PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay);
    messageLabel = PP_APP_OBJ(pause, NSTextField *, _messageLabel);
    XCTAssertEqualObjects(messageLabel.stringValue, @"Camera unavailable. Press Resume to continue with keyboard.");
    NSView *notice = PP_APP_OBJ(game, NSView *, _notice);
    XCTAssertFalse(notice.hidden);
    XCTAssertEqualObjects([notice accessibilityLabel], noticeMessage);

    // Resuming without a hand is now allowed because keyboard fallback is active.
    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertTrue(pause.hidden);
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _pausedForHandLoss));
    XCTAssertTrue(notice.hidden);
    PPButton *hudPause = PP_APP_OBJ(game, PPButton *, _pauseButton);
    XCTAssertEqualObjects(hudPause.title, @"Pause");
}

- (void)testDeferredWindowInactivePauseResolvesWhenCameraStartsRunning {
    self.store.controlSource = PPControlSourceCamera;
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];
    PPInputManager *input = [self inputOfGame:game];
    PPCameraHandTracker *tracker = input.cameraTracker;
    NSWindow *window = game.view.window;
    XCTAssertNotNil(tracker);
    XCTAssertTrue(tracker.isRunning);

    // Permission prompt takes key focus; defer instead of pausing.
    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusRequestingPermission
                 message:@"Waiting for camera permission…"];
    [window orderOut:nil];
    [self drainMainQueue];
    XCTAssertFalse(window.isKeyWindow);
    [game handleWindowInactive];
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _pendingInactivePause));
    XCTAssertEqual(session.state, PPGameStateReady);

    // Still exempt during ticks while permission is outstanding.
    [self tickGame:game dt:0.05];
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _pendingInactivePause));
    XCTAssertEqual(session.state, PPGameStateReady);

    // Starting capture is also exempt.
    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusStarting message:@"Starting camera…"];
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _pendingInactivePause));
    [self tickGame:game dt:0.05];
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _pendingInactivePause));
    XCTAssertEqual(session.state, PPGameStateReady);

    // Running resolves the deferred pause through inputManagerDidUpdateState:.
    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusRunning message:@"Tracking"];
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _pendingInactivePause));
    XCTAssertEqual(session.state, PPGameStatePaused);
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _pausedForHandLoss));
    XCTAssertTrue(PP_APP_OBJ(game, NSString *, _pauseMessage) == nil);
    XCTAssertFalse(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay).hidden);
    XCTAssertTrue(PP_APP_OBJ(game, NSView *, _notice).hidden);
}

- (void)testDeferredWindowInactivePauseResolvesOnCameraFallbackFailure {
    self.store.controlSource = PPControlSourceCamera;
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];
    PPInputManager *input = [self inputOfGame:game];
    PPCameraHandTracker *tracker = input.cameraTracker;
    NSWindow *window = game.view.window;

    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusRequestingPermission
                 message:@"Waiting for camera permission…"];
    [window orderOut:nil];
    [self drainMainQueue];
    XCTAssertFalse(window.isKeyWindow);
    [game handleWindowInactive];
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _pendingInactivePause));
    XCTAssertEqual(session.state, PPGameStateReady);

    // Denial triggers fallback; the manager is no longer in an exempt camera
    // state, so inputManagerDidUpdateState: applies the deferred pause.
    NSString *message = @"Camera permission denied for test.";
    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusPermissionDenied message:message];
    XCTAssertTrue(input.cameraFallbackActive);
    XCTAssertFalse(input.cameraActive);
    XCTAssertEqual(input.effectiveSource, PPControlSourceKeyboard);
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _pendingInactivePause));
    XCTAssertEqual(session.state, PPGameStatePaused);
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _pausedForHandLoss));
    XCTAssertFalse(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay).hidden);
    XCTAssertTrue(PP_APP_OBJ(game, NSString *, _pauseMessage) == nil);
    NSView *notice = PP_APP_OBJ(game, NSView *, _notice);
    XCTAssertFalse(notice.hidden);
    XCTAssertEqualObjects([notice accessibilityLabel], message);
    XCTAssertEqualObjects(PP_APP_OBJ(game, PPStatusPillView *, _cameraPill).title, @"Keyboard fallback");
}

- (void)testDeferredWindowInactivePauseResolvesOnTickAndClearsOnBecomeKey {
    self.store.controlSource = PPControlSourceCamera;
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];
    PPInputManager *input = [self inputOfGame:game];
    PPCameraHandTracker *tracker = input.cameraTracker;
    NSWindow *window = game.view.window;

    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusRequestingPermission
                 message:@"Waiting for camera permission…"];
    [window orderOut:nil];
    [self drainMainQueue];
    [game handleWindowInactive];
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _pendingInactivePause));
    XCTAssertEqual(session.state, PPGameStateReady);

    // Even without a delegate callback, a tick applies the deferred pause once
    // the tracker is out of RequestingPermission/Starting.
    PP_APP_SCALAR(input, PPCameraTrackerStatus, _cameraStatus) = PPCameraTrackerStatusRunning;
    [self tickGame:game dt:0.05];
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _pendingInactivePause));
    XCTAssertEqual(session.state, PPGameStatePaused);

    // A second game: regaining key status cancels the pending pause.
    game = [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    session = [self sessionOfGame:game];
    input = [self inputOfGame:game];
    tracker = input.cameraTracker;
    window = game.view.window;
    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusRequestingPermission
                 message:@"Waiting for camera permission…"];
    [window orderOut:nil];
    [self drainMainQueue];
    XCTAssertFalse(window.isKeyWindow);
    // AppKit calls viewWillDisappear (which removes observers) when a test
    // window is ordered out; reinstall to model an inactive but visible game.
    [game installWindowObservers];
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _observersInstalled));
    [game handleWindowInactive];
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _pendingInactivePause));
    [[NSNotificationCenter defaultCenter] postNotificationName:NSWindowDidBecomeKeyNotification object:window];
    [self drainMainQueue];
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _pendingInactivePause));

    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusRunning message:@"Tracking"];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _pendingInactivePause));
    [self tickGame:game dt:0.05];
    XCTAssertEqual(session.state, PPGameStateReady);

    // Shutdown discards any pending deferred pause.
    [input cameraTracker:tracker didUpdateStatus:PPCameraTrackerStatusRequestingPermission
                 message:@"Waiting for camera permission…"];
    [game handleWindowInactive];
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _pendingInactivePause));
    [game shutdown];
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _pendingInactivePause));
}

- (void)testPreviewLayerClearsOnInputEndGameAndRestartMatch {
    self.store.controlSource = PPControlSourceCamera;
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameView *view = [self viewOfGame:game];
    PPInputManager *input = [self inputOfGame:game];
    PPGameSession *session = [self sessionOfGame:game];
    PPCameraHandTracker *tracker = input.cameraTracker;
    XCTAssertNotNil(tracker);
    XCTAssertNil(view.previewLayer);

    AVCaptureVideoPreviewLayer *layer = [[AVCaptureVideoPreviewLayer alloc] init];
    [input cameraTracker:tracker didUpdatePreviewLayer:layer];
    XCTAssertTrue(view.previewLayer == layer);
    XCTAssertTrue(layer.superlayer == view.layer);

    // Ending input stops the tracker and clears the displayed preview layer.
    [input endGame];
    XCTAssertNil(view.previewLayer);
    XCTAssertNil(layer.superlayer);
    XCTAssertNil(input.cameraTracker);
    XCTAssertFalse(input.cameraActive);

    // Re-beginning a camera game can show a new layer; restarting clears it.
    [input beginGameWithConfig:session.config];
    XCTAssertNotNil(input.cameraTracker);
    XCTAssertTrue(input.cameraTracker.isRunning);
    AVCaptureVideoPreviewLayer *second = [[AVCaptureVideoPreviewLayer alloc] init];
    [game inputManager:input didUpdateCameraPreviewLayer:second];
    XCTAssertTrue(view.previewLayer == second);
    XCTAssertTrue(second.superlayer == view.layer);

    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStatePaused);
    XCTAssertTrue(view.previewLayer == second);

    [game restartMatch];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertNil(view.previewLayer);
    XCTAssertNil(second.superlayer);
    XCTAssertNotNil(input.cameraTracker);
    XCTAssertTrue(input.cameraTracker.isRunning);
    XCTAssertTrue(input.cameraTracker != tracker);
}

#pragma mark - Mute and audio state

- (void)testMuteButtonReflectsMutedAndZeroVolume {
    self.store.muted = YES;
    PPGameRecordingAudioEngine *audio = [[PPGameRecordingAudioEngine alloc] init];
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:audio];
    PPButton *mute = PP_APP_OBJ(game, PPButton *, _muteButton);
    XCTAssertEqual(mute.icon, PPIconSpeakerOff);
    XCTAssertEqualObjects([mute accessibilityLabel], @"Unmute sound");
    XCTAssertEqualObjects([mute accessibilityHelp], @"Toggle all game audio (M)");

    // Unmuting plays a click; muting stays silent.
    [game toggleMute];
    XCTAssertFalse(self.store.muted);
    XCTAssertEqual(mute.icon, PPIconSpeakerOn);
    XCTAssertEqualObjects([mute accessibilityLabel], @"Mute sound");
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxUIClick, 0.50f, 1);
    [game toggleMute];
    XCTAssertTrue(self.store.muted);
    XCTAssertEqual(mute.icon, PPIconSpeakerOff);
    XCTAssertEqual(audio.sfxKinds.count, 1);

    // Zero master volume forces the muted appearance even when muted == NO.
    self.store.muted = NO;
    self.store.masterVolume = 0.0;
    XCTAssertEqual(mute.icon, PPIconSpeakerOff);
    XCTAssertEqualObjects([mute accessibilityLabel], @"Unmute sound");
    self.store.masterVolume = 0.5;
    XCTAssertEqual(mute.icon, PPIconSpeakerOn);
    XCTAssertEqualObjects([mute accessibilityLabel], @"Mute sound");

    // Direct store changes refresh the button without needing a tick.
    self.store.muted = YES;
    XCTAssertEqual(mute.icon, PPIconSpeakerOff);
    self.store.muted = NO;
    XCTAssertEqual(mute.icon, PPIconSpeakerOn);
    XCTAssertEqual(audio.sfxKinds.count, 1);
}

- (void)testAudioStateAdaptsToModeAndGameplay {
    // Classic: Low -> Medium in play; High at rally 8 or high ball speed.
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];
    XCTAssertEqual(self.audio.scene, PPAudioSceneClassic);
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityLow);

    [self startPlayingForSession:session];
    [self tickGame:game dt:0.0];
    XCTAssertEqual(session.state, PPGameStatePlaying);
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityMedium);

    *(int *)PPAppIvarPtr(session, "_rally") = 8;
    [self tickGame:game dt:0.0];
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityHigh);

    *(int *)PPAppIvarPtr(session, "_rally") = 0;
    PPBall *balls = [self ballsOfSession:session];
    balls[0].vx = 900.0;
    balls[0].vy = 0.0;
    [self tickGame:game dt:0.0];
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityMedium);

    balls[0].vx = 1100.0;
    [self tickGame:game dt:0.0];
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityHigh);

    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertTrue(self.audio.paused);
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityLow);
    [game shutdown];
    XCTAssertEqual(self.audio.scene, PPAudioSceneMenu);
    XCTAssertFalse(self.audio.paused);

    // Breakout: High with 2+ active balls, combo >= 5 or level 3.
    game = [self makeGameMode:PPGameModeBreakout difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    session = [self sessionOfGame:game];
    XCTAssertEqual(self.audio.scene, PPAudioSceneBreakout);
    [self startPlayingForSession:session];
    [self tickGame:game dt:0.0];
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityMedium);

    *(int *)PPAppIvarPtr(session, "_combo") = 5;
    [self tickGame:game dt:0.0];
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityHigh);

    *(int *)PPAppIvarPtr(session, "_combo") = 1;
    *(int *)PPAppIvarPtr(session, "_level") = 3;
    [self tickGame:game dt:0.0];
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityHigh);

    *(int *)PPAppIvarPtr(session, "_level") = 2;
    *(int *)PPAppIvarPtr(session, "_ballCount") = 2;
    balls = [self ballsOfSession:session];
    balls[1] = balls[0];
    balls[1].active = YES;
    [self tickGame:game dt:0.0];
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityHigh);

    balls[1].active = NO;
    *(int *)PPAppIvarPtr(session, "_ballCount") = 1;
    [self tickGame:game dt:0.0];
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityMedium);
    [game shutdown];

    // Blitz: High with timer <= 10 s or combo >= 5.
    game = [self makeGameMode:PPGameModeBlitz difficulty:PPDifficultyEasy opponent:PPOpponentAI audio:self.audio];
    session = [self sessionOfGame:game];
    XCTAssertEqual(self.audio.scene, PPAudioSceneBlitz);
    [self startPlayingForSession:session];
    [self tickGame:game dt:0.0];
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityMedium);

    *(double *)PPAppIvarPtr(session, "_timer") = 9.0;
    [self tickGame:game dt:0.0];
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityHigh);

    *(double *)PPAppIvarPtr(session, "_timer") = 20.0;
    *(int *)PPAppIvarPtr(session, "_combo") = 5;
    [self tickGame:game dt:0.0];
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityHigh);

    *(int *)PPAppIvarPtr(session, "_combo") = 1;
    [self tickGame:game dt:0.0];
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityMedium);

    [self pressKey:PPKeyEscape game:game modifiers:0];
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityLow);
    XCTAssertTrue(self.audio.paused);
    [game shutdown];
    XCTAssertEqual(self.audio.scene, PPAudioSceneMenu);
    XCTAssertFalse(self.audio.paused);
    XCTAssertEqual(self.audio.intensity, PPAudioIntensityLow);
}

#pragma mark - Records and result overlays

- (void)assertStatLabel:(NSString *)text inOverlay:(NSView *)overlay {
    XCTAssertNotNil(PPAppLabelWithString(overlay, text), @"Missing stat label %@", text);
}

- (void)testClassicWinRecordsFirstWinStatsAndRestart {
    PPGameRecordingAudioEngine *audio = [[PPGameRecordingAudioEngine alloc] init];
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:audio];
    PPGameSession *session = [self sessionOfGame:game];
    [self scoresOfSession:session][0] = 7;
    [self scoresOfSession:session][1] = 4;
    *(int *)PPAppIvarPtr(session, "_bestRally") = 0;
    [self setSession:session state:PPGameStateGameOver];

    [self tickGame:game dt:0.0];
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _committedRecord));
    XCTAssertEqual([self.store classicWinsForDifficulty:PPDifficultyNormal], 1);
    XCTAssertEqual([self.store classicLossesForDifficulty:PPDifficultyNormal], 0);
    XCTAssertEqual([self.store classicBestRallyForDifficulty:PPDifficultyNormal], 0);
    XCTAssertEqual([self.store classicWinsForDifficulty:PPDifficultyEasy], 0);
    XCTAssertEqual([self.store classicWinsForDifficulty:PPDifficultyHard], 0);

    PPGameOverOverlayView *over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    XCTAssertFalse(over.hidden);
    XCTAssertTrue(PP_APP_OBJ(game, PPPauseOverlayView *, _pauseOverlay).hidden);
    XCTAssertEqualWithAccuracy(over.panel.frame.size.width, 540.0, 0.5);
    XCTAssertEqualWithAccuracy(over.contentWidth, 468.0, 0.5);
    NSTextField *headline = PP_APP_OBJ(over, NSTextField *, _headlineLabel);
    NSTextField *subtitle = PP_APP_OBJ(over, NSTextField *, _subtitleLabel);
    PPTagView *badge = PP_APP_OBJ(over, PPTagView *, _badgeView);
    XCTAssertEqualObjects(headline.stringValue, @"VICTORY");
    XCTAssertTrue([headline.textColor isEqual:[PPTheme cyan]]);
    XCTAssertEqualObjects(subtitle.stringValue, @"You reached 7 first against Normal AI.");
    XCTAssertFalse(badge.hidden);
    XCTAssertEqualObjects([badge accessibilityLabel], @"FIRST WIN!");
    XCTAssertTrue([PP_APP_OBJ(badge, NSColor *, _color) isEqual:[PPTheme lime]]);
    XCTAssertNotNil(PPAppLabelWithString(over, @"Return play again  ·  Esc change mode"));
    [self assertStatLabel:@"7" inOverlay:over];
    [self assertStatLabel:@"4" inOverlay:over];
    [self assertStatLabel:@"0" inOverlay:over];
    [self assertStatLabel:@"YOUR SCORE" inOverlay:over];
    [self assertStatLabel:@"OPPONENT" inOverlay:over];
    [self assertStatLabel:@"BEST RALLY" inOverlay:over];
    XCTAssertEqualObjects(over.accessibilityLabel, @"Victory. You reached 7 first against Normal AI.");
    XCTAssertEqualObjects(game.announcements.lastObject, @"Victory. You reached 7 first against Normal AI.");
    XCTAssertFalse(audio.paused);
    XCTAssertEqual(audio.intensity, PPAudioIntensityLow);

    // A second tick does not commit again or duplicate the announcement.
    NSUInteger count = game.announcements.count;
    [self tickGame:game dt:0.0];
    XCTAssertEqual([self.store classicWinsForDifficulty:PPDifficultyNormal], 1);
    XCTAssertEqual(game.announcements.count, count);

    // Space restarts from Game Over and clears the commit latch.
    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _committedRecord));
    XCTAssertTrue(PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay).hidden);
    XCTAssertTrue(PP_APP_OBJ(game, PPGameResult *, _result) == nil);
    XCTAssertEqual([self.store classicWinsForDifficulty:PPDifficultyNormal], 1);
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxResume, 0.50f, 1);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Match restarted");
}

- (void)testClassicLossRecordsNewBestRallyAndFirstWinBadgePrecedence {
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyHard opponent:PPOpponentAI audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];
    [self scoresOfSession:session][0] = 4;
    [self scoresOfSession:session][1] = 7;
    *(int *)PPAppIvarPtr(session, "_bestRally") = 11;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];

    XCTAssertEqual([self.store classicWinsForDifficulty:PPDifficultyHard], 0);
    XCTAssertEqual([self.store classicLossesForDifficulty:PPDifficultyHard], 1);
    XCTAssertEqual([self.store classicBestRallyForDifficulty:PPDifficultyHard], 11);
    XCTAssertEqual([self.store classicWinsForDifficulty:PPDifficultyNormal], 0);

    PPGameOverOverlayView *over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    NSTextField *headline = PP_APP_OBJ(over, NSTextField *, _headlineLabel);
    NSTextField *subtitle = PP_APP_OBJ(over, NSTextField *, _subtitleLabel);
    PPTagView *badge = PP_APP_OBJ(over, PPTagView *, _badgeView);
    XCTAssertEqualObjects(headline.stringValue, @"DEFEAT");
    XCTAssertTrue([headline.textColor isEqual:[PPTheme magenta]]);
    XCTAssertEqualObjects(subtitle.stringValue, @"Hard AI reached 7 first. Final score 4 – 7.");
    XCTAssertFalse(badge.hidden);
    XCTAssertEqualObjects([badge accessibilityLabel], @"NEW BEST RALLY!");
    [self assertStatLabel:@"4" inOverlay:over];
    [self assertStatLabel:@"7" inOverlay:over];
    [self assertStatLabel:@"11" inOverlay:over];
    XCTAssertEqualObjects(over.accessibilityLabel, @"Defeat. Hard AI reached 7 first. Final score 4 – 7.");
    XCTAssertEqualObjects(game.announcements.lastObject, @"Defeat. Hard AI reached 7 first. Final score 4 – 7.");

    // Restart and win without beating the rally record or any previous win -> FIRST WIN!.
    [self pressKey:PPKeySpace game:game modifiers:0];
    [self scoresOfSession:session][0] = 7;
    [self scoresOfSession:session][1] = 2;
    *(int *)PPAppIvarPtr(session, "_bestRally") = 5;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];
    XCTAssertEqual([self.store classicWinsForDifficulty:PPDifficultyHard], 1);
    XCTAssertEqual([self.store classicLossesForDifficulty:PPDifficultyHard], 1);
    XCTAssertEqual([self.store classicBestRallyForDifficulty:PPDifficultyHard], 11);
    over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    headline = PP_APP_OBJ(over, NSTextField *, _headlineLabel);
    subtitle = PP_APP_OBJ(over, NSTextField *, _subtitleLabel);
    badge = PP_APP_OBJ(over, PPTagView *, _badgeView);
    XCTAssertEqualObjects(headline.stringValue, @"VICTORY");
    XCTAssertTrue([headline.textColor isEqual:[PPTheme cyan]]);
    XCTAssertEqualObjects(subtitle.stringValue, @"You reached 7 first against Hard AI.");
    XCTAssertFalse(badge.hidden);
    XCTAssertEqualObjects([badge accessibilityLabel], @"FIRST WIN!");
    [self assertStatLabel:@"5" inOverlay:over];
    XCTAssertEqualObjects(over.accessibilityLabel, @"Victory. You reached 7 first against Hard AI.");

    // A later win without a new rally record and with a win already recorded has no badge.
    [self pressKey:PPKeySpace game:game modifiers:0];
    [self scoresOfSession:session][0] = 7;
    [self scoresOfSession:session][1] = 1;
    *(int *)PPAppIvarPtr(session, "_bestRally") = 9;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];
    XCTAssertEqual([self.store classicWinsForDifficulty:PPDifficultyHard], 2);
    XCTAssertEqual([self.store classicBestRallyForDifficulty:PPDifficultyHard], 11);
    over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    headline = PP_APP_OBJ(over, NSTextField *, _headlineLabel);
    XCTAssertEqualObjects(headline.stringValue, @"VICTORY");
    XCTAssertTrue([headline.textColor isEqual:[PPTheme cyan]]);
    XCTAssertTrue(PP_APP_OBJ(over, PPTagView *, _badgeView).hidden);
    XCTAssertEqualObjects(PP_APP_OBJ(over, NSTextField *, _subtitleLabel).stringValue,
                          @"You reached 7 first against Hard AI.");
    [self assertStatLabel:@"9" inOverlay:over];
}

- (void)testClassicLocal2PResultDoesNotTouchRecords {
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentLocal2P audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];
    [self scoresOfSession:session][0] = 5;
    [self scoresOfSession:session][1] = 7;
    *(int *)PPAppIvarPtr(session, "_bestRally") = 6;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];

    XCTAssertEqual([self.store classicWinsForDifficulty:PPDifficultyNormal], 0);
    XCTAssertEqual([self.store classicLossesForDifficulty:PPDifficultyNormal], 0);
    XCTAssertEqual([self.store classicBestRallyForDifficulty:PPDifficultyNormal], 0);

    PPGameOverOverlayView *over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    NSTextField *headline = PP_APP_OBJ(over, NSTextField *, _headlineLabel);
    NSTextField *subtitle = PP_APP_OBJ(over, NSTextField *, _subtitleLabel);
    XCTAssertEqualObjects(headline.stringValue, @"PLAYER 2 WINS");
    XCTAssertTrue([headline.textColor isEqual:[PPTheme cyan]]);
    XCTAssertEqualObjects(subtitle.stringValue, @"Final score  5 – 7");
    XCTAssertTrue(PP_APP_OBJ(over, PPTagView *, _badgeView).hidden);
    [self assertStatLabel:@"PLAYER 1" inOverlay:over];
    [self assertStatLabel:@"PLAYER 2" inOverlay:over];
    [self assertStatLabel:@"BEST RALLY" inOverlay:over];
    [self assertStatLabel:@"5" inOverlay:over];
    [self assertStatLabel:@"7" inOverlay:over];
    [self assertStatLabel:@"6" inOverlay:over];
    XCTAssertEqualObjects(over.accessibilityLabel, @"Player 2 Wins. Final score  5 – 7");
    XCTAssertEqualObjects(game.announcements.lastObject, @"Player 2 Wins. Final score  5 – 7");

    // Ties resolve to Player 1 in local play; records still stay untouched.
    [self pressKey:PPKeySpace game:game modifiers:0];
    [self scoresOfSession:session][0] = 7;
    [self scoresOfSession:session][1] = 7;
    *(int *)PPAppIvarPtr(session, "_bestRally") = 2;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];
    over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    headline = PP_APP_OBJ(over, NSTextField *, _headlineLabel);
    XCTAssertEqualObjects(headline.stringValue, @"PLAYER 1 WINS");
    XCTAssertTrue([headline.textColor isEqual:[PPTheme cyan]]);
    XCTAssertEqualObjects(PP_APP_OBJ(over, NSTextField *, _subtitleLabel).stringValue, @"Final score  7 – 7");
    XCTAssertEqualObjects(over.accessibilityLabel, @"Player 1 Wins. Final score  7 – 7");
    XCTAssertEqual([self.store classicWinsForDifficulty:PPDifficultyNormal], 0);
    XCTAssertEqual([self.store classicLossesForDifficulty:PPDifficultyNormal], 0);
    XCTAssertEqual([self.store classicBestRallyForDifficulty:PPDifficultyNormal], 0);
}

- (void)testBreakoutAllClearGameOverAndRecordPersistence {
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeBreakout difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];

    // Full run: all three levels cleared at 2,500 points.
    [self scoresOfSession:session][0] = 2500;
    *(int *)PPAppIvarPtr(session, "_level") = 3;
    *(int *)PPAppIvarPtr(session, "_lives") = 0;
    PP_APP_SCALAR(game, BOOL, _allClear) = YES;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];

    XCTAssertEqual([self.store breakoutBestScore], 2500);
    XCTAssertEqual([self.store breakoutBestLevel], 3);
    PPGameOverOverlayView *over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    NSTextField *headline = PP_APP_OBJ(over, NSTextField *, _headlineLabel);
    NSTextField *subtitle = PP_APP_OBJ(over, NSTextField *, _subtitleLabel);
    PPTagView *badge = PP_APP_OBJ(over, PPTagView *, _badgeView);
    XCTAssertEqualObjects(headline.stringValue, @"ALL CLEAR");
    XCTAssertTrue([headline.textColor isEqual:[PPTheme cyan]]);
    XCTAssertEqualObjects(subtitle.stringValue, @"All 3 levels cleared with 2,500 points!");
    XCTAssertFalse(badge.hidden);
    XCTAssertEqualObjects([badge accessibilityLabel], @"NEW BEST SCORE!");
    XCTAssertNotNil(PPAppLabelWithString(over, @"Return play again  ·  Esc change mode"));
    [self assertStatLabel:@"2,500" inOverlay:over];
    [self assertStatLabel:@"3 / 3" inOverlay:over];
    [self assertStatLabel:@"SCORE" inOverlay:over];
    [self assertStatLabel:@"HIGH SCORE" inOverlay:over];
    [self assertStatLabel:@"LEVEL REACHED" inOverlay:over];
    XCTAssertEqualObjects(over.accessibilityLabel, @"All Clear. All 3 levels cleared with 2,500 points!");
    XCTAssertEqualObjects(game.announcements.lastObject, @"All Clear. All 3 levels cleared with 2,500 points!");

    // Restart and post a lower, unfinished run: records stay high.
    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _allClear));
    [self scoresOfSession:session][0] = 800;
    *(int *)PPAppIvarPtr(session, "_level") = 2;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];

    XCTAssertEqual([self.store breakoutBestScore], 2500);
    XCTAssertEqual([self.store breakoutBestLevel], 3);
    over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    headline = PP_APP_OBJ(over, NSTextField *, _headlineLabel);
    subtitle = PP_APP_OBJ(over, NSTextField *, _subtitleLabel);
    badge = PP_APP_OBJ(over, PPTagView *, _badgeView);
    XCTAssertEqualObjects(headline.stringValue, @"GAME OVER");
    XCTAssertTrue([headline.textColor isEqual:[PPTheme magenta]]);
    XCTAssertEqualObjects(subtitle.stringValue, @"Reached level 2 of 3 with 800 points.");
    XCTAssertTrue(badge.hidden);
    [self assertStatLabel:@"800" inOverlay:over];
    [self assertStatLabel:@"2,500" inOverlay:over];
    [self assertStatLabel:@"2 / 3" inOverlay:over];
    XCTAssertEqualObjects(over.accessibilityLabel, @"Game Over. Reached level 2 of 3 with 800 points.");
    XCTAssertEqualObjects(game.announcements.lastObject, @"Game Over. Reached level 2 of 3 with 800 points.");
}

- (void)testBreakoutFullRunBadgeAndLevelClamping {
    // An existing high score that cannot be beaten; only new level progress remains.
    XCTAssertTrue([self.store recordBreakoutScore:5000 level:1]);
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeBreakout difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];
    [self scoresOfSession:session][0] = 1000;
    *(int *)PPAppIvarPtr(session, "_level") = 3;
    PP_APP_SCALAR(game, BOOL, _allClear) = YES;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];

    XCTAssertEqual([self.store breakoutBestScore], 5000);
    XCTAssertEqual([self.store breakoutBestLevel], 3);
    PPGameOverOverlayView *over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    NSTextField *headline = PP_APP_OBJ(over, NSTextField *, _headlineLabel);
    NSTextField *subtitle = PP_APP_OBJ(over, NSTextField *, _subtitleLabel);
    PPTagView *badge = PP_APP_OBJ(over, PPTagView *, _badgeView);
    XCTAssertEqualObjects(headline.stringValue, @"ALL CLEAR");
    XCTAssertTrue([headline.textColor isEqual:[PPTheme cyan]]);
    XCTAssertEqualObjects(subtitle.stringValue, @"All 3 levels cleared with 1,000 points!");
    XCTAssertFalse(badge.hidden);
    XCTAssertEqualObjects([badge accessibilityLabel], @"FULL RUN!");
    [self assertStatLabel:@"1,000" inOverlay:over];
    [self assertStatLabel:@"5,000" inOverlay:over];
    [self assertStatLabel:@"3 / 3" inOverlay:over];

    // Out-of-range levels clamp to 1..3 in the subtitle, stats and store.
    [self pressKey:PPKeySpace game:game modifiers:0];
    [self scoresOfSession:session][0] = 10;
    *(int *)PPAppIvarPtr(session, "_level") = 0;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];
    XCTAssertEqual([self.store breakoutBestScore], 5000);
    XCTAssertEqual([self.store breakoutBestLevel], 3);
    over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    headline = PP_APP_OBJ(over, NSTextField *, _headlineLabel);
    subtitle = PP_APP_OBJ(over, NSTextField *, _subtitleLabel);
    XCTAssertEqualObjects(headline.stringValue, @"GAME OVER");
    XCTAssertTrue([headline.textColor isEqual:[PPTheme magenta]]);
    XCTAssertEqualObjects(subtitle.stringValue, @"Reached level 1 of 3 with 10 points.");
    XCTAssertTrue(PP_APP_OBJ(over, PPTagView *, _badgeView).hidden);
    [self assertStatLabel:@"10" inOverlay:over];
    [self assertStatLabel:@"1 / 3" inOverlay:over];
}

- (void)testBlitzResultBadgesRecordsAndDifficultyScoping {
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeBlitz difficulty:PPDifficultyEasy opponent:PPOpponentAI audio:self.audio];
    PPGameSession *session = [self sessionOfGame:game];

    // A blank first run gets no badge and is colored as a negative result.
    [self scoresOfSession:session][0] = 0;
    *(int *)PPAppIvarPtr(session, "_maxCombo") = 1;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];
    XCTAssertEqual([self.store blitzBestScoreForDifficulty:PPDifficultyEasy], 0);
    XCTAssertEqual([self.store blitzBestComboForDifficulty:PPDifficultyEasy], 1);

    PPGameOverOverlayView *over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    NSTextField *headline = PP_APP_OBJ(over, NSTextField *, _headlineLabel);
    NSTextField *subtitle = PP_APP_OBJ(over, NSTextField *, _subtitleLabel);
    PPTagView *badge = PP_APP_OBJ(over, PPTagView *, _badgeView);
    XCTAssertEqualObjects(headline.stringValue, @"TIME'S UP");
    XCTAssertTrue([headline.textColor isEqual:[PPTheme magenta]]);
    XCTAssertEqualObjects(subtitle.stringValue, @"Easy difficulty  ·  0 points in 60 seconds.");
    XCTAssertTrue(badge.hidden);
    [self assertStatLabel:@"SCORE" inOverlay:over];
    [self assertStatLabel:@"BEST COMBO" inOverlay:over];
    [self assertStatLabel:@"HIGH SCORE" inOverlay:over];
    [self assertStatLabel:@"0" inOverlay:over];
    [self assertStatLabel:@"×1" inOverlay:over];
    XCTAssertEqualObjects(over.accessibilityLabel, @"Time's Up. Easy difficulty  ·  0 points in 60 seconds.");
    XCTAssertEqualObjects(game.announcements.lastObject, @"Time's Up. Easy difficulty  ·  0 points in 60 seconds.");

    // New best score wins badge precedence over a new best combo.
    [self pressKey:PPKeySpace game:game modifiers:0];
    XCTAssertEqual(session.state, PPGameStateReady);
    [self scoresOfSession:session][0] = 1234;
    *(int *)PPAppIvarPtr(session, "_maxCombo") = 6;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];
    XCTAssertEqual([self.store blitzBestScoreForDifficulty:PPDifficultyEasy], 1234);
    XCTAssertEqual([self.store blitzBestComboForDifficulty:PPDifficultyEasy], 6);
    over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    headline = PP_APP_OBJ(over, NSTextField *, _headlineLabel);
    subtitle = PP_APP_OBJ(over, NSTextField *, _subtitleLabel);
    badge = PP_APP_OBJ(over, PPTagView *, _badgeView);
    XCTAssertEqualObjects(headline.stringValue, @"TIME'S UP");
    XCTAssertTrue([headline.textColor isEqual:[PPTheme cyan]]);
    XCTAssertEqualObjects(subtitle.stringValue, @"Easy difficulty  ·  1,234 points in 60 seconds.");
    XCTAssertFalse(badge.hidden);
    XCTAssertEqualObjects([badge accessibilityLabel], @"NEW BEST SCORE!");
    [self assertStatLabel:@"1,234" inOverlay:over];
    [self assertStatLabel:@"×6" inOverlay:over];
    XCTAssertEqualObjects(over.accessibilityLabel, @"Time's Up. Easy difficulty  ·  1,234 points in 60 seconds.");

    NSUInteger committedAnnouncements = game.announcements.count;
    [self tickGame:game dt:0.0];
    XCTAssertEqual(game.announcements.count, committedAnnouncements);
    XCTAssertEqual([self.store blitzBestScoreForDifficulty:PPDifficultyEasy], 1234);

    // A new combo with a lower score gets NEW BEST COMBO! and keeps the high score.
    [self pressKey:PPKeySpace game:game modifiers:0];
    [self scoresOfSession:session][0] = 100;
    *(int *)PPAppIvarPtr(session, "_maxCombo") = 8;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];
    XCTAssertEqual([self.store blitzBestScoreForDifficulty:PPDifficultyEasy], 1234);
    XCTAssertEqual([self.store blitzBestComboForDifficulty:PPDifficultyEasy], 8);
    over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    headline = PP_APP_OBJ(over, NSTextField *, _headlineLabel);
    subtitle = PP_APP_OBJ(over, NSTextField *, _subtitleLabel);
    badge = PP_APP_OBJ(over, PPTagView *, _badgeView);
    XCTAssertEqualObjects(headline.stringValue, @"TIME'S UP");
    XCTAssertTrue([headline.textColor isEqual:[PPTheme cyan]]);
    XCTAssertEqualObjects(subtitle.stringValue, @"Easy difficulty  ·  100 points in 60 seconds.");
    XCTAssertFalse(badge.hidden);
    XCTAssertEqualObjects([badge accessibilityLabel], @"NEW BEST COMBO!");
    [self assertStatLabel:@"100" inOverlay:over];
    [self assertStatLabel:@"×8" inOverlay:over];
    [self assertStatLabel:@"1,234" inOverlay:over];
    XCTAssertEqualObjects(over.accessibilityLabel, @"Time's Up. Easy difficulty  ·  100 points in 60 seconds.");
    [game shutdown];

    // Hard keeps its own records and can set its own first best score.
    XCTAssertEqual([self.store blitzBestScoreForDifficulty:PPDifficultyHard], 0);
    game = [self makeGameMode:PPGameModeBlitz difficulty:PPDifficultyHard opponent:PPOpponentAI audio:self.audio];
    session = [self sessionOfGame:game];
    [self scoresOfSession:session][0] = 50;
    *(int *)PPAppIvarPtr(session, "_maxCombo") = 1;
    [self setSession:session state:PPGameStateGameOver];
    [self tickGame:game dt:0.0];
    XCTAssertEqual([self.store blitzBestScoreForDifficulty:PPDifficultyHard], 50);
    XCTAssertEqual([self.store blitzBestComboForDifficulty:PPDifficultyHard], 1);
    XCTAssertEqual([self.store blitzBestScoreForDifficulty:PPDifficultyEasy], 1234);
    XCTAssertEqual([self.store blitzBestComboForDifficulty:PPDifficultyEasy], 8);
    over = PP_APP_OBJ(game, PPGameOverOverlayView *, _gameOverOverlay);
    XCTAssertEqualObjects(PP_APP_OBJ(over, NSTextField *, _headlineLabel).stringValue, @"TIME'S UP");
    XCTAssertEqualObjects([PP_APP_OBJ(over, PPTagView *, _badgeView) accessibilityLabel], @"NEW BEST SCORE!");
    XCTAssertEqualObjects(PP_APP_OBJ(over, NSTextField *, _subtitleLabel).stringValue,
                          @"Hard difficulty  ·  50 points in 60 seconds.");
}

#pragma mark - Events

- (void)testEventHandlingPlaysSFXAndAnnouncesWithoutSimulation {
    PPGameRecordingAudioEngine *audio = [[PPGameRecordingAudioEngine alloc] init];
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeBreakout difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:audio];
    PPGameSession *session = [self sessionOfGame:game];
    NSUInteger n = 0;

    [self sendEvent:PPGameEventPaddleHit intValue:0 value:0.5 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxPaddleHit, 0.425f, ++n);

    [self sendEvent:PPGameEventWallHit intValue:0 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxWallHit, 0.32f, ++n);

    [self sendEvent:PPGameEventBrickHit intValue:0 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxWallHit, 0.45f, ++n);

    [self sendEvent:PPGameEventBrickCracked intValue:0 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxBrickCrack, 0.5f, ++n);

    *(int *)PPAppIvarPtr(session, "_combo") = 4;
    [self sendEvent:PPGameEventBrickDestroyed intValue:0 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxBrickBreak, 0.25f, ++n);

    [self sendEvent:PPGameEventPickupSpawned intValue:0 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxPickupSpawn, 0.5f, ++n);

    [self sendEvent:PPGameEventPickupCollected intValue:PPPickupWide value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxPickupCollect, 0.8f, ++n);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Wide paddle collected");

    [self sendEvent:PPGameEventPickupCollected intValue:PPPickupMultiBall value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxPickupCollect, 0.8f, ++n);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Multi-ball collected");

    [self sendEvent:PPGameEventTargetHit intValue:5 value:40.4 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxTargetHit, 0.625f, ++n);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Target hit. 40 points, combo 5.");

    [self scoresOfSession:session][0] = 2;
    [self scoresOfSession:session][1] = 3;
    [self sendEvent:PPGameEventScore intValue:0 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxScore, 0.9f, ++n);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Point for you. 2 to 3.");

    [self sendEvent:PPGameEventScore intValue:1 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxScore, 0.45f, ++n);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Point for the opponent. 2 to 3.");

    [self sendEvent:PPGameEventLifeLost intValue:2 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxLifeLost, 0.6f, ++n);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Life lost. 2 lives left.");

    [self sendEvent:PPGameEventLifeLost intValue:0 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxLifeLost, 0.6f, ++n);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Last life lost.");

    [self sendEvent:PPGameEventLevelCleared intValue:2 value:500 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxScore, 1.0f, ++n);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Level 2 cleared. Bonus 500.");

    [self sendEvent:PPGameEventCountdownTick intValue:3 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxCountdownTick, 1.0f, ++n);

    [self sendEvent:PPGameEventTimeWarning intValue:3 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxTimeWarning, 0.3f, ++n);
    XCTAssertEqualObjects(game.announcements.lastObject, @"3 seconds left");

    NSUInteger announceBefore = game.announcements.count;
    [self sendEvent:PPGameEventTimeWarning intValue:7 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxTimeWarning, 0.7f, ++n);
    XCTAssertEqual(game.announcements.count, announceBefore);

    [self sendEvent:PPGameEventTimeWarning intValue:0 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxTimeWarning, 0.2f, ++n);
    XCTAssertEqual(game.announcements.count, announceBefore);

    [self sendEvent:PPGameEventMatchWon intValue:0 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxMatchWin, 0.0f, ++n);
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _allClear));

    [self sendEvent:PPGameEventMatchLost intValue:0 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxMatchLose, 0.0f, ++n);

    [self sendEvent:PPGameEventTimeUp intValue:0 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxTimeUp, 0.0f, ++n);

    [self sendEvent:PPGameEventPlayerMiss intValue:0 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxLifeLost, 0.22f, ++n);
    XCTAssertEqualObjects(game.announcements.lastObject, @"Missed! Minus 3 seconds.");

    [self sendEvent:PPGameEventBallLaunched intValue:0 value:0 toGame:game];
    PP_ASSERT_LAST_SFX(audio, PPAudioSfxWallHit, 0.55f, ++n);
    [game shutdown];

    // Local 2P score announcements name the player and read the current score.
    game = [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentLocal2P audio:audio];
    session = [self sessionOfGame:game];
    [self scoresOfSession:session][0] = 3;
    [self scoresOfSession:session][1] = 4;
    [self sendEvent:PPGameEventScore intValue:0 value:0 toGame:game];
    XCTAssertEqualObjects(game.announcements.lastObject, @"Player 1 scores. 3 to 4.");
    [self sendEvent:PPGameEventScore intValue:1 value:0 toGame:game];
    XCTAssertEqualObjects(game.announcements.lastObject, @"Player 2 scores. 3 to 4.");
}

#if DEBUG
- (void)testDebugOverlayAccumulatesFPSWhenEnabled {
    PPGameRecordingViewController *game =
        [self makeGameMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI audio:self.audio];
    PPGameView *view = [self viewOfGame:game];
    XCTAssertNil(view.renderer.debugOverlayText);

    PP_APP_SCALAR(game, BOOL, _showDebugOverlay) = YES;
    for (int i = 0; i < 5; i++) [self tickGame:game dt:0.1];
    NSString *text = view.renderer.debugOverlayText;
    XCTAssertNotNil(text);
    XCTAssertTrue([text containsString:@"fps"]);
    XCTAssertTrue([text containsString:@"Ready"]);
    XCTAssertTrue([text containsString:@"src 0"]);

    PP_APP_SCALAR(game, BOOL, _showDebugOverlay) = NO;
    [self tickGame:game dt:0.1];
    XCTAssertNil(view.renderer.debugOverlayText);
}
#endif

@end
