#import "PPRootViewController.h"
#import "PPTheme.h"
#import "PPControls.h"
#import "PPHomeViewController.h"
#import "PPHighScoresViewController.h"
#import "PPHowToViewController.h"
#import "PPSettingsViewController.h"
#import "PPCameraSetupViewController.h"
#import "PPGameViewController.h"
#import "PPInputManager.h"
#import <QuartzCore/QuartzCore.h>

typedef NS_ENUM(NSInteger, PPRoute) {
    PPRouteHome = 0,
    PPRouteHighScores,
    PPRouteHowTo,
    PPRouteSettings,
    PPRouteGame,
};

static const CGFloat PPSidebarWidth = 220.0;

#pragma mark - Backdrop

/// Draws the static neon gradient + grid. Drifting glow orbs are separate
/// CALayer sublayers so Reduce Motion can stop them without touching the base.
@interface PPRootBackgroundView : NSView
@end

@implementation PPRootBackgroundView
- (BOOL)isOpaque { return YES; }
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    PPDrawAppBackground(ctx, self.bounds.size);
}
@end

#pragma mark - Sidebar chrome

@interface PPSidebarView : NSView
@end

@implementation PPSidebarView
- (BOOL)isOpaque { return NO; }
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGRect b = self.bounds;
    if (b.size.width < 2.0 || b.size.height < 2.0) return;
    PPDrawVerticalGradient(ctx, b, 0.0, PPColorHex(0x121D48, 0.92), PPColorHex(0x080D24, 0.95));
    // Cool glow near the brand.
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    NSArray *cols = @[ (id)PPColorHex(0x35F2FF, 0.12).CGColor, (id)PPColorHex(0x35F2FF, 0.0).CGColor ];
    CGGradientRef grad = CGGradientCreateWithColors(space, (__bridge CFArrayRef)cols, NULL);
    CGPoint c = CGPointMake(36.0, b.size.height - 18.0);
    CGContextDrawRadialGradient(ctx, grad, c, 0.0, c, 380.0, 0);
    CGGradientRelease(grad);
    // Warm magenta hint near the bottom controls.
    NSArray *cols2 = @[ (id)PPColorHex(0xFF3D9A, 0.08).CGColor, (id)PPColorHex(0xFF3D9A, 0.0).CGColor ];
    CGGradientRef grad2 = CGGradientCreateWithColors(space, (__bridge CFArrayRef)cols2, NULL);
    CGPoint c2 = CGPointMake(190.0, 30.0);
    CGContextDrawRadialGradient(ctx, grad2, c2, 0.0, c2, 280.0, 0);
    CGGradientRelease(grad2);
    CGColorSpaceRelease(space);
    // Right hairline + subtle inner highlight.
    CGContextSetFillColorWithColor(ctx, PPColorHex(0xFFFFFF, 0.08).CGColor);
    CGContextFillRect(ctx, CGRectMake(b.size.width - 1.0, 0.0, 1.0, b.size.height));
    CGContextSetFillColorWithColor(ctx, PPColorHex(0x35F2FF, 0.16).CGColor);
    CGContextFillRect(ctx, CGRectMake(b.size.width - 1.0, b.size.height - 140.0, 1.0, 140.0));
}
@end

/// Logo mark + wordmark + "NEON ARCADE" caption.
@interface PPSidebarBrandView : NSView
@end

@implementation PPSidebarBrandView
- (BOOL)isOpaque { return NO; }
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGRect b = self.bounds;
    if (b.size.width < 120.0 || b.size.height < 24.0) return;

    CGRect mark = CGRectMake(0.0, floor((b.size.height - 40.0) * 0.5), 40.0, 40.0);
    PPDrawLogoMark(ctx, mark);

    CGFloat x = CGRectGetMaxX(mark) + 10.0;
    CGFloat top = b.size.height - 3.0;

    NSDictionary *wordAttrs = @{
        NSFontAttributeName: [PPTheme displayFontOfSize:21.0 weight:NSFontWeightHeavy],
        NSForegroundColorAttributeName: [PPTheme textPrimary],
        NSKernAttributeName: @0.8,
    };
    NSAttributedString *word = [[NSAttributedString alloc] initWithString:@"PONG POP" attributes:wordAttrs];
    NSSize wordSize = word.size;
    [word drawAtPoint:CGPointMake(x, top - wordSize.height)];

    NSDictionary *subAttrs = @{
        NSFontAttributeName: [PPTheme textFontOfSize:9.0 weight:NSFontWeightHeavy],
        NSForegroundColorAttributeName: PPColorHex(0x8FE9FF, 0.92),
        NSKernAttributeName: @2.2,
    };
    NSAttributedString *sub = [[NSAttributedString alloc] initWithString:@"NEON ARCADE" attributes:subAttrs];
    NSSize subSize = sub.size;
    [sub drawAtPoint:CGPointMake(x + 1.0, top - wordSize.height - subSize.height + 1.0)];
}
@end

