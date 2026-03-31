#import "PPAppTestSupport.h"
#import "PPRootViewController.h"
#import "PPHomeViewController.h"
#import "PPHighScoresViewController.h"
#import "PPHowToViewController.h"
#import "PPSettingsViewController.h"
#import "PPCameraSetupViewController.h"
#import "PPGameViewController.h"
#import "PPGameView.h"
#import "PPGameChrome.h"
#import "PPGameSession.h"
#import "PPInputManager.h"
#import "PPCameraHandTracker.h"
#import "PPControls.h"
#import "PPTheme.h"
#import <QuartzCore/QuartzCore.h>

@interface PPRootViewController (PPRootTestHooks)
- (void)updateBackdropMotion;
@end

@interface PPRootViewControllerTests : PPAppTestCase
@end

@implementation PPRootViewControllerTests

#pragma mark - Helpers

- (PPRootViewController *)makeRoot {
    // Reduce motion "Always On" keeps drifting orbs and route transitions off.
    self.store.reduceMotionMode = 1;
    PPRootViewController *root = [[PPRootViewController alloc] initWithStore:self.store audio:self.audio];
    [self makeTestWindowWithController:root size:NSMakeSize(1280.0, 820.0)];
    [self addCleanupBlock:^{ [root prepareForTermination]; }];
    [root.view layoutSubtreeIfNeeded];
    [root viewDidLayout];
    return root;
}

- (NSInteger)routeOfRoot:(PPRootViewController *)root {
    return *(NSInteger *)PPAppIvarPtr(root, "_route");
}

- (void)stopGameDisplayLink:(PPGameViewController *)game {
    PPGameView *view = PP_APP_OBJ(game, PPGameView *, _gameView);
    [view stopDisplayLink];
}

#pragma mark - Layout

