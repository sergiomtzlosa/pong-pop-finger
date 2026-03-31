#import "PPAppTestSupport.h"
#import "PPAppDelegate.h"
#import "PPMainMenu.h"
#import "PPMainWindowController.h"
#import "PPRootViewController.h"
#import "PPGameViewController.h"
#import "PPGameView.h"
#import "PPGameSession.h"
#import "PPTheme.h"
#import <Security/Security.h>

#pragma mark - Test hooks

@interface PPAppDelegate (PPAppShellTestHooks)
- (void)storeDidChange:(NSNotification *)note;
- (void)playUISound:(NSNotification *)note;
- (void)menuSettings:(nullable id)sender;
- (void)menuPlayPause:(nullable id)sender;
- (void)menuRestart:(nullable id)sender;
- (void)menuMute:(nullable id)sender;
- (void)menuHighScores:(nullable id)sender;
- (void)menuBackToMenu:(nullable id)sender;
- (void)menuHowToPlay:(nullable id)sender;
@end

@interface PPMainWindowController (PPAppShellTestHooks)
- (void)constrainWindowToVisibleScreens;
@end

#pragma mark - Helpers

@interface PPAppRecordingAudioEngine : PPAudioEngine
@property (nonatomic, strong) NSMutableArray<NSNumber *> *sfxKinds;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *sfxParams;
@end

@implementation PPAppRecordingAudioEngine
- (void)playSFX:(PPAudioSfxKind)kind param:(float)param {
    if (!self.sfxKinds) {
        self.sfxKinds = [NSMutableArray array];
        self.sfxParams = [NSMutableArray array];
    }
    [self.sfxKinds addObject:@(kind)];
    [self.sfxParams addObject:@(param)];
    [super playSFX:kind param:param];
}
@end

@interface PPAppTestContentViewController : NSViewController
@end

@implementation PPAppTestContentViewController
- (void)loadView {
    self.view = [[NSView alloc] initWithFrame:NSMakeRect(0.0, 0.0, 320.0, 240.0)];
}
@end

#pragma mark - Tests

@interface PPAppShellTests : PPAppTestCase
@end

@implementation PPAppShellTests

#pragma mark - Helpers

- (PPRootViewController *)makeRootWithAudio:(PPAudioEngine *)audio {
    self.store.reduceMotionMode = 1;
    PPRootViewController *root = [[PPRootViewController alloc] initWithStore:self.store audio:audio];
    [self makeTestWindowWithController:root size:NSMakeSize(1280.0, 820.0)];
    [self addCleanupBlock:^{ [root prepareForTermination]; }];
    [root.view layoutSubtreeIfNeeded];
    return root;
}

- (PPAppDelegate *)makeDelegateWithAudio:(PPAudioEngine *)audio root:(nullable PPRootViewController *)root {
    PPAppDelegate *delegate = [[PPAppDelegate alloc] init];
    PPAppSetObjIvar(delegate, "_store", self.store);
    PPAppSetObjIvar(delegate, "_audio", audio);
    if (root) PPAppSetObjIvar(delegate, "_rootViewController", root);
    return delegate;
}

- (void)preserveHostMenus {
    NSMenu *oldMain = NSApp.mainMenu;
    NSMenu *oldServices = NSApp.servicesMenu;
    NSMenu *oldWindows = NSApp.windowsMenu;
    NSMenu *oldHelp = NSApp.helpMenu;
    [self addCleanupBlock:^{
        NSApp.mainMenu = oldMain;
        NSApp.servicesMenu = oldServices;
        NSApp.windowsMenu = oldWindows;
        NSApp.helpMenu = oldHelp;
    }];
}

- (NSInteger)routeOfRoot:(PPRootViewController *)root {
    return *(NSInteger *)PPAppIvarPtr(root, "_route");
}

- (void)stopDisplayLinkForGame:(PPGameViewController *)game {
    PPGameView *view = PP_APP_OBJ(game, PPGameView *, _gameView);
    [view stopDisplayLink];
}

- (void)assertItem:(NSMenuItem *)item
             title:(NSString *)title
            action:(nullable SEL)action
               key:(NSString *)key
            target:(nullable id)target {
    XCTAssertNotNil(item);
    XCTAssertEqualObjects(item.title, title);
    XCTAssertTrue(item.action == action, @"Unexpected action for %@", title);
    XCTAssertEqualObjects(item.keyEquivalent, key);
    XCTAssertTrue(item.target == target, @"Unexpected target for %@", title);
}

#pragma mark - Bundle metadata

