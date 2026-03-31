#import "PPAppTestSupport.h"
#import "PPSettingsViewController.h"
#import "PPControls.h"
#import "PPTheme.h"
#import "PPScrollPage.h"
#import "PPCameraHandTracker.h"
#import "PPInputManager.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>
#import <math.h>

#pragma mark - Camera class-method stubs

static AVAuthorizationStatus sPPSettingsTestAuthStatus = AVAuthorizationStatusNotDetermined;
static BOOL sPPSettingsTestSyntheticEnabled = NO;
static BOOL sPPSettingsTestStubsInstalled = NO;
static Method sPPSettingsTestOrigAuthMethod = NULL;
static Method sPPSettingsTestStubAuthMethod = NULL;
static Method sPPSettingsTestOrigSynthMethod = NULL;
static Method sPPSettingsTestStubSynthMethod = NULL;

@interface PPCameraHandTracker (PPSettingsTestOverrides)
+ (AVAuthorizationStatus)pptest_authorizationStatus;
+ (BOOL)pptest_syntheticCameraEnabled;
@end

@implementation PPCameraHandTracker (PPSettingsTestOverrides)
+ (AVAuthorizationStatus)pptest_authorizationStatus {
    return sPPSettingsTestAuthStatus;
}
+ (BOOL)pptest_syntheticCameraEnabled {
    return sPPSettingsTestSyntheticEnabled;
}
@end

@interface PPSettingsViewController (PPSettingsTestHooks)
- (void)refreshAudioStatus;
- (void)refreshCameraAuthStatus;
- (void)reloadCameraPopup;
- (void)cameraDeviceChanged:(id)sender;
- (void)applicationDidBecomeActive:(NSNotification *)note;
@end

@interface PPSettingsViewControllerTests : PPAppTestCase
@end

@implementation PPSettingsViewControllerTests

#pragma mark - Helpers

- (PPSettingsViewController *)makeSettings {
    PPSettingsViewController *vc = [[PPSettingsViewController alloc] initWithStore:self.store audio:self.audio];
    [self makeTestWindowWithController:vc size:NSMakeSize(1060.0, 760.0)];
    [vc.view layoutSubtreeIfNeeded];
    [vc.view layoutSubtreeIfNeeded];
    return vc;
}

- (void)installCameraStubsAuth:(AVAuthorizationStatus)auth synthetic:(BOOL)synthetic {
    sPPSettingsTestAuthStatus = auth;
    sPPSettingsTestSyntheticEnabled = synthetic;
    if (sPPSettingsTestStubsInstalled) return;

    Class cls = [PPCameraHandTracker class];
    Method origAuth = class_getClassMethod(cls, @selector(authorizationStatus));
    Method stubAuth = class_getClassMethod(cls, @selector(pptest_authorizationStatus));
    Method origSynth = class_getClassMethod(cls, @selector(syntheticCameraEnabled));
    Method stubSynth = class_getClassMethod(cls, @selector(pptest_syntheticCameraEnabled));
    NSCAssert(origAuth && stubAuth && origSynth && stubSynth, @"Missing PPCameraHandTracker class methods for test stubs");
    sPPSettingsTestOrigAuthMethod = origAuth;
    sPPSettingsTestStubAuthMethod = stubAuth;
    sPPSettingsTestOrigSynthMethod = origSynth;
    sPPSettingsTestStubSynthMethod = stubSynth;
    method_exchangeImplementations(origAuth, stubAuth);
    method_exchangeImplementations(origSynth, stubSynth);
    sPPSettingsTestStubsInstalled = YES;

    [self addCleanupBlock:^{
        if (!sPPSettingsTestStubsInstalled) return;
        method_exchangeImplementations(sPPSettingsTestOrigAuthMethod, sPPSettingsTestStubAuthMethod);
        method_exchangeImplementations(sPPSettingsTestOrigSynthMethod, sPPSettingsTestStubSynthMethod);
        sPPSettingsTestOrigAuthMethod = NULL;
        sPPSettingsTestStubAuthMethod = NULL;
        sPPSettingsTestOrigSynthMethod = NULL;
        sPPSettingsTestStubSynthMethod = NULL;
        sPPSettingsTestStubsInstalled = NO;
    }];
}

- (void)layout:(PPSettingsViewController *)vc {
    PPScrollPageView *page = PP_APP_OBJ(vc, PPScrollPageView *, _page);
    [page layoutSubtreeIfNeeded];
    [page layoutSubtreeIfNeeded];
    [vc.view layoutSubtreeIfNeeded];
}

#pragma mark - Default chrome, rows, controls and synthetic status

