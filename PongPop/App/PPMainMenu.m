#import "PPMainMenu.h"
#import "PPAppDelegate.h"

@implementation PPMainMenu

+ (NSMenuItem *)addItemTo:(NSMenu *)menu
                    title:(NSString *)title
                   action:(nullable SEL)action
            keyEquivalent:(NSString *)key
                   target:(nullable id)target {
    NSMenuItem *item = [menu addItemWithTitle:title action:action keyEquivalent:key];
    item.target = target;
    return item;
}

+ (void)installWithDelegate:(PPAppDelegate *)delegate {
    NSString *appName = @"Pong Pop";
    NSMenu *mainMenu = [[NSMenu alloc] initWithTitle:@"Main Menu"];

    // Application menu.
    NSMenuItem *appItem = [[NSMenuItem alloc] initWithTitle:appName action:nil keyEquivalent:@""];
    NSMenu *appMenu = [[NSMenu alloc] initWithTitle:appName];
    appItem.submenu = appMenu;
    [mainMenu addItem:appItem];

    [self addItemTo:appMenu title:[NSString stringWithFormat:@"About %@", appName]
             action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@"" target:NSApp];
    [appMenu addItem:[NSMenuItem separatorItem]];
    [self addItemTo:appMenu title:@"Settings…" action:@selector(menuSettings:) keyEquivalent:@"," target:delegate];
    [appMenu addItem:[NSMenuItem separatorItem]];

    NSMenu *servicesMenu = [[NSMenu alloc] initWithTitle:@"Services"];
    NSMenuItem *servicesItem = [[NSMenuItem alloc] initWithTitle:@"Services" action:nil keyEquivalent:@""];
    servicesItem.submenu = servicesMenu;
    [appMenu addItem:servicesItem];
    NSApp.servicesMenu = servicesMenu;

    [appMenu addItem:[NSMenuItem separatorItem]];
    [self addItemTo:appMenu title:[NSString stringWithFormat:@"Hide %@", appName]
             action:@selector(hide:) keyEquivalent:@"h" target:NSApp];
    NSMenuItem *hideOthers = [self addItemTo:appMenu title:@"Hide Others"
                                      action:@selector(hideOtherApplications:) keyEquivalent:@"h" target:NSApp];
    hideOthers.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagOption;
    [self addItemTo:appMenu title:@"Show All" action:@selector(unhideAllApplications:) keyEquivalent:@"" target:NSApp];
    [appMenu addItem:[NSMenuItem separatorItem]];
    [self addItemTo:appMenu title:[NSString stringWithFormat:@"Quit %@", appName]
             action:@selector(terminate:) keyEquivalent:@"q" target:NSApp];

    // Game menu.
    NSMenuItem *gameItem = [[NSMenuItem alloc] initWithTitle:@"Game" action:nil keyEquivalent:@""];
    NSMenu *gameMenu = [[NSMenu alloc] initWithTitle:@"Game"];
    gameItem.submenu = gameMenu;
    [mainMenu addItem:gameItem];
    [self addItemTo:gameMenu title:@"Play / Pause" action:@selector(menuPlayPause:) keyEquivalent:@"" target:delegate];
    [self addItemTo:gameMenu title:@"Restart Match" action:@selector(menuRestart:) keyEquivalent:@"" target:delegate];
    [self addItemTo:gameMenu title:@"Mute" action:@selector(menuMute:) keyEquivalent:@"" target:delegate];
    [gameMenu addItem:[NSMenuItem separatorItem]];
    [self addItemTo:gameMenu title:@"High Scores" action:@selector(menuHighScores:) keyEquivalent:@"" target:delegate];
    [self addItemTo:gameMenu title:@"Back to Menu" action:@selector(menuBackToMenu:) keyEquivalent:@"" target:delegate];

    // View menu.
    NSMenuItem *viewItem = [[NSMenuItem alloc] initWithTitle:@"View" action:nil keyEquivalent:@""];
    NSMenu *viewMenu = [[NSMenu alloc] initWithTitle:@"View"];
    viewItem.submenu = viewMenu;
    [mainMenu addItem:viewItem];
    NSMenuItem *fullScreen = [self addItemTo:viewMenu title:@"Enter Full Screen"
                                      action:@selector(toggleFullScreen:) keyEquivalent:@"f" target:nil];
    fullScreen.keyEquivalentModifierMask = NSEventModifierFlagControl | NSEventModifierFlagCommand;

    // Window menu.
    NSMenuItem *windowItem = [[NSMenuItem alloc] initWithTitle:@"Window" action:nil keyEquivalent:@""];
    NSMenu *windowMenu = [[NSMenu alloc] initWithTitle:@"Window"];
    windowItem.submenu = windowMenu;
    [mainMenu addItem:windowItem];
    [self addItemTo:windowMenu title:@"Minimize" action:@selector(performMiniaturize:) keyEquivalent:@"m" target:nil];
    [self addItemTo:windowMenu title:@"Zoom" action:@selector(performZoom:) keyEquivalent:@"" target:nil];
    [windowMenu addItem:[NSMenuItem separatorItem]];
    [self addItemTo:windowMenu title:@"Bring All to Front" action:@selector(arrangeInFront:) keyEquivalent:@"" target:nil];
    NSApp.windowsMenu = windowMenu;

    // Help menu.
    NSMenuItem *helpItem = [[NSMenuItem alloc] initWithTitle:@"Help" action:nil keyEquivalent:@""];
    NSMenu *helpMenu = [[NSMenu alloc] initWithTitle:@"Help"];
    helpItem.submenu = helpMenu;
    [mainMenu addItem:helpItem];
    [self addItemTo:helpMenu title:@"Pong Pop Help" action:@selector(menuHowToPlay:) keyEquivalent:@"?" target:delegate];
    NSApp.helpMenu = helpMenu;

    NSApp.mainMenu = mainMenu;
}

@end