#pragma mark - Root view controller

@implementation PPRootViewController {
    PPRoute _route;
    BOOL _didBuild;

    PPSidebarView *_sidebar;
    PPSidebarBrandView *_brand;
    PPButton *_navHome;
    PPButton *_navHighScores;
    PPButton *_navHowTo;
    PPButton *_navSettings;
    PPButton *_muteButton;
    NSView *_contentContainer;

    // Drifting backdrop orbs.
    CAGradientLayer *_orbCyan;
    CAGradientLayer *_orbMagenta;
    CGSize _lastOrbLayoutSize;

    // Menu screens.
    PPHomeViewController *_home;
    PPHighScoresViewController *_highScores;
    PPHowToViewController *_howTo;
    PPSettingsViewController *_settings;
    NSViewController *_currentMenuChild;

    // Match screen.
    PPGameViewController *_game;
    PPCameraSetupViewController *_cameraSheet;
}

- (instancetype)initWithStore:(PPAppStore *)store audio:(PPAudioEngine *)audio {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _store = store;
        _audio = audio;
        _route = PPRouteHome;
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [[NSWorkspace sharedWorkspace].notificationCenter removeObserver:self];
}

- (BOOL)isInGame {
    return _game != nil;
}

#pragma mark - View setup

- (void)loadView {
    PPRootBackgroundView *root = [[PPRootBackgroundView alloc] initWithFrame:NSMakeRect(0.0, 0.0, 1280.0, 820.0)];
    self.view = root;
    root.wantsLayer = YES;

    // Two soft radial-gradient orbs sit above the drawn backdrop and below all
    // interface layers.
    _orbCyan = [self makeOrbWithColor:[PPTheme cyan] alpha:0.17];
    _orbMagenta = [self makeOrbWithColor:[PPTheme magenta] alpha:0.14];
    [root.layer addSublayer:_orbCyan];
    [root.layer addSublayer:_orbMagenta];

    // Sidebar.
    _sidebar = [[PPSidebarView alloc] initWithFrame:NSZeroRect];
    _sidebar.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:_sidebar];

    _brand = [[PPSidebarBrandView alloc] initWithFrame:NSZeroRect];
    _brand.translatesAutoresizingMaskIntoConstraints = NO;
    [_sidebar addSubview:_brand];

    __weak PPRootViewController *weakSelf = self;

    _navHome = [[PPButton alloc] initWithTitle:@"Play" icon:PPIconPlay hasIcon:YES style:PPButtonStyleNav];
    _navHome.onPress = ^(PPButton *b) { (void)b; [weakSelf showHome]; };
    [_navHome setAccessibilityLabel:@"Play"];
    [_navHome setAccessibilityHelp:@"Open the Play screen with the three game modes."];
    _navHighScores = [[PPButton alloc] initWithTitle:@"High Scores" icon:PPIconTrophy hasIcon:YES style:PPButtonStyleNav];
    _navHighScores.onPress = ^(PPButton *b) { (void)b; [weakSelf showHighScores]; };
    [_navHighScores setAccessibilityLabel:@"High Scores"];
    [_navHighScores setAccessibilityHelp:@"Open the records screen with personal bests for every mode."];
    _navHowTo = [[PPButton alloc] initWithTitle:@"How to Play" icon:PPIconBook hasIcon:YES style:PPButtonStyleNav];
    _navHowTo.onPress = ^(PPButton *b) { (void)b; [weakSelf showHowToPlay]; };
    [_navHowTo setAccessibilityLabel:@"How to Play"];
    [_navHowTo setAccessibilityHelp:@"Open the controls reference and shortcuts."];
    _navSettings = [[PPButton alloc] initWithTitle:@"Settings" icon:PPIconGear hasIcon:YES style:PPButtonStyleNav];
    _navSettings.onPress = ^(PPButton *b) { (void)b; [weakSelf showSettings]; };
    [_navSettings setAccessibilityLabel:@"Settings"];
    [_navSettings setAccessibilityHelp:@"Open audio, gameplay, camera and control settings."];

    NSStackView *navStack = PPMakeStack(NSUserInterfaceLayoutOrientationVertical, 8.0);
    navStack.alignment = NSLayoutAttributeCenterX;
    for (PPButton *button in @[ _navHome, _navHighScores, _navHowTo, _navSettings ]) {
        [button.widthAnchor constraintEqualToConstant:190.0].active = YES;
        [button.heightAnchor constraintEqualToConstant:46.0].active = YES;
        [navStack addArrangedSubview:button];
    }
    [_sidebar addSubview:navStack];

    _muteButton = [[PPButton alloc] initWithTitle:@"Sound: On" icon:PPIconSpeakerOn hasIcon:YES style:PPButtonStyleNav];
    _muteButton.onPress = ^(PPButton *b) { (void)b; [weakSelf toggleMute]; };
    [_muteButton.widthAnchor constraintEqualToConstant:190.0].active = YES;
    [_muteButton.heightAnchor constraintEqualToConstant:46.0].active = YES;

    NSString *shortVersion = NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"] ?: @"1.0";
    NSString *build = NSBundle.mainBundle.infoDictionary[@"CFBundleVersion"] ?: @"1";
    NSTextField *versionLabel = PPMakeLabel([NSString stringWithFormat:@"Pong Pop %@ (%@)", shortVersion, build],
                                            [PPTheme textFontOfSize:11.0 weight:NSFontWeightMedium],
                                            PPColorHex(0x9BA8C9, 0.78));
    versionLabel.alignment = NSTextAlignmentCenter;
    [versionLabel.widthAnchor constraintEqualToConstant:190.0].active = YES;

    NSStackView *bottomStack = PPMakeStack(NSUserInterfaceLayoutOrientationVertical, 8.0);
    bottomStack.alignment = NSLayoutAttributeCenterX;
    [bottomStack addArrangedSubview:_muteButton];
    [bottomStack addArrangedSubview:versionLabel];
    [_sidebar addSubview:bottomStack];

    [NSLayoutConstraint activateConstraints:@[
        [_sidebar.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [_sidebar.topAnchor constraintEqualToAnchor:root.topAnchor],
        [_sidebar.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        [_sidebar.widthAnchor constraintEqualToConstant:PPSidebarWidth],

        [_brand.topAnchor constraintEqualToAnchor:_sidebar.topAnchor constant:50.0],
        [_brand.leadingAnchor constraintEqualToAnchor:_sidebar.leadingAnchor constant:15.0],
        [_brand.widthAnchor constraintEqualToConstant:190.0],
        [_brand.heightAnchor constraintEqualToConstant:46.0],

        [navStack.topAnchor constraintEqualToAnchor:_brand.bottomAnchor constant:28.0],
        [navStack.leadingAnchor constraintEqualToAnchor:_sidebar.leadingAnchor constant:15.0],
        [navStack.widthAnchor constraintEqualToConstant:190.0],

        [bottomStack.leadingAnchor constraintEqualToAnchor:_sidebar.leadingAnchor constant:15.0],
        [bottomStack.widthAnchor constraintEqualToConstant:190.0],
        [bottomStack.bottomAnchor constraintEqualToAnchor:_sidebar.bottomAnchor constant:-18.0],
    ]];

    // Menu content host.
    _contentContainer = [[NSView alloc] initWithFrame:NSZeroRect];
    _contentContainer.translatesAutoresizingMaskIntoConstraints = NO;
    _contentContainer.wantsLayer = YES;
    [root addSubview:_contentContainer];
    [NSLayoutConstraint activateConstraints:@[
        [_contentContainer.leadingAnchor constraintEqualToAnchor:_sidebar.trailingAnchor],
        [_contentContainer.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [_contentContainer.topAnchor constraintEqualToAnchor:root.topAnchor],
        [_contentContainer.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
    ]];

    _didBuild = YES;
}

- (CAGradientLayer *)makeOrbWithColor:(NSColor *)color alpha:(CGFloat)alpha {
    CAGradientLayer *orb = [CAGradientLayer layer];
    orb.type = kCAGradientLayerRadial;
    orb.startPoint = CGPointMake(0.5, 0.5);
    orb.endPoint = CGPointMake(1.0, 1.0);
    orb.colors = @[ (id)[color colorWithAlphaComponent:alpha].CGColor,
                    (id)[color colorWithAlphaComponent:0.0].CGColor ];
    orb.locations = @[ @0.0, @1.0 ];
    orb.anchorPoint = CGPointMake(0.5, 0.5);
    orb.bounds = CGRectMake(0.0, 0.0, 820.0, 820.0);
    return orb;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self refreshMuteButton];
    [self updateBackdropMotion];

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(storeDidChange:) name:PPAppStoreDidChangeNotification object:_store];
    [center addObserver:self selector:@selector(applicationDidBecomeActive:) name:NSApplicationDidBecomeActiveNotification object:nil];
    [center addObserver:self selector:@selector(displayOptionsDidChange:) name:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification object:nil];
    [[NSWorkspace sharedWorkspace].notificationCenter addObserver:self selector:@selector(displayOptionsDidChange:) name:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification object:nil];

    [self showHome];
}

- (void)viewDidAppear {
    [super viewDidAppear];
    dispatch_async(dispatch_get_main_queue(), ^{
        [self focusCurrentScreenIfAppropriate];
    });
}

- (void)viewDidLayout {
    [super viewDidLayout];
    CGSize size = self.view.bounds.size;
    if (size.width < 10.0 || size.height < 10.0) return;
    if (CGSizeEqualToSize(size, _lastOrbLayoutSize)) return;
    _lastOrbLayoutSize = size;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _orbCyan.position = CGPointMake(size.width * 0.88, size.height * 0.90);
    _orbMagenta.position = CGPointMake(size.width * 0.30, size.height * 0.08);
    [CATransaction commit];
}

#pragma mark - Backdrop motion

- (void)updateBackdropMotion {
    if (!_didBuild) return;
    BOOL reduce = PPReduceMotionForMode(_store.reduceMotionMode);
    for (CALayer *orb in @[ _orbCyan, _orbMagenta ]) {
        if (reduce) {
            [orb removeAnimationForKey:@"pp.driftX"];
            [orb removeAnimationForKey:@"pp.driftY"];
        } else if (![orb animationForKey:@"pp.driftX"]) {
            [self addDriftAnimationsToOrb:orb];
        }
    }
}

- (void)addDriftAnimationsToOrb:(CALayer *)orb {
    BOOL second = (orb == _orbMagenta);
    CAMediaTimingFunction *ease = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];

    CABasicAnimation *dx = [CABasicAnimation animationWithKeyPath:@"transform.translation.x"];
    dx.fromValue = @(second ? 34.0 : -36.0);
    dx.toValue = @(second ? -28.0 : 30.0);
    dx.duration = second ? 13.0 : 11.0;
    dx.autoreverses = YES;
    dx.repeatCount = HUGE_VALF;
    dx.timingFunction = ease;
    dx.removedOnCompletion = NO;
    [orb addAnimation:dx forKey:@"pp.driftX"];

    CABasicAnimation *dy = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
    dy.fromValue = @(second ? -20.0 : 16.0);
    dy.toValue = @(second ? 18.0 : -14.0);
    dy.duration = second ? 9.5 : 12.5;
    dy.autoreverses = YES;
    dy.repeatCount = HUGE_VALF;
    dy.timingFunction = ease;
    dy.removedOnCompletion = NO;
    [orb addAnimation:dy forKey:@"pp.driftY"];
}