- (void)testDefaultChromeRowsControlsAndSyntheticCameraStatus {
    PPSettingsViewController *vc = [self makeSettings];
    [self layout:vc];

    NSTextField *title = PPAppLabelWithString(vc.view, @"Settings");
    XCTAssertNotNil(title);
    XCTAssertEqualObjects(title.accessibilityRole, PPHeadingAccessibilityRole());
    XCTAssertNotNil(PPAppLabelWithString(vc.view,
        @"Tune the sound, motion, controls and camera. Changes apply immediately and are saved automatically."));
    XCTAssertNotNil(PPAppLabelWithString(vc.view, @"AUDIO"));
    XCTAssertNotNil(PPAppLabelWithString(vc.view, @"GAMEPLAY"));
    XCTAssertNotNil(PPAppLabelWithString(vc.view, @"CAMERA & CONTROLS"));
    XCTAssertNotNil(PPAppLabelWithString(vc.view, @"ABOUT"));

    PPScrollPageView *page = PP_APP_OBJ(vc, PPScrollPageView *, _page);
    XCTAssertNotNil(page);
    XCTAssertTrue(page.scrollView.hasVerticalScroller);
    XCTAssertFalse(page.scrollView.hasHorizontalScroller);
    XCTAssertGreaterThan(NSHeight(page.scrollView.documentView.frame), 760.0);

    // Every row title exists.
    NSArray<NSString *> *rowTitles = @[
        @"Master volume", @"Music", @"Sound effects", @"Mute", @"Audio engine",
        @"Default difficulty", @"Reduce motion", @"Reset records",
        @"Default control source", @"Camera device", @"Camera setup",
        @"Show tracking preview during play", @"Camera permission", @"Privacy",
        @"Pong Pop", @"Built natively", @"Controls reference",
    ];
    for (NSString *rowTitle in rowTitles) {
        XCTAssertNotNil(PPAppLabelWithString(vc.view, rowTitle), @"Missing row title %@", rowTitle);
    }

    // Audio sliders and percentage labels.
    PPSlider *master = PP_APP_OBJ(vc, PPSlider *, _masterSlider);
    PPSlider *music = PP_APP_OBJ(vc, PPSlider *, _musicSlider);
    PPSlider *sfx = PP_APP_OBJ(vc, PPSlider *, _sfxSlider);
    NSTextField *masterValue = PP_APP_OBJ(vc, NSTextField *, _masterValueLabel);
    NSTextField *musicValue = PP_APP_OBJ(vc, NSTextField *, _musicValueLabel);
    NSTextField *sfxValue = PP_APP_OBJ(vc, NSTextField *, _sfxValueLabel);

    XCTAssertEqualObjects(master.accessibilityLabel, @"Master volume");
    XCTAssertEqualObjects(music.accessibilityLabel, @"Music volume");
    XCTAssertEqualObjects(sfx.accessibilityLabel, @"Sound effects volume");
    XCTAssertEqualObjects([master accessibilityRole], NSAccessibilitySliderRole);
    XCTAssertEqualWithAccuracy(master.value, 80.0, 0.001);
    XCTAssertEqualWithAccuracy(music.value, 80.0, 0.001);
    XCTAssertEqualWithAccuracy(sfx.value, 85.0, 0.001);
    XCTAssertEqualWithAccuracy([master.accessibilityValue doubleValue], 80.0, 0.001);
    XCTAssertEqualWithAccuracy(NSWidth([master alignmentRectForFrame:master.frame]), 220.0, 0.6);
    XCTAssertEqualWithAccuracy(NSWidth([music alignmentRectForFrame:music.frame]), 220.0, 0.6);
    XCTAssertEqualWithAccuracy(NSWidth([sfx alignmentRectForFrame:sfx.frame]), 220.0, 0.6);
    XCTAssertEqualWithAccuracy(NSWidth([masterValue alignmentRectForFrame:masterValue.frame]), 46.0, 0.6);
    XCTAssertEqualWithAccuracy(NSWidth([musicValue alignmentRectForFrame:musicValue.frame]), 46.0, 0.6);
    XCTAssertEqualWithAccuracy(NSWidth([sfxValue alignmentRectForFrame:sfxValue.frame]), 46.0, 0.6);
    XCTAssertEqualObjects(masterValue.stringValue, @"80%");
    XCTAssertEqualObjects(musicValue.stringValue, @"80%");
    XCTAssertEqualObjects(sfxValue.stringValue, @"85%");
    XCTAssertEqual(masterValue.alignment, NSTextAlignmentRight);

    // Mute toggle.
    PPToggleSwitch *muteToggle = PP_APP_OBJ(vc, PPToggleSwitch *, _muteToggle);
    XCTAssertNotNil(muteToggle);
    XCTAssertEqualObjects(muteToggle.accessibilityLabel, @"Mute all audio");
    XCTAssertEqualObjects(muteToggle.accessibilityRole, NSAccessibilityCheckBoxRole);
    XCTAssertFalse(muteToggle.isOn);
    XCTAssertEqualObjects(muteToggle.accessibilityValue, @0);
    XCTAssertEqual([muteToggle intrinsicContentSize].width, 54.0);
    XCTAssertEqual([muteToggle intrinsicContentSize].height, 32.0);

    // Segmented controls.
    PPSegmentedControl *difficulty = PP_APP_OBJ(vc, PPSegmentedControl *, _difficultyControl);
    PPSegmentedControl *motion = PP_APP_OBJ(vc, PPSegmentedControl *, _reduceMotionControl);
    PPSegmentedControl *source = PP_APP_OBJ(vc, PPSegmentedControl *, _sourceControl);

    XCTAssertEqualObjects(difficulty.accessibilityLabel, @"Default difficulty");
    XCTAssertEqualObjects(difficulty.accessibilityRole, NSAccessibilityRadioGroupRole);
    XCTAssertEqualObjects(difficulty.items, (@[ @"Easy", @"Normal", @"Hard" ]));
    XCTAssertEqual(difficulty.selectedIndex, 1);
    XCTAssertEqualObjects(difficulty.accessibilityValue, @"Normal");
    XCTAssertEqualWithAccuracy(NSWidth(difficulty.frame), 276.0, 0.6);

    XCTAssertEqualObjects(motion.accessibilityLabel, @"Reduce motion");
    XCTAssertEqualObjects(motion.accessibilityRole, NSAccessibilityRadioGroupRole);
    XCTAssertEqualObjects(motion.items, (@[ @"Follow System", @"Always On", @"Off" ]));
    XCTAssertEqual(motion.selectedIndex, 0);
    XCTAssertEqualObjects(motion.accessibilityValue, @"Follow System");
    XCTAssertEqualWithAccuracy(NSWidth(motion.frame), 318.0, 0.6);

    XCTAssertEqualObjects(source.accessibilityLabel, @"Default control source");
    XCTAssertEqualObjects(source.accessibilityRole, NSAccessibilityRadioGroupRole);
    XCTAssertEqualObjects(source.items, (@[ @"Keyboard", @"Mouse", @"Camera" ]));
    XCTAssertEqual(source.selectedIndex, 0);
    XCTAssertEqualObjects(source.accessibilityValue, @"Keyboard");
    XCTAssertEqualWithAccuracy(NSWidth(source.frame), 318.0, 0.6);

    // Camera popup defaults to System Default.
    NSPopUpButton *popup = PP_APP_OBJ(vc, NSPopUpButton *, _cameraPopup);
    XCTAssertNotNil(popup);
    XCTAssertEqualObjects(popup.accessibilityLabel, @"Camera device");
    XCTAssertEqualWithAccuracy(NSWidth(popup.frame), 270.0, 0.6);
    XCTAssertGreaterThanOrEqual(popup.numberOfItems, 1);
    XCTAssertEqualObjects([popup itemTitleAtIndex:0], @"System Default");
    XCTAssertEqual(popup.indexOfSelectedItem, 0);
    NSArray *ids = PP_APP_OBJ(vc, NSArray *, _cameraDeviceIDs);
    XCTAssertGreaterThanOrEqual(ids.count, (NSUInteger)1);
    XCTAssertTrue(ids.firstObject == [NSNull null]);
    XCTAssertNil(self.store.cameraDeviceID);

    // Preview toggle and privacy button.
    PPToggleSwitch *preview = PP_APP_OBJ(vc, PPToggleSwitch *, _previewToggle);
    XCTAssertEqualObjects(preview.accessibilityLabel, @"Show tracking preview during play");
    XCTAssertEqualObjects(preview.accessibilityRole, NSAccessibilityCheckBoxRole);
    XCTAssertFalse(preview.isOn);
    XCTAssertEqualObjects(preview.accessibilityValue, @0);

    PPButton *privacy = PP_APP_OBJ(vc, PPButton *, _privacyButton);
    XCTAssertEqualObjects(privacy.title, @"Open Privacy Settings");
    XCTAssertEqual(privacy.style, PPButtonStyleSecondary);
    XCTAssertTrue(privacy.isCompact);
    XCTAssertTrue(privacy.hasIcon);
    XCTAssertEqual(privacy.icon, PPIconGear);

    // Debug synthetic camera message overrides authorization in the test host.
    NSTextField *authLabel = PP_APP_OBJ(vc, NSTextField *, _cameraAuthLabel);
    XCTAssertEqualObjects(authLabel.stringValue,
        @"Synthetic camera is active for this Debug session (-PPSimulateCamera YES); no real camera is used.");
    XCTAssertTrue([authLabel.textColor isEqual:[PPTheme cyan]]);
    XCTAssertTrue(privacy.hidden);

    // Audio is not running in the isolated test engine.
    NSTextField *audioStatus = PP_APP_OBJ(vc, NSTextField *, _audioStatusLabel);
    XCTAssertEqualObjects(audioStatus.stringValue, @"Not running");
    XCTAssertTrue([audioStatus.textColor isEqual:[PPTheme textMuted]]);

    // Reset row copy and danger button; never press it in automated tests.
    id resetRow = PP_APP_OBJ(vc, id, _resetRow);
    NSTextField *resetSubtitle = [resetRow valueForKey:@"subtitleLabel"];
    XCTAssertEqualObjects(resetSubtitle.stringValue,
        @"Clears wins, losses, best rallies, high scores and best combos. Settings and camera calibration are kept.");
    PPButton *reset = PPAppButtonWithTitle(vc.view, @"Reset Records…");
    XCTAssertNotNil(reset);
    XCTAssertEqual(reset.style, PPButtonStyleDanger);
    XCTAssertTrue(reset.isCompact);
    XCTAssertTrue(reset.hasIcon);
    XCTAssertEqual(reset.icon, PPIconRestart);
    XCTAssertEqualObjects([reset accessibilityHelp],
        @"Asks for confirmation, then clears all high scores and win records.");

    // Action buttons and version row.
    PPButton *setup = PPAppButtonWithTitle(vc.view, @"Set Up & Calibrate Camera…");
    XCTAssertNotNil(setup);
    XCTAssertEqual(setup.style, PPButtonStyleSecondary);
    XCTAssertTrue(setup.isCompact);
    XCTAssertEqual(setup.icon, PPIconCamera);
    PPButton *howTo = PPAppButtonWithTitle(vc.view, @"How to Play & Shortcuts");
    XCTAssertNotNil(howTo);
    XCTAssertEqual(howTo.style, PPButtonStyleGhost);
    XCTAssertTrue(howTo.isCompact);
    XCTAssertEqual(howTo.icon, PPIconBook);

    NSTextField *version = PP_APP_OBJ(vc, NSTextField *, _versionValueLabel);
    XCTAssertEqualObjects(version.stringValue, @"Version 1.0 (1)");
    XCTAssertEqual(version.alignment, NSTextAlignmentRight);

    NSBitmapImageRep *rep = [self renderViewToBitmap:vc.view];
    XCTAssertTrue([self bitmapHasDistinctContent:rep]);
}

