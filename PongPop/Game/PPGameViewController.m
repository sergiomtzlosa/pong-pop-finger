#import "PPGameViewController.h"
#import "PPGameView.h"
#import "PPGameChrome.h"
#import "PPGameSession.h"
#import "PPInputManager.h"
#import "PPCameraHandTracker.h"
#import "PPInputMath.h"
#import "PPTheme.h"
#import "PPViewport.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static NSString *PPFormatScore(int value) {
    static NSNumberFormatter *formatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSNumberFormatter alloc] init];
        formatter.numberStyle = NSNumberFormatterDecimalStyle;
        formatter.usesGroupingSeparator = YES;
        formatter.groupingSeparator = @",";
        formatter.groupingSize = 3;
    });
    NSString *s = [formatter stringFromNumber:@(value)];
    return s ?: [NSString stringWithFormat:@"%d", value];
}

static uint64_t PPNewSeed(void) {
    uint64_t seed = ((uint64_t)arc4random() << 32) | (uint64_t)arc4random();
    return seed ? seed : 0x9E3779B97F4A7C15ULL;
}

#pragma mark - Notice banner

@interface PPNoticeBannerView : NSView
@property (nonatomic, strong, readonly) NSTextField *label;
@property (nonatomic, strong, readonly) PPButton *actionButton;
@property (nonatomic, strong, readonly) PPButton *dismissButton;
@property (nonatomic, copy, nullable) void (^onAction)(void);
@property (nonatomic, copy, nullable) void (^onDismiss)(void);
- (void)configureWithMessage:(NSString *)message actionTitle:(nullable NSString *)actionTitle;
@end

@implementation PPNoticeBannerView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.wantsLayer = YES;
        _label = PPMakeWrappingLabel(@"", [PPTheme textFontOfSize:13.0 weight:NSFontWeightMedium], [PPTheme textPrimary]);
        _label.maximumNumberOfLines = 2;
        [_label.widthAnchor constraintLessThanOrEqualToConstant:400.0].active = YES;
        __weak PPNoticeBannerView *weakSelf = self;
        _actionButton = [[PPButton alloc] initWithTitle:@"Camera Settings" icon:PPIconGear hasIcon:YES style:PPButtonStyleSecondary];
        _actionButton.compact = YES;
        _actionButton.onPress = ^(PPButton *b) { (void)b; if (weakSelf.onAction) weakSelf.onAction(); };
        _dismissButton = [[PPButton alloc] initWithTitle:@"Dismiss" icon:PPIconClose hasIcon:YES style:PPButtonStyleGhost];
        _dismissButton.compact = YES;
        _dismissButton.onPress = ^(PPButton *b) { (void)b; if (weakSelf.onDismiss) weakSelf.onDismiss(); };
        NSStackView *row = PPMakeStack(NSUserInterfaceLayoutOrientationHorizontal, 10.0);
        row.alignment = NSLayoutAttributeCenterY;
        [row addArrangedSubview:_label];
        [row addArrangedSubview:_actionButton];
        [row addArrangedSubview:_dismissButton];
        [self addSubview:row];
        [NSLayoutConstraint activateConstraints:@[
            [row.topAnchor constraintEqualToAnchor:self.topAnchor constant:12.0],
            [row.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-12.0],
            [row.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16.0],
            [row.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12.0],
        ]];
        self.hidden = YES;
    }
    return self;
}

- (void)configureWithMessage:(NSString *)message actionTitle:(nullable NSString *)actionTitle {
    self.label.stringValue = message ?: @"";
    self.actionButton.hidden = (actionTitle.length == 0);
    if (actionTitle.length > 0) [self.actionButton setTitle:actionTitle icon:PPIconGear hasIcon:YES];
    [self setAccessibilityLabel:message];
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    CGRect r = CGRectInset(self.bounds, 1.0, 1.0);
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0.0, -4.0), 18.0, PPColorHex(0x000000, 0.5).CGColor);
    PPDrawRoundedRect(ctx, r, 16.0, PPColorHex(0x231F3F, 0.97), PPColorHex(0xFFC857, 0.65), 1.5);
    CGContextRestoreGState(ctx);
    PPDrawRoundedRect(ctx, CGRectMake(r.origin.x + 6.0, r.origin.y + 12.0, 3.0, r.size.height - 24.0),
                      1.5, [PPTheme amber], nil, 0.0);
}

@end

#pragma mark - Game view controller

@interface PPGameViewController () <PPGameViewDelegate, PPInputManagerDelegate>
@end

@implementation PPGameViewController {
    PPGameSession *_session;
    PPInputManager *_input;
    PPGameView *_gameView;
    PPHudBarView *_hudBar;
    PPButton *_backButton;
    NSTextField *_modeLabel;
    NSTextField *_modeSubLabel;
    NSTextField *_primaryLabel;
    NSTextField *_secondaryLabel;
    NSStackView *_centerStack;
    PPStatusPillView *_cameraPill;
    PPButton *_muteButton;
    PPButton *_pauseButton;
    PPNoticeBannerView *_notice;
    NSUInteger _noticeGeneration;

    PPPauseOverlayView *_pauseOverlay;
    PPGameOverOverlayView *_gameOverOverlay;
    BOOL _pauseOverlayShown;
    BOOL _gameOverOverlayShown;

    PPGameSnapshot _snap;
    BOOL _committedRecord;
    BOOL _allClear;
    BOOL _pausedForHandLoss;
    BOOL _handLossPromptShort;
    NSString *_pauseMessage;
    NSString *_appliedPauseMessage;
    PPGameResult *_result;
    BOOL _shutdown;

    // HUD caches so labels are only touched when values change.
    char _cachePrimaryC[64];
    char _cacheSecondaryC[192];
    NSInteger _cachePrimaryColor;
    NSString *_cacheSub;
    NSString *_cacheMuteIcon;
    NSInteger _summaryKey;

    // Overlay transition tracking for focus hand-off.
    BOOL _prevSyncPaused;
    BOOL _prevSyncOver;

    // Debug FPS overlay.
    double _fpsAccum;
    int _fpsFrames;
    double _fpsValue;
    BOOL _showDebugOverlay;

    NSMutableArray *_windowObservers;
    BOOL _observersInstalled;
    BOOL _pendingInactivePause;
}

- (instancetype)initWithStore:(PPAppStore *)store
                        audio:(PPAudioEngine *)audio
                         mode:(PPGameMode)mode
                   difficulty:(PPDifficulty)difficulty
                     opponent:(PPOpponent)opponent {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _store = store;
        _audio = audio;
        _mode = mode;
        _difficulty = difficulty;
        _opponent = (mode == PPGameModeClassic) ? opponent : PPOpponentAI;
        memset(&_snap, 0, sizeof(_snap));
        _windowObservers = [NSMutableArray array];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    for (id token in _windowObservers) [[NSNotificationCenter defaultCenter] removeObserver:token];
    [_windowObservers removeAllObjects];
    [_input endGame];
}

#pragma mark - View setup