- (void)displayOptionsDidChange:(NSNotification *)note {
    (void)note;
    [self updateBackdropMotion];
}

- (void)applicationDidBecomeActive:(NSNotification *)note {
    (void)note;
    [self updateBackdropMotion];
    [self refreshMuteButton];
}

#pragma mark - Store sync

- (void)storeDidChange:(NSNotification *)note {
    (void)note;
    [self refreshMuteButton];
    [self updateBackdropMotion];
}

- (void)refreshMuteButton {
    if (!_muteButton) return;
    BOOL muted = _store.muted;
    [_muteButton setTitle:(muted ? @"Sound: Muted" : @"Sound: On")
                     icon:(muted ? PPIconSpeakerOff : PPIconSpeakerOn)
                  hasIcon:YES];
    _muteButton.selected = muted;
    [_muteButton setAccessibilityLabel:@"Mute audio"];
    [_muteButton setAccessibilityValue:(muted ? @"Muted" : @"On")];
}

#pragma mark - Menu controllers

- (PPHomeViewController *)ensureHomeController {
    if (_home) return _home;
    __weak PPRootViewController *weakSelf = self;
    _home = [[PPHomeViewController alloc] initWithStore:_store];
    _home.onPlay = ^(PPGameMode mode, PPDifficulty difficulty, PPOpponent opponent) {
        [weakSelf startGameWithMode:mode difficulty:difficulty opponent:opponent];
    };
    _home.onOpenCameraSetup = ^{
        [weakSelf presentCameraSetup];
    };
    return _home;
}

