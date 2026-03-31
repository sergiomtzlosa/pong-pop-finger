#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Creates the single main window: 1280×820 default, 1024×680 minimum,
/// transparent full-size title bar, dark appearance, saved frame, full-screen.
@interface PPMainWindowController : NSWindowController

- (instancetype)init;

/// Installs the root controller while keeping the current (possibly restored)
/// window frame instead of resizing to the controller's design size.
- (void)attachRootViewController:(NSViewController *)controller;

@end

NS_ASSUME_NONNULL_END
