#import <Cocoa/Cocoa.h>

#if DEBUG

NS_ASSUME_NONNULL_BEGIN

@class PPRootViewController;

/// Debug-only, launch-argument-driven UI snapshot tour. Enabled with
/// `-PPDebugSnapshotDir <path>`; writes PNGs of every screen at default and
/// minimum window sizes plus synthetic-camera gameplay, then quits (unless
/// `-PPDebugSnapshotQuit NO`). Uses in-process view caching, so it needs no
/// screen-recording permission and is never compiled into Release.
@interface PPDebugSnapshotter : NSObject

- (instancetype)initWithRoot:(PPRootViewController *)root
            windowController:(NSWindowController *)windowController
                  directory:(NSString *)directory;

- (void)run;
- (void)cancel;

@end

NS_ASSUME_NONNULL_END

#endif
