#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@class PPAppDelegate;

/// Builds the programmatic main menu (no nibs). The delegate is the target for
/// app-specific items and supplies validation / dynamic titles.
@interface PPMainMenu : NSObject

+ (void)installWithDelegate:(PPAppDelegate *)delegate;

@end

NS_ASSUME_NONNULL_END
