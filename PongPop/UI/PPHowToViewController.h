#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Scrollable reference page with control cards, drawn axis diagrams, the
/// shortcuts table and camera tips.
@interface PPHowToViewController : NSViewController

@property (nonatomic, copy, nullable) void (^onOpenCameraSetup)(void);
@property (nonatomic, copy, nullable) void (^onBackToPlay)(void);

- (void)reload;
- (void)focusPrimaryButton;

@end

NS_ASSUME_NONNULL_END