- (void)loadView {
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 1280, 760)];
    root.wantsLayer = YES;
    root.layer.backgroundColor = [PPTheme ink].CGColor;
    self.view = root;

    _gameView = [[PPGameView alloc] initWithFrame:NSZeroRect];
    _gameView.translatesAutoresizingMaskIntoConstraints = NO;
    _gameView.delegate = self;
    [root addSubview:_gameView];

    _hudBar = [[PPHudBarView alloc] initWithFrame:NSZeroRect];
    [root addSubview:_hudBar];

    // Left cluster: back + mode title.
    _backButton = [[PPButton alloc] initWithTitle:@"Menu" icon:PPIconBack hasIcon:YES style:PPButtonStyleGhost];
    _backButton.compact = YES;
    __weak PPGameViewController *weakSelf = self;
    _backButton.onPress = ^(PPButton *b) { (void)b; [weakSelf requestExitToMenu]; };
    [_backButton setAccessibilityLabel:@"Back to Menu"];

    _modeLabel = PPMakeLabel(@"", [PPTheme displayFontOfSize:16.5 weight:NSFontWeightBold], [PPTheme textPrimary]);
    _modeSubLabel = PPMakeLabel(@"", [PPTheme textFontOfSize:11.5 weight:NSFontWeightSemibold], [PPTheme textMuted]);
    NSStackView *titleStack = PPMakeStack(NSUserInterfaceLayoutOrientationVertical, 0.0);
    titleStack.alignment = NSLayoutAttributeLeading;
    [titleStack addArrangedSubview:_modeLabel];
    [titleStack addArrangedSubview:_modeSubLabel];
    NSStackView *leftCluster = PPMakeStack(NSUserInterfaceLayoutOrientationHorizontal, 12.0);
    leftCluster.alignment = NSLayoutAttributeCenterY;
    [leftCluster addArrangedSubview:_backButton];
    [leftCluster addArrangedSubview:titleStack];

    // Center cluster: primary score/timer + secondary detail line.
    _primaryLabel = PPMakeLabel(@"", [PPTheme monoFontOfSize:27.0 weight:NSFontWeightBold], [PPTheme textPrimary]);
    _primaryLabel.alignment = NSTextAlignmentCenter;
    _secondaryLabel = PPMakeLabel(@"", [PPTheme textFontOfSize:11.5 weight:NSFontWeightSemibold], [PPTheme textMuted]);
    _secondaryLabel.alignment = NSTextAlignmentCenter;
    _centerStack = PPMakeStack(NSUserInterfaceLayoutOrientationVertical, 0.0);
    _centerStack.alignment = NSLayoutAttributeCenterX;
    [_centerStack addArrangedSubview:_primaryLabel];
    [_centerStack addArrangedSubview:_secondaryLabel];

    // Right cluster: camera pill, mute, pause.
    _cameraPill = [[PPStatusPillView alloc] initWithFrame:NSZeroRect];
    _cameraPill.hidden = YES;
    _muteButton = [[PPButton alloc] initWithTitle:@"" icon:PPIconSpeakerOn hasIcon:YES style:PPButtonStyleGhost];
    _muteButton.compact = YES;
    _muteButton.onPress = ^(PPButton *b) { (void)b; [weakSelf toggleMute]; };
    _pauseButton = [[PPButton alloc] initWithTitle:@"Pause" icon:PPIconPause hasIcon:YES style:PPButtonStyleSecondary];
    _pauseButton.compact = YES;
    _pauseButton.onPress = ^(PPButton *b) { (void)b; [weakSelf togglePause]; };
    NSStackView *rightCluster = PPMakeStack(NSUserInterfaceLayoutOrientationHorizontal, 8.0);
    rightCluster.alignment = NSLayoutAttributeCenterY;
    [rightCluster addArrangedSubview:_cameraPill];
    [rightCluster addArrangedSubview:_muteButton];
    [rightCluster addArrangedSubview:_pauseButton];

    NSView *leftSpacer = [[NSView alloc] initWithFrame:NSZeroRect];
    leftSpacer.translatesAutoresizingMaskIntoConstraints = NO;
    NSView *rightSpacer = [[NSView alloc] initWithFrame:NSZeroRect];
    rightSpacer.translatesAutoresizingMaskIntoConstraints = NO;
    for (NSView *sp in @[leftSpacer, rightSpacer]) {
        [sp setContentHuggingPriority:1.0 forOrientation:NSLayoutConstraintOrientationHorizontal];
        [sp setContentCompressionResistancePriority:1.0 forOrientation:NSLayoutConstraintOrientationHorizontal];
        [sp.widthAnchor constraintGreaterThanOrEqualToConstant:8.0].active = YES;
    }

    NSStackView *hudContent = PPMakeStack(NSUserInterfaceLayoutOrientationHorizontal, 12.0);
    hudContent.distribution = NSStackViewDistributionFill;
    hudContent.alignment = NSLayoutAttributeCenterY;
    for (NSView *v in @[leftCluster, leftSpacer, _centerStack, rightSpacer, rightCluster]) {
        [hudContent addArrangedSubview:v];
    }
    [leftSpacer.widthAnchor constraintEqualToAnchor:rightSpacer.widthAnchor].active = YES;
    [_hudBar addSubview:hudContent];

    // Overlays cover the arena only; the HUD bar stays interactive.
    _pauseOverlay = [[PPPauseOverlayView alloc] initWithSubtitle:@"" controlsSummary:@""];
    _pauseOverlay.hidden = YES;
    [root addSubview:_pauseOverlay];
    _gameOverOverlay = [[PPGameOverOverlayView alloc] init];
    _gameOverOverlay.hidden = YES;
    [root addSubview:_gameOverOverlay];

    // Camera fallback notice banner.
    _notice = [[PPNoticeBannerView alloc] initWithFrame:NSZeroRect];
    _notice.onAction = ^{ [PPCameraHandTracker openCameraPrivacySettings]; };
    _notice.onDismiss = ^{ [weakSelf hideNotice]; };
    [root addSubview:_notice];

    [NSLayoutConstraint activateConstraints:@[
        [_hudBar.topAnchor constraintEqualToAnchor:root.topAnchor],
        [_hudBar.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [_hudBar.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [_hudBar.bottomAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.topAnchor constant:56.0],

        [hudContent.topAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.topAnchor],
        [hudContent.heightAnchor constraintEqualToConstant:56.0],
        [hudContent.leadingAnchor constraintEqualToAnchor:_hudBar.leadingAnchor constant:18.0],
        [hudContent.trailingAnchor constraintEqualToAnchor:_hudBar.trailingAnchor constant:-18.0],

        [_gameView.topAnchor constraintEqualToAnchor:_hudBar.bottomAnchor],
        [_gameView.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [_gameView.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [_gameView.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],

        [_pauseOverlay.topAnchor constraintEqualToAnchor:_hudBar.bottomAnchor],
        [_pauseOverlay.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [_pauseOverlay.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [_pauseOverlay.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],

        [_gameOverOverlay.topAnchor constraintEqualToAnchor:_hudBar.bottomAnchor],
        [_gameOverOverlay.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [_gameOverOverlay.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [_gameOverOverlay.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],

        [_notice.topAnchor constraintEqualToAnchor:_hudBar.bottomAnchor constant:12.0],
        [_notice.centerXAnchor constraintEqualToAnchor:_gameView.centerXAnchor],
        [_notice.leadingAnchor constraintGreaterThanOrEqualToAnchor:_gameView.leadingAnchor constant:16.0],
    ]];
}

- (void)viewDidLoad {
    [super viewDidLoad];

    uint64_t seed = PPNewSeed();
    PPGameConfig config = [PPGameSession configForMode:_mode difficulty:_difficulty opponent:_opponent seed:seed];
    _session = [[PPGameSession alloc] initWithConfig:config];
    _snap = [_session snapshot];

    _input = [[PPInputManager alloc] initWithStore:_store delegate:self];
    [_input beginGameWithConfig:config];

    _showDebugOverlay = [NSUserDefaults.standardUserDefaults boolForKey:@"PPShowFPS"];
    _gameView.renderer.reduceMotion = PPReduceMotionForMode(_store.reduceMotionMode);
    _gameView.renderer.displayScale = 2.0;

    __weak PPGameViewController *weakSelf = self;
    _pauseOverlay.onResume = ^{ [weakSelf attemptResume]; };
    _pauseOverlay.onRestart = ^{ [weakSelf restartMatch]; };
    _pauseOverlay.onSettings = ^{ [weakSelf requestOpenSettings]; };
    _pauseOverlay.onQuit = ^{ [weakSelf requestExitToMenu]; };
    _gameOverOverlay.onPlayAgain = ^{ [weakSelf restartMatch]; };
    _gameOverOverlay.onChangeMode = ^{ [weakSelf requestChangeMode]; };

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(storeDidChange:)
                                                 name:PPAppStoreDidChangeNotification
                                               object:_store];
    [self configureStaticHUD];
    [self refreshHUDForce:YES];
    [self refreshMuteButtonForce:YES];
    [self refreshCameraPill];
    [self applyAudioState];
    _gameView.snapshot = _snap;
}

- (PPControlSource)effectiveControlSource {
    if (_input.cameraFallbackActive) return _input.effectiveSource;
    return _input.activeSource;
}

- (NSInteger)summaryKeyForSource:(PPControlSource)source {
    return (NSInteger)source + (_input.cameraFallbackActive ? 10 : 0) +
           (_opponent == PPOpponentLocal2P && _mode == PPGameModeClassic ? 100 : 0);
}

- (void)configureStaticHUD {
    __weak PPGameViewController *weakSelf = self;
    _modeLabel.stringValue = [PPTheme nameForMode:_mode];
    NSString *detail = @"";
    if (_mode == PPGameModeClassic) {
        detail = (_opponent == PPOpponentLocal2P) ? @"Local 2P  ·  Keyboard" : [NSString stringWithFormat:@"vs AI  ·  %@", [PPTheme difficultyName:_difficulty]];
    } else if (_mode == PPGameModeBreakout) {
        detail = [NSString stringWithFormat:@"Solo  ·  Level %d", MAX(1, _snap.level)];
    } else {
        detail = [NSString stringWithFormat:@"vs AI  ·  %@", [PPTheme difficultyName:_difficulty]];
    }
    NSString *upperDetail = detail.uppercaseString;
    if (![_cacheSub isEqualToString:upperDetail]) {
        _cacheSub = upperDetail;
        _modeSubLabel.stringValue = upperDetail;
    }

    PPControlSource source = [self effectiveControlSource];
    _summaryKey = [self summaryKeyForSource:source];
    NSString *summary = @"";
    BOOL horizontal = (_mode == PPGameModeBreakout);
    if (_opponent == PPOpponentLocal2P && _mode == PPGameModeClassic) {
        summary = @"Player 1: W / S   ·   Player 2: ↑ / ↓   ·   Space: serve   ·   Esc / P: pause   ·   R: restart   ·   M: mute";
    } else if (source == PPControlSourceMouse) {
        summary = horizontal
            ? @"Move the mouse left / right inside the arena   ·   Click / Space: launch   ·   Esc / P: pause   ·   R: restart"
            : @"Move the mouse up / down inside the arena   ·   Click / Space: serve   ·   Esc / P: pause   ·   R: restart";
    } else if (source == PPControlSourceCamera) {
        summary = horizontal
            ? @"Move your whole hand left / right   ·   Space: launch   ·   Camera loss auto-pauses   ·   Esc / P: pause"
            : @"Move your whole hand up / down   ·   Space: serve   ·   Camera loss auto-pauses   ·   Esc / P: pause";
    } else if (horizontal) {
        summary = @"A / D or ← / →: move   ·   Space: launch   ·   Esc / P: pause   ·   R: restart   ·   M: mute";
    } else {
        summary = @"W / S or ↑ / ↓: move   ·   Space: serve   ·   Esc / P: pause   ·   R: restart   ·   M: mute";
    }
    NSString *subtitle = [NSString stringWithFormat:@"%@  ·  %@", [PPTheme nameForMode:_mode], detail];
    BOOL wasPaused = _pauseOverlayShown;
    [_pauseOverlay removeFromSuperview];
    _pauseOverlay = [[PPPauseOverlayView alloc] initWithSubtitle:subtitle controlsSummary:summary];
    _pauseOverlay.hidden = !_pauseOverlayShown;
    _appliedPauseMessage = nil;
    [self applyPauseOverlayMessage:[self currentPauseOverlayMessage]];
    _pauseOverlay.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_pauseOverlay positioned:NSWindowBelow relativeTo:_notice];
    [NSLayoutConstraint activateConstraints:@[
        [_pauseOverlay.topAnchor constraintEqualToAnchor:_hudBar.bottomAnchor],
        [_pauseOverlay.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_pauseOverlay.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_pauseOverlay.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];
    _pauseOverlay.onResume = ^{ [weakSelf attemptResume]; };
    _pauseOverlay.onRestart = ^{ [weakSelf restartMatch]; };
    _pauseOverlay.onSettings = ^{ [weakSelf requestOpenSettings]; };
    _pauseOverlay.onQuit = ^{ [weakSelf requestExitToMenu]; };
    if (wasPaused && _pauseOverlayShown) {
        dispatch_async(dispatch_get_main_queue(), ^{
            PPGameViewController *ss = weakSelf;
            if (ss && ss->_pauseOverlayShown) [ss->_pauseOverlay focusDefaultButton];
        });
    }
}

- (void)viewDidAppear {
    [super viewDidAppear];
    [self installWindowObservers];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_shutdown) return;
        NSWindow *window = self.view.window;
        if (window && !self->_pauseOverlayShown && !self->_gameOverOverlayShown) {
            [window makeFirstResponder:self->_gameView];
        }
    });
}

- (void)viewWillDisappear {
    [super viewWillDisappear];
    [self removeWindowObservers];
    [_input clearHeldKeys];
    [NSCursor.arrowCursor set];
}

- (void)installWindowObservers {
    if (_observersInstalled) return;
    NSWindow *window = self.view.window;
    if (!window) return;
    _observersInstalled = YES;
    __weak PPGameViewController *weakSelf = self;
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    void (^handler)(NSNotification *) = ^(NSNotification *note) {
        (void)note;
        [weakSelf handleWindowInactive];
    };
    for (NSString *name in @[NSWindowDidResignKeyNotification, NSWindowDidMiniaturizeNotification]) {
        id token = [nc addObserverForName:name object:window queue:NSOperationQueue.mainQueue usingBlock:handler];
        if (token) [_windowObservers addObject:token];
    }
    id keyToken = [nc addObserverForName:NSWindowDidBecomeKeyNotification object:window queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        (void)note;
        PPGameViewController *ss = weakSelf;
        if (ss) ss->_pendingInactivePause = NO;
    }];
    if (keyToken) [_windowObservers addObject:keyToken];
    id occToken = [nc addObserverForName:NSWindowDidChangeOcclusionStateNotification object:window queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        NSWindow *w = weakSelf.view.window;
        if (w && !(w.occlusionState & NSWindowOcclusionStateVisible)) [weakSelf handleWindowInactive];
    }];
    if (occToken) [_windowObservers addObject:occToken];
}

- (void)removeWindowObservers {
    if (!_observersInstalled) return;
    _observersInstalled = NO;
    for (id token in _windowObservers) [[NSNotificationCenter defaultCenter] removeObserver:token];
    [_windowObservers removeAllObjects];
}

- (void)storeDidChange:(NSNotification *)note {
    (void)note;
    _gameView.renderer.reduceMotion = PPReduceMotionForMode(_store.reduceMotionMode);
    [self refreshMuteButtonForce:NO];
    [self refreshCameraPill];
    _gameView.previewVisible = (_store.showTrackingPreview && _input.cameraActive);
}

#pragma mark - Navigation and commands

- (void)requestExitToMenu {
    if (_shutdown) return;
    [self shutdown];
    if (self.onExitToMenu) self.onExitToMenu();
}

- (void)requestChangeMode {
    if (_shutdown) return;
    [self shutdown];
    if (self.onChangeMode) self.onChangeMode();
}

- (void)requestOpenSettings {
    if (_shutdown) return;
    void (^cb)(void) = self.onOpenSettings;
    [self shutdown];
    if (cb) cb();
}

- (void)toggleMute {
    _store.muted = !_store.muted;
    if (!_store.muted) [_audio playSFX:PPAudioSfxUIClick param:0.5f];
    [self refreshMuteButtonForce:NO];
}

- (void)refreshMuteButtonForce:(BOOL)force {
    BOOL muted = _store.muted || _store.masterVolume <= 0.001;
    NSString *key = muted ? @"off" : @"on";
    if (!force && _cacheMuteIcon && [key isEqualToString:_cacheMuteIcon]) return;
    _cacheMuteIcon = key;
    _muteButton.icon = muted ? PPIconSpeakerOff : PPIconSpeakerOn;
    [_muteButton setAccessibilityLabel:(muted ? @"Unmute sound" : @"Mute sound")];
    [_muteButton setAccessibilityHelp:@"Toggle all game audio (M)"];
}

- (void)togglePause {
    if (_shutdown) return;
    PPGameState st = _session.state;
    if (st == PPGameStatePaused) {
        [self attemptResume];
    } else if (st == PPGameStateGameOver) {
        // Result overlay owns the screen; buttons handle navigation.
    } else {
        [self pauseGameWithMessage:nil handLost:NO];
    }
}

- (void)pauseGameWithMessage:(nullable NSString *)message handLost:(BOOL)handLost {
    _pendingInactivePause = NO;
    PPGameState st = _session.state;
    if (st == PPGameStatePaused || st == PPGameStateGameOver) return;
    [_session pause];
    _pausedForHandLoss = handLost;
    _handLossPromptShort = NO;
    _pauseMessage = [message copy];
    [_input clearHeldKeys];
    _gameView.pointerTrackingActive = NO;
    _audio.paused = YES;
    _audio.intensity = PPAudioIntensityLow;
    [_audio playSFX:PPAudioSfxPause param:0.55f];
    [self syncOverlays];
    [self announce:(message ?: @"Paused")];
    if (message.length > 0) [self showCameraNoticeWithMessage:message];
}

- (void)attemptResume {
    if (_session.state != PPGameStatePaused) return;
    BOOL needsHand = _pausedForHandLoss && _input.cameraActive;
    if (needsHand && !_input.handTracked) {
        _handLossPromptShort = YES;
        [self applyPauseOverlayMessage:@"Show your hand to the camera, then press Resume or Space."];
        PPPostUISound(PPAudioSfxUIHover, 0.4f);
        return;
    }
    _pendingInactivePause = NO;
    _pausedForHandLoss = NO;
    _handLossPromptShort = NO;
    _pauseMessage = nil;
    [self applyPauseOverlayMessage:nil];
    [_input clearHeldKeys];
    [_session resume];
    _audio.paused = NO;
    [_audio playSFX:PPAudioSfxResume param:0.55f];
    _snap = [_session snapshot];
    [self hideNotice];
    [self syncOverlays];
    [self applyAudioState];
    [self announce:@"Resumed"];
}

- (void)restartMatch {
    PPGameState st = _session.state;
    if (st != PPGameStatePaused && st != PPGameStateGameOver) return;
    [_session restartWithSeed:PPNewSeed()];
    _committedRecord = NO;
    _allClear = NO;
    _result = nil;
    _pendingInactivePause = NO;
    _pausedForHandLoss = NO;
    _handLossPromptShort = NO;
    _pauseMessage = nil;
    _pauseOverlayShown = NO;
    _gameOverOverlayShown = NO;
    _pauseOverlay.hidden = YES;
    _gameOverOverlay.hidden = YES;
    [self applyPauseOverlayMessage:nil];
    [_gameView.renderer reset];
    [_input clearHeldKeys];
    _snap = [_session snapshot];
    [self hideNotice];
    _audio.paused = NO;
    [_audio playSFX:PPAudioSfxResume param:0.5f];
    [self refreshHUDForce:YES];
    [self applyAudioState];
    // Begin a fresh match with a new seed in the input manager's config so
    // camera/2P wiring is re-evaluated cleanly.
    if (_input.cameraFallbackActive || _input.activeSource == PPControlSourceCamera) {
        [_input endGame];
        [_input beginGameWithConfig:_session.config];
    }
    [self syncOverlays];
    [self refreshCameraPill];
    [self announce:@"Match restarted"];
    NSWindow *window = _gameView.window;
    if (window) [window makeFirstResponder:_gameView];
}

- (void)shutdown {
    if (_shutdown) return;
    _shutdown = YES;
    _pendingInactivePause = NO;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self removeWindowObservers];
    [_input clearHeldKeys];
    _input.delegate = nil;
    [_input endGame];
    _gameView.delegate = nil;
    [_gameView stopDisplayLink];
    _gameView.previewLayer = nil;
    _gameView.pointerTrackingActive = NO;
    [NSCursor.arrowCursor set];
    _audio.paused = NO;
    _audio.intensity = PPAudioIntensityLow;
    _audio.scene = PPAudioSceneMenu;
}

#pragma mark - Frame tick

- (void)gameView:(PPGameView *)view didTickWithDelta:(double)delta timestamp:(double)timestamp {
    (void)view;
    (void)timestamp;
    if (_shutdown) return;
    double dt = delta;
    if (!isfinite(dt) || dt < 0.0) dt = 0.0;
    if (dt > 0.1) dt = 0.1;

    // The hand-loss state machine runs even while paused so reacquisition is
    // detected before the player resumes.
    [_input updateHandLossWithDelta:dt];
    [self resolvePendingInactivePauseIfNeeded];

    PPGameState state = _session.state;
    if (state != PPGameStatePaused && state != PPGameStateGameOver) {
        PPInputState in = [_input currentInputState];
        [_session advanceWithInput:in frameDelta:dt];
    }

    [self drainEvents];

    _snap = [_session snapshot];
    double alpha = [_session interpolationAlpha];
    BOOL frozen = (_snap.state == PPGameStatePaused || _snap.state == PPGameStateGameOver);
    [_gameView.renderer updateWithDelta:(frozen ? 0.0 : dt)];

    if (_snap.state == PPGameStateGameOver && !_committedRecord) {
        [self commitRecordsAndShowGameOver];
    }

    [self syncOverlays];
    [self refreshHUD];
    [self refreshCameraPill];
    [self applyAudioState];

    BOOL mouseDriving = !_input.isLocal2P && _input.activeSource == PPControlSourceMouse &&
                        _input.effectiveSource == PPControlSourceMouse;
    _gameView.pointerTrackingActive = mouseDriving && !frozen;
    _gameView.previewVisible = (_store.showTrackingPreview && _input.cameraActive);
    _gameView.snapshot = _snap;
    _gameView.interpolationAlpha = alpha;

#if DEBUG
    [self updateDebugOverlayWithDelta:dt];
#endif
}

#pragma mark - Events

- (void)drainEvents {
    PPGameEvent events[64];
    NSUInteger n = 0;
    int guard = 0;
    while ((n = [_session copyEvents:events maxCount:64]) > 0 && guard++ < 8) {
        for (NSUInteger i = 0; i < n; i++) [self handleEvent:events[i]];
        if (n < 64) break;
    }
}

- (void)handleEvent:(PPGameEvent)e {
    [_gameView.renderer handleEvent:e snapshot:_snap];
    PPGameSnapshot cur = [_session snapshot];
    switch (e.type) {
        case PPGameEventPaddleHit: {
            double speedHeat = PPClamp((cur.ballSpeed - PP_CLASSIC_BALL_SPEED) /
                                       (PP_CLASSIC_BALL_SPEED_MAX - PP_CLASSIC_BALL_SPEED), 0.0, 1.0);
            float param = (float)PPClamp(0.25 + fabs(e.value) * 0.35 + speedHeat * 0.4, 0.0, 1.0);
            [_audio playSFX:PPAudioSfxPaddleHit param:param];
            break;
        }
        case PPGameEventWallHit:
            [_audio playSFX:PPAudioSfxWallHit param:0.32f];
            break;
        case PPGameEventBrickHit:
            [_audio playSFX:PPAudioSfxWallHit param:0.45f];
            break;
        case PPGameEventBrickCracked:
            [_audio playSFX:PPAudioSfxBrickCrack param:0.5f];
            break;
        case PPGameEventBrickDestroyed: {
            float heat = (float)PPClamp((cur.combo - 1) / 12.0, 0.0, 1.0);
            [_audio playSFX:PPAudioSfxBrickBreak param:heat];
            break;
        }
        case PPGameEventPickupSpawned:
            [_audio playSFX:PPAudioSfxPickupSpawn param:0.5f];
            break;
        case PPGameEventPickupCollected:
            [_audio playSFX:PPAudioSfxPickupCollect param:0.8f];
            [self announce:(e.intValue == PPPickupWide ? @"Wide paddle collected" : @"Multi-ball collected")];
            break;
        case PPGameEventTargetHit: {
            float heat = (float)PPClamp((double)MAX(1, e.intValue) / 8.0, 0.0, 1.0);
            [_audio playSFX:PPAudioSfxTargetHit param:heat];
            [self announce:[NSString stringWithFormat:@"Target hit. %d points, combo %d.", (int)llround(e.value), e.intValue]];
            break;
        }
        case PPGameEventScore: {
            [_audio playSFX:PPAudioSfxScore param:(e.intValue == 0 ? 0.9f : 0.45f)];
            NSString *who;
            if (cur.opponent == PPOpponentLocal2P) who = (e.intValue == 0) ? @"Player 1 scores" : @"Player 2 scores";
            else who = (e.intValue == 0) ? @"Point for you" : @"Point for the opponent";
            [self announce:[NSString stringWithFormat:@"%@. %d to %d.", who, cur.score[0], cur.score[1]]];
            break;
        }
        case PPGameEventLifeLost:
            [_audio playSFX:PPAudioSfxLifeLost param:0.6f];
            [self announce:(e.intValue > 0 ? [NSString stringWithFormat:@"Life lost. %d lives left.", e.intValue] : @"Last life lost.")];
            break;
        case PPGameEventLevelCleared:
            [_audio playSFX:PPAudioSfxScore param:1.0f];
            [self announce:[NSString stringWithFormat:@"Level %d cleared. Bonus %d.", e.intValue, (int)llround(e.value)]];
            break;
        case PPGameEventCountdownTick:
            [_audio playSFX:PPAudioSfxCountdownTick param:(float)e.intValue / 3.0f];
            break;
        case PPGameEventTimeWarning:
            [_audio playSFX:PPAudioSfxTimeWarning param:(float)PPClamp((double)e.intValue / 10.0, 0.2, 1.0)];
            if (e.intValue <= 5 && e.intValue > 0) {
                [self announce:[NSString stringWithFormat:@"%d seconds left", e.intValue]];
            }
            break;
        case PPGameEventMatchWon:
            if (_mode == PPGameModeBreakout) _allClear = YES;
            [_audio playSFX:PPAudioSfxMatchWin param:0.0f];
            break;
        case PPGameEventMatchLost:
            [_audio playSFX:PPAudioSfxMatchLose param:0.0f];
            break;
        case PPGameEventTimeUp:
            [_audio playSFX:PPAudioSfxTimeUp param:0.0f];
            break;
        case PPGameEventPlayerMiss:
            [_audio playSFX:PPAudioSfxLifeLost param:0.22f];
            [self announce:@"Missed! Minus 3 seconds."];
            break;
        case PPGameEventBallLaunched:
            [_audio playSFX:PPAudioSfxWallHit param:0.55f];
            break;
        default:
            break;
    }
}

- (void)announce:(NSString *)text {
    if (text.length == 0) return;
    NSView *view = self.view;
    if (!view) return;
    NSAccessibilityPostNotificationWithUserInfo(view, NSAccessibilityAnnouncementRequestedNotification, @{
        NSAccessibilityAnnouncementKey: text,
        NSAccessibilityPriorityKey: @(NSAccessibilityPriorityMedium),
    });
}

#pragma mark - Records and game over

- (void)commitRecordsAndShowGameOver {
    _committedRecord = YES;
    PPGameResult *result = [[PPGameResult alloc] init];
    NSString *headline = @"Game Over";
    NSString *subtitle = @"";
    NSString *badge = nil;
    BOOL positive = NO;
    NSArray<NSString *> *titles = @[];
    NSArray<NSString *> *values = @[];

    if (_mode == PPGameModeClassic) {
        int p1 = _snap.score[0];
        int p2 = _snap.score[1];
        NSInteger bestRally = MAX(0, _snap.bestRally);
        if (_opponent == PPOpponentLocal2P) {
            BOOL p1Won = (p1 >= p2);
            headline = p1Won ? @"Player 1 Wins" : @"Player 2 Wins";
            subtitle = [NSString stringWithFormat:@"Final score  %d – %d", p1, p2];
            positive = YES;
            titles = @[ @"PLAYER 1", @"PLAYER 2", @"BEST RALLY" ];
            values = @[ [NSString stringWithFormat:@"%d", p1], [NSString stringWithFormat:@"%d", p2],
                        [NSString stringWithFormat:@"%ld", (long)bestRally] ];
        } else {
            BOOL won = (p1 > p2);
            NSInteger prevBest = [_store classicBestRallyForDifficulty:_difficulty];
            NSInteger prevWins = [_store classicWinsForDifficulty:_difficulty];
            NSInteger prevLosses = [_store classicLossesForDifficulty:_difficulty];
            [_store recordClassicWin:won rally:bestRally difficulty:_difficulty];
            NSInteger wins = [_store classicWinsForDifficulty:_difficulty];
            NSInteger losses = [_store classicLossesForDifficulty:_difficulty];
            BOOL newBestRally = (bestRally > prevBest && bestRally > 0);
            BOOL firstWin = (won && prevWins == 0);
            headline = won ? @"Victory" : @"Defeat";
            subtitle = won
                ? [NSString stringWithFormat:@"You reached %d first against %@ AI.", _snap.winScore, [PPTheme difficultyName:_difficulty]]
                : [NSString stringWithFormat:@"%@ AI reached %d first. Final score %d – %d.", [PPTheme difficultyName:_difficulty], _snap.winScore, p1, p2];
            positive = won;
            if (newBestRally) badge = @"NEW BEST RALLY!";
            else if (firstWin) badge = @"FIRST WIN!";
            titles = @[ @"YOUR SCORE", @"OPPONENT", @"BEST RALLY" ];
            values = @[ [NSString stringWithFormat:@"%d", p1], [NSString stringWithFormat:@"%d", p2],
                        [NSString stringWithFormat:@"%ld", (long)bestRally] ];
            (void)prevLosses;
            (void)wins;
            (void)losses;
        }
    } else if (_mode == PPGameModeBreakout) {
        NSInteger score = MAX(0, _snap.score[0]);
        NSInteger level = MAX(1, MIN(_snap.level, PP_BREAKOUT_LEVELS));
        NSInteger prevBestScore = [_store breakoutBestScore];
        NSInteger prevBestLevel = [_store breakoutBestLevel];
        BOOL newBest = [_store recordBreakoutScore:score level:level];
        NSInteger bestScore = MAX(prevBestScore, score);
        BOOL allClear = _allClear;
        headline = allClear ? @"All Clear" : @"Game Over";
        if (allClear) {
            subtitle = [NSString stringWithFormat:@"All %d levels cleared with %@ points!", PP_BREAKOUT_LEVELS, PPFormatScore((int)score)];
        } else {
            subtitle = [NSString stringWithFormat:@"Reached level %ld of %d with %@ points.",
                        (long)level, PP_BREAKOUT_LEVELS, PPFormatScore((int)score)];
        }
        positive = allClear || newBest;
        if (newBest && score > 0) badge = @"NEW BEST SCORE!";
        else if (level > prevBestLevel && allClear) badge = @"FULL RUN!";
        titles = @[ @"SCORE", @"HIGH SCORE", @"LEVEL REACHED" ];
        values = @[ PPFormatScore((int)score), PPFormatScore((int)bestScore),
                    [NSString stringWithFormat:@"%ld / %d", (long)level, PP_BREAKOUT_LEVELS] ];
    } else {
        NSInteger score = MAX(0, _snap.score[0]);
        NSInteger combo = MAX(1, _snap.maxCombo);
        NSInteger prevBestScore = [_store blitzBestScoreForDifficulty:_difficulty];
        NSInteger prevBestCombo = [_store blitzBestComboForDifficulty:_difficulty];
        BOOL newBest = [_store recordBlitzScore:score combo:combo difficulty:_difficulty];
        NSInteger bestScore = MAX(prevBestScore, score);
        BOOL newCombo = (combo > prevBestCombo && combo > 1);
        headline = @"Time's Up";
        subtitle = [NSString stringWithFormat:@"%@ difficulty  ·  %@ points in 60 seconds.",
                    [PPTheme difficultyName:_difficulty], PPFormatScore((int)score)];
        positive = newBest || newCombo;
        if (newBest && score > 0) badge = @"NEW BEST SCORE!";
        else if (newCombo) badge = @"NEW BEST COMBO!";
        titles = @[ @"SCORE", @"BEST COMBO", @"HIGH SCORE" ];
        values = @[ PPFormatScore((int)score), [NSString stringWithFormat:@"×%ld", (long)combo],
                    PPFormatScore((int)bestScore) ];
    }

    result.headline = headline;
    result.subtitle = subtitle;
    result.badgeText = badge;
    result.statTitles = titles;
    result.statValues = values;
    result.positive = positive;
    _result = result;

    _pauseOverlayShown = NO;
    _pauseOverlay.hidden = YES;
    _gameOverOverlayShown = YES;
    _gameOverOverlay.hidden = NO;
    [_gameOverOverlay configureWithResult:result];
    _audio.paused = NO;
    [self syncOverlays];
    __weak PPGameViewController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        PPGameViewController *ss = weakSelf;
        if (ss && ss->_gameOverOverlayShown) [ss->_gameOverOverlay focusDefaultButton];
    });
    [self announce:[NSString stringWithFormat:@"%@. %@", headline, subtitle]];
}