#pragma mark - Slider, toggle, segmented and store synchronization

- (void)testAudioSlidersClampRoundAndSynchronizeWithStore {
    PPSettingsViewController *vc = [self makeSettings];
    [self layout:vc];

    PPSlider *master = PP_APP_OBJ(vc, PPSlider *, _masterSlider);
    PPSlider *music = PP_APP_OBJ(vc, PPSlider *, _musicSlider);
    PPSlider *sfx = PP_APP_OBJ(vc, PPSlider *, _sfxSlider);
    NSTextField *masterValue = PP_APP_OBJ(vc, NSTextField *, _masterValueLabel);
    NSTextField *musicValue = PP_APP_OBJ(vc, NSTextField *, _musicValueLabel);
    NSTextField *sfxValue = PP_APP_OBJ(vc, NSTextField *, _sfxValueLabel);

    __block NSInteger masterCalls = 0;
    __block double lastMasterValue = -1.0;
    __block BOOL lastFinished = YES;
    // Preserve the controller's existing handler and observe around it.
    void (^originalMasterChange)(double, BOOL) = master.onChange;
    master.onChange = ^(double value, BOOL finished) {
        masterCalls++;
        lastMasterValue = value;
        lastFinished = finished;
        if (originalMasterChange) originalMasterChange(value, finished);
    };

    // notify:YES writes the store and reloads percentage labels synchronously.
    [master setValue:42.6 notify:YES];
    XCTAssertEqualWithAccuracy(self.store.masterVolume, 0.426, 1e-9);
    XCTAssertEqualWithAccuracy(master.value, 42.6, 0.001);
    XCTAssertEqualObjects(masterValue.stringValue, @"43%");
    XCTAssertEqual(masterCalls, 1);
    XCTAssertEqualWithAccuracy(lastMasterValue, 42.6, 0.001);
    XCTAssertFalse(lastFinished);

    // notify:NO leaves the store untouched; explicit reload restores the slider.
    [master setValue:77.0 notify:NO];
    XCTAssertEqualWithAccuracy(self.store.masterVolume, 0.426, 1e-9);
    XCTAssertEqualObjects(masterValue.stringValue, @"43%");
    XCTAssertEqual(masterCalls, 1);
    [vc reloadFromStore];
    XCTAssertEqualWithAccuracy(master.value, 42.6, 0.001);

    // Non-finite and sub-threshold changes are ignored by the slider.
    [master setValue:NAN notify:YES];
    XCTAssertEqualWithAccuracy(master.value, 42.6, 0.001);
    XCTAssertEqual(masterCalls, 1);
    [master setValue:42.6005 notify:YES];
    XCTAssertEqual(masterCalls, 1);

    // Out-of-range values clamp at 100%; store clamps externally too.
    [master setValue:150.0 notify:YES];
    XCTAssertEqualWithAccuracy(self.store.masterVolume, 1.0, 1e-9);
    XCTAssertEqualWithAccuracy(master.value, 100.0, 0.001);
    XCTAssertEqualObjects(masterValue.stringValue, @"100%");
    XCTAssertEqual(masterCalls, 2);

    // External store writes (notification, non-finite, overflow) refresh slider and label.
    self.store.masterVolume = 0.855;
    XCTAssertEqualWithAccuracy(master.value, 85.5, 0.001);
    XCTAssertEqualObjects(masterValue.stringValue, @"86%");
    self.store.masterVolume = NAN;
    XCTAssertEqualWithAccuracy(self.store.masterVolume, 0.8, 1e-9);
    XCTAssertEqualWithAccuracy(master.value, 80.0, 0.001);
    XCTAssertEqualObjects(masterValue.stringValue, @"80%");
    self.store.masterVolume = 1.5;
    XCTAssertEqualWithAccuracy(self.store.masterVolume, 1.0, 1e-9);
    XCTAssertEqualWithAccuracy(master.value, 100.0, 0.001);
    XCTAssertEqualObjects(masterValue.stringValue, @"100%");

    // Music slider.
    [music setValue:61.2 notify:YES];
    XCTAssertEqualWithAccuracy(self.store.musicVolume, 0.612, 1e-9);
    XCTAssertEqualObjects(musicValue.stringValue, @"61%");
    [music setValue:0.0 notify:YES];
    XCTAssertEqualWithAccuracy(self.store.musicVolume, 0.0, 1e-9);
    XCTAssertEqualObjects(musicValue.stringValue, @"0%");

    // SFX slider (dragging also asks the isolated engine for a preview blip).
    [sfx setValue:15.0 notify:YES];
    XCTAssertEqualWithAccuracy(self.store.sfxVolume, 0.15, 1e-9);
    XCTAssertEqualObjects(sfxValue.stringValue, @"15%");
    [sfx setValue:100.0 notify:YES];
    XCTAssertEqualWithAccuracy(self.store.sfxVolume, 1.0, 1e-9);
    XCTAssertEqualObjects(sfxValue.stringValue, @"100%");
}