- (void)testInitialLayoutSidebarBrandOrbsAndChrome {
    PPRootViewController *root = [self makeRoot];
    NSView *rootView = root.view;
    XCTAssertEqualWithAccuracy(NSWidth(rootView.bounds), 1280.0, 0.5);
    XCTAssertEqualWithAccuracy(NSHeight(rootView.bounds), 820.0, 0.5);

    NSView *sidebar = PP_APP_OBJ(root, NSView *, _sidebar);
    NSView *brand = PP_APP_OBJ(root, NSView *, _brand);
    NSView *content = PP_APP_OBJ(root, NSView *, _contentContainer);
    XCTAssertNotNil(sidebar);
    XCTAssertNotNil(brand);
    XCTAssertNotNil(content);
    XCTAssertFalse(sidebar.hidden);
    XCTAssertFalse(content.hidden);
    XCTAssertEqualWithAccuracy(NSMinX(sidebar.frame), 0.0, 0.5);
    XCTAssertEqualWithAccuracy(NSWidth(sidebar.frame), 220.0, 0.5);
    XCTAssertEqualWithAccuracy(NSHeight(sidebar.frame), 820.0, 0.5);

    NSRect brandInRoot = [brand convertRect:brand.bounds toView:rootView];
    XCTAssertEqualWithAccuracy(NSMinX(brandInRoot), 15.0, 0.5);
    XCTAssertEqualWithAccuracy(NSWidth(brandInRoot), 190.0, 0.5);
    XCTAssertEqualWithAccuracy(NSHeight(brandInRoot), 46.0, 0.5);
    XCTAssertEqualWithAccuracy(NSMaxY(brandInRoot), 770.0, 0.5);

    PPButton *navHome = PP_APP_OBJ(root, PPButton *, _navHome);
    PPButton *navHigh = PP_APP_OBJ(root, PPButton *, _navHighScores);
    PPButton *navHow = PP_APP_OBJ(root, PPButton *, _navHowTo);
    PPButton *navSet = PP_APP_OBJ(root, PPButton *, _navSettings);
    XCTAssertEqualObjects(navHome.title, @"Play");
    XCTAssertEqualObjects(navHigh.title, @"High Scores");
    XCTAssertEqualObjects(navHow.title, @"How to Play");
    XCTAssertEqualObjects(navSet.title, @"Settings");
    XCTAssertEqualObjects([navHome accessibilityLabel], @"Play");
    XCTAssertEqualObjects([navHigh accessibilityLabel], @"High Scores");
    XCTAssertEqualObjects([navHow accessibilityLabel], @"How to Play");
    XCTAssertEqualObjects([navSet accessibilityLabel], @"Settings");
    XCTAssertEqualObjects([navHome accessibilityHelp], @"Open the Play screen with the three game modes.");
    XCTAssertEqualObjects([navHigh accessibilityHelp], @"Open the records screen with personal bests for every mode.");
    XCTAssertEqualObjects([navHow accessibilityHelp], @"Open the controls reference and shortcuts.");
    XCTAssertEqualObjects([navSet accessibilityHelp], @"Open audio, gameplay, camera and control settings.");
    XCTAssertTrue(navHome.selected);
    XCTAssertFalse(navHigh.selected);
    XCTAssertFalse(navHow.selected);
    XCTAssertFalse(navSet.selected);
    NSRect homeInRoot = [navHome convertRect:navHome.bounds toView:rootView];
    XCTAssertEqualWithAccuracy(NSWidth(homeInRoot), 190.0, 0.5);
    XCTAssertEqualWithAccuracy(NSHeight(homeInRoot), 46.0, 0.5);
    XCTAssertEqualWithAccuracy(NSMinX(homeInRoot), 15.0, 0.5);
    XCTAssertEqualWithAccuracy(NSMaxY(homeInRoot), 696.0, 0.6);
    NSRect highInRoot = [navHigh convertRect:navHigh.bounds toView:rootView];
    XCTAssertEqualWithAccuracy(NSMaxY(highInRoot), 642.0, 0.6);
    NSRect howInRoot = [navHow convertRect:navHow.bounds toView:rootView];
    XCTAssertEqualWithAccuracy(NSMaxY(howInRoot), 588.0, 0.6);
    NSRect setInRoot = [navSet convertRect:navSet.bounds toView:rootView];
    XCTAssertEqualWithAccuracy(NSMaxY(setInRoot), 534.0, 0.6);

    PPButton *mute = PP_APP_OBJ(root, PPButton *, _muteButton);
    XCTAssertEqualObjects(mute.title, @"Sound: On");
    XCTAssertFalse(mute.selected);
    XCTAssertEqual(mute.icon, PPIconSpeakerOn);
    XCTAssertEqualObjects([mute accessibilityLabel], @"Mute audio");
    XCTAssertEqualObjects([mute accessibilityValue], @"On");
    XCTAssertEqualWithAccuracy(NSWidth(mute.frame), 190.0, 0.5);
    XCTAssertEqualWithAccuracy(NSHeight(mute.frame), 46.0, 0.5);

    NSTextField *version = PPAppLabelWithString(rootView, @"Pong Pop 1.0 (1)");
    XCTAssertNotNil(version);
    XCTAssertEqualWithAccuracy(NSWidth([version alignmentRectForFrame:version.frame]), 190.0, 0.5);
    // Bottom stack sits 18 pt above the sidebar's bottom edge.
    NSRect versionInRoot = [version convertRect:version.bounds toView:rootView];
    XCTAssertEqualWithAccuracy(NSMinY(versionInRoot), 18.0, 0.6);

    XCTAssertEqual([self routeOfRoot:root], 0);
    CAGradientLayer *cyanOrb = PP_APP_OBJ(root, CAGradientLayer *, _orbCyan);
    CAGradientLayer *magentaOrb = PP_APP_OBJ(root, CAGradientLayer *, _orbMagenta);
    XCTAssertNotNil(cyanOrb);
    XCTAssertNotNil(magentaOrb);
    XCTAssertEqual(cyanOrb.type, kCAGradientLayerRadial);
    XCTAssertEqual(magentaOrb.type, kCAGradientLayerRadial);
    XCTAssertEqualWithAccuracy(cyanOrb.bounds.size.width, 820.0, 0.5);
    XCTAssertEqualWithAccuracy(cyanOrb.bounds.size.height, 820.0, 0.5);
    XCTAssertEqualWithAccuracy(cyanOrb.position.x, 1280.0 * 0.88, 0.6);
    XCTAssertEqualWithAccuracy(cyanOrb.position.y, 820.0 * 0.90, 0.6);
    XCTAssertEqualWithAccuracy(magentaOrb.position.x, 1280.0 * 0.30, 0.6);
    XCTAssertEqualWithAccuracy(magentaOrb.position.y, 820.0 * 0.08, 0.6);
    XCTAssertNil([cyanOrb animationForKey:@"pp.driftX"]);
    XCTAssertNil([cyanOrb animationForKey:@"pp.driftY"]);
    XCTAssertNil([magentaOrb animationForKey:@"pp.driftX"]);
    XCTAssertNil([magentaOrb animationForKey:@"pp.driftY"]);
}