#pragma mark - Overlay sync

- (NSString *)handLossPauseMessage {
    if (!_input.cameraActive) {
        return @"Camera unavailable. Press Resume to continue with keyboard.";
    }
    if (_input.handTracked) {
        return @"Hand detected. Press Resume or Space to continue.";
    }
    if (_handLossPromptShort) {
        return @"Show your hand to the camera, then press Resume or Space.";
    }
    return @"Hand lost. Show your hand to the camera, then press Resume or Space.";
}

- (NSString *)currentPauseOverlayMessage {
    if (_session.state == PPGameStatePaused && _pausedForHandLoss) {
        return [self handLossPauseMessage];
    }
    return _pauseMessage;
}

- (void)applyPauseOverlayMessage:(nullable NSString *)message {
    if (message == _appliedPauseMessage) return;
    if (message && _appliedPauseMessage && [message isEqualToString:_appliedPauseMessage]) return;
    _appliedPauseMessage = [message copy];
    [_pauseOverlay setMessage:message];
}

- (void)syncOverlays {
    PPGameState st = _session.state;
    BOOL paused = (st == PPGameStatePaused);
    BOOL over = (st == PPGameStateGameOver);
    BOOL wasPaused = _prevSyncPaused;
    BOOL wasOver = _prevSyncOver;

    if (paused != _pauseOverlayShown) {
        _pauseOverlayShown = paused;
        _pauseOverlay.hidden = !paused;
        if (paused) {
            [self applyPauseOverlayMessage:[self currentPauseOverlayMessage]];
            __weak PPGameViewController *weakSelf = self;
            dispatch_async(dispatch_get_main_queue(), ^{
                PPGameViewController *ss = weakSelf;
                if (ss && ss->_pauseOverlayShown) [ss->_pauseOverlay focusDefaultButton];
            });
        } else {
            [self applyPauseOverlayMessage:nil];
        }
    } else if (paused && _pausedForHandLoss) {
        // Keep the hand-loss guidance current while paused: reacquire, a
        // second loss, or a camera fallback must replace the visible prompt.
        [self applyPauseOverlayMessage:[self handLossPauseMessage]];
    }
    if (over != _gameOverOverlayShown) {
        _gameOverOverlayShown = over;
        _gameOverOverlay.hidden = !over;
        if (over) {
            PPGameViewController *ss = self;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (ss->_gameOverOverlayShown) [ss->_gameOverOverlay focusDefaultButton];
            });
        }
    }
    _prevSyncPaused = paused;
    _prevSyncOver = over;

    // Keep the HUD Pause button in sync with the pause state.
    NSString *pauseTitle = paused ? @"Resume" : @"Pause";
    PPIconType pauseIcon = paused ? PPIconPlay : PPIconPause;
    if (![_pauseButton.title isEqualToString:pauseTitle] ||
        _pauseButton.icon != pauseIcon || !_pauseButton.hasIcon) {
        [_pauseButton setTitle:pauseTitle icon:pauseIcon hasIcon:YES];
    }
    NSString *pauseHelp = paused ? @"Resume the paused match (Esc or P)" : @"Pause the match (Esc or P)";
    if (![[_pauseButton accessibilityHelp] isEqualToString:pauseHelp]) {
        [_pauseButton setAccessibilityHelp:pauseHelp];
    }

    if (!paused && !over && (wasPaused || wasOver) && !_shutdown) {
        NSWindow *window = _gameView.window;
        if (window) [window makeFirstResponder:_gameView];
    }
}