- (void)testMutePreviewAndSegmentedControlsRespectNotifyAndUpdatingGuard {
    PPSettingsViewController *vc = [self makeSettings];
    [self layout:vc];

    PPToggleSwitch *mute = PP_APP_OBJ(vc, PPToggleSwitch *, _muteToggle);
    PPToggleSwitch *preview = PP_APP_OBJ(vc, PPToggleSwitch *, _previewToggle);
    PPSegmentedControl *difficulty = PP_APP_OBJ(vc, PPSegmentedControl *, _difficultyControl);
    PPSegmentedControl *motion = PP_APP_OBJ(vc, PPSegmentedControl *, _reduceMotionControl);
    PPSegmentedControl *source = PP_APP_OBJ(vc, PPSegmentedControl *, _sourceControl);

    // Mute toggle: activate toggles and writes store; notify:NO stays local-only.
    XCTAssertFalse(self.store.muted);
    XCTAssertTrue([mute activateControl]);
    XCTAssertTrue(self.store.muted);
    XCTAssertTrue(mute.isOn);
    XCTAssertEqualObjects(mute.accessibilityValue, @1);
    [mute setOn:NO notify:NO];
    XCTAssertFalse(mute.isOn);
    XCTAssertTrue(self.store.muted);
    [vc reloadFromStore];
    XCTAssertTrue(mute.isOn);
    [mute setOn:NO notify:YES];
    XCTAssertFalse(self.store.muted);
    XCTAssertFalse(mute.isOn);
    XCTAssertEqualObjects(mute.accessibilityValue, @0);
    // Already off: notifying again is a no-op and stays off.
    [mute setOn:NO notify:YES];
    XCTAssertFalse(self.store.muted);
    // Accessibility press activates the toggle.
    XCTAssertTrue([mute accessibilityPerformPress]);
    XCTAssertTrue(self.store.muted);
    XCTAssertTrue(mute.isOn);
    // External store change reloads the toggle.
    self.store.muted = NO;
    XCTAssertFalse(mute.isOn);

    // Preview toggle follows the same semantics.
    XCTAssertFalse(self.store.showTrackingPreview);
    XCTAssertTrue([preview activateControl]);
    XCTAssertTrue(self.store.showTrackingPreview);
    XCTAssertTrue(preview.isOn);
    XCTAssertEqualObjects(preview.accessibilityValue, @1);
    [preview setOn:NO notify:NO];
    XCTAssertFalse(preview.isOn);
    XCTAssertTrue(self.store.showTrackingPreview);
    [vc reloadFromStore];
    XCTAssertTrue(preview.isOn);
    [preview setOn:NO notify:YES];
    XCTAssertFalse(self.store.showTrackingPreview);
    XCTAssertFalse(preview.isOn);
    self.store.showTrackingPreview = YES;
    XCTAssertTrue(preview.isOn);

    // Difficulty segmented control.
    [difficulty setSelectedIndex:2 notify:YES];
    XCTAssertEqual(self.store.difficulty, PPDifficultyHard);
    XCTAssertEqual(difficulty.selectedIndex, 2);
    XCTAssertEqualObjects(difficulty.accessibilityValue, @"Hard");
    [difficulty setSelectedIndex:0 notify:NO];
    XCTAssertEqual(difficulty.selectedIndex, 0);
    XCTAssertEqual(self.store.difficulty, PPDifficultyHard);
    [vc reloadFromStore];
    XCTAssertEqual(difficulty.selectedIndex, 2);
    [difficulty setSelectedIndex:1 notify:YES];
    XCTAssertEqual(self.store.difficulty, PPDifficultyNormal);
    // Out-of-range indices clamp to the last item.
    [difficulty setSelectedIndex:99 notify:YES];
    XCTAssertEqual(self.store.difficulty, PPDifficultyHard);
    XCTAssertEqual(difficulty.selectedIndex, 2);

    // Reduce motion segmented control.
    [motion setSelectedIndex:2 notify:YES];
    XCTAssertEqual(self.store.reduceMotionMode, 2);
    XCTAssertEqualObjects(motion.accessibilityValue, @"Off");
    [motion setSelectedIndex:0 notify:NO];
    XCTAssertEqual(motion.selectedIndex, 0);
    XCTAssertEqual(self.store.reduceMotionMode, 2);
    self.store.reduceMotionMode = 1;
    XCTAssertEqual(motion.selectedIndex, 1);
    XCTAssertEqualObjects(motion.accessibilityValue, @"Always On");
    [motion setSelectedIndex:-5 notify:YES];
    XCTAssertEqual(motion.selectedIndex, 0);
    XCTAssertEqual(self.store.reduceMotionMode, 0);

    // Control source segmented control.
    [source setSelectedIndex:2 notify:YES];
    XCTAssertEqual(self.store.controlSource, PPControlSourceCamera);
    XCTAssertEqualObjects(source.accessibilityValue, @"Camera");
    [source setSelectedIndex:0 notify:NO];
    XCTAssertEqual(source.selectedIndex, 0);
    XCTAssertEqual(self.store.controlSource, PPControlSourceCamera);
    [vc reloadFromStore];
    XCTAssertEqual(source.selectedIndex, 2);
    [source setSelectedIndex:1 notify:YES];
    XCTAssertEqual(self.store.controlSource, PPControlSourceMouse);
    XCTAssertEqualObjects(source.accessibilityValue, @"Mouse");

    // External store writes refresh all controls.
    self.store.muted = YES;
    self.store.showTrackingPreview = NO;
    self.store.difficulty = PPDifficultyEasy;
    self.store.reduceMotionMode = 2;
    self.store.controlSource = PPControlSourceKeyboard;
    XCTAssertTrue(mute.isOn);
    XCTAssertFalse(preview.isOn);
    XCTAssertEqual(difficulty.selectedIndex, 0);
    XCTAssertEqual(motion.selectedIndex, 2);
    XCTAssertEqual(source.selectedIndex, 0);
}