- (void)testBundleMetadataResourcesAndExecutable {
    NSBundle *bundle = NSBundle.mainBundle;
    NSDictionary *info = bundle.infoDictionary;
    XCTAssertNotNil(info);
    XCTAssertTrue([bundle.bundlePath hasSuffix:@".app"]);
    XCTAssertEqualObjects(bundle.bundleIdentifier, @"com.pongpop.game");
    XCTAssertEqualObjects(info[@"CFBundleIdentifier"], @"com.pongpop.game");
    XCTAssertEqualObjects(info[@"CFBundleDevelopmentRegion"], @"en");
    XCTAssertEqualObjects(info[@"CFBundleDisplayName"], @"Pong Pop");
    XCTAssertEqualObjects(info[@"CFBundleName"], @"Pong Pop");
    XCTAssertEqualObjects(info[@"CFBundleExecutable"], @"PongPop");
    XCTAssertEqualObjects(info[@"CFBundleIconFile"], @"AppIcon");
    XCTAssertEqualObjects(info[@"CFBundleIconName"], @"AppIcon");
    XCTAssertEqualObjects(info[@"CFBundleInfoDictionaryVersion"], @"6.0");
    XCTAssertEqualObjects(info[@"CFBundlePackageType"], @"APPL");
    XCTAssertEqualObjects(info[@"CFBundleShortVersionString"], @"1.0");
    XCTAssertEqualObjects(info[@"CFBundleVersion"], @"1");
    XCTAssertEqualObjects(info[@"LSApplicationCategoryType"], @"public.app-category.arcade-games");
    XCTAssertEqualObjects(info[@"LSMinimumSystemVersion"], @"14.0");
    XCTAssertEqualObjects(info[@"NSAccentColorName"], @"AccentColor");
    XCTAssertEqualObjects(info[@"NSPrincipalClass"], @"NSApplication");
    XCTAssertEqualObjects(info[@"NSCameraUsageDescription"],
                          @"Pong Pop uses the camera only to track your hand so you can move the paddle. Video stays on this Mac and is never saved or sent.");
    XCTAssertEqualObjects(info[@"NSHumanReadableCopyright"], @"Copyright © 2026 Pong Pop. All rights reserved.");
    XCTAssertEqualObjects(info[@"NSHighResolutionCapable"], @YES);
    XCTAssertEqualObjects(info[@"NSSupportsAutomaticGraphicsSwitching"], @YES);
    XCTAssertNil(info[@"NSMainNibFile"]);
    XCTAssertNil(info[@"NSMainStoryboardFile"]);

    NSString *executable = bundle.executablePath;
    XCTAssertNotNil(executable);
    XCTAssertTrue([[NSFileManager defaultManager] isExecutableFileAtPath:executable]);

    // Only the compiled icon and asset catalog live in Resources.
    NSString *resourcePath = bundle.resourcePath;
    XCTAssertNotNil(resourcePath);
    NSError *error = nil;
    NSArray<NSString *> *items = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:resourcePath error:&error];
    XCTAssertNotNil(items, @"Could not list resources: %@", error);
    NSArray<NSString *> *sorted = [items sortedArrayUsingSelector:@selector(compare:)];
    XCTAssertEqualObjects(sorted, (@[ @"AppIcon.icns", @"Assets.car" ]));
    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:[resourcePath stringByAppendingPathComponent:@"AppIcon.icns"]]);
    XCTAssertTrue([[NSFileManager defaultManager] fileExistsAtPath:[resourcePath stringByAppendingPathComponent:@"Assets.car"]]);

    // No nib, xib or storyboard exists anywhere inside the built application.
    NSDirectoryEnumerator<NSString *> *enumerator = [[NSFileManager defaultManager] enumeratorAtPath:bundle.bundlePath];
    for (NSString *relativePath in enumerator) {
        NSString *ext = relativePath.pathExtension.lowercaseString;
        XCTAssertFalse([ext isEqualToString:@"nib"] || [ext isEqualToString:@"xib"] || [ext isEqualToString:@"storyboard"],
                       @"Unexpected interface resource: %@", relativePath);
    }
}