#pragma mark - Backdrop motion

- (void)testBackdropMotionFollowsReduceMotionSetting {
    PPRootViewController *root = [self makeRoot];
    CAGradientLayer *cyan = PP_APP_OBJ(root, CAGradientLayer *, _orbCyan);
    CAGradientLayer *magenta = PP_APP_OBJ(root, CAGradientLayer *, _orbMagenta);
    XCTAssertNil([cyan animationForKey:@"pp.driftX"]);
    XCTAssertNil([cyan animationForKey:@"pp.driftY"]);

    // Mode 2 = Off: drifting animations are installed via the store notification.
    self.store.reduceMotionMode = 2;
    CABasicAnimation *cyanX = (CABasicAnimation *)[cyan animationForKey:@"pp.driftX"];
    CABasicAnimation *cyanY = (CABasicAnimation *)[cyan animationForKey:@"pp.driftY"];
    CABasicAnimation *magentaX = (CABasicAnimation *)[magenta animationForKey:@"pp.driftX"];
    CABasicAnimation *magentaY = (CABasicAnimation *)[magenta animationForKey:@"pp.driftY"];
    XCTAssertNotNil(cyanX);
    XCTAssertNotNil(cyanY);
    XCTAssertNotNil(magentaX);
    XCTAssertNotNil(magentaY);

    XCTAssertEqualObjects(cyanX.keyPath, @"transform.translation.x");
    XCTAssertEqualWithAccuracy(cyanX.fromValue ? [cyanX.fromValue doubleValue] : 0.0, -36.0, 0.01);
    XCTAssertEqualWithAccuracy(cyanX.toValue ? [cyanX.toValue doubleValue] : 0.0, 30.0, 0.01);
    XCTAssertEqualWithAccuracy(cyanX.duration, 11.0, 0.01);
    XCTAssertEqualObjects(cyanY.keyPath, @"transform.translation.y");
    XCTAssertEqualWithAccuracy(cyanY.fromValue ? [cyanY.fromValue doubleValue] : 0.0, 16.0, 0.01);
    XCTAssertEqualWithAccuracy(cyanY.toValue ? [cyanY.toValue doubleValue] : 0.0, -14.0, 0.01);
    XCTAssertEqualWithAccuracy(cyanY.duration, 12.5, 0.01);

    XCTAssertEqualWithAccuracy(magentaX.fromValue ? [magentaX.fromValue doubleValue] : 0.0, 34.0, 0.01);
    XCTAssertEqualWithAccuracy(magentaX.toValue ? [magentaX.toValue doubleValue] : 0.0, -28.0, 0.01);
    XCTAssertEqualWithAccuracy(magentaX.duration, 13.0, 0.01);
    XCTAssertEqualWithAccuracy(magentaY.fromValue ? [magentaY.fromValue doubleValue] : 0.0, -20.0, 0.01);
    XCTAssertEqualWithAccuracy(magentaY.toValue ? [magentaY.toValue doubleValue] : 0.0, 18.0, 0.01);
    XCTAssertEqualWithAccuracy(magentaY.duration, 9.5, 0.01);

    for (CABasicAnimation *anim in @[ cyanX, cyanY, magentaX, magentaY ]) {
        XCTAssertTrue(anim.autoreverses);
        XCTAssertFalse(anim.removedOnCompletion);
        XCTAssertTrue(isinf(anim.repeatCount) && anim.repeatCount > 0.0);
    }

    // Calling update repeatedly keeps existing animations in place.
    [root updateBackdropMotion];
    XCTAssertNotNil([cyan animationForKey:@"pp.driftX"]);

    // Mode 1 = Always On: reduce motion removes them.
    self.store.reduceMotionMode = 1;
    XCTAssertNil([cyan animationForKey:@"pp.driftX"]);
    XCTAssertNil([cyan animationForKey:@"pp.driftY"]);
    XCTAssertNil([magenta animationForKey:@"pp.driftX"]);
    XCTAssertNil([magenta animationForKey:@"pp.driftY"]);

    // Turning reduce motion back off re-installs fresh animations.
    self.store.reduceMotionMode = 2;
    XCTAssertNotNil([cyan animationForKey:@"pp.driftX"]);
    XCTAssertNotNil([magenta animationForKey:@"pp.driftY"]);
}