- (PPHighScoresViewController *)ensureHighScoresController {
    if (_highScores) return _highScores;
    __weak PPRootViewController *weakSelf = self;
    _highScores = [[PPHighScoresViewController alloc] initWithStore:_store];
    _highScores.onPlay = ^{
        [weakSelf showHome];
    };
    return _highScores;
}

- (PPHowToViewController *)ensureHowToController {
    if (_howTo) return _howTo;
    __weak PPRootViewController *weakSelf = self;
    _howTo = [[PPHowToViewController alloc] init];
    _howTo.onOpenCameraSetup = ^{
        [weakSelf presentCameraSetup];
    };
    _howTo.onBackToPlay = ^{
        [weakSelf showHome];
    };
    return _howTo;
}

- (PPSettingsViewController *)ensureSettingsController {
    if (_settings) return _settings;
    __weak PPRootViewController *weakSelf = self;
    _settings = [[PPSettingsViewController alloc] initWithStore:_store audio:_audio];
    _settings.onOpenCameraSetup = ^{
        [weakSelf presentCameraSetup];
    };
    _settings.onShowHowToPlay = ^{
        [weakSelf showHowToPlay];
    };
    return _settings;
}

- (NSViewController *)controllerForMenuRoute:(PPRoute)route {
    switch (route) {
        case PPRouteHighScores: return [self ensureHighScoresController];
        case PPRouteHowTo: return [self ensureHowToController];
        case PPRouteSettings: return [self ensureSettingsController];
        case PPRouteHome:
        default: return [self ensureHomeController];
    }
}

