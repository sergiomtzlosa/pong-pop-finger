#import "PPSettingsViewController.h"
#import "PPControls.h"
#import "PPTheme.h"
#import "PPScrollPage.h"
#import "PPCameraHandTracker.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

#pragma mark - Settings building blocks

/// Rounded section card that hosts a vertical stack of rows.
@interface PPSettingsCardView : NSView
@property (nonatomic, strong) NSColor *accent;
@property (nonatomic, strong, readonly) NSStackView *stack;
- (instancetype)initWithAccent:(NSColor *)accent;
- (void)addRow:(NSView *)row;
@end

@implementation PPSettingsCardView

- (instancetype)initWithAccent:(NSColor *)accent {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        _accent = accent;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        _stack = [[NSStackView alloc] initWithFrame:NSZeroRect];
        _stack.orientation = NSUserInterfaceLayoutOrientationVertical;
        _stack.alignment = NSLayoutAttributeLeading;
        _stack.spacing = 0.0;
        _stack.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_stack];
        [NSLayoutConstraint activateConstraints:@[
            [_stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:4.0],
            [_stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-4.0],
            [_stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        ]];
    }
    return self;
}

- (void)addRow:(NSView *)row {
    [_stack addArrangedSubview:row];
    [row.widthAnchor constraintEqualToAnchor:_stack.widthAnchor].active = YES;
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGRect r = CGRectInset(self.bounds, 1.0, 1.0);
    if (r.size.width < 12.0 || r.size.height < 12.0) return;
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0.0, -6.0), 20.0, PPColorHex(0x000000, 0.30).CGColor);
    PPDrawVerticalGradient(ctx, r, 18.0, PPColorHex(0x16234D, 0.95), PPColorHex(0x0E1738, 0.95));
    CGContextRestoreGState(ctx);
    PPDrawRoundedRect(ctx, CGRectInset(r, 0.5, 0.5), 17.5, nil,
                      [self.accent colorWithAlphaComponent:0.22], 1.1);
}

@end

/// One settings row: title (+ optional wrapping subtitle) on the left, an
/// optional control on the right, with a hairline separator below.
@interface PPSettingsRowView : NSView
@property (nonatomic, strong, readonly) NSTextField *titleLabel;
@property (nonatomic, strong, readonly, nullable) NSTextField *subtitleLabel;
- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(nullable NSString *)subtitle
                      control:(nullable NSView *)control;
@end

@implementation PPSettingsRowView

