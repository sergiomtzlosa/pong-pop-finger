#import <Cocoa/Cocoa.h>
#import "PPAppStore.h"
#import "PPGameTypes.h"

NS_ASSUME_NONNULL_BEGIN

/// Play screen: mode cards + launch panel for the selected mode.
@interface PPHomeViewController : NSViewController

@property (nonatomic, strong, readonly) PPAppStore *store;
@property (nonatomic, assign, readonly) PPGameMode selectedMode;

/// Called when the hero Play button (or Return) launches a match.
@property (nonatomic, copy, nullable) void (^onPlay)(PPGameMode mode, PPDifficulty difficulty, PPOpponent opponent);
/// Called when the user asks to open Camera Setup from the launch panel.
@property (nonatomic, copy, nullable) void (^onOpenCameraSetup)(void);

- (instancetype)initWithStore:(PPAppStore *)store NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithNibName:(nullable NSNibName)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

/// Re-reads settings, records and card selection from the store.
- (void)reloadFromStore;
/// Launches the selected mode with the current options.
- (void)launchSelectedMode;
/// Moves keyboard focus to the hero Play button.
- (void)focusPlayButton;
/// Selects a mode card programmatically (updates the launch panel).
- (void)selectMode:(PPGameMode)mode;

@end

NS_ASSUME_NONNULL_END