- (void)testSandboxCameraEntitlementsAndAbsentNetworkEntitlements {
    SecTaskRef task = SecTaskCreateFromSelf(kCFAllocatorDefault);
    XCTAssertTrue(task != NULL);
    if (!task) return;

    CFTypeRef sandbox = SecTaskCopyValueForEntitlement(task, CFSTR("com.apple.security.app-sandbox"), NULL);
    XCTAssertTrue(sandbox != NULL);
    if (sandbox) {
        XCTAssertTrue(CFEqual(sandbox, kCFBooleanTrue));
        CFRelease(sandbox);
    }

    CFTypeRef camera = SecTaskCopyValueForEntitlement(task, CFSTR("com.apple.security.device.camera"), NULL);
    XCTAssertTrue(camera != NULL);
    if (camera) {
        XCTAssertTrue(CFEqual(camera, kCFBooleanTrue));
        CFRelease(camera);
    }

    CFTypeRef networkClient = SecTaskCopyValueForEntitlement(task, CFSTR("com.apple.security.network.client"), NULL);
    XCTAssertTrue(networkClient == NULL);
    if (networkClient) CFRelease(networkClient);

    CFTypeRef networkServer = SecTaskCopyValueForEntitlement(task, CFSTR("com.apple.security.network.server"), NULL);
    XCTAssertTrue(networkServer == NULL);
    if (networkServer) CFRelease(networkServer);

    CFRelease(task);
}

- (void)testHostApplicationLaunchState {
    id delegate = NSApp.delegate;
    XCTAssertTrue([delegate isKindOfClass:[PPAppDelegate class]]);
    PPAppDelegate *appDelegate = (PPAppDelegate *)delegate;
    XCTAssertNotNil(appDelegate.store);
    XCTAssertNotNil(appDelegate.audio);
    XCTAssertTrue(appDelegate.store.defaults == NSUserDefaults.standardUserDefaults);
    XCTAssertTrue([appDelegate applicationShouldTerminateAfterLastWindowClosed:NSApp]);
    XCTAssertTrue([appDelegate applicationSupportsSecureRestorableState:NSApp]);

    PPRootViewController *root = appDelegate.rootViewController;
    XCTAssertNotNil(root);
    XCTAssertEqual([self routeOfRoot:root], 0);
    XCTAssertFalse(root.isInGame);
    XCTAssertNil(root.debugGameViewController);

    NSWindow *window = root.view.window;
    XCTAssertNotNil(window);
    XCTAssertTrue([NSApp.windows containsObject:window]);
    XCTAssertEqualObjects(window.title, @"Pong Pop");
    XCTAssertGreaterThanOrEqual(window.frame.size.width, 1024.0 - 0.5);
    XCTAssertGreaterThanOrEqual(window.frame.size.height, 680.0 - 0.5);
    XCTAssertFalse(PP_APP_OBJ(root, NSView *, _sidebar).hidden);
    XCTAssertFalse(PP_APP_OBJ(root, NSView *, _contentContainer).hidden);

    NSMenu *mainMenu = NSApp.mainMenu;
    XCTAssertNotNil(mainMenu);
    XCTAssertEqual(mainMenu.numberOfItems, 5);
    XCTAssertEqualObjects(mainMenu.itemArray[0].title, @"Pong Pop");
    XCTAssertEqualObjects(mainMenu.itemArray[1].title, @"Game");
    XCTAssertEqualObjects(mainMenu.itemArray[2].title, @"View");
    XCTAssertEqualObjects(mainMenu.itemArray[3].title, @"Window");
    XCTAssertEqualObjects(mainMenu.itemArray[4].title, @"Help");

    // At real launch AppKit's standard services/window/help wiring is in place.
    NSMenu *appMenu = mainMenu.itemArray[0].submenu;
    XCTAssertNotNil(appMenu);
    XCTAssertEqual(appMenu.numberOfItems, 11);
    XCTAssertTrue(appMenu.itemArray[4].submenu == NSApp.servicesMenu);
    XCTAssertTrue(mainMenu.itemArray[3].submenu == NSApp.windowsMenu);
    XCTAssertTrue(mainMenu.itemArray[4].submenu == NSApp.helpMenu);
    NSMenu *viewMenu = mainMenu.itemArray[2].submenu;
    NSUInteger visibleFullScreen = 0;
    for (NSMenuItem *item in viewMenu.itemArray) {
        if (!item.hidden && item.action == @selector(toggleFullScreen:) && item.target == nil) visibleFullScreen++;
    }
    XCTAssertEqual(visibleFullScreen, 1);
}

#pragma mark - Main menu