#pragma mark - HUD

static void PPFormatCommaInt(int value, char *buf, size_t size) {
    if (!buf || size == 0) return;
    char digits[24];
    BOOL neg = (value < 0);
    unsigned int v = neg ? (unsigned int)(-(long long)value) : (unsigned int)value;
    int n = 0;
    do {
        digits[n++] = (char)('0' + (v % 10));
        v /= 10;
    } while (v > 0 && n < 20);
    int out = 0;
    if (neg && out < (int)size - 1) buf[out++] = '-';
    for (int i = n - 1; i >= 0 && out < (int)size - 1; i--) {
        buf[out++] = digits[i];
        if (i > 0 && ((i % 3) == 0) && out < (int)size - 1) buf[out++] = ',';
    }
    buf[out] = '\0';
}

static void PPFormatTimer(double timer, char *buf, size_t size) {
    if (!buf || size == 0) return;
    double t = timer;
    if (!isfinite(t) || t < 0.0) t = 0.0;
    int tenths = (int)ceil(t * 10.0 - 1e-6);
    if (tenths < 0) tenths = 0;
    int minutes = tenths / 600;
    int secs = (tenths / 10) % 60;
    int frac = tenths % 10;
    snprintf(buf, size, "%d:%02d.%d", minutes, secs, frac);
}

