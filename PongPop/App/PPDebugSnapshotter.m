#import "PPDebugSnapshotter.h"

#if DEBUG

#import "PPRootViewController.h"
#import "PPGameViewController.h"
#import "PPControls.h"
#import "PPCameraHandTracker.h"
#import <QuartzCore/QuartzCore.h>

typedef void (^PPDebugStepBlock)(void);

@implementation PPDebugSnapshotter {
    PPRootViewController *_root;
    NSWindowController *_windowController;
    NSString *_directory;
    NSMutableArray<NSDictionary *> *_steps;
    BOOL _running;
    NSInteger _captureCount;
    NSInteger _savedControlSource;
}

- (instancetype)initWithRoot:(PPRootViewController *)root
            windowController:(NSWindowController *)windowController
                  directory:(NSString *)directory {
    self = [super init];
    if (self) {
        _root = root;
        _windowController = windowController;
        _directory = [directory copy];
        _steps = [NSMutableArray array];
        _savedControlSource = root.store.controlSource;
    }
    return self;
}

- (void)dealloc {
    _running = NO;
}

#pragma mark - Scheduling

- (void)addStepAfter:(NSTimeInterval)delay block:(PPDebugStepBlock)block {
    [_steps addObject:@{ @"delay": @(delay), @"block": [block copy] }];
}

- (void)prepareDirectory {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSError *error = nil;
    BOOL ok = [fm createDirectoryAtPath:_directory
            withIntermediateDirectories:YES
                             attributes:nil
                                  error:&error];
    NSString *probe = [_directory stringByAppendingPathComponent:@".write-probe"];
    if (ok && ![@"" writeToFile:probe atomically:YES encoding:NSUTF8StringEncoding error:&error]) {
        ok = NO;
    } else if (ok) {
        [fm removeItemAtPath:probe error:nil];
    }
    if (!ok) {
        // Sandboxed builds can only write inside their container. Fall back to
        // the app's temporary directory instead of failing every capture.
        NSString *fallback = [NSTemporaryDirectory() stringByAppendingPathComponent:
                              [NSString stringWithFormat:@"PongPopSnapshots-%@", _directory.lastPathComponent ?: @"tour"]];
        NSError *fallbackError = nil;
        BOOL fallbackOK = [fm createDirectoryAtPath:fallback
                        withIntermediateDirectories:YES
                                         attributes:nil
                                              error:&fallbackError];
        NSLog(@"[PongPop snapshots] %@ is not writable (%@); using %@ (%@)",
              _directory, error.localizedDescription ?: @"sandbox",
              fallback, fallbackOK ? @"ok" : (fallbackError.localizedDescription ?: @"failed"));
        if (fallbackOK) _directory = fallback;
    }
}

- (void)run {
    [self prepareDirectory];
    _running = YES;
    _captureCount = 0;
    [self enqueueTour];
    [self runNextStep];
}

- (void)cancel {
    _running = NO;
    [_steps removeAllObjects];
}

- (PPRootViewController *)tourRoot {
    return _root;
}

- (void)runNextStep {
    if (!_running) return;
    if (_steps.count == 0) {
        [self finish];
        return;
    }
    NSDictionary *step = _steps.firstObject;
    [_steps removeObjectAtIndex:0];
    NSTimeInterval delay = [step[@"delay"] doubleValue];
    PPDebugStepBlock block = step[@"block"];
    __weak PPDebugSnapshotter *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MAX(0.0, delay) * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        PPDebugSnapshotter *ss = weakSelf;
        if (!ss || !ss->_running) return;
        if (block) block();
        [ss runNextStep];
    });
}

- (void)finish {
    _running = NO;
    [self restoreWindowSize];
    [_root showHome];
    _root.store.controlSource = _savedControlSource;
    NSLog(@"[PongPop snapshots] wrote %ld PNGs to %@", (long)_captureCount, _directory);
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    BOOL quit = YES;
    if ([defaults objectForKey:@"PPDebugSnapshotQuit"] != nil) {
        quit = [defaults boolForKey:@"PPDebugSnapshotQuit"];
    }
    if (quit) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [NSApp terminate:nil];
        });
    }
}

#pragma mark - Tour