- (void)testApplicationWillFinishLaunchingInstallsMainMenuTree {
    [self preserveHostMenus];
    PPAppDelegate *delegate = [[PPAppDelegate alloc] init];
    [delegate applicationWillFinishLaunching:[NSNotification notificationWithName:NSApplicationWillFinishLaunchingNotification
                                                                          object:NSApp]];

    NSMenu *main = NSApp.mainMenu;
    XCTAssertNotNil(main);
    XCTAssertEqualObjects(main.title, @"Main Menu");
    XCTAssertEqual(main.numberOfItems, 5);
    NSArray<NSString *> *topTitles = @[ @"Pong Pop", @"Game", @"View", @"Window", @"Help" ];
    for (NSUInteger i = 0; i < topTitles.count; i++) {
        XCTAssertEqualObjects(main.itemArray[i].title, topTitles[i]);
    }

    // Application menu: 11 items including separators and the Services submenu.
    NSMenu *appMenu = main.itemArray[0].submenu;
    XCTAssertNotNil(appMenu);
    XCTAssertEqualObjects(appMenu.title, @"Pong Pop");
    XCTAssertEqual(appMenu.numberOfItems, 11);
    NSArray<NSString *> *appTitles = @[ @"About Pong Pop", @"", @"Settings…", @"", @"Services", @"",
                                        @"Hide Pong Pop", @"Hide Others", @"Show All", @"", @"Quit Pong Pop" ];
    NSMutableIndexSet *appSepSet = [NSMutableIndexSet indexSetWithIndexesInRange:NSMakeRange(0, 11)];
    [appSepSet removeIndex:0];
    [appSepSet removeIndex:2];
    [appSepSet removeIndex:4];
    [appSepSet removeIndex:6];
    [appSepSet removeIndex:7];
    [appSepSet removeIndex:8];
    [appSepSet removeIndex:10];
    for (NSUInteger i = 0; i < appTitles.count; i++) {
        NSMenuItem *item = appMenu.itemArray[i];
        if ([appSepSet containsIndex:i]) {
            XCTAssertTrue(item.isSeparatorItem, @"Expected separator at app index %lu", (unsigned long)i);
        } else {
            XCTAssertFalse(item.isSeparatorItem);
            XCTAssertEqualObjects(item.title, appTitles[i]);
        }
    }
    [self assertItem:appMenu.itemArray[0] title:@"About Pong Pop" action:@selector(orderFrontStandardAboutPanel:) key:@"" target:NSApp];
    [self assertItem:appMenu.itemArray[2] title:@"Settings…" action:@selector(menuSettings:) key:@"," target:delegate];
    XCTAssertNotNil(appMenu.itemArray[4].submenu);
    XCTAssertEqualObjects(appMenu.itemArray[4].submenu.title, @"Services");
    XCTAssertNotNil(NSApp.servicesMenu);
    XCTAssertEqualObjects(NSApp.servicesMenu.title, @"Services");
    [self assertItem:appMenu.itemArray[6] title:@"Hide Pong Pop" action:@selector(hide:) key:@"h" target:NSApp];
    [self assertItem:appMenu.itemArray[7] title:@"Hide Others" action:@selector(hideOtherApplications:) key:@"h" target:NSApp];
    XCTAssertEqual(appMenu.itemArray[7].keyEquivalentModifierMask,
                   (NSEventModifierFlagCommand | NSEventModifierFlagOption));
    [self assertItem:appMenu.itemArray[8] title:@"Show All" action:@selector(unhideAllApplications:) key:@"" target:NSApp];
    [self assertItem:appMenu.itemArray[10] title:@"Quit Pong Pop" action:@selector(terminate:) key:@"q" target:NSApp];

    // Game menu.
    NSMenu *gameMenu = main.itemArray[1].submenu;
    XCTAssertNotNil(gameMenu);
    XCTAssertEqual(gameMenu.numberOfItems, 6);
    NSArray<NSString *> *gameTitles = @[ @"Play / Pause", @"Restart Match", @"Mute", @"", @"High Scores", @"Back to Menu" ];
    for (NSUInteger i = 0; i < gameTitles.count; i++) {
        NSMenuItem *item = gameMenu.itemArray[i];
        XCTAssertEqualObjects(item.title, gameTitles[i]);
        XCTAssertEqual(item.isSeparatorItem, (i == 3));
    }
    [self assertItem:gameMenu.itemArray[0] title:@"Play / Pause" action:@selector(menuPlayPause:) key:@"" target:delegate];
    [self assertItem:gameMenu.itemArray[1] title:@"Restart Match" action:@selector(menuRestart:) key:@"" target:delegate];
    [self assertItem:gameMenu.itemArray[2] title:@"Mute" action:@selector(menuMute:) key:@"" target:delegate];
    [self assertItem:gameMenu.itemArray[4] title:@"High Scores" action:@selector(menuHighScores:) key:@"" target:delegate];
    [self assertItem:gameMenu.itemArray[5] title:@"Back to Menu" action:@selector(menuBackToMenu:) key:@"" target:delegate];

    // View menu. AppKit may install its own visible full-screen item alongside
    // (and hide) the app-provided Control-Command-F item.
    NSMenu *viewMenu = main.itemArray[2].submenu;
    XCTAssertNotNil(viewMenu);
    NSUInteger visibleFullScreen = 0;
    BOOL hasStandardShortcut = NO;
    for (NSMenuItem *item in viewMenu.itemArray) {
        if (item.action != @selector(toggleFullScreen:)) continue;
        XCTAssertEqualObjects(item.title, @"Enter Full Screen");
        XCTAssertEqualObjects(item.keyEquivalent, @"f");
        XCTAssertTrue(item.target == nil);
        if (!item.hidden) visibleFullScreen++;
        if (item.keyEquivalentModifierMask == (NSEventModifierFlagControl | NSEventModifierFlagCommand)) {
            hasStandardShortcut = YES;
        }
    }
    XCTAssertEqual(visibleFullScreen, 1);
    XCTAssertTrue(hasStandardShortcut);

    // Window menu: four static items followed by AppKit's dynamic window list.
    NSMenu *windowMenu = main.itemArray[3].submenu;
    XCTAssertNotNil(windowMenu);
    XCTAssertTrue(windowMenu == NSApp.windowsMenu);
    XCTAssertGreaterThanOrEqual(windowMenu.numberOfItems, 4u);
    [self assertItem:windowMenu.itemArray[0] title:@"Minimize" action:@selector(performMiniaturize:) key:@"m" target:nil];
    [self assertItem:windowMenu.itemArray[1] title:@"Zoom" action:@selector(performZoom:) key:@"" target:nil];
    XCTAssertTrue(windowMenu.itemArray[2].isSeparatorItem);
    [self assertItem:windowMenu.itemArray[3] title:@"Bring All to Front" action:@selector(arrangeInFront:) key:@"" target:nil];
    if (windowMenu.numberOfItems > 4) {
        XCTAssertTrue(windowMenu.itemArray[4].isSeparatorItem);
        for (NSUInteger i = 5; i < windowMenu.numberOfItems; i++) {
            XCTAssertEqual(windowMenu.itemArray[i].action, @selector(makeKeyAndOrderFront:));
        }
    }

    // Help menu.
    NSMenu *helpMenu = main.itemArray[4].submenu;
    XCTAssertNotNil(helpMenu);
    XCTAssertTrue(helpMenu == NSApp.helpMenu);
    XCTAssertEqual(helpMenu.numberOfItems, 1);
    [self assertItem:helpMenu.itemArray[0] title:@"Pong Pop Help" action:@selector(menuHowToPlay:) key:@"?" target:delegate];
}