#pragma mark - Mute sync

- (void)testMuteButtonReflectsStoreAndToggles {
    PPRootViewController *root = [self makeRoot];
    PPButton *mute = PP_APP_OBJ(root, PPButton *, _muteButton);
    XCTAssertEqualObjects(mute.title, @"Sound: On");
    XCTAssertFalse(mute.selected);
    XCTAssertEqual(mute.icon, PPIconSpeakerOn);
    XCTAssertEqualObjects([mute accessibilityLabel], @"Mute audio");
    XCTAssertEqualObjects([mute accessibilityValue], @"On");

    [mute performPress];
    XCTAssertTrue(self.store.muted);
    XCTAssertEqualObjects(mute.title, @"Sound: Muted");
    XCTAssertTrue(mute.selected);
    XCTAssertEqual(mute.icon, PPIconSpeakerOff);
    XCTAssertEqualObjects([mute accessibilityLabel], @"Mute audio");
    XCTAssertEqualObjects([mute accessibilityValue], @"Muted");

    [root toggleMute];
    XCTAssertFalse(self.store.muted);
    XCTAssertEqualObjects(mute.title, @"Sound: On");
    XCTAssertFalse(mute.selected);
    XCTAssertEqual(mute.icon, PPIconSpeakerOn);
    XCTAssertEqualObjects([mute accessibilityValue], @"On");

    // External store writes refresh the sidebar button through notifications.
    self.store.muted = YES;
    XCTAssertEqualObjects(mute.title, @"Sound: Muted");
    XCTAssertTrue(mute.selected);
    XCTAssertEqual(mute.icon, PPIconSpeakerOff);
    XCTAssertEqualObjects([mute accessibilityValue], @"Muted");
    [root toggleMute];
    XCTAssertFalse(self.store.muted);
    XCTAssertEqualObjects(mute.title, @"Sound: On");
    XCTAssertFalse(mute.selected);
}

#pragma mark - Menu routes