- (void)enqueueTour {
    __weak PPDebugSnapshotter *weakSelf = self;

    [self addStepAfter:1.1 block:^{ [weakSelf captureWindow:@"01-home-default"]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf setWindowContentSize:NSMakeSize(1024.0, 680.0)]; }];
    [self addStepAfter:0.5 block:^{ [weakSelf captureWindow:@"02-home-min"]; }];

    [self addStepAfter:0.1 block:^{ [[weakSelf tourRoot] showHighScores]; }];
    [self addStepAfter:0.5 block:^{ [weakSelf captureWindow:@"03-highscores-min"]; }];

    [self addStepAfter:0.1 block:^{ [[weakSelf tourRoot] showHowToPlay]; }];
    [self addStepAfter:0.5 block:^{ [weakSelf captureWindow:@"04-howto-min"]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf scrollCurrentPageToBottom]; }];
    [self addStepAfter:0.35 block:^{ [weakSelf captureWindow:@"05-howto-min-bottom"]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf scrollCurrentPageToTop]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf setWindowContentSize:NSMakeSize(1280.0, 820.0)]; }];
    [self addStepAfter:0.45 block:^{ [weakSelf captureWindow:@"06-howto-default"]; }];

    [self addStepAfter:0.1 block:^{ [[weakSelf tourRoot] showSettings]; }];
    [self addStepAfter:0.5 block:^{ [weakSelf captureWindow:@"07-settings-default"]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf scrollCurrentPageToBottom]; }];
    [self addStepAfter:0.35 block:^{ [weakSelf captureWindow:@"08-settings-bottom"]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf scrollCurrentPageToTop]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf setWindowContentSize:NSMakeSize(1024.0, 680.0)]; }];
    [self addStepAfter:0.45 block:^{ [weakSelf captureWindow:@"09-settings-min"]; }];

    [self addStepAfter:0.1 block:^{ [[weakSelf tourRoot] showHome]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf setWindowContentSize:NSMakeSize(1280.0, 820.0)]; }];
    [self addStepAfter:0.5 block:^{ [[weakSelf tourRoot] presentCameraSetup]; }];
    [self addStepAfter:1.6 block:^{ [weakSelf captureCameraSheet:@"10-camera-setup"]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf pressButtonInCameraSheetWithPrefix:@"Calibrate"]; }];
    [self addStepAfter:2.0 block:^{ [weakSelf captureCameraSheet:@"11-camera-calibrating"]; }];
    [self addStepAfter:3.8 block:^{ [weakSelf captureCameraSheet:@"12-camera-calibrated"]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf pressButtonInCameraSheetWithPrefix:@"Done"]; }];
    [self addStepAfter:0.9 block:^{ [weakSelf captureWindow:@"13-home-after-camera"]; }];

    BOOL synthetic = [PPCameraHandTracker syntheticCameraEnabled];
    _root.store.controlSource = synthetic ? 2 : 0;

    // Classic: ready, playing, paused.
    [self addStepAfter:0.1 block:^{
        [[weakSelf tourRoot] debugStartGameWithMode:PPGameModeClassic difficulty:PPDifficultyNormal opponent:PPOpponentAI];
    }];
    [self addStepAfter:1.1 block:^{ [weakSelf captureWindow:@"14-classic-ready"]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf sendGameKey:49]; }];
    [self addStepAfter:1.8 block:^{ [weakSelf captureWindow:@"15-classic-playing"]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf sendGameKey:53]; }];
    [self addStepAfter:0.5 block:^{ [weakSelf captureWindow:@"16-classic-paused"]; }];
    [self addStepAfter:0.1 block:^{ [[weakSelf tourRoot] handleBackToMenu]; }];

    // Brick Breaker.
    [self addStepAfter:0.7 block:^{
        [[weakSelf tourRoot] debugStartGameWithMode:PPGameModeBreakout difficulty:PPDifficultyNormal opponent:PPOpponentAI];
    }];
    [self addStepAfter:1.0 block:^{ [weakSelf captureWindow:@"17-breakout-ready"]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf sendGameKey:49]; }];
    [self addStepAfter:1.8 block:^{ [weakSelf captureWindow:@"18-breakout-playing"]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf sendGameKey:53]; }];
    [self addStepAfter:0.4 block:^{ [weakSelf captureWindow:@"19-breakout-paused"]; }];
    [self addStepAfter:0.1 block:^{ [[weakSelf tourRoot] handleBackToMenu]; }];

    // Blitz.
    [self addStepAfter:0.7 block:^{
        [[weakSelf tourRoot] debugStartGameWithMode:PPGameModeBlitz difficulty:PPDifficultyNormal opponent:PPOpponentAI];
    }];
    [self addStepAfter:1.0 block:^{ [weakSelf captureWindow:@"20-blitz-ready"]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf sendGameKey:49]; }];
    [self addStepAfter:2.2 block:^{ [weakSelf captureWindow:@"21-blitz-playing"]; }];
    [self addStepAfter:0.1 block:^{ [weakSelf sendGameKey:53]; }];
    [self addStepAfter:0.4 block:^{ [weakSelf captureWindow:@"22-blitz-paused"]; }];
    [self addStepAfter:0.1 block:^{ [[weakSelf tourRoot] handleBackToMenu]; }];

    // Records screen with the freshly played (in-progress, so likely empty) state.
    [self addStepAfter:0.8 block:^{ [[weakSelf tourRoot] showHighScores]; }];
    [self addStepAfter:0.4 block:^{ [weakSelf captureWindow:@"23-highscores-final"]; }];
}

#pragma mark - Captures

- (NSString *)pathForName:(NSString *)name {
    return [_directory stringByAppendingPathComponent:[name stringByAppendingString:@".png"]];
}