- (void)testMenuActionsDriveRootCommands {
    PPAppRecordingAudioEngine *audio = [[PPAppRecordingAudioEngine alloc] init];
    PPRootViewController *root = [self makeRootWithAudio:audio];
    PPAppDelegate *delegate = [self makeDelegateWithAudio:audio root:root];

    [delegate menuSettings:nil];
    XCTAssertEqual([self routeOfRoot:root], 3);
    [delegate menuHowToPlay:nil];
    XCTAssertEqual([self routeOfRoot:root], 2);
    [delegate menuHighScores:nil];
    XCTAssertEqual([self routeOfRoot:root], 1);
    [delegate menuBackToMenu:nil];
    XCTAssertEqual([self routeOfRoot:root], 0);
    XCTAssertFalse(root.isInGame);

    // Mute toggles silently to muted, then plays a click when unmuting from Home.
    [delegate menuMute:nil];
    XCTAssertTrue(self.store.muted);
    XCTAssertTrue(audio.sfxKinds.count == 0);
    [delegate menuMute:nil];
    XCTAssertFalse(self.store.muted);
    XCTAssertEqual(audio.sfxKinds.count, 1);
    XCTAssertEqualObjects(audio.sfxKinds.lastObject, @(PPAudioSfxUIClick));
    XCTAssertEqualWithAccuracy(audio.sfxParams.lastObject.floatValue, 0.5f, 1e-5);

    // Play / Pause on Home launches the selected mode.
    [delegate menuPlayPause:nil];
    XCTAssertTrue(root.isInGame);
    XCTAssertEqual([self routeOfRoot:root], 4);
    PPGameViewController *game = root.debugGameViewController;
    XCTAssertNotNil(game);
    [self stopDisplayLinkForGame:game];
    XCTAssertEqual(game.mode, PPGameModeClassic);

    PPGameSession *session = PP_APP_OBJ(game, PPGameSession *, _session);
    XCTAssertEqual(session.state, PPGameStateReady);

    // In-game Play / Pause pauses, and Restart Match resets to Ready.
    [delegate menuPlayPause:nil];
    XCTAssertEqual(session.state, PPGameStatePaused);
    [delegate menuRestart:nil];
    XCTAssertEqual(session.state, PPGameStateReady);

    // Back to Menu tears the game down and returns to the home route.
    [delegate menuBackToMenu:nil];
    XCTAssertFalse(root.isInGame);
    XCTAssertEqual([self routeOfRoot:root], 0);
    XCTAssertNil(root.debugGameViewController);
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _shutdown));
}