- (void)reloadMenuController:(NSViewController *)controller {
    if (controller == _home) [_home reloadFromStore];
    else if (controller == _highScores) [_highScores reloadFromStore];
    else if (controller == _howTo) [_howTo reload];
    else if (controller == _settings) [_settings reloadFromStore];
}

- (void)updateNavSelection {
    _navHome.selected = (_route == PPRouteHome);
    _navHighScores.selected = (_route == PPRouteHighScores);
    _navHowTo.selected = (_route == PPRouteHowTo);
    _navSettings.selected = (_route == PPRouteSettings);
}

#pragma mark - Navigation

- (void)showMenuRoute:(PPRoute)route {
    if (_cameraSheet) return;
    BOOL cameFromGame = (_route == PPRouteGame) || (_game != nil);
    BOOL routeChanged = (_route != route);
    if (_game) [self teardownGame];

    _route = route;
    _sidebar.hidden = NO;
    _contentContainer.hidden = NO;
    _orbCyan.hidden = NO;
    _orbMagenta.hidden = NO;

    NSViewController *target = [self controllerForMenuRoute:route];
    if (_currentMenuChild != target) {
        if (_currentMenuChild) {
            [_currentMenuChild.view removeFromSuperview];
            [_currentMenuChild removeFromParentViewController];
        }
        [self addChildViewController:target];
        target.view.translatesAutoresizingMaskIntoConstraints = NO;
        [_contentContainer addSubview:target.view];
        [NSLayoutConstraint activateConstraints:@[
            [target.view.leadingAnchor constraintEqualToAnchor:_contentContainer.leadingAnchor],
            [target.view.trailingAnchor constraintEqualToAnchor:_contentContainer.trailingAnchor],
            [target.view.topAnchor constraintEqualToAnchor:_contentContainer.topAnchor],
            [target.view.bottomAnchor constraintEqualToAnchor:_contentContainer.bottomAnchor],
        ]];
        _currentMenuChild = target;
    }
    [self reloadMenuController:target];
    [self updateNavSelection];
    [self updateBackdropMotion];

    if ((routeChanged || cameFromGame) && self.view.window != nil && !PPReduceMotionForMode(_store.reduceMotionMode)) {
        [self animateContentTransition];
    }
    if (cameFromGame) [self announceRoute:route];

    __weak PPRootViewController *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf focusCurrentScreenIfAppropriate];
    });
}