- (NSColor *)primaryColorForTag:(NSInteger)tag {
    switch (tag) {
        case 1: return [PPTheme cyan];
        case 2: return [PPTheme magenta];
        case 3: return [PPTheme amber];
        case 4: return [PPTheme danger];
        case 5: return [PPTheme lime];
        default: return [PPTheme textPrimary];
    }
}

- (void)refreshHUD {
    [self refreshHUDForce:NO];
}

- (void)refreshHUDForce:(BOOL)force {
    if (!_primaryLabel) return;
    char primary[64] = {0};
    char secondary[192] = {0};
    NSInteger primaryColorTag = 0;
    const char *bullet = "  \xC2\xB7  ";

    if (_mode == PPGameModeClassic) {
        int p1 = _snap.score[0], p2 = _snap.score[1];
        if (_snap.opponent == PPOpponentLocal2P) {
            snprintf(primary, sizeof(primary), "P1 %d  \xC2\xB7  %d P2", p1, p2);
            primaryColorTag = 0;
        } else {
            snprintf(primary, sizeof(primary), "%d  \xE2\x80\x93  %d", p1, p2);
            primaryColorTag = (p1 > p2) ? 1 : ((p2 > p1) ? 2 : 0);
        }
        snprintf(secondary, sizeof(secondary), "FIRST TO %d%sRALLY %d%sBEST %d",
                 _snap.winScore > 0 ? _snap.winScore : PP_CLASSIC_WIN_SCORE, bullet,
                 _snap.rally, bullet, _snap.bestRally);
    } else if (_mode == PPGameModeBreakout) {
        char scoreBuf[32];
        PPFormatCommaInt(_snap.score[0], scoreBuf, sizeof(scoreBuf));
        snprintf(primary, sizeof(primary), "%s", scoreBuf);
        primaryColorTag = (_snap.combo >= 4) ? 3 : 0;

        int level = MAX(1, MIN(_snap.level, PP_BREAKOUT_LEVELS));
        if (_snap.wideActive && _snap.wideTimer > 0.0) {
            int wideSecs = (int)ceil(_snap.wideTimer);
            snprintf(secondary, sizeof(secondary), "LEVEL %d/%d%s%d LIVES%sCOMBO \xC3\x97%d%sWIDE %ds",
                     level, PP_BREAKOUT_LEVELS, bullet, MAX(0, _snap.lives), bullet,
                     MAX(1, _snap.combo), bullet, wideSecs);
        } else {
            snprintf(secondary, sizeof(secondary), "LEVEL %d/%d%s%d LIVES%sCOMBO \xC3\x97%d",
                     level, PP_BREAKOUT_LEVELS, bullet, MAX(0, _snap.lives), bullet, MAX(1, _snap.combo));
        }
        char detail[64];
        snprintf(detail, sizeof(detail), "SOLO  \xC2\xB7  LEVEL %d", level);
        NSString *detailStr = [NSString stringWithUTF8String:detail];
        if (![_cacheSub isEqualToString:detailStr]) {
            _cacheSub = detailStr;
            _modeSubLabel.stringValue = detailStr;
        }
    } else {
        PPFormatTimer(_snap.timer, primary, sizeof(primary));
        if (_snap.timer <= 5.0) primaryColorTag = 4;
        else if (_snap.timer <= 10.0) primaryColorTag = 3;
        else primaryColorTag = 0;

        char scoreBuf[32];
        PPFormatCommaInt(_snap.score[0], scoreBuf, sizeof(scoreBuf));
        snprintf(secondary, sizeof(secondary), "SCORE %s%sCOMBO \xC3\x97%d%sBEST %d",
                 scoreBuf, bullet, MAX(1, _snap.combo), bullet, _snap.bestRally);
    }

    if (force || primaryColorTag != _cachePrimaryColor || strcmp(primary, _cachePrimaryC) != 0) {
        strncpy(_cachePrimaryC, primary, sizeof(_cachePrimaryC) - 1);
        _cachePrimaryC[sizeof(_cachePrimaryC) - 1] = '\0';
        _primaryLabel.stringValue = [NSString stringWithUTF8String:primary] ?: @"";
        if (primaryColorTag != _cachePrimaryColor) {
            _cachePrimaryColor = primaryColorTag;
            _primaryLabel.textColor = [self primaryColorForTag:primaryColorTag];
        }
    }
    if (force || strcmp(secondary, _cacheSecondaryC) != 0) {
        strncpy(_cacheSecondaryC, secondary, sizeof(_cacheSecondaryC) - 1);
        _cacheSecondaryC[sizeof(_cacheSecondaryC) - 1] = '\0';
        _secondaryLabel.stringValue = [NSString stringWithUTF8String:secondary] ?: @"";
        _secondaryLabel.textColor = (_mode == PPGameModeBlitz && _snap.combo >= 4) ? [PPTheme amber] : [PPTheme textMuted];
    }
    // Accessibility: expose the central HUD as a single frequently-read value.
    NSString *ax = [NSString stringWithFormat:@"%@. %@", _primaryLabel.stringValue, _secondaryLabel.stringValue];
    if (force || ![_gameView.accessibilityLabel isEqualToString:ax]) {
        _gameView.accessibilityLabel = ax;
    }
}