- (void)testMenuValidationTitlesReflectState {
    PPRootViewController *root = [self makeRootWithAudio:self.audio];
    PPAppDelegate *delegate = [self makeDelegateWithAudio:self.audio root:root];

    NSMenuItem *mute = [[NSMenuItem alloc] initWithTitle:@"Mute" action:@selector(menuMute:) keyEquivalent:@""];
    NSMenuItem *play = [[NSMenuItem alloc] initWithTitle:@"Play" action:@selector(menuPlayPause:) keyEquivalent:@""];
    NSMenuItem *restart = [[NSMenuItem alloc] initWithTitle:@"Restart Match" action:@selector(menuRestart:) keyEquivalent:@""];
    NSMenuItem *back = [[NSMenuItem alloc] initWithTitle:@"Back to Menu" action:@selector(menuBackToMenu:) keyEquivalent:@""];
    NSMenuItem *scores = [[NSMenuItem alloc] initWithTitle:@"High Scores" action:@selector(menuHighScores:) keyEquivalent:@""];
    NSMenuItem *help = [[NSMenuItem alloc] initWithTitle:@"Pong Pop Help" action:@selector(menuHowToPlay:) keyEquivalent:@""];

    // Home: Mute reflects store, Play / Pause is "Play", game-only commands disabled.
    XCTAssertTrue([delegate validateMenuItem:mute]);
    XCTAssertEqualObjects(mute.title, @"Mute");
    self.store.muted = YES;
    XCTAssertTrue([delegate validateMenuItem:mute]);
    XCTAssertEqualObjects(mute.title, @"Unmute");
    self.store.muted = NO;
    XCTAssertTrue([delegate validateMenuItem:play]);
    XCTAssertEqualObjects(play.title, @"Play");
    XCTAssertFalse([delegate validateMenuItem:restart]);
    XCTAssertFalse([delegate validateMenuItem:back]);
    XCTAssertTrue([delegate validateMenuItem:scores]);
    XCTAssertEqualObjects(scores.title, @"High Scores");
    XCTAssertTrue([delegate validateMenuItem:help]);
    XCTAssertEqualObjects(help.title, @"Pong Pop Help");

    // In a match: Play / Pause becomes "Pause / Resume" and game commands enable.
    [root debugStartGameWithMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI];
    PPGameViewController *game = root.debugGameViewController;
    XCTAssertNotNil(game);
    [self stopDisplayLinkForGame:game];
    XCTAssertTrue([delegate validateMenuItem:play]);
    XCTAssertEqualObjects(play.title, @"Pause / Resume");
    XCTAssertTrue([delegate validateMenuItem:restart]);
    XCTAssertTrue([delegate validateMenuItem:back]);
    self.store.muted = YES;
    XCTAssertTrue([delegate validateMenuItem:mute]);
    XCTAssertEqualObjects(mute.title, @"Unmute");
    XCTAssertTrue([delegate validateMenuItem:scores]);
    XCTAssertTrue([delegate validateMenuItem:help]);
}

#pragma mark - Store notifications and termination