#pragma mark - Camera popup and selection

- (void)testCameraPopupUnknownStoredIDSelectionAndUpdatingGuard {
    self.store.cameraDeviceID = @"test-stored";

    PPSettingsViewController *vc = [self makeSettings];
    [self layout:vc];

    NSPopUpButton *popup = PP_APP_OBJ(vc, NSPopUpButton *, _cameraPopup);
    XCTAssertGreaterThanOrEqual(popup.numberOfItems, 2);
    XCTAssertEqualObjects([popup itemTitleAtIndex:0], @"System Default");
    XCTAssertEqualObjects([popup itemTitleAtIndex:popup.numberOfItems - 1], @"test-stored (not connected)");
    XCTAssertEqual(popup.indexOfSelectedItem, popup.numberOfItems - 1);
    NSArray *ids = PP_APP_OBJ(vc, NSArray *, _cameraDeviceIDs);
    XCTAssertTrue(ids.firstObject == [NSNull null]);
    XCTAssertEqualObjects(ids.lastObject, @"test-stored");
    XCTAssertEqualObjects(self.store.cameraDeviceID, @"test-stored");

    // Selecting System Default clears the stored device ID.
    [popup selectItemAtIndex:0];
    [vc cameraDeviceChanged:popup];
    XCTAssertNil(self.store.cameraDeviceID);
    XCTAssertEqualObjects([popup itemTitleAtIndex:0], @"System Default");
    XCTAssertEqual(popup.indexOfSelectedItem, 0);
    NSArray *refreshedIDs = PP_APP_OBJ(vc, NSArray *, _cameraDeviceIDs);
    XCTAssertEqual((NSUInteger)popup.numberOfItems, refreshedIDs.count);

    // Inject deterministic entries so selection writes a known device ID.
    NSArray *fakeIDs = @[ [NSNull null], @"test-device-id" ];
    NSArray<NSString *> *fakeTitles = @[ @"System Default", @"Test Camera" ];
    PPAppSetObjIvar(vc, "_cameraDeviceIDs", fakeIDs);
    [popup removeAllItems];
    [popup addItemsWithTitles:fakeTitles];
    [popup selectItemAtIndex:1];
    [vc cameraDeviceChanged:popup];
    XCTAssertEqualObjects(self.store.cameraDeviceID, @"test-device-id");
    // The store notification reloads from disk/discovery, appending the stored ID if unseen.
    XCTAssertEqualObjects([popup itemTitleAtIndex:0], @"System Default");
    XCTAssertEqualObjects([popup itemTitleAtIndex:popup.numberOfItems - 1], @"test-device-id (not connected)");
    XCTAssertEqual(popup.indexOfSelectedItem, popup.numberOfItems - 1);

    // A no-op reselection of the current stored ID posts no store change.
    __block NSInteger notifications = 0;
    id token = [[NSNotificationCenter defaultCenter] addObserverForName:PPAppStoreDidChangeNotification
                                                                 object:self.store
                                                                  queue:nil
                                                             usingBlock:^(NSNotification *note) {
        (void)note;
        notifications++;
    }];
    [vc cameraDeviceChanged:popup];
    XCTAssertEqual(notifications, 0);
    [[NSNotificationCenter defaultCenter] removeObserver:token];

    // Clear back to System Default before testing the _updating guard.
    [popup selectItemAtIndex:0];
    [vc cameraDeviceChanged:popup];
    XCTAssertNil(self.store.cameraDeviceID);

    NSArray *blockedIDs = @[ [NSNull null], @"blocked-device" ];
    PPAppSetObjIvar(vc, "_cameraDeviceIDs", blockedIDs);
    [popup removeAllItems];
    [popup addItemsWithTitles:@[ @"System Default", @"Blocked Camera" ]];
    [popup selectItemAtIndex:1];
    PP_APP_SCALAR(vc, BOOL, _updating) = YES;
    [vc cameraDeviceChanged:popup];
    PP_APP_SCALAR(vc, BOOL, _updating) = NO;
    XCTAssertNil(self.store.cameraDeviceID);

    // With _updating cleared the same selection writes the store and reloads popup.
    [vc cameraDeviceChanged:popup];
    XCTAssertEqualObjects(self.store.cameraDeviceID, @"blocked-device");
    XCTAssertEqualObjects([popup itemTitleAtIndex:popup.numberOfItems - 1], @"blocked-device (not connected)");
    XCTAssertEqual(popup.indexOfSelectedItem, popup.numberOfItems - 1);

    // An empty popup (invalid index) is ignored safely.
    NSArray *keptIDs = PP_APP_OBJ(vc, NSArray *, _cameraDeviceIDs);
    XCTAssertGreaterThan(keptIDs.count, (NSUInteger)0);
    [popup removeAllItems];
    [vc cameraDeviceChanged:popup];
    XCTAssertEqualObjects(self.store.cameraDeviceID, @"blocked-device");

    // A non-string (NSNull) entry resolves to a nil device ID and clears the stored ID.
    NSArray *nullEntryIDs = @[ [NSNull null], [NSNull null] ];
    PPAppSetObjIvar(vc, "_cameraDeviceIDs", nullEntryIDs);
    [popup removeAllItems];
    [popup addItemsWithTitles:@[ @"System Default", @"Detached Entry" ]];
    [popup selectItemAtIndex:1];
    [vc cameraDeviceChanged:popup];
    XCTAssertNil(self.store.cameraDeviceID);
    XCTAssertEqualObjects([popup itemTitleAtIndex:0], @"System Default");
    XCTAssertEqual(popup.indexOfSelectedItem, 0);
}

