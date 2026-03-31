#import <Cocoa/Cocoa.h>
#import "PPAppStore.h"

NS_ASSUME_NONNULL_BEGIN

/// Records screen: personal bests for Classic Pong, Brick Breaker and Blitz,
/// plus an empty state and a shortcut back to the Play screen.
@interface PPHighScoresViewController : NSViewController

@property (nonatomic, strong, readonly) PPAppStore *store;

/// Called by the "Play" button; the root controller shows the Play screen.
@property (nonatomic, copy, nullable) void (^onPlay)(void);

- (instancetype)initWithStore:(PPAppStore *)store NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithNibName:(nullable NSNibName)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

/// Re-reads all records from the store.
- (void)reloadFromStore;
/// Moves keyboard focus to the Play button.
- (void)focusPrimaryButton;

@end

NS_ASSUME_NONNULL_END