- (void)testStoreChangeAppliesVolumesAndUISoundsDispatch {
    PPAppRecordingAudioEngine *audio = [[PPAppRecordingAudioEngine alloc] init];
    PPAppDelegate *delegate = [self makeDelegateWithAudio:audio root:nil];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:delegate
               selector:@selector(storeDidChange:)
                   name:PPAppStoreDidChangeNotification
                 object:self.store];
    [center addObserver:delegate
               selector:@selector(playUISound:)
                   name:PPPlayUISoundNotification
                 object:nil];
    [self addCleanupBlock:^{ [center removeObserver:delegate]; }];

    self.store.masterVolume = 0.25;
    self.store.musicVolume = 0.5;
    self.store.sfxVolume = 0.75;
    self.store.muted = YES;
    XCTAssertEqualWithAccuracy(PP_APP_SCALAR(audio, double, _masterVolume), 0.25, 1e-9);
    XCTAssertEqualWithAccuracy(PP_APP_SCALAR(audio, double, _musicVolume), 0.5, 1e-9);
    XCTAssertEqualWithAccuracy(PP_APP_SCALAR(audio, double, _sfxVolume), 0.75, 1e-9);
    XCTAssertTrue(PP_APP_SCALAR(audio, BOOL, _muted));

    self.store.muted = NO;
    XCTAssertFalse(PP_APP_SCALAR(audio, BOOL, _muted));

    // Valid UI sound notifications carry kind and param (0.5 default).
    [center postNotificationName:PPPlayUISoundNotification object:nil
                        userInfo:@{ @"kind": @(PPAudioSfxPaddleHit), @"param": @0.75 }];
    [center postNotificationName:PPPlayUISoundNotification object:nil
                        userInfo:@{ @"kind": @(PPAudioSfxScore) }];
    [center postNotificationName:PPPlayUISoundNotification object:nil
                        userInfo:@{ @"kind": @(PPAudioSfxWallHit), @"param": @"not-a-number" }];
    XCTAssertEqual(audio.sfxKinds.count, 3);
    XCTAssertEqualObjects(audio.sfxKinds, (@[ @(PPAudioSfxPaddleHit), @(PPAudioSfxScore), @(PPAudioSfxWallHit) ]));
    XCTAssertEqualObjects(audio.sfxParams, (@[ @0.75f, @0.5f, @0.5f ]));

    // Malformed notifications are ignored safely.
    [center postNotificationName:PPPlayUISoundNotification object:nil userInfo:@{ @"param": @0.4 }];
    [center postNotificationName:PPPlayUISoundNotification object:nil userInfo:@{}];
    [center postNotificationName:PPPlayUISoundNotification object:nil userInfo:nil];
    [center postNotificationName:PPPlayUISoundNotification object:nil userInfo:(id)@"bogus"];
    [center postNotificationName:PPPlayUISoundNotification object:nil userInfo:@{ @"kind": @"1", @"param": @0.4 }];
    XCTAssertEqual(audio.sfxKinds.count, 3);
}

- (void)testApplicationWillTerminateTearsDownAndRemovesObservers {
    PPAppRecordingAudioEngine *audio = [[PPAppRecordingAudioEngine alloc] init];
    PPRootViewController *root = [self makeRootWithAudio:audio];
    PPAppDelegate *delegate = [self makeDelegateWithAudio:audio root:root];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:delegate
               selector:@selector(storeDidChange:)
                   name:PPAppStoreDidChangeNotification
                 object:self.store];
    [center addObserver:delegate
               selector:@selector(playUISound:)
                   name:PPPlayUISoundNotification
                 object:nil];
    [self addCleanupBlock:^{ [center removeObserver:delegate]; }];

    // The delegate's store observer applies volume changes before termination.
    self.store.masterVolume = 0.2;
    XCTAssertEqualWithAccuracy(PP_APP_SCALAR(audio, double, _masterVolume), 0.2, 1e-9);

    [root debugStartGameWithMode:PPGameModeBreakout difficulty:PPDifficultyNormal opponent:PPOpponentAI];
    PPGameViewController *game = root.debugGameViewController;
    XCTAssertNotNil(game);
    [self stopDisplayLinkForGame:game];
    XCTAssertTrue(root.isInGame);
    XCTAssertEqual([self routeOfRoot:root], 4);
    XCTAssertFalse(PP_APP_SCALAR(game, BOOL, _shutdown));

    NSUInteger sfxBefore = audio.sfxKinds.count;
    [delegate applicationWillTerminate:[NSNotification notificationWithName:NSApplicationWillTerminateNotification
                                                                      object:NSApp]];

    // Root tears down its active game and audio is stopped.
    XCTAssertFalse(root.isInGame);
    XCTAssertNil(root.debugGameViewController);
    XCTAssertTrue(PP_APP_SCALAR(game, BOOL, _shutdown));
    XCTAssertFalse(audio.running);

    // Observers are gone: later store/UI-sound notifications do not reach the delegate.
    self.store.masterVolume = 0.9;
    [center postNotificationName:PPPlayUISoundNotification object:nil
                        userInfo:@{ @"kind": @(PPAudioSfxScore), @"param": @0.7 }];
    XCTAssertEqualWithAccuracy(PP_APP_SCALAR(audio, double, _masterVolume), 0.2, 1e-9);
    XCTAssertEqual(audio.sfxKinds.count, sfxBefore);
}

