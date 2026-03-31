#import "PPAppTestSupport.h"
#import "PPHowToViewController.h"
#import "PPControls.h"
#import "PPTheme.h"
#import "PPScrollPage.h"

@interface PPHowToViewControllerTests : PPAppTestCase
@end

@implementation PPHowToViewControllerTests

#pragma mark - Helpers

- (PPHowToViewController *)makeHowTo {
    self.store.reduceMotionMode = 1;
    PPHowToViewController *vc = [[PPHowToViewController alloc] init];
    [self makeTestWindowWithController:vc size:NSMakeSize(1060.0, 760.0)];
    PPScrollPageView *page = PP_APP_OBJ(vc, PPScrollPageView *, _page);
    [page layoutSubtreeIfNeeded];
    [page layoutSubtreeIfNeeded];
    [vc.view layoutSubtreeIfNeeded];
    return vc;
}

- (void)layout:(PPHowToViewController *)vc {
    PPScrollPageView *page = PP_APP_OBJ(vc, PPScrollPageView *, _page);
    [page layoutSubtreeIfNeeded];
    [page layoutSubtreeIfNeeded];
    [vc.view layoutSubtreeIfNeeded];
}

#pragma mark - Chrome, cards and reference panels

- (void)testChromeSectionsControlCardsAndReferencePanels {
    PPHowToViewController *vc = [self makeHowTo];
    [self layout:vc];

    NSTextField *title = PPAppLabelWithString(vc.view, @"How to Play");
    XCTAssertNotNil(title);
    XCTAssertEqualObjects(title.accessibilityRole, PPHeadingAccessibilityRole());
    XCTAssertNotNil(PPAppLabelWithString(vc.view,
        @"Every mode works with the keyboard, the mouse, or the camera tracking your whole hand. Pick a control source on the Play screen — or switch it up between matches."));
    XCTAssertNotNil(PPAppLabelWithString(vc.view, @"CONTROLS"));
    XCTAssertNotNil(PPAppLabelWithString(vc.view, @"SHORTCUTS"));
    XCTAssertNotNil(PPAppLabelWithString(vc.view, @"CAMERA TIPS"));
    XCTAssertNotNil(PPAppLabelWithString(vc.view, @"TROUBLESHOOTING"));

    PPScrollPageView *page = PP_APP_OBJ(vc, PPScrollPageView *, _page);
    XCTAssertNotNil(page);
    XCTAssertTrue(page.scrollView.hasVerticalScroller);
    XCTAssertFalse(page.scrollView.hasHorizontalScroller);
    XCTAssertGreaterThan(NSHeight(page.scrollView.documentView.frame), 760.0);

    // Three equal-width control cards with exact copy, options and AX labels.
    NSStackView *cardsRow = PP_APP_OBJ(vc, NSStackView *, _cardsRow);
    XCTAssertNotNil(cardsRow);
    XCTAssertEqual(cardsRow.arrangedSubviews.count, (NSUInteger)3);
    XCTAssertEqual(cardsRow.spacing, 14.0);
    XCTAssertEqual(cardsRow.distribution, NSStackViewDistributionFillEqually);

    NSArray<NSString *> *expectedTitles = @[ @"Keyboard", @"Mouse", @"Hand Camera" ];
    NSArray<NSString *> *expectedSubtitles = @[ @"TACTILE · PRECISE", @"POINT · GLIDE", @"WAVE · PLAY" ];
    NSArray<NSString *> *expectedAX = @[
        @"Keyboard controls. TACTILE · PRECISE",
        @"Mouse controls. POINT · GLIDE",
        @"Hand Camera controls. WAVE · PLAY",
    ];
    NSArray<NSArray<NSArray<NSString *> *> *> *expectedRows = @[
        @[
            @[ @"CLASSIC · BLITZ", @"W / S or ↑ / ↓ to move" ],
            @[ @"BRICK BREAKER", @"A / D or ← / → to move" ],
            @[ @"CLASSIC LOCAL 2P", @"P1: W / S   ·   P2: ↑ / ↓" ],
            @[ @"LAUNCH · PAUSE", @"Space to serve · Esc or P to pause" ],
        ],
        @[
            @[ @"CLASSIC · BLITZ", @"Pointer up / down in the arena" ],
            @[ @"BRICK BREAKER", @"Pointer left / right in the arena" ],
            @[ @"LAUNCH / SERVE", @"Click or press Space" ],
            @[ @"CURSOR", @"Hidden only over the arena" ],
        ],
        @[
            @[ @"CLASSIC · BLITZ", @"Whole hand up / down" ],
            @[ @"BRICK BREAKER", @"Whole hand left / right" ],
            @[ @"TRACKING", @"Mirrored preview · smoothed" ],
            @[ @"HAND LOST", @"Auto-pauses after 2 seconds" ],
        ],
    ];

    CGFloat previousWidth = -1.0;
    for (NSUInteger i = 0; i < 3; i++) {
        NSView *card = cardsRow.arrangedSubviews[i];
        XCTAssertEqualObjects([card valueForKey:@"titleText"], expectedTitles[i]);
        XCTAssertEqualObjects([card valueForKey:@"subtitleText"], expectedSubtitles[i]);
        XCTAssertEqualObjects([card valueForKey:@"rows"], expectedRows[i]);
        XCTAssertEqualObjects(card.accessibilityRole, NSAccessibilityGroupRole);
        XCTAssertEqualObjects(card.accessibilityLabel, expectedAX[i]);
        XCTAssertEqualWithAccuracy(NSHeight(card.frame), 300.0, 0.6);
        // Fill-equally stacking over fractional widths can round adjacent cards
        // to neighboring whole pixels (e.g. 322 vs 323 pt).
        if (i > 0) XCTAssertEqualWithAccuracy(NSWidth(card.frame), previousWidth, 1.5);
        previousWidth = NSWidth(card.frame);
    }

    // Shortcuts, camera tips, troubleshooting panels.
    NSString *shortcutsLabel =
        @"Keyboard shortcuts. Space: Serve or launch immediately. Also resumes from pause. "
        @"Esc  or  P: Pause or resume the match. "
        @"R: Restart the match — available from pause or game over. "
        @"M: Mute or unmute all game audio. "
        @"Cmd + ,: Open Settings from anywhere. "
        @"Tab  ·  Shift+Tab  ·  Return: Move focus between controls, then activate. "
        @"Ctrl+Cmd+F  ·  Cmd+W  ·  Cmd+Q: Enter full screen · close the window · quit. ";
    NSView *shortcuts = PPAppViewWithAccessibilityLabel(vc.view, shortcutsLabel);
    XCTAssertNotNil(shortcuts);
    XCTAssertEqualObjects(shortcuts.accessibilityRole, NSAccessibilityGroupRole);
    XCTAssertEqualWithAccuracy(NSHeight(shortcuts.frame), 228.0, 0.6);

    NSString *tipsLabel =
        @"Camera tips. Even front lighting. Keep your whole hand 40 to 80 centimetres from the camera. "
        @"Keep it fully inside the frame. Use relaxed, steady motion. "
        @"Video is processed locally and never saved or sent.";
    NSView *tips = PPAppViewWithAccessibilityLabel(vc.view, tipsLabel);
    XCTAssertNotNil(tips);
    XCTAssertEqualObjects(tips.accessibilityRole, NSAccessibilityGroupRole);
    XCTAssertEqualWithAccuracy(NSHeight(tips.frame), 156.0, 0.6);

    NSString *troubleLabel =
        @"Troubleshooting. Camera sees no hand: face a window or lamp, keep your whole hand 40 to 80 centimetres away and hold it in view. "
        @"Camera permission is off: enable Pong Pop in System Settings, Privacy and Security, Camera, then reopen Camera Setup. "
        @"No sound: press M to unmute, check the volume sliders, and confirm the audio engine is running in Settings. "
        @"Tracking feels off: re-run the five second calibration or reset it in Camera Setup; calibration is stored per camera.";
    NSView *trouble = PPAppViewWithAccessibilityLabel(vc.view, troubleLabel);
    XCTAssertNotNil(trouble);
    XCTAssertEqualObjects(trouble.accessibilityRole, NSAccessibilityGroupRole);
    XCTAssertEqualWithAccuracy(NSHeight(trouble.frame), 150.0, 0.6);

    // Action buttons.
    PPButton *cameraButton = PP_APP_OBJ(vc, PPButton *, _cameraButton);
    PPButton *playButton = PP_APP_OBJ(vc, PPButton *, _playButton);
    XCTAssertNotNil(cameraButton);
    XCTAssertNotNil(playButton);
    XCTAssertEqualObjects(cameraButton.title, @"Set Up & Calibrate Camera…");
    XCTAssertEqual(cameraButton.style, PPButtonStyleSecondary);
    XCTAssertTrue(cameraButton.hasIcon);
    XCTAssertEqual(cameraButton.icon, PPIconCamera);
    XCTAssertFalse(cameraButton.hero);
    XCTAssertEqualWithAccuracy(NSWidth(cameraButton.frame), 260.0, 0.6);
    XCTAssertEqualWithAccuracy(NSHeight(cameraButton.frame), 46.0, 0.6);

    XCTAssertEqualObjects(playButton.title, @"Start Playing");
    XCTAssertEqual(playButton.style, PPButtonStylePrimary);
    XCTAssertTrue(playButton.hasIcon);
    XCTAssertEqual(playButton.icon, PPIconPlay);
    XCTAssertTrue(playButton.hero);
    XCTAssertEqualWithAccuracy(NSWidth(playButton.frame), 200.0, 0.6);
    XCTAssertEqualWithAccuracy(NSHeight(playButton.frame), 50.0, 0.6);

    NSStackView *actions = (NSStackView *)cameraButton.superview;
    XCTAssertTrue(actions == playButton.superview);
    XCTAssertTrue([actions isKindOfClass:[NSStackView class]]);
    XCTAssertEqual(actions.arrangedSubviews.count, (NSUInteger)2);
    XCTAssertTrue(actions.arrangedSubviews[0] == cameraButton);
    XCTAssertTrue(actions.arrangedSubviews[1] == playButton);
    XCTAssertEqualWithAccuracy(NSHeight(actions.frame), 54.0, 0.6);

    NSBitmapImageRep *rep = [self renderViewToBitmap:vc.view];
    XCTAssertTrue([self bitmapHasDistinctContent:rep]);
}