- (void)showHome {
    [self showMenuRoute:PPRouteHome];
}

- (void)showHighScores {
    [self showMenuRoute:PPRouteHighScores];
}

- (void)showHowToPlay {
    [self showMenuRoute:PPRouteHowTo];
}

- (void)showSettings {
    [self showMenuRoute:PPRouteSettings];
}

- (void)animateContentTransition {
    CAMediaTimingFunction *ease = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @0.0;
    fade.toValue = @1.0;
    fade.duration = 0.22;
    fade.timingFunction = ease;
    CABasicAnimation *slide = [CABasicAnimation animationWithKeyPath:@"transform.translation.x"];
    slide.fromValue = @16.0;
    slide.toValue = @0.0;
    slide.duration = 0.24;
    slide.timingFunction = ease;
    CAAnimationGroup *group = [CAAnimationGroup animation];
    group.animations = @[ fade, slide ];
    group.duration = 0.24;
    group.timingFunction = ease;
    group.removedOnCompletion = YES;
    [_contentContainer.layer removeAnimationForKey:@"pp.route"];
    [_contentContainer.layer addAnimation:group forKey:@"pp.route"];
}

- (void)announceRoute:(PPRoute)route {
    if (!self.view) return;
    NSString *text = nil;
    switch (route) {
        case PPRouteHighScores: text = @"High Scores"; break;
        case PPRouteHowTo: text = @"How to Play"; break;
        case PPRouteSettings: text = @"Settings"; break;
        case PPRouteHome: text = @"Play screen"; break;
        default: break;
    }
    if (text.length == 0) return;
    NSAccessibilityPostNotificationWithUserInfo(self.view, NSAccessibilityAnnouncementRequestedNotification, @{
        NSAccessibilityAnnouncementKey: text,
        NSAccessibilityPriorityKey: @(NSAccessibilityPriorityLow),
    });
}

#pragma mark - Focus

- (void)focusCurrentScreenIfAppropriate {
    NSWindow *window = self.view.window;
    if (!window || !window.isKeyWindow || _cameraSheet) return;
    [self focusCurrentScreen];
}

- (void)focusCurrentScreen {
    NSWindow *window = self.view.window;
    if (!window) return;
    switch (_route) {
        case PPRouteHome:
            [_home focusPlayButton];
            break;
        case PPRouteHighScores:
            [_highScores focusPrimaryButton];
            break;
        case PPRouteHowTo:
            [_howTo focusPrimaryButton];
            break;
        case PPRouteSettings:
            [_settings focusFirstControl];
            break;
        case PPRouteGame:
        default:
            break;
    }
}

#pragma mark - Game lifecycle