- (void)testMenuRoutesSwitchContentAndSidebarSelection {
    PPRootViewController *root = [self makeRoot];
    NSView *rootView = root.view;
    NSView *sidebar = PP_APP_OBJ(root, NSView *, _sidebar);
    NSView *content = PP_APP_OBJ(root, NSView *, _contentContainer);
    PPButton *navHome = PP_APP_OBJ(root, PPButton *, _navHome);
    PPButton *navHigh = PP_APP_OBJ(root, PPButton *, _navHighScores);
    PPButton *navHow = PP_APP_OBJ(root, PPButton *, _navHowTo);
    PPButton *navSet = PP_APP_OBJ(root, PPButton *, _navSettings);

    XCTAssertEqual([self routeOfRoot:root], 0);
    XCTAssertFalse(sidebar.hidden);
    XCTAssertFalse(content.hidden);
    XCTAssertTrue(navHome.selected);
    XCTAssertFalse(navHigh.selected);
    XCTAssertFalse(navHow.selected);
    XCTAssertFalse(navSet.selected);

    PPHomeViewController *home = PP_APP_OBJ(root, PPHomeViewController *, _home);
    XCTAssertNotNil(home);
    XCTAssertTrue(PP_APP_OBJ(root, NSViewController *, _currentMenuChild) == home);
    XCTAssertTrue(home.parentViewController == root);
    XCTAssertTrue(home.view.superview == content);
    NSRect homeInRoot = [home.view convertRect:home.view.bounds toView:rootView];
    XCTAssertEqualWithAccuracy(NSMinX(homeInRoot), 220.0, 0.6);
    XCTAssertEqualWithAccuracy(NSWidth(homeInRoot), 1060.0, 0.6);
    XCTAssertEqualWithAccuracy(NSHeight(homeInRoot), 820.0, 0.6);

    [root showHighScores];
    XCTAssertEqual([self routeOfRoot:root], 1);
    XCTAssertFalse(navHome.selected);
    XCTAssertTrue(navHigh.selected);
    XCTAssertFalse(navHow.selected);
    XCTAssertFalse(navSet.selected);
    PPHighScoresViewController *high = PP_APP_OBJ(root, PPHighScoresViewController *, _highScores);
    XCTAssertNotNil(high);
    XCTAssertTrue(PP_APP_OBJ(root, NSViewController *, _currentMenuChild) == high);
    XCTAssertNotNil(high.parentViewController);
    XCTAssertTrue(high.view.superview == content);
    XCTAssertNil(home.parentViewController);
    XCTAssertNil(home.view.superview);
    XCTAssertFalse(sidebar.hidden);
    XCTAssertFalse(content.hidden);
    [root.view layoutSubtreeIfNeeded];
    NSRect highInRoot = [high.view convertRect:high.view.bounds toView:rootView];
    XCTAssertEqualWithAccuracy(NSMinX(highInRoot), 220.0, 0.6);
    XCTAssertEqualWithAccuracy(NSWidth(highInRoot), 1060.0, 0.6);

    [root showHowToPlay];
    XCTAssertEqual([self routeOfRoot:root], 2);
    XCTAssertTrue(navHow.selected);
    XCTAssertFalse(navHigh.selected);
    PPHowToViewController *howTo = PP_APP_OBJ(root, PPHowToViewController *, _howTo);
    XCTAssertNotNil(howTo);
    XCTAssertTrue(PP_APP_OBJ(root, NSViewController *, _currentMenuChild) == howTo);
    XCTAssertNil(high.parentViewController);
    XCTAssertTrue(howTo.view.superview == content);

    [root showSettings];
    XCTAssertEqual([self routeOfRoot:root], 3);
    XCTAssertTrue(navSet.selected);
    XCTAssertFalse(navHow.selected);
    PPSettingsViewController *settings = PP_APP_OBJ(root, PPSettingsViewController *, _settings);
    XCTAssertNotNil(settings);
    XCTAssertTrue(PP_APP_OBJ(root, NSViewController *, _currentMenuChild) == settings);
    XCTAssertNil(howTo.parentViewController);
    XCTAssertTrue(settings.view.superview == content);
    XCTAssertNotNil(PPAppLabelWithString(settings.view, @"Settings"));

    [root showHome];
    XCTAssertEqual([self routeOfRoot:root], 0);
    XCTAssertTrue(navHome.selected);
    XCTAssertFalse(navSet.selected);
    XCTAssertTrue(PP_APP_OBJ(root, NSViewController *, _currentMenuChild) == home);
    XCTAssertNotNil(home.parentViewController);
    XCTAssertTrue(home.view.superview == content);
    XCTAssertNil(settings.parentViewController);

    // Selecting the current route is harmless.
    [root showHome];
    XCTAssertEqual([self routeOfRoot:root], 0);
    XCTAssertTrue(PP_APP_OBJ(root, NSViewController *, _currentMenuChild) == home);
    XCTAssertEqual(root.childViewControllers.count, (NSUInteger)1);
}

#pragma mark - Game lifecycle