#pragma mark - Audio status branches and refresh hooks

- (void)testAudioStatusBranchesAndRefreshHooks {
    PPSettingsViewController *vc = [self makeSettings];
    NSTextField *status = PP_APP_OBJ(vc, NSTextField *, _audioStatusLabel);
    XCTAssertEqualObjects(status.stringValue, @"Not running");
    XCTAssertTrue([status.textColor isEqual:[PPTheme textMuted]]);

    // Running takes precedence when a healthy sample rate is present.
    PP_APP_SCALAR(self.audio, BOOL, _running) = YES;
    PP_APP_SCALAR(self.audio, double, _sampleRate) = 48000.0;
    [vc refreshAudioStatus];
    XCTAssertEqualObjects(status.stringValue, @"Running · 48 kHz");
    XCTAssertTrue([status.textColor isEqual:[PPTheme lime]]);

    PP_APP_SCALAR(self.audio, double, _sampleRate) = 44100.0;
    [vc refreshAudioStatus];
    XCTAssertEqualObjects(status.stringValue, @"Running · 44.1 kHz");
    XCTAssertTrue([status.textColor isEqual:[PPTheme lime]]);

    // Store notification triggers a reload including audio status.
    PP_APP_SCALAR(self.audio, double, _sampleRate) = 96000.0;
    self.store.muted = YES;
    XCTAssertEqualObjects(status.stringValue, @"Running · 96 kHz");
    XCTAssertTrue([status.textColor isEqual:[PPTheme lime]]);

    // Application activation refreshes audio status too.
    PP_APP_SCALAR(self.audio, double, _sampleRate) = 32000.0;
    NSNotification *activeNote = [NSNotification notificationWithName:NSApplicationDidBecomeActiveNotification object:nil];
    [vc applicationDidBecomeActive:activeNote];
    XCTAssertEqualObjects(status.stringValue, @"Running · 32 kHz");
    XCTAssertTrue([status.textColor isEqual:[PPTheme lime]]);

    // Failure message while running but with no valid sample rate.
    NSString *failure = @"Audio engine could not start (test failure).";
    PPAppSetObjIvar(self.audio, "_statusMessage", failure);
    PP_APP_SCALAR(self.audio, double, _sampleRate) = 0.0;
    [vc refreshAudioStatus];
    XCTAssertEqualObjects(status.stringValue, failure);
    XCTAssertTrue([status.textColor isEqual:[PPTheme amber]]);

    // Failure message while stopped.
    PP_APP_SCALAR(self.audio, BOOL, _running) = NO;
    PP_APP_SCALAR(self.audio, double, _sampleRate) = 48000.0;
    [vc refreshAudioStatus];
    XCTAssertEqualObjects(status.stringValue, failure);
    XCTAssertTrue([status.textColor isEqual:[PPTheme amber]]);

    // No message and not running falls back to Not running.
    PPAppSetObjIvar(self.audio, "_statusMessage", nil);
    PP_APP_SCALAR(self.audio, BOOL, _running) = NO;
    PP_APP_SCALAR(self.audio, double, _sampleRate) = 0.0;
    [vc refreshAudioStatus];
    XCTAssertEqualObjects(status.stringValue, @"Not running");
    XCTAssertTrue([status.textColor isEqual:[PPTheme textMuted]]);
}