- (void)startGameWithMode:(PPGameMode)mode
               difficulty:(PPDifficulty)difficulty
                 opponent:(PPOpponent)opponent {
    if (_cameraSheet) return;
    if (_game) [self teardownGame];

    PPGameViewController *game = [[PPGameViewController alloc] initWithStore:_store
                                                                       audio:_audio
                                                                        mode:mode
                                                                  difficulty:difficulty
                                                                    opponent:opponent];
    __weak PPRootViewController *weakSelf = self;
    game.onExitToMenu = ^{
        [weakSelf showHome];
    };
    game.onChangeMode = ^{
        [weakSelf showHome];
    };
    game.onOpenSettings = ^{
        [weakSelf showSettings];
    };

    _game = game;
    _route = PPRouteGame;

    [self addChildViewController:game];
    NSView *gameView = game.view;
    gameView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:gameView];
    [NSLayoutConstraint activateConstraints:@[
        [gameView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [gameView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [gameView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [gameView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    _sidebar.hidden = YES;
    _contentContainer.hidden = YES;
    _orbCyan.hidden = YES;
    _orbMagenta.hidden = YES;
    [self updateNavSelection];
}

- (void)teardownGame {
    PPGameViewController *game = _game;
    if (!game) return;
    _game = nil;
    [game shutdown];
    [game.view removeFromSuperview];
    [game removeFromParentViewController];
}

#pragma mark - Camera Setup sheet

- (void)presentCameraSetup {
    if (_cameraSheet || _game) return;
    if (!self.view.window) return;

    PPCameraSetupViewController *sheet = [[PPCameraSetupViewController alloc] initWithStore:_store];
    _cameraSheet = sheet;
    __weak PPRootViewController *weakSelf = self;
    __weak PPCameraSetupViewController *weakSheet = sheet;
    sheet.onClose = ^{
        PPRootViewController *ss = weakSelf;
        if (!ss) return;
        if (ss->_cameraSheet != weakSheet) return;
        ss->_cameraSheet = nil;
        ss->_audio.paused = NO;
        [ss refreshMuteButton];
        [ss->_home reloadFromStore];
        if (ss->_highScores) [ss->_highScores reloadFromStore];
        if (ss->_settings) [ss->_settings reloadFromStore];
        dispatch_async(dispatch_get_main_queue(), ^{
            [ss focusCurrentScreenIfAppropriate];
        });
    };

    _audio.paused = YES;
    [self presentViewControllerAsSheet:sheet];
}

#pragma mark - Commands

- (void)toggleMute {
    if (_game) {
        [_game toggleMute];
        return;
    }
    _store.muted = !_store.muted;
    if (!_store.muted) [_audio playSFX:PPAudioSfxUIClick param:0.5f];
    [self refreshMuteButton];
}

- (void)handlePauseOrPlay {
    if (_game) {
        [_game togglePause];
        return;
    }
    if (_route == PPRouteHome) {
        [_home launchSelectedMode];
        return;
    }
    [self showHome];
}

- (void)handleRestart {
    if (_game) [_game restartMatch];
}

- (void)handleBackToMenu {
    if (_game || _route != PPRouteHome) [self showHome];
}

#pragma mark - Keyboard

- (void)keyDown:(NSEvent *)event {
    if (_game || !event) {
        [super keyDown:event];
        return;
    }
    NSEventModifierFlags mods = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    unsigned short code = event.keyCode;
    if (mods & NSEventModifierFlagCommand) {
        if (code == 43) { // Cmd+,
            [self showSettings];
            return;
        }
        [super keyDown:event];
        return;
    }
    if ((mods & (NSEventModifierFlagControl | NSEventModifierFlagOption)) != 0) {
        [super keyDown:event];
        return;
    }
    if (code == PPKeyM) {
        [self toggleMute];
        return;
    }
    if (code == PPKeyEscape && (_route == PPRouteHighScores || _route == PPRouteHowTo || _route == PPRouteSettings)) {
        [self showHome];
        return;
    }
    [super keyDown:event];
}

- (void)cancelOperation:(id)sender {
    (void)sender;
    if (!_game && (_route == PPRouteHighScores || _route == PPRouteHowTo || _route == PPRouteSettings)) {
        [self showHome];
    }
}

#pragma mark - Termination

- (void)prepareForTermination {
    if (_cameraSheet) {
        [_cameraSheet closeSheet];
        _cameraSheet = nil;
    }
    if (_game) [self teardownGame];
    _audio.paused = NO;
}

#pragma mark - Debug hooks

#if DEBUG
- (void)debugStartGameWithMode:(PPGameMode)mode
                    difficulty:(PPDifficulty)difficulty
                      opponent:(PPOpponent)opponent {
    [self startGameWithMode:mode difficulty:difficulty opponent:opponent];
}

- (PPGameViewController *)debugGameViewController {
    return _game;
}

- (void)debugSelectHomeMode:(PPGameMode)mode {
    [self showHome];
    [_home selectMode:mode];
}

- (BOOL)debugIsCameraSheetPresented {
    return _cameraSheet != nil;
}
#endif

@end
