#import "PPMainWindowController.h"
#import "PPTheme.h"

static NSString *const PPMainWindowFrameName = @"PongPopMainWindow";

@implementation PPMainWindowController

- (instancetype)init {
    NSRect contentRect = NSMakeRect(0.0, 0.0, 1280.0, 820.0);
    NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                              NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable |
                              NSWindowStyleMaskFullSizeContentView;
    NSWindow *window = [[NSWindow alloc] initWithContentRect:contentRect
                                                   styleMask:style
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
    self = [super initWithWindow:window];
    if (!self) return nil;

    window.title = @"Pong Pop";
    window.titleVisibility = NSWindowTitleHidden;
    window.titlebarAppearsTransparent = YES;
    if (@available(macOS 11.0, *)) {
        window.titlebarSeparatorStyle = NSTitlebarSeparatorStyleNone;
    }
    window.movableByWindowBackground = NO;
    window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    window.backgroundColor = PPColorHex(0x070B1F, 1.0);
    window.opaque = YES;
    window.hasShadow = YES;
    window.releasedWhenClosed = NO;
    window.restorable = NO;
    window.acceptsMouseMovedEvents = YES;
    window.tabbingMode = NSWindowTabbingModeDisallowed;
    window.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary;
    window.minSize = NSMakeSize(1024.0, 680.0);
    window.contentMinSize = NSMakeSize(1024.0, 680.0);

    NSString *savedKey = [@"NSWindow Frame " stringByAppendingString:PPMainWindowFrameName];
    BOOL hadSavedFrame = [[NSUserDefaults standardUserDefaults] objectForKey:savedKey] != nil;
    [window setFrameAutosaveName:PPMainWindowFrameName];
    if (!hadSavedFrame) [window center];
    [self constrainWindowToVisibleScreens];

    self.shouldCascadeWindows = NO;
    return self;
}

- (void)attachRootViewController:(NSViewController *)controller {
    NSWindow *window = self.window;
    if (!window) return;
    NSRect frame = window.frame;
    window.contentViewController = controller;
    if (frame.size.width > 1.0 && frame.size.height > 1.0) {
        [window setFrame:frame display:NO];
    }
    [self constrainWindowToVisibleScreens];
}

- (void)constrainWindowToVisibleScreens {
    NSWindow *window = self.window;
    if (!window) return;
    NSScreen *bestScreen = nil;
    CGFloat bestArea = 0.0;
    for (NSScreen *screen in NSScreen.screens) {
        NSRect visible = screen.visibleFrame;
        NSRect intersection = NSIntersectionRect(window.frame, visible);
        CGFloat area = intersection.size.width * intersection.size.height;
        if (area > bestArea) {
            bestArea = area;
            bestScreen = screen;
        }
    }
    if (!bestScreen) {
        [window center];
        return;
    }
    NSRect frame = window.frame;
    NSRect visible = bestScreen.visibleFrame;
    BOOL needsAdjust = NO;
    if (frame.size.width > visible.size.width) {
        frame.size.width = visible.size.width;
        needsAdjust = YES;
    }
    if (frame.size.height > visible.size.height) {
        frame.size.height = visible.size.height;
        needsAdjust = YES;
    }
    if (frame.size.width < window.minSize.width) frame.size.width = window.minSize.width;
    if (frame.size.height < window.minSize.height) frame.size.height = window.minSize.height;
    if (frame.origin.x < visible.origin.x) {
        frame.origin.x = visible.origin.x;
        needsAdjust = YES;
    }
    if (NSMaxX(frame) > NSMaxX(visible)) {
        frame.origin.x = NSMaxX(visible) - frame.size.width;
        needsAdjust = YES;
    }
    if (frame.origin.y < visible.origin.y) {
        frame.origin.y = visible.origin.y;
        needsAdjust = YES;
    }
    if (NSMaxY(frame) > NSMaxY(visible)) {
        frame.origin.y = NSMaxY(visible) - frame.size.height;
        needsAdjust = YES;
    }
    if (needsAdjust) {
        [window setFrame:frame display:NO];
    }
}

@end
