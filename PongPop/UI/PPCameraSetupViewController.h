#import <Cocoa/Cocoa.h>
#import "PPAppStore.h"

NS_ASSUME_NONNULL_BEGIN

/// Sheet with a mirrored live camera preview, whole-hand tracking marker, live X/Y
/// position meters, and a guided 5-second calibration flow. Capture runs only
/// while the sheet is visible.
@interface PPCameraSetupViewController : NSViewController

@property (nonatomic, strong, readonly) PPAppStore *store;

/// Called once when the sheet closes (Done, Esc, or dismissal). Restores audio.
@property (nonatomic, copy, nullable) void (^onClose)(void);

- (instancetype)initWithStore:(PPAppStore *)store NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithNibName:(nullable NSNibName)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

/// Closes the sheet programmatically (same path as the Done button).
- (void)closeSheet;

@end

NS_ASSUME_NONNULL_END