#pragma mark - Camera pill and notices

- (void)refreshCameraPill {
    if (!_cameraPill) return;
    PPCameraPillStyle style = _input.pillStyle;
    if (style == PPCameraPillHidden) {
        if (!_cameraPill.hidden) _cameraPill.hidden = YES;
        return;
    }
    NSColor *accent = [PPTheme cyan];
    if (style == PPCameraPillWarning) accent = [PPTheme amber];
    else if (style == PPCameraPillFallback) accent = [PPTheme textMuted];
    NSString *text = _input.pillText ?: @"Camera";
    if (_cameraPill.hidden) _cameraPill.hidden = NO;
    [_cameraPill setTitle:text accent:accent];
}

- (void)showCameraNoticeWithMessage:(NSString *)message {
    if (_shutdown || message.length == 0) return;
    PPCameraTrackerStatus cs = _input.cameraStatus;
    BOOL privacy = (_input.cameraFallbackActive &&
                    (cs == PPCameraTrackerStatusPermissionDenied || cs == PPCameraTrackerStatusPermissionRestricted));
    [_notice configureWithMessage:message actionTitle:(privacy ? @"Open Privacy Settings" : nil)];
    _notice.hidden = NO;
    NSUInteger gen = ++_noticeGeneration;
    __weak PPGameViewController *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(16.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        PPGameViewController *ss = weakSelf;
        if (ss && ss->_noticeGeneration == gen) [ss hideNotice];
    });
}