#pragma mark - Camera authorization branches

- (void)testCameraAuthStatusBranchesAndSyntheticOverride {
    [self installCameraStubsAuth:AVAuthorizationStatusNotDetermined synthetic:NO];

    PPSettingsViewController *vc = [self makeSettings];
    NSTextField *label = PP_APP_OBJ(vc, NSTextField *, _cameraAuthLabel);
    PPButton *privacy = PP_APP_OBJ(vc, PPButton *, _privacyButton);

    // Not determined.
    XCTAssertEqualObjects(label.stringValue,
        @"Permission is requested the first time you open Camera Setup or start a camera game.");
    XCTAssertTrue([label.textColor isEqual:[PPTheme textMuted]]);
    XCTAssertTrue(privacy.hidden);

    // Authorized.
    sPPSettingsTestAuthStatus = AVAuthorizationStatusAuthorized;
    [vc refreshCameraAuthStatus];
    XCTAssertEqualObjects(label.stringValue, @"Camera access is granted.");
    XCTAssertTrue([label.textColor isEqual:[PPTheme lime]]);
    XCTAssertTrue(privacy.hidden);

    // Denied shows privacy action.
    sPPSettingsTestAuthStatus = AVAuthorizationStatusDenied;
    [vc refreshCameraAuthStatus];
    XCTAssertEqualObjects(label.stringValue,
        @"Camera access is off. Enable Pong Pop in System Settings → Privacy & Security → Camera.");
    XCTAssertTrue([label.textColor isEqual:[PPTheme amber]]);
    XCTAssertFalse(privacy.hidden);
    XCTAssertEqualObjects(privacy.title, @"Open Privacy Settings");

    // Restricted shows message but no privacy action.
    sPPSettingsTestAuthStatus = AVAuthorizationStatusRestricted;
    [vc refreshCameraAuthStatus];
    XCTAssertEqualObjects(label.stringValue, @"Camera access is restricted on this Mac.");
    XCTAssertTrue([label.textColor isEqual:[PPTheme amber]]);
    XCTAssertTrue(privacy.hidden);

    // Unknown/default authorization falls back to restricted messaging.
    sPPSettingsTestAuthStatus = (AVAuthorizationStatus)99;
    [vc refreshCameraAuthStatus];
    XCTAssertEqualObjects(label.stringValue, @"Camera access is restricted on this Mac.");
    XCTAssertTrue([label.textColor isEqual:[PPTheme amber]]);
    XCTAssertTrue(privacy.hidden);

    // Synthetic mode overrides even a Denied authorization and hides privacy action.
    sPPSettingsTestAuthStatus = AVAuthorizationStatusDenied;
    sPPSettingsTestSyntheticEnabled = YES;
    [vc refreshCameraAuthStatus];
    XCTAssertEqualObjects(label.stringValue,
        @"Synthetic camera is active for this Debug session (-PPSimulateCamera YES); no real camera is used.");
    XCTAssertTrue([label.textColor isEqual:[PPTheme cyan]]);
    XCTAssertTrue(privacy.hidden);

    // Store notifications and app activation refresh camera authorization.
    sPPSettingsTestSyntheticEnabled = NO;
    sPPSettingsTestAuthStatus = AVAuthorizationStatusDenied;
    [vc reloadFromStore];
    XCTAssertEqualObjects(label.stringValue,
        @"Camera access is off. Enable Pong Pop in System Settings → Privacy & Security → Camera.");
    XCTAssertFalse(privacy.hidden);

    sPPSettingsTestAuthStatus = AVAuthorizationStatusAuthorized;
    NSNotification *activeNote = [NSNotification notificationWithName:NSApplicationDidBecomeActiveNotification object:nil];
    [vc applicationDidBecomeActive:activeNote];
    XCTAssertEqualObjects(label.stringValue, @"Camera access is granted.");
    XCTAssertTrue([label.textColor isEqual:[PPTheme lime]]);
    XCTAssertTrue(privacy.hidden);

    // Store change path with denied status.
    sPPSettingsTestAuthStatus = AVAuthorizationStatusDenied;
    self.store.muted = YES;
    XCTAssertEqualObjects(label.stringValue,
        @"Camera access is off. Enable Pong Pop in System Settings → Privacy & Security → Camera.");
    XCTAssertFalse(privacy.hidden);
}