#pragma mark - Main window

- (void)testMainWindowConfigurationSavedFrameAndAttach {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSString *key = @"NSWindow Frame PongPopMainWindow";
    id original = [[defaults objectForKey:key] copy];
    [self addCleanupBlock:^{
        id current = [defaults objectForKey:key];
        if (original) {
            if (![current isEqual:original]) [defaults setObject:original forKey:key];
        } else if (current) {
            [defaults removeObjectForKey:key];
        }
    }];

    PPMainWindowController *controller = [[PPMainWindowController alloc] init];
    NSWindow *window = controller.window;
    XCTAssertNotNil(window);
    // Detach from frame autosaving immediately so closing/moving the test window
    // can never rewrite the user's saved frame.
    window.frameAutosaveName = @"";
    [self trackTestWindow:window];

    XCTAssertEqualObjects(window.title, @"Pong Pop");
    XCTAssertEqual(window.titleVisibility, NSWindowTitleHidden);
    XCTAssertTrue(window.titlebarAppearsTransparent);
    if (@available(macOS 11.0, *)) {
        XCTAssertEqual(window.titlebarSeparatorStyle, NSTitlebarSeparatorStyleNone);
    }
    XCTAssertFalse(window.movableByWindowBackground);
    XCTAssertEqualObjects(window.appearance.name, NSAppearanceNameDarkAqua);
    XCTAssertTrue([window.backgroundColor isEqual:PPColorHex(0x070B1F, 1.0)]);
    XCTAssertTrue(window.opaque);
    XCTAssertTrue(window.hasShadow);
    XCTAssertFalse(window.releasedWhenClosed);
    XCTAssertFalse(window.restorable);
    XCTAssertTrue(window.acceptsMouseMovedEvents);
    XCTAssertEqual(window.tabbingMode, NSWindowTabbingModeDisallowed);
    XCTAssertTrue((window.collectionBehavior & NSWindowCollectionBehaviorFullScreenPrimary) != 0);
    XCTAssertEqualWithAccuracy(window.contentMinSize.width, 1024.0, 0.5);
    XCTAssertEqualWithAccuracy(window.contentMinSize.height, 680.0, 0.5);
    XCTAssertEqualWithAccuracy(window.minSize.width, 1024.0, 0.5);
    XCTAssertGreaterThanOrEqual(window.minSize.height, 680.0 - 0.5);
    XCTAssertFalse(controller.shouldCascadeWindows);

    // Default 1280x820 content (or the restored saved frame) is preserved.
    XCTAssertEqualWithAccuracy(window.frame.size.width, 1280.0, 1.0);
    XCTAssertEqualWithAccuracy(window.frame.size.height, 820.0, 1.0);

    // The saved frame defaults entry was not modified by creating the window.
    XCTAssertEqualObjects([defaults objectForKey:key], original);

    // Out-of-screen windows are pulled back onto a visible screen.
    NSScreen *screen = NSScreen.mainScreen ?: NSScreen.screens.firstObject;
    if (screen) {
        NSRect visible = screen.visibleFrame;
        [window setFrameOrigin:NSMakePoint(NSMinX(visible) - 3000.0, NSMinY(visible) + 40.0)];
        [controller constrainWindowToVisibleScreens];
        NSRect frame = window.frame;
        XCTAssertGreaterThanOrEqual(NSMinX(frame), NSMinX(visible) - 0.5);
        XCTAssertLessThanOrEqual(NSMaxX(frame), NSMaxX(visible) + 0.5);
        XCTAssertGreaterThanOrEqual(NSMinY(frame), NSMinY(visible) - 0.5);
        XCTAssertLessThanOrEqual(NSMaxY(frame), NSMaxY(visible) + 0.5);
    }

    // Attaching a root view controller keeps the current window frame.
    NSRect before = window.frame;
    PPAppTestContentViewController *content = [[PPAppTestContentViewController alloc] init];
    [controller attachRootViewController:content];
    XCTAssertTrue(window.contentViewController == content);
    XCTAssertTrue(window.contentView == content.view);
    XCTAssertEqualWithAccuracy(window.frame.size.width, before.size.width, 0.5);
    XCTAssertEqualWithAccuracy(window.frame.size.height, before.size.height, 0.5);
    XCTAssertEqualWithAccuracy(window.frame.origin.x, before.origin.x, 0.5);
    XCTAssertEqualWithAccuracy(window.frame.origin.y, before.origin.y, 0.5);

    // Still untouched after moving and attaching the controller.
    XCTAssertEqualObjects([defaults objectForKey:key], original);
}

@end