- (void)hideNotice {
    _noticeGeneration++;
    if (_notice && !_notice.hidden) _notice.hidden = YES;
}

#pragma mark - Audio state

- (void)applyAudioState {
    if (_shutdown) return;
    PPAudioScene scene = PPAudioSceneClassic;
    if (_mode == PPGameModeBreakout) scene = PPAudioSceneBreakout;
    else if (_mode == PPGameModeBlitz) scene = PPAudioSceneBlitz;
    if (_audio.scene != scene) _audio.scene = scene;

    PPGameState st = _session.state;
    PPAudioIntensity intensity = PPAudioIntensityLow;
    if (st == PPGameStatePlaying) {
        if (_mode == PPGameModeClassic) {
            double speedHeat = PPClamp((_snap.ballSpeed - PP_CLASSIC_BALL_SPEED) /
                                       (PP_CLASSIC_BALL_SPEED_MAX - PP_CLASSIC_BALL_SPEED), 0.0, 1.0);
            intensity = (_snap.rally >= 8 || speedHeat >= 0.55) ? PPAudioIntensityHigh : PPAudioIntensityMedium;
        } else if (_mode == PPGameModeBreakout) {
            int active = 0;
            for (int i = 0; i < _snap.ballCount && i < PP_MAX_BALLS; i++) if (_snap.balls[i].active) active++;
            intensity = (active >= 2 || _snap.combo >= 5 || _snap.level >= 3) ? PPAudioIntensityHigh : PPAudioIntensityMedium;
        } else {
            intensity = (_snap.timer <= 10.0 || _snap.combo >= 5) ? PPAudioIntensityHigh : PPAudioIntensityMedium;
        }
    }
    if (_audio.intensity != intensity) _audio.intensity = intensity;
}

#pragma mark - Keyboard handling

- (void)keyDown:(NSEvent *)event {
    [self handleKeyEvent:event];
}