#pragma mark - Callbacks, focus and reload

- (void)testCallbacksFocusReloadAndViewDidAppear {
    PPHowToViewController *vc = [self makeHowTo];
    [self layout:vc];

    PPButton *cameraButton = PP_APP_OBJ(vc, PPButton *, _cameraButton);
    PPButton *playButton = PP_APP_OBJ(vc, PPButton *, _playButton);

    // Nil callbacks are safe.
    XCTAssertNil(vc.onOpenCameraSetup);
    XCTAssertNil(vc.onBackToPlay);
    XCTAssertTrue([cameraButton activateControl]);
    XCTAssertTrue([playButton activateControl]);

    __block NSInteger cameraCalls = 0;
    __block NSInteger backCalls = 0;
    vc.onOpenCameraSetup = ^{ cameraCalls++; };
    vc.onBackToPlay = ^{ backCalls++; };

    XCTAssertTrue([cameraButton accessibilityPerformPress]);
    XCTAssertEqual(cameraCalls, 1);
    XCTAssertEqual(backCalls, 0);
    [playButton performPress];
    XCTAssertEqual(cameraCalls, 1);
    XCTAssertEqual(backCalls, 1);

    vc.onOpenCameraSetup = nil;
    vc.onBackToPlay = nil;
    [cameraButton performPress];
    [playButton performPress];
    XCTAssertEqual(cameraCalls, 1);
    XCTAssertEqual(backCalls, 1);

    // Focus goes to the primary action.
    NSWindow *window = vc.view.window;
    XCTAssertNotNil(window);
    [vc focusPrimaryButton];
    XCTAssertTrue(window.firstResponder == playButton);

    // Explicit reload and appearance both request a page layout pass.
    PPScrollPageView *page = PP_APP_OBJ(vc, PPScrollPageView *, _page);
    page.needsLayout = NO;
    XCTAssertFalse(page.needsLayout);
    [vc reload];
    XCTAssertTrue(page.needsLayout);

    page.needsLayout = NO;
    [vc viewDidAppear];
    XCTAssertTrue(page.needsLayout);
}

@end