- (instancetype)initWithTitle:(NSString *)title
                     subtitle:(nullable NSString *)subtitle
                      control:(nullable NSView *)control {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        NSTextField *titleLabel = PPMakeLabel(title, [PPTheme textFontOfSize:13.5 weight:NSFontWeightSemibold], [PPTheme textPrimary]);
        titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [titleLabel setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
        [titleLabel setContentHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
        _titleLabel = titleLabel;
        [self addSubview:titleLabel];

        NSTextField *subtitleLabel = nil;
        if (subtitle.length > 0) {
            subtitleLabel = PPMakeWrappingLabel(subtitle, [PPTheme textFontOfSize:11.5 weight:NSFontWeightMedium], [PPTheme textMuted]);
            subtitleLabel.maximumNumberOfLines = 3;
            _subtitleLabel = subtitleLabel;
            [self addSubview:subtitleLabel];
        }

        [NSLayoutConstraint activateConstraints:@[
            [titleLabel.topAnchor constraintEqualToAnchor:self.topAnchor constant:14.0],
            [titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:20.0],
        ]];
        if (subtitleLabel) {
            [NSLayoutConstraint activateConstraints:@[
                [subtitleLabel.topAnchor constraintEqualToAnchor:titleLabel.bottomAnchor constant:2.0],
                [subtitleLabel.leadingAnchor constraintEqualToAnchor:titleLabel.leadingAnchor],
                [subtitleLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-13.0],
            ]];
        } else {
            [titleLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-14.0].active = YES;
        }
        [self.heightAnchor constraintGreaterThanOrEqualToConstant:52.0].active = YES;

        if (control) {
            [self addSubview:control];
            [NSLayoutConstraint activateConstraints:@[
                [control.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-20.0],
                [control.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
                [control.topAnchor constraintGreaterThanOrEqualToAnchor:self.topAnchor constant:8.0],
                [control.bottomAnchor constraintLessThanOrEqualToAnchor:self.bottomAnchor constant:-8.0],
                [titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:control.leadingAnchor constant:-16.0],
            ]];
            if (subtitleLabel) {
                [subtitleLabel.trailingAnchor constraintEqualToAnchor:control.leadingAnchor constant:-16.0].active = YES;
            }
        } else {
            [titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor constant:-20.0].active = YES;
            if (subtitleLabel) {
                [subtitleLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-20.0].active = YES;
            }
        }
    }
    return self;
}

@end

static NSView *PPSettingsSeparator(void) {
    NSView *line = [[NSView alloc] initWithFrame:NSZeroRect];
    line.translatesAutoresizingMaskIntoConstraints = NO;
    line.wantsLayer = YES;
    line.layer.backgroundColor = PPColorHex(0xFFFFFF, 0.06).CGColor;
    [line.heightAnchor constraintEqualToConstant:1.0].active = YES;
    return line;
}

#pragma mark - Settings view controller

@implementation PPSettingsViewController {
    PPScrollPageView *_page;
    BOOL _updating;
    BOOL _didBuild;

    // Audio
    PPSlider *_masterSlider;
    PPSlider *_musicSlider;
    PPSlider *_sfxSlider;
    NSTextField *_masterValueLabel;
    NSTextField *_musicValueLabel;
    NSTextField *_sfxValueLabel;
    PPToggleSwitch *_muteToggle;
    NSTextField *_audioStatusLabel;
    NSTimeInterval _lastPreviewTime;

    // Gameplay
    PPSegmentedControl *_difficultyControl;
    PPSegmentedControl *_reduceMotionControl;
    PPSettingsRowView *_resetRow;

    // Camera & Controls
    PPSegmentedControl *_sourceControl;
    NSPopUpButton *_cameraPopup;
    NSArray *_cameraDeviceIDs;
    PPToggleSwitch *_previewToggle;
    NSTextField *_cameraAuthLabel;
    PPButton *_privacyButton;
    PPSettingsRowView *_cameraAuthRow;

    // About
    NSTextField *_versionValueLabel;
}

- (instancetype)initWithStore:(PPAppStore *)store audio:(PPAudioEngine *)audio {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _store = store;
        _audio = audio;
        _cameraDeviceIDs = @[];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - View setup

- (void)loadView {
    _page = [[PPScrollPageView alloc] initWithHorizontalMargin:32.0 verticalMargin:16.0 maxContentWidth:860.0];
    self.view = _page;
    _page.contentStack.spacing = 14.0;

    NSTextField *title = PPMakeLabel(@"Settings", [PPTheme displayFontOfSize:36.0 weight:NSFontWeightHeavy], [PPTheme textPrimary]);
    title.accessibilityRole = PPHeadingAccessibilityRole();
    [self addFullWidth:title];

    NSTextField *sub = PPMakeWrappingLabel(@"Tune the sound, motion, controls and camera. Changes apply immediately and are saved automatically.",
                                           [PPTheme textFontOfSize:13.5 weight:NSFontWeightMedium], [PPTheme textMuted]);
    [self addFullWidth:sub];
    [_page.contentStack setCustomSpacing:4.0 afterView:title];
    [_page.contentStack setCustomSpacing:18.0 afterView:sub];

    [self buildAudioSection];
    [self buildGameplaySection];
    [self buildCameraSection];
    [self buildAboutSection];
}

- (void)addFullWidth:(NSView *)view {
    NSStackView *stack = _page.contentStack;
    [stack addArrangedSubview:view];
    [view.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;
}

- (PPSettingsCardView *)addSectionTitle:(NSString *)title accent:(NSColor *)accent {
    NSStackView *pageStack = _page.contentStack;
    NSTextField *label = PPMakeSectionLabel(title);
    [self addFullWidth:label];
    [pageStack setCustomSpacing:8.0 afterView:label];
    PPSettingsCardView *card = [[PPSettingsCardView alloc] initWithAccent:accent];
    [self addFullWidth:card];
    return card;
}

- (void)finishCard:(PPSettingsCardView *)card {
    [_page.contentStack setCustomSpacing:20.0 afterView:card];
}

- (PPSettingsRowView *)addRowToCard:(PPSettingsCardView *)card
                              title:(NSString *)title
                           subtitle:(nullable NSString *)subtitle
                            control:(nullable NSView *)control {
    PPSettingsRowView *row = [[PPSettingsRowView alloc] initWithTitle:title subtitle:subtitle control:control];
    [card addRow:row];
    return row;
}

- (void)addSeparatorToCard:(PPSettingsCardView *)card {
    NSView *sep = PPSettingsSeparator();
    [card addRow:sep];
}

- (NSView *)sliderBoxWithSlider:(PPSlider *)slider valueLabel:(NSTextField *)valueLabel {
    NSView *box = [[NSView alloc] initWithFrame:NSZeroRect];
    box.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:slider];
    [box addSubview:valueLabel];
    [NSLayoutConstraint activateConstraints:@[
        [slider.leadingAnchor constraintEqualToAnchor:box.leadingAnchor],
        [slider.topAnchor constraintEqualToAnchor:box.topAnchor],
        [slider.bottomAnchor constraintEqualToAnchor:box.bottomAnchor],
        [slider.widthAnchor constraintEqualToConstant:220.0],
        [valueLabel.leadingAnchor constraintEqualToAnchor:slider.trailingAnchor constant:8.0],
        [valueLabel.trailingAnchor constraintEqualToAnchor:box.trailingAnchor],
        [valueLabel.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
        [valueLabel.widthAnchor constraintEqualToConstant:46.0],
    ]];
    return box;
}

- (NSTextField *)valueLabel {
    NSTextField *label = PPMakeLabel(@"0%", [PPTheme monoFontOfSize:13.0 weight:NSFontWeightSemibold], [PPTheme textPrimary]);
    label.alignment = NSTextAlignmentRight;
    return label;
}

#pragma mark Audio section

- (void)buildAudioSection {
    __weak PPSettingsViewController *weakSelf = self;
    PPSettingsCardView *card = [self addSectionTitle:@"Audio" accent:[PPTheme cyan]];

    _masterValueLabel = [self valueLabel];
    _masterSlider = [[PPSlider alloc] initWithValue:_store.masterVolume * 100.0];
    [_masterSlider setAccessibilityLabel:@"Master volume"];
    _masterSlider.onChange = ^(double value, BOOL finished) {
        (void)finished;
        PPSettingsViewController *ss = weakSelf;
        if (!ss || ss->_updating) return;
        ss.store.masterVolume = value / 100.0;
    };
    [self addRowToCard:card title:@"Master volume" subtitle:@"Overall level of music and sound effects." control:[self sliderBoxWithSlider:_masterSlider valueLabel:_masterValueLabel]];
    [self addSeparatorToCard:card];

    _musicValueLabel = [self valueLabel];
    _musicSlider = [[PPSlider alloc] initWithValue:_store.musicVolume * 100.0];
    [_musicSlider setAccessibilityLabel:@"Music volume"];
    _musicSlider.onChange = ^(double value, BOOL finished) {
        (void)finished;
        PPSettingsViewController *ss = weakSelf;
        if (!ss || ss->_updating) return;
        ss.store.musicVolume = value / 100.0;
    };
    [self addRowToCard:card title:@"Music" subtitle:@"Adaptive synthwave soundtrack, generated live." control:[self sliderBoxWithSlider:_musicSlider valueLabel:_musicValueLabel]];
    [self addSeparatorToCard:card];

    _sfxValueLabel = [self valueLabel];
    _sfxSlider = [[PPSlider alloc] initWithValue:_store.sfxVolume * 100.0];
    [_sfxSlider setAccessibilityLabel:@"Sound effects volume"];
    _sfxSlider.onChange = ^(double value, BOOL finished) {
        PPSettingsViewController *ss = weakSelf;
        if (!ss) return;
        if (!ss->_updating) ss.store.sfxVolume = value / 100.0;
        NSTimeInterval now = CACurrentMediaTime();
        if (finished || (now - ss->_lastPreviewTime) > 0.11) {
            ss->_lastPreviewTime = now;
            [ss.audio playSFX:PPAudioSfxUIClick param:0.8f];
        }
    };
    [self addRowToCard:card title:@"Sound effects" subtitle:@"Paddle hits, bricks, pickups, targets and UI blips. Dragging previews a blip." control:[self sliderBoxWithSlider:_sfxSlider valueLabel:_sfxValueLabel]];
    [self addSeparatorToCard:card];

    _muteToggle = [[PPToggleSwitch alloc] initWithOn:_store.muted];
    [_muteToggle setAccessibilityLabel:@"Mute all audio"];
    _muteToggle.onChange = ^(BOOL on) {
        PPSettingsViewController *ss = weakSelf;
        if (!ss || ss->_updating) return;
        ss.store.muted = on;
    };
    [self addRowToCard:card title:@"Mute" subtitle:@"Silences all game audio. Press M in a match to toggle quickly." control:_muteToggle];
    [self addSeparatorToCard:card];

    NSTextField *status = PPMakeLabel(@"", [PPTheme textFontOfSize:12.5 weight:NSFontWeightSemibold], [PPTheme textMuted]);
    status.alignment = NSTextAlignmentRight;
    status.maximumNumberOfLines = 2;
    status.lineBreakMode = NSLineBreakByWordWrapping;
    [status.widthAnchor constraintLessThanOrEqualToConstant:330.0].active = YES;
    _audioStatusLabel = status;
    [self addRowToCard:card title:@"Audio engine" subtitle:nil control:status];
    // The status row above is the last one; the card's own hairline is not needed.
    [self finishCard:card];
}

- (void)refreshAudioStatus {
    if (_audio.running && _audio.sampleRate > 0.0) {
        _audioStatusLabel.stringValue = [NSString stringWithFormat:@"Running · %g kHz", _audio.sampleRate / 1000.0];
        _audioStatusLabel.textColor = [PPTheme lime];
    } else if (_audio.statusMessage.length > 0) {
        _audioStatusLabel.stringValue = _audio.statusMessage;
        _audioStatusLabel.textColor = [PPTheme amber];
    } else {
        _audioStatusLabel.stringValue = @"Not running";
        _audioStatusLabel.textColor = [PPTheme textMuted];
    }
}

#pragma mark Gameplay section

- (void)buildGameplaySection {
    __weak PPSettingsViewController *weakSelf = self;
    PPSettingsCardView *card = [self addSectionTitle:@"Gameplay" accent:[PPTheme magenta]];

    _difficultyControl = [[PPSegmentedControl alloc] initWithItems:@[ @"Easy", @"Normal", @"Hard" ]];
    [_difficultyControl setAccessibilityLabel:@"Default difficulty"];
    [_difficultyControl.widthAnchor constraintEqualToConstant:276.0].active = YES;
    _difficultyControl.onChange = ^(NSInteger index) {
        PPSettingsViewController *ss = weakSelf;
        if (!ss || ss->_updating) return;
        ss.store.difficulty = (PPDifficulty)MAX(0, MIN(2, index));
    };
    [self addRowToCard:card title:@"Default difficulty" subtitle:@"Used for Classic Pong vs AI and Blitz. Brick Breaker is always solo." control:_difficultyControl];
    [self addSeparatorToCard:card];

    _reduceMotionControl = [[PPSegmentedControl alloc] initWithItems:@[ @"Follow System", @"Always On", @"Off" ]];
    [_reduceMotionControl setAccessibilityLabel:@"Reduce motion"];
    [_reduceMotionControl.widthAnchor constraintEqualToConstant:318.0].active = YES;
    _reduceMotionControl.onChange = ^(NSInteger index) {
        PPSettingsViewController *ss = weakSelf;
        if (!ss || ss->_updating) return;
        ss.store.reduceMotionMode = MAX(0, MIN(2, index));
    };
    [self addRowToCard:card title:@"Reduce motion"
              subtitle:@"Follow System honors the macOS Reduce Motion setting. When on, backdrop drift, screen shake, flashes and menu transitions are disabled. Game speed is never affected."
               control:_reduceMotionControl];
    [self addSeparatorToCard:card];

    PPButton *resetButton = [[PPButton alloc] initWithTitle:@"Reset Records…" icon:PPIconRestart hasIcon:YES style:PPButtonStyleDanger];
    resetButton.compact = YES;
    resetButton.onPress = ^(PPButton *b) {
        (void)b;
        [weakSelf confirmResetRecords];
    };
    [resetButton setAccessibilityHelp:@"Asks for confirmation, then clears all high scores and win records."];
    _resetRow = [self addRowToCard:card title:@"Reset records"
                          subtitle:@"Clears wins, losses, best rallies, high scores and best combos. Settings and camera calibration are kept."
                           control:resetButton];
    [self finishCard:card];
}

- (void)confirmResetRecords {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleWarning;
    alert.messageText = @"Reset all records?";
    alert.informativeText = @"This permanently clears Classic Pong wins/losses and best rallies, Brick Breaker high scores and best level, and Blitz high scores and best combos. Your settings and camera calibration are kept.";
    NSButton *reset = [alert addButtonWithTitle:@"Reset Records"];
    [alert addButtonWithTitle:@"Cancel"];
    if (@available(macOS 11.0, *)) {
        reset.hasDestructiveAction = YES;
    }
    __weak PPSettingsViewController *weakSelf = self;
    void (^handle)(NSModalResponse) = ^(NSModalResponse response) {
        PPSettingsViewController *ss = weakSelf;
        if (!ss) return;
        if (response == NSAlertFirstButtonReturn) {
            [ss.store resetRecords];
            [ss.audio playSFX:PPAudioSfxUIClick param:0.35f];
            ss->_resetRow.subtitleLabel.stringValue = @"All records cleared. Settings and camera calibration were kept.";
            ss->_resetRow.subtitleLabel.textColor = [PPTheme lime];
            [ss->_resetRow.subtitleLabel setAccessibilityLabel:@"All records cleared."];
        }
    };
    NSWindow *window = self.view.window;
    if (window) {
        [alert beginSheetModalForWindow:window completionHandler:^(NSModalResponse returnCode) {
            handle(returnCode);
        }];
    } else {
        handle([alert runModal]);
    }
}

#pragma mark Camera & Controls section

- (void)buildCameraSection {
    __weak PPSettingsViewController *weakSelf = self;
    PPSettingsCardView *card = [self addSectionTitle:@"Camera & Controls" accent:[PPTheme amber]];

    _sourceControl = [[PPSegmentedControl alloc] initWithItems:@[ @"Keyboard", @"Mouse", @"Camera" ]];
    [_sourceControl setAccessibilityLabel:@"Default control source"];
    [_sourceControl.widthAnchor constraintEqualToConstant:318.0].active = YES;
    _sourceControl.onChange = ^(NSInteger index) {
        PPSettingsViewController *ss = weakSelf;
        if (!ss || ss->_updating) return;
        ss.store.controlSource = MAX(0, MIN(2, index));
    };
    [self addRowToCard:card title:@"Default control source" subtitle:@"Solo play uses only this source. Classic local 2P always uses the keyboard (W / S vs ↑ / ↓)." control:_sourceControl];
    [self addSeparatorToCard:card];

    _cameraPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    _cameraPopup.translatesAutoresizingMaskIntoConstraints = NO;
    _cameraPopup.target = self;
    _cameraPopup.action = @selector(cameraDeviceChanged:);
    [_cameraPopup setAccessibilityLabel:@"Camera device"];
    [_cameraPopup.widthAnchor constraintEqualToConstant:270.0].active = YES;
    [self addRowToCard:card title:@"Camera device" subtitle:@"Choose which camera tracks your whole hand. Calibration is stored per camera." control:_cameraPopup];
    [self addSeparatorToCard:card];

    PPButton *setupButton = [[PPButton alloc] initWithTitle:@"Set Up & Calibrate Camera…" icon:PPIconCamera hasIcon:YES style:PPButtonStyleSecondary];
    setupButton.compact = YES;
    setupButton.onPress = ^(PPButton *b) {
        (void)b;
        PPSettingsViewController *ss = weakSelf;
        if (ss && ss.onOpenCameraSetup) ss.onOpenCameraSetup();
    };
    [self addRowToCard:card title:@"Camera setup" subtitle:@"Open a mirrored preview, watch the live hand marker and meter, and run the guided 5-second calibration." control:setupButton];
    [self addSeparatorToCard:card];

    _previewToggle = [[PPToggleSwitch alloc] initWithOn:_store.showTrackingPreview];
    [_previewToggle setAccessibilityLabel:@"Show tracking preview during play"];
    _previewToggle.onChange = ^(BOOL on) {
        PPSettingsViewController *ss = weakSelf;
        if (!ss || ss->_updating) return;
        ss.store.showTrackingPreview = on;
    };
    [self addRowToCard:card title:@"Show tracking preview during play" subtitle:@"Off by default. Draws a small mirrored camera preview in the corner of the arena while you play with the camera." control:_previewToggle];
    [self addSeparatorToCard:card];

    _cameraAuthLabel = PPMakeWrappingLabel(@"", [PPTheme textFontOfSize:12.0 weight:NSFontWeightMedium], [PPTheme textMuted]);
    _cameraAuthLabel.alignment = NSTextAlignmentRight;
    _cameraAuthLabel.maximumNumberOfLines = 2;
    _privacyButton = [[PPButton alloc] initWithTitle:@"Open Privacy Settings" icon:PPIconGear hasIcon:YES style:PPButtonStyleSecondary];
    _privacyButton.compact = YES;
    _privacyButton.onPress = ^(PPButton *b) {
        (void)b;
        [PPCameraHandTracker openCameraPrivacySettings];
    };
    _privacyButton.hidden = YES;
    NSStackView *authBox = PPMakeStack(NSUserInterfaceLayoutOrientationHorizontal, 8.0);
    authBox.alignment = NSLayoutAttributeCenterY;
    [authBox addArrangedSubview:_cameraAuthLabel];
    [authBox addArrangedSubview:_privacyButton];
    [_cameraAuthLabel.widthAnchor constraintLessThanOrEqualToConstant:300.0].active = YES;
    _cameraAuthRow = [self addRowToCard:card title:@"Camera permission" subtitle:nil control:authBox];
    [self addSeparatorToCard:card];

    [self addRowToCard:card title:@"Privacy"
              subtitle:@"Video is processed locally on this Mac and is never saved or sent. Camera capture runs only during a camera game or while Camera Setup is open."
               control:nil];
    [self finishCard:card];
}

- (void)cameraDeviceChanged:(id)sender {
    (void)sender;
    if (_updating) return;
    NSInteger idx = _cameraPopup.indexOfSelectedItem;
    if (idx < 0 || idx >= (NSInteger)_cameraDeviceIDs.count) return;
    id entry = _cameraDeviceIDs[(NSUInteger)idx];
    NSString *deviceID = [entry isKindOfClass:[NSString class]] ? (NSString *)entry : nil;
    NSString *current = _store.cameraDeviceID;
    if (deviceID == current || [deviceID isEqualToString:current ?: @""]) return;
    _store.cameraDeviceID = deviceID;
}

- (void)reloadCameraPopup {
    NSString *stored = _store.cameraDeviceID;
    NSArray<AVCaptureDevice *> *cameras = [PPCameraHandTracker discoverCameras];
    NSMutableArray<NSString *> *titles = [NSMutableArray arrayWithObject:@"System Default"];
    NSMutableArray *ids = [NSMutableArray arrayWithObject:[NSNull null]];
    BOOL foundStored = (stored.length == 0);
    for (AVCaptureDevice *device in cameras) {
        if (device.uniqueID.length == 0) continue;
        [titles addObject:device.localizedName ?: device.uniqueID];
        [ids addObject:device.uniqueID];
        if (stored.length > 0 && [device.uniqueID isEqualToString:stored]) foundStored = YES;
    }
    if (!foundStored) {
        [titles addObject:[NSString stringWithFormat:@"%@ (not connected)", stored ?: @"Selected camera"]];
        [ids addObject:stored ?: @""];
    }
    _cameraDeviceIDs = ids;
    [_cameraPopup removeAllItems];
    [_cameraPopup addItemsWithTitles:titles];
    NSInteger selected = 0;
    if (stored.length > 0) {
        for (NSUInteger i = 0; i < ids.count; i++) {
            id entry = ids[i];
            if ([entry isKindOfClass:[NSString class]] && [(NSString *)entry isEqualToString:stored]) {
                selected = (NSInteger)i;
                break;
            }
        }
    }
    if (selected >= 0 && selected < _cameraPopup.numberOfItems) [_cameraPopup selectItemAtIndex:selected];
}

- (void)refreshCameraAuthStatus {
    AVAuthorizationStatus auth = [PPCameraHandTracker authorizationStatus];
    NSString *text = @"";
    NSColor *color = [PPTheme textMuted];
    BOOL showButton = NO;
    switch (auth) {
        case AVAuthorizationStatusAuthorized:
            text = @"Camera access is granted.";
            color = [PPTheme lime];
            break;
        case AVAuthorizationStatusNotDetermined:
            text = @"Permission is requested the first time you open Camera Setup or start a camera game.";
            break;
        case AVAuthorizationStatusDenied:
            text = @"Camera access is off. Enable Pong Pop in System Settings → Privacy & Security → Camera.";
            color = [PPTheme amber];
            showButton = YES;
            break;
        case AVAuthorizationStatusRestricted:
        default:
            text = @"Camera access is restricted on this Mac.";
            color = [PPTheme amber];
            break;
    }
#if DEBUG
    if ([PPCameraHandTracker syntheticCameraEnabled]) {
        text = @"Synthetic camera is active for this Debug session (-PPSimulateCamera YES); no real camera is used.";
        color = [PPTheme cyan];
        showButton = NO;
    }
#endif
    _cameraAuthLabel.stringValue = text;
    _cameraAuthLabel.textColor = color;
    _privacyButton.hidden = !showButton;
}

#pragma mark About section

- (void)buildAboutSection {
    __weak PPSettingsViewController *weakSelf = self;
    PPSettingsCardView *card = [self addSectionTitle:@"About" accent:[PPTheme lime]];

    NSString *shortVersion = NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] ?: @"1.0";
    NSString *build = NSBundle.mainBundle.infoDictionary[@"CFBundleVersion"] ?: @"1";
    _versionValueLabel = PPMakeLabel([NSString stringWithFormat:@"Version %@ (%@)", shortVersion, build],
                                     [PPTheme monoFontOfSize:12.5 weight:NSFontWeightSemibold], [PPTheme textPrimary]);
    _versionValueLabel.alignment = NSTextAlignmentRight;
    [self addRowToCard:card title:@"Pong Pop" subtitle:nil control:_versionValueLabel];
    [self addSeparatorToCard:card];

    [self addRowToCard:card title:@"Built natively"
              subtitle:@"100% Objective-C for macOS. Every music track and sound effect is synthesized live by an adaptive synthwave engine — no bundled audio or art assets."
               control:nil];
    [self addSeparatorToCard:card];

    PPButton *howToButton = [[PPButton alloc] initWithTitle:@"How to Play & Shortcuts" icon:PPIconBook hasIcon:YES style:PPButtonStyleGhost];
    howToButton.compact = YES;
    howToButton.onPress = ^(PPButton *b) {
        (void)b;
        PPSettingsViewController *ss = weakSelf;
        if (ss && ss.onShowHowToPlay) ss.onShowHowToPlay();
    };
    [self addRowToCard:card title:@"Controls reference"
              subtitle:@"Movement keys, axis diagrams, shortcuts and camera tips."
               control:howToButton];
    [self finishCard:card];
}

#pragma mark - Lifecycle & store sync

- (void)viewDidLoad {
    [super viewDidLoad];
    _didBuild = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(storeDidChange:)
                                                 name:PPAppStoreDidChangeNotification
                                               object:_store];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(applicationDidBecomeActive:)
                                                 name:NSApplicationDidBecomeActiveNotification
                                               object:nil];
    [self reloadFromStore];
}

- (void)viewDidAppear {
    [super viewDidAppear];
    _page.needsLayout = YES;
    [self reloadFromStore];
}

- (void)storeDidChange:(NSNotification *)note {
    (void)note;
    [self reloadFromStore];
}

- (void)applicationDidBecomeActive:(NSNotification *)note {
    (void)note;
    [self refreshCameraAuthStatus];
    [self refreshAudioStatus];
}

- (void)reloadFromStore {
    if (!_didBuild || !_masterSlider) return;
    BOOL wasUpdating = _updating;
    _updating = YES;

    double master = _store.masterVolume * 100.0;
    [_masterSlider setValue:master notify:NO];
    _masterValueLabel.stringValue = [NSString stringWithFormat:@"%ld%%", (long)llround(master)];
    double music = _store.musicVolume * 100.0;
    [_musicSlider setValue:music notify:NO];
    _musicValueLabel.stringValue = [NSString stringWithFormat:@"%ld%%", (long)llround(music)];
    double sfx = _store.sfxVolume * 100.0;
    [_sfxSlider setValue:sfx notify:NO];
    _sfxValueLabel.stringValue = [NSString stringWithFormat:@"%ld%%", (long)llround(sfx)];
    [_muteToggle setOn:_store.muted notify:NO];

    [_difficultyControl setSelectedIndex:(NSInteger)_store.difficulty notify:NO];
    [_reduceMotionControl setSelectedIndex:_store.reduceMotionMode notify:NO];

    [_sourceControl setSelectedIndex:_store.controlSource notify:NO];
    [_previewToggle setOn:_store.showTrackingPreview notify:NO];
    [self reloadCameraPopup];

    _updating = wasUpdating;
    [self refreshAudioStatus];
    [self refreshCameraAuthStatus];
}

- (void)focusFirstControl {
    NSWindow *window = self.view.window;
    if (window && _masterSlider) [window makeFirstResponder:_masterSlider];
}

@end