#pragma mark - Callbacks and focus

- (void)testCallbacksFireNilSafelyAndFocusMovesToMasterSlider {
    PPSettingsViewController *vc = [self makeSettings];
    [self layout:vc];

    PPButton *setup = PPAppButtonWithTitle(vc.view, @"Set Up & Calibrate Camera…");
    PPButton *howTo = PPAppButtonWithTitle(vc.view, @"How to Play & Shortcuts");
    XCTAssertNotNil(setup);
    XCTAssertNotNil(howTo);

    // Nil callbacks are harmless.
    XCTAssertNil(vc.onOpenCameraSetup);
    XCTAssertNil(vc.onShowHowToPlay);
    XCTAssertTrue([setup activateControl]);
    XCTAssertTrue([howTo activateControl]);

    __block NSInteger setupCalls = 0;
    __block NSInteger howToCalls = 0;
    vc.onOpenCameraSetup = ^{ setupCalls++; };
    vc.onShowHowToPlay = ^{ howToCalls++; };

    XCTAssertTrue([setup accessibilityPerformPress]);
    XCTAssertEqual(setupCalls, 1);
    XCTAssertEqual(howToCalls, 0);
    [howTo performPress];
    XCTAssertEqual(setupCalls, 1);
    XCTAssertEqual(howToCalls, 1);

    vc.onOpenCameraSetup = nil;
    vc.onShowHowToPlay = nil;
    [setup performPress];
    [howTo performPress];
    XCTAssertEqual(setupCalls, 1);
    XCTAssertEqual(howToCalls, 1);

    PPSlider *master = PP_APP_OBJ(vc, PPSlider *, _masterSlider);
    NSWindow *window = vc.view.window;
    XCTAssertNotNil(window);
    [vc focusFirstControl];
    XCTAssertTrue(window.firstResponder == master);
}

@end