- (void)testStartGameHidesSidebarAndTeardownRestoresMenu {
    PPRootViewController *root = [self makeRoot];
    NSView *sidebar = PP_APP_OBJ(root, NSView *, _sidebar);
    NSView *content = PP_APP_OBJ(root, NSView *, _contentContainer);
    CAGradientLayer *orbCyan = PP_APP_OBJ(root, CAGradientLayer *, _orbCyan);
    CAGradientLayer *orbMagenta = PP_APP_OBJ(root, CAGradientLayer *, _orbMagenta);
    PPButton *navHome = PP_APP_OBJ(root, PPButton *, _navHome);
    PPButton *navHigh = PP_APP_OBJ(root, PPButton *, _navHighScores);
    PPHomeViewController *home = PP_APP_OBJ(root, PPHomeViewController *, _home);
    self.store.difficulty = PPDifficultyEasy;
    self.store.controlSource = PPControlSourceKeyboard;
    XCTAssertFalse(root.isInGame);

    [root debugStartGameWithMode:PPGameModeClassic
                      difficulty:PPDifficultyHard
                        opponent:PPOpponentLocal2P];
    XCTAssertTrue(root.isInGame);
    PPGameViewController *game = [root debugGameViewController];
    XCTAssertNotNil(game);
    [self stopGameDisplayLink:game];
    XCTAssertEqual([self routeOfRoot:root], 4);
    XCTAssertEqual(game.mode, PPGameModeClassic);
    XCTAssertEqual(game.difficulty, PPDifficultyHard);
    XCTAssertEqual(game.opponent, PPOpponentLocal2P);
    XCTAssertTrue(game.store == self.store);
    XCTAssertTrue(game.audio == self.audio);
    XCTAssertTrue(game.parentViewController == root);
    XCTAssertNotNil(game.view.superview);
    XCTAssertTrue(sidebar.hidden);
    XCTAssertTrue(content.hidden);
    XCTAssertTrue(orbCyan.hidden);
    XCTAssertTrue(orbMagenta.hidden);
    XCTAssertFalse(navHome.selected);
    XCTAssertFalse(navHigh.selected);
    // The menu stays parented under the hidden content container so returning
    // to the menu is instant and preserves the selected Play mode.
    XCTAssertTrue(home.parentViewController == root);
    XCTAssertTrue(home.view.superview == content);
    XCTAssertTrue(PP_APP_OBJ(root, NSViewController *, _currentMenuChild) == home);
    [root.view layoutSubtreeIfNeeded];
    NSRect gameInRoot = [game.view convertRect:game.view.bounds toView:root.view];
    XCTAssertEqualWithAccuracy(NSMinX(gameInRoot), 0.0, 0.6);
    XCTAssertEqualWithAccuracy(NSMinY(gameInRoot), 0.0, 0.6);
    XCTAssertEqualWithAccuracy(NSWidth(gameInRoot), 1280.0, 0.6);
    XCTAssertEqualWithAccuracy(NSHeight(gameInRoot), 820.0, 0.6);

    [root handleBackToMenu];
    XCTAssertFalse(root.isInGame);
    XCTAssertNil([root debugGameViewController]);
    XCTAssertEqual([self routeOfRoot:root], 0);
    XCTAssertFalse(sidebar.hidden);
    XCTAssertFalse(content.hidden);
    XCTAssertFalse(orbCyan.hidden);
    XCTAssertFalse(orbMagenta.hidden);
    XCTAssertTrue(navHome.selected);
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _shutdown));
    XCTAssertNil(game.view.superview);
    XCTAssertNil(game.parentViewController);
    XCTAssertTrue(PP_APP_OBJ(root, NSViewController *, _currentMenuChild) == home);
    XCTAssertNotNil(home.parentViewController);
    XCTAssertTrue(home.view.superview == content);
}