- (void)handleKeyEvent:(NSEvent *)event {
    if (_shutdown || !event) return;
    NSEventModifierFlags mods = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    unsigned short code = event.keyCode;

    if (mods & NSEventModifierFlagCommand) {
        if (code == 43) { // Cmd+,
            if (!event.isARepeat) [self requestOpenSettings];
            return;
        }
        [super keyDown:event];
        return;
    }
    if ((mods & (NSEventModifierFlagControl | NSEventModifierFlagOption)) != 0) {
        [super keyDown:event];
        return;
    }

    PPGameState st = _session.state;

    // Gameplay movement keys (WASD / arrows) only while the simulation is live.
    if (st == PPGameStateReady || st == PPGameStatePlaying || st == PPGameStateTransition) {
        if ([_input handleKeyDown:event]) return;
    }

    // Auto-repeat re-arms held movement keys above, but command keys must act
    // only once per physical press (e.g. holding Space must not resume then launch).
    if (event.isARepeat &&
        (code == PPKeySpace || code == 36 || code == 76 || code == PPKeyEscape ||
         code == PPKeyP || code == PPKeyR || code == PPKeyM)) {
        return;
    }

    if (code == PPKeySpace || code == 36 || code == 76) {
        if (st == PPGameStatePaused) {
            [self attemptResume];
        } else if (st == PPGameStateGameOver) {
            if (code == PPKeySpace) [self restartMatch];
        } else if (st == PPGameStateReady) {
            [_session launchNow];
            [self drainEvents];
        }
        return;
    }

    if (code == PPKeyEscape || code == PPKeyP) {
        if (st == PPGameStatePaused) {
            [self attemptResume];
        } else if (st == PPGameStateGameOver) {
            if (code == PPKeyEscape) [self requestChangeMode];
        } else {
            [self pauseGameWithMessage:nil handLost:NO];
        }
        return;
    }

    if (code == PPKeyR) {
        if (st == PPGameStatePaused || st == PPGameStateGameOver) {
            [self restartMatch];
        }
        return;
    }

    if (code == PPKeyM) {
        [self toggleMute];
        return;
    }

    [super keyDown:event];
}

- (void)gameView:(PPGameView *)view keyDown:(NSEvent *)event {
    (void)view;
    [self handleKeyEvent:event];
}

- (void)gameView:(PPGameView *)view keyUp:(NSEvent *)event {
    (void)view;
    [_input handleKeyUp:event];
}

- (void)keyUp:(NSEvent *)event {
    [_input handleKeyUp:event];
}

#pragma mark - Mouse handling

- (void)gameView:(PPGameView *)view mouseMovedToWorldPoint:(CGPoint)worldPoint {
    (void)view;
    [_input updateMouseWithWorldX:worldPoint.x worldY:worldPoint.y];
}

- (void)gameViewMouseDown:(PPGameView *)view {
    (void)view;
    if (_shutdown) return;
    PPGameState st = _session.state;
    if (st == PPGameStateReady) {
        [_session launchNow];
        [self drainEvents];
    } else if (st == PPGameStatePaused) {
        [self attemptResume];
    }
}

- (void)gameViewMouseExited:(PPGameView *)view {
    (void)view;
}

#pragma mark - PPInputManagerDelegate

- (void)inputManagerDidUpdateState:(PPInputManager *)manager {
    (void)manager;
    if (_shutdown) return;
    [self refreshCameraPill];
    PPControlSource source = [self effectiveControlSource];
    NSInteger key = [self summaryKeyForSource:source];
    if (key != _summaryKey) {
        [self configureStaticHUD];
    }
    [self applyAudioState];
    [self resolvePendingInactivePauseIfNeeded];
}

- (void)inputManagerDidDetectHandLoss:(PPInputManager *)manager {
    (void)manager;
    if (_shutdown) return;
    PPGameState st = _session.state;
    if (st == PPGameStatePaused || st == PPGameStateGameOver) {
        if (st == PPGameStatePaused && _pausedForHandLoss) {
            // Hand was lost again while paused: restore the full lost prompt.
            _handLossPromptShort = NO;
            [self syncOverlays];
        }
        return;
    }
    // If capture never delivered a hand during startup, let the Ready countdown
    // finish before pausing so a slow camera warm-up does not interrupt play.
    [self pauseGameWithMessage:@"Hand lost. Show your hand to the camera, then press Resume or Space."
                       handLost:YES];
}

- (void)inputManagerDidReacquireHand:(PPInputManager *)manager {
    (void)manager;
    if (_shutdown) return;
    if (_session.state == PPGameStatePaused && _pausedForHandLoss) {
        _handLossPromptShort = NO;
        [self applyPauseOverlayMessage:@"Hand detected. Press Resume or Space to continue."];
        [self announce:@"Hand detected. Ready to resume."];
    }
}

- (void)inputManager:(PPInputManager *)manager didUpdateCameraPreviewLayer:(nullable AVCaptureVideoPreviewLayer *)previewLayer {
    (void)manager;
    if (_shutdown) return;
    _gameView.previewLayer = previewLayer;
    _gameView.previewVisible = (_store.showTrackingPreview && _input.cameraActive);
}

- (void)inputManager:(PPInputManager *)manager didReceiveHandSample:(PPHandSample)sample {
    (void)manager;
    (void)sample;
}

- (void)inputManager:(PPInputManager *)manager didFallbackWithMessage:(NSString *)message {
    (void)manager;
    if (_shutdown) return;
    [self showCameraNoticeWithMessage:message];
    [self announce:message];
    [self configureStaticHUD];
    [self refreshCameraPill];
}

#pragma mark - Window focus

- (void)handleWindowInactive {
    if (_shutdown) return;
    PPGameState st = _session.state;
    if (st == PPGameStatePaused || st == PPGameStateGameOver) {
        _pendingInactivePause = NO;
        return;
    }
    // Do not self-pause while the system camera permission prompt or initial
    // capture warm-up is taking focus away from the app. Defer the pause until
    // the tracker leaves those states (or the window regains key).
    if (_input.cameraActive) {
        PPCameraTrackerStatus cs = _input.cameraStatus;
        if (cs == PPCameraTrackerStatusRequestingPermission || cs == PPCameraTrackerStatusStarting) {
            _pendingInactivePause = YES;
            return;
        }
    }
    _pendingInactivePause = NO;
    [self pauseGameWithMessage:nil handLost:NO];
}

- (void)resolvePendingInactivePauseIfNeeded {
    if (!_pendingInactivePause || _shutdown) return;
    PPGameState st = _session.state;
    if (st == PPGameStatePaused || st == PPGameStateGameOver) {
        _pendingInactivePause = NO;
        return;
    }
    NSWindow *window = self.view.window;
    if (window && window.isKeyWindow) {
        _pendingInactivePause = NO;
        return;
    }
    if (_input.cameraActive) {
        PPCameraTrackerStatus cs = _input.cameraStatus;
        if (cs == PPCameraTrackerStatusRequestingPermission || cs == PPCameraTrackerStatusStarting) return;
    }
    _pendingInactivePause = NO;
    [self pauseGameWithMessage:nil handLost:NO];
}

#pragma mark - Debug overlay

#if DEBUG
- (void)updateDebugOverlayWithDelta:(double)dt {
    if (!_showDebugOverlay) {
        if (_gameView.renderer.debugOverlayText) _gameView.renderer.debugOverlayText = nil;
        return;
    }
    _fpsAccum += dt;
    _fpsFrames++;
    if (_fpsAccum >= 0.5) {
        _fpsValue = (double)_fpsFrames / _fpsAccum;
        _fpsAccum = 0.0;
        _fpsFrames = 0;
    }
    static const char *stateNames[] = { "Ready", "Playing", "Paused", "Transition", "GameOver" };
    int si = (int)_snap.state;
    if (si < 0 || si > 4) si = 0;
    _gameView.renderer.debugOverlayText = [NSString stringWithFormat:
        @"%.0f fps  %dx%d  alpha %.2f\n%s  rally %d  balls %d  seed %llu  src %ld",
        _fpsValue, (int)self.view.bounds.size.width, (int)self.view.bounds.size.height,
        [_session interpolationAlpha], stateNames[si], _snap.rally, _snap.activeBallCount,
        (unsigned long long)_session.config.seed, (long)_input.effectiveSource];
}
#endif

@end
