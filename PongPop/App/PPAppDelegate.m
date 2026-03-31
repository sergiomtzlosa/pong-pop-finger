#import "PPAppDelegate.h"
#import "PPMainMenu.h"
#import "PPMainWindowController.h"
#import "PPTheme.h"
#if DEBUG
#import "PPDebugSnapshotter.h"
#endif

@implementation PPAppDelegate {
    PPMainWindowController *_windowController;
#if DEBUG
    PPDebugSnapshotter *_snapshotter;
#endif
}

- (void)applicationWillFinishLaunching:(NSNotification *)notification {
    (void)notification;
    [PPMainMenu installWithDelegate:self];
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    _store = [PPAppStore standardStore];
    _audio = [[PPAudioEngine alloc] init];
    [_audio applyMasterVolume:_store.masterVolume
                        music:_store.musicVolume
                          sfx:_store.sfxVolume
                        muted:_store.muted];
    _audio.scene = PPAudioSceneMenu;
    _audio.intensity = PPAudioIntensityLow;
    _audio.paused = NO;

    _windowController = [[PPMainWindowController alloc] init];
    _rootViewController = [[PPRootViewController alloc] initWithStore:_store audio:_audio];
    [_windowController attachRootViewController:_rootViewController];
    [_windowController showWindow:nil];
    [NSApp activate];
    [_rootViewController focusCurrentScreen];
    [_audio start];

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(storeDidChange:)
                   name:PPAppStoreDidChangeNotification
                 object:_store];
    [center addObserver:self
               selector:@selector(playUISound:)
                   name:PPPlayUISoundNotification
                 object:nil];

#if DEBUG
    NSString *snapshotDir = [[NSUserDefaults standardUserDefaults] stringForKey:@"PPDebugSnapshotDir"];
    if (snapshotDir.length > 0) {
        _snapshotter = [[PPDebugSnapshotter alloc] initWithRoot:_rootViewController
                                                windowController:_windowController
                                                      directory:snapshotDir];
        [_snapshotter run];
    }
#endif
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    (void)sender;
    return YES;
}

- (BOOL)applicationSupportsSecureRestorableState:(NSApplication *)app {
    (void)app;
    return YES;
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    (void)notification;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_rootViewController prepareForTermination];
    [_audio stop];
#if DEBUG
    [_snapshotter cancel];
    _snapshotter = nil;
#endif
}

#pragma mark - Store + UI sounds

- (void)storeDidChange:(NSNotification *)note {
    (void)note;
    [_audio applyMasterVolume:_store.masterVolume
                        music:_store.musicVolume
                          sfx:_store.sfxVolume
                        muted:_store.muted];
}

- (void)playUISound:(NSNotification *)note {
    NSDictionary *info = note.userInfo;
    if (![info isKindOfClass:[NSDictionary class]]) return;
    NSNumber *kind = info[@"kind"];
    NSNumber *param = info[@"param"];
    if (![kind isKindOfClass:[NSNumber class]]) return;
    float p = [param isKindOfClass:[NSNumber class]] ? param.floatValue : 0.5f;
    [_audio playSFX:(PPAudioSfxKind)kind.intValue param:p];
}

#pragma mark - Menu actions

- (void)menuSettings:(id)sender {
    (void)sender;
    [_rootViewController showSettings];
}

- (void)menuPlayPause:(id)sender {
    (void)sender;
    [_rootViewController handlePauseOrPlay];
}

- (void)menuRestart:(id)sender {
    (void)sender;
    [_rootViewController handleRestart];
}

- (void)menuMute:(id)sender {
    (void)sender;
    [_rootViewController toggleMute];
}

- (void)menuHighScores:(id)sender {
    (void)sender;
    [_rootViewController showHighScores];
}

- (void)menuBackToMenu:(id)sender {
    (void)sender;
    [_rootViewController handleBackToMenu];
}

- (void)menuHowToPlay:(id)sender {
    (void)sender;
    [_rootViewController showHowToPlay];
}

#pragma mark - Menu validation

- (BOOL)validateMenuItem:(NSMenuItem *)menuItem {
    SEL action = menuItem.action;
    if (action == @selector(menuMute:)) {
        menuItem.title = _store.muted ? @"Unmute" : @"Mute";
        return YES;
    }
    if (action == @selector(menuPlayPause:)) {
        menuItem.title = _rootViewController.isInGame ? @"Pause / Resume" : @"Play";
        return YES;
    }
    if (action == @selector(menuRestart:) || action == @selector(menuBackToMenu:)) {
        return _rootViewController.isInGame;
    }
    return YES;
}

@end