- (void)testCommandsLaunchPauseRestartMuteAndQuitFlow {
    PPRootViewController *root = [self makeRoot];
    [root debugSelectHomeMode:PPGameModeBreakout];
    PPHomeViewController *home = PP_APP_OBJ(root, PPHomeViewController *, _home);
    XCTAssertEqual(home.selectedMode, PPGameModeBreakout);

    // On Home, Play/Pause launches the selected mode with current settings.
    [root handlePauseOrPlay];
    XCTAssertTrue(root.isInGame);
    PPGameViewController *game = [root debugGameViewController];
    XCTAssertNotNil(game);
    [self stopGameDisplayLink:game];
    XCTAssertEqual(game.mode, PPGameModeBreakout);
    XCTAssertEqual(game.opponent, PPOpponentAI);
    XCTAssertEqual(game.difficulty, self.store.difficulty);

    PPGameSession *session = PP_APP_OBJ(game, PPGameSession *, _session);
    XCTAssertEqual(session.state, PPGameStateReady);

    [root handlePauseOrPlay];
    XCTAssertEqual(session.state, PPGameStatePaused);
    [root handlePauseOrPlay];
    XCTAssertEqual(session.state, PPGameStateReady);

    // Space launches from Ready; Restart is ignored mid-rally.
    NSEvent *space = PPAppKeyEvent(NSEventTypeKeyDown, PPKeySpace, @" ", 0);
    [game keyDown:space];
    XCTAssertEqual(session.state, PPGameStatePlaying);
    [root handleRestart];
    XCTAssertEqual(session.state, PPGameStatePlaying);

    // Esc pauses; Restart resets to Ready with a fresh match.
    NSEvent *esc = PPAppKeyEvent(NSEventTypeKeyDown, PPKeyEscape, @"\x1b", 0);
    [game keyDown:esc];
    XCTAssertEqual(session.state, PPGameStatePaused);
    [root handleRestart];
    XCTAssertEqual(session.state, PPGameStateReady);
    XCTAssertEqual(game.mode, PPGameModeBreakout);

    // Mute commands delegate to the active game.
    XCTAssertFalse(self.store.muted);
    [root toggleMute];
    XCTAssertTrue(self.store.muted);
    [root toggleMute];
    XCTAssertFalse(self.store.muted);

    [root handleBackToMenu];
    XCTAssertFalse(root.isInGame);
    XCTAssertEqual([self routeOfRoot:root], 0);

    // Home commands are safe no-ops for restart; Play launches again.
    [root handleRestart];
    XCTAssertFalse(root.isInGame);
    [root showHighScores];
    [root handleBackToMenu];
    XCTAssertEqual([self routeOfRoot:root], 0);
    XCTAssertFalse(root.isInGame);
    [root handlePauseOrPlay];
    XCTAssertTrue(root.isInGame);
    PPGameViewController *second = [root debugGameViewController];
    XCTAssertNotNil(second);
    [self stopGameDisplayLink:second];
    XCTAssertEqual(second.mode, PPGameModeBreakout);
    [root prepareForTermination];
    XCTAssertFalse(root.isInGame);
}

#pragma mark - Camera setup sheet

- (void)testCameraSheetPausesMusicBlocksNavigationAndCloses {
    PPRootViewController *root = [self makeRoot];
    NSWindow *window = root.view.window;
    XCTAssertFalse([root debugIsCameraSheetPresented]);

    [root presentCameraSetup];
    XCTAssertTrue([root debugIsCameraSheetPresented]);
    PPCameraSetupViewController *sheet = PP_APP_OBJ(root, PPCameraSetupViewController *, _cameraSheet);
    XCTAssertNotNil(sheet);
    XCTAssertTrue(sheet.store == self.store);
    XCTAssertNotNil(sheet.onClose);
    XCTAssertTrue(self.audio.paused);
    XCTAssertEqual([self routeOfRoot:root], 0);

    // Let the sheet lifecycle run; a second presentation or navigation is ignored.
    PPAppSpinRunLoop(0.05);
    PPCameraSetupViewController *again = PP_APP_OBJ(root, PPCameraSetupViewController *, _cameraSheet);
    XCTAssertTrue(again == sheet);
    [root presentCameraSetup];
    XCTAssertTrue(PP_APP_OBJ(root, PPCameraSetupViewController *, _cameraSheet) == sheet);
    [root showHome];
    [root showSettings];
    XCTAssertEqual([self routeOfRoot:root], 0);
    [root debugStartGameWithMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI];
    XCTAssertFalse(root.isInGame);

    // Closing via Done clears the sheet, restores audio and stops capture.
    PPButton *done = PPAppButtonWithTitle(sheet.view, @"Done");
    XCTAssertNotNil(done);
    XCTAssertEqualObjects([done accessibilityHelp], @"Close Camera Setup and return to the game.");
    [done performPress];
    XCTAssertFalse([root debugIsCameraSheetPresented]);
    XCTAssertNil(PP_APP_OBJ(root, PPCameraSetupViewController *, _cameraSheet));
    XCTAssertFalse(self.audio.paused);
    BOOL detached = PPAppSpinUntil(^BOOL {
        return window.attachedSheet == nil;
    }, 2.0);
    XCTAssertTrue(detached);
    PPCameraHandTracker *tracker = PP_APP_OBJ(sheet, PPCameraHandTracker *, _tracker);
    XCTAssertNotNil(tracker);
    XCTAssertFalse(tracker.isRunning);
    XCTAssertNil(PP_APP_OBJ(sheet, NSTimer *, _timer));

    // Termination also closes a presented sheet and restores audio.
    [root presentCameraSetup];
    XCTAssertTrue([root debugIsCameraSheetPresented]);
    XCTAssertTrue(self.audio.paused);
    [root prepareForTermination];
    XCTAssertFalse([root debugIsCameraSheetPresented]);
    XCTAssertFalse(self.audio.paused);
    PPAppSpinUntil(^BOOL {
        return window.attachedSheet == nil;
    }, 2.0);
    XCTAssertFalse(root.isInGame);
}