- (void)captureView:(NSView *)view name:(NSString *)name {
    if (!view) return;
    [view layoutSubtreeIfNeeded];
    NSRect bounds = view.bounds;
    if (bounds.size.width < 2.0 || bounds.size.height < 2.0) return;
    NSBitmapImageRep *rep = [view bitmapImageRepForCachingDisplayInRect:bounds];
    if (!rep) return;
    [view cacheDisplayInRect:bounds toBitmapImageRep:rep];
    NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    if (!png) return;
    NSString *path = [self pathForName:name];
    if ([png writeToFile:path atomically:YES]) {
        _captureCount += 1;
        NSLog(@"[PongPop snapshots] %@ (%ldx%ld)", path, (long)rep.pixelsWide, (long)rep.pixelsHigh);
    } else {
        NSLog(@"[PongPop snapshots] failed to write %@", path);
    }
}

- (void)captureWindow:(NSString *)name {
    NSWindow *window = _windowController.window;
    [window.contentView layoutSubtreeIfNeeded];
    [self captureView:window.contentView name:name];
}

- (void)captureCameraSheet:(NSString *)name {
    NSWindow *window = _windowController.window;
    NSWindow *sheet = window.attachedSheet;
    NSView *view = sheet.contentView ?: self.cameraSheetView;
    [view layoutSubtreeIfNeeded];
    [self captureView:view name:name];
}

- (NSView *)cameraSheetView {
    for (NSViewController *controller in _root.presentedViewControllers) {
        if ([controller isKindOfClass:[NSViewController class]]) return controller.view;
    }
    return nil;
}

#pragma mark - Window size

- (void)setWindowContentSize:(NSSize)size {
    NSWindow *window = _windowController.window;
    if (!window) return;
    NSRect frame = window.frame;
    NSRect content = [window contentRectForFrameRect:frame];
    content.size = size;
    NSRect newFrame = [window frameRectForContentRect:content];
    newFrame.origin.x = frame.origin.x;
    newFrame.origin.y = NSMaxY(frame) - newFrame.size.height;
    [window setFrame:newFrame display:YES animate:NO];
    [window.contentView layoutSubtreeIfNeeded];
}

- (void)restoreWindowSize {
    [self setWindowContentSize:NSMakeSize(1280.0, 820.0)];
}

#pragma mark - Scrolling

- (NSScrollView *)firstScrollViewInView:(NSView *)view {
    if ([view isKindOfClass:[NSScrollView class]]) return (NSScrollView *)view;
    for (NSView *subview in view.subviews) {
        NSScrollView *found = [self firstScrollViewInView:subview];
        if (found) return found;
    }
    return nil;
}

- (void)scrollCurrentPageToBottom {
    NSScrollView *scrollView = [self firstScrollViewInView:_root.view];
    if (!scrollView || !scrollView.documentView) return;
    NSView *doc = scrollView.documentView;
    CGFloat maxY = MAX(0.0, doc.bounds.size.height - scrollView.contentView.bounds.size.height);
    [scrollView.contentView scrollToPoint:NSMakePoint(0.0, maxY)];
    [scrollView reflectScrolledClipView:scrollView.contentView];
}

- (void)scrollCurrentPageToTop {
    NSScrollView *scrollView = [self firstScrollViewInView:_root.view];
    if (!scrollView) return;
    [scrollView.contentView scrollToPoint:NSZeroPoint];
    [scrollView reflectScrolledClipView:scrollView.contentView];
}

#pragma mark - Input

- (void)sendGameKey:(unsigned short)keyCode {
    PPGameViewController *game = [_root debugGameViewController];
    if (!game) return;
    NSString *characters = (keyCode == 49) ? @" " : @"";
    NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                     location:NSZeroPoint
                                modifierFlags:0
                                   timestamp:NSProcessInfo.processInfo.systemUptime
                                windowNumber:_windowController.window.windowNumber
                                     context:nil
                                  characters:characters
                     charactersIgnoringModifiers:characters
                                   isARepeat:NO
                                     keyCode:keyCode];
    [game keyDown:event];
}

- (PPButton *)firstButtonInView:(NSView *)view matchingPrefix:(NSString *)prefix {
    if ([view isKindOfClass:[PPButton class]]) {
        PPButton *button = (PPButton *)view;
        if ([button.title hasPrefix:prefix]) return button;
    }
    for (NSView *subview in view.subviews) {
        PPButton *found = [self firstButtonInView:subview matchingPrefix:prefix];
        if (found) return found;
    }
    return nil;
}

- (void)pressButtonInCameraSheetWithPrefix:(NSString *)prefix {
    NSWindow *sheet = _windowController.window.attachedSheet;
    NSView *view = sheet.contentView ?: self.cameraSheetView;
    PPButton *button = [self firstButtonInView:view matchingPrefix:prefix];
    if (button) {
        [button performPress];
    } else {
        NSLog(@"[PongPop snapshots] no button with prefix %@", prefix);
    }
}

@end

#endif