#pragma mark - Focus

- (void)testFocusCurrentScreenMovesFirstResponderPerRoute {
    PPRootViewController *root = [self makeRoot];
    NSWindow *window = root.view.window;

    [root focusCurrentScreen];
    PPHomeViewController *home = PP_APP_OBJ(root, PPHomeViewController *, _home);
    PPButton *homePlay = PP_APP_OBJ(home, PPButton *, _playButton);
    XCTAssertTrue(window.firstResponder == homePlay);

    [root showHighScores];
    [root focusCurrentScreen];
    PPHighScoresViewController *high = PP_APP_OBJ(root, PPHighScoresViewController *, _highScores);
    PPButton *highPlay = PP_APP_OBJ(high, PPButton *, _playButton);
    XCTAssertTrue(window.firstResponder == highPlay);

    [root showHowToPlay];
    [root focusCurrentScreen];
    PPHowToViewController *howTo = PP_APP_OBJ(root, PPHowToViewController *, _howTo);
    PPButton *howToPlay = PP_APP_OBJ(howTo, PPButton *, _playButton);
    XCTAssertTrue(window.firstResponder == howToPlay);

    [root showSettings];
    [root focusCurrentScreen];
    PPSettingsViewController *settings = PP_APP_OBJ(root, PPSettingsViewController *, _settings);
    PPSlider *master = PP_APP_OBJ(settings, PPSlider *, _masterSlider);
    XCTAssertTrue(window.firstResponder == master);

    [root showHome];
    [root focusCurrentScreen];
    XCTAssertTrue(window.firstResponder == homePlay);
}

#pragma mark - Keyboard shortcuts

- (void)testKeyboardShortcutsForSettingsMuteAndEscape {
    PPRootViewController *root = [self makeRoot];
    PPButton *navSet = PP_APP_OBJ(root, PPButton *, _navSettings);

    // Cmd+, opens Settings from any menu screen.
    NSEvent *cmdComma = PPAppKeyEvent(NSEventTypeKeyDown, 43, @",", NSEventModifierFlagCommand);
    [root keyDown:cmdComma];
    XCTAssertEqual([self routeOfRoot:root], 3);
    XCTAssertTrue(navSet.selected);

    // Esc returns Home from Settings, High Scores and How to Play.
    NSEvent *esc = PPAppKeyEvent(NSEventTypeKeyDown, PPKeyEscape, @"\x1b", 0);
    [root keyDown:esc];
    XCTAssertEqual([self routeOfRoot:root], 0);

    [root showHighScores];
    [root keyDown:esc];
    XCTAssertEqual([self routeOfRoot:root], 0);

    [root showHowToPlay];
    [root keyDown:esc];
    XCTAssertEqual([self routeOfRoot:root], 0);

    [root showSettings];
    [root cancelOperation:nil];
    XCTAssertEqual([self routeOfRoot:root], 0);

    [root showHowToPlay];
    [root cancelOperation:nil];
    XCTAssertEqual([self routeOfRoot:root], 0);

    // M toggles mute while on menu screens.
    XCTAssertFalse(self.store.muted);
    NSEvent *m = PPAppKeyEvent(NSEventTypeKeyDown, PPKeyM, @"m", 0);
    [root keyDown:m];
    XCTAssertTrue(self.store.muted);
    [root keyDown:m];
    XCTAssertFalse(self.store.muted);
}

@end
