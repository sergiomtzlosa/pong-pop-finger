#import <Cocoa/Cocoa.h>
#import "PPAppStore.h"
#import "PPAudioEngine.h"

NS_ASSUME_NONNULL_BEGIN

/// Scrollable Settings page: Audio, Gameplay, Camera & Controls, About.
/// Every control writes straight to PPAppStore so changes apply live and persist.
@interface PPSettingsViewController : NSViewController

@property (nonatomic, strong, readonly) PPAppStore *store;
@property (nonatomic, strong, readonly) PPAudioEngine *audio;

@property (nonatomic, copy, nullable) void (^onOpenCameraSetup)(void);
@property (nonatomic, copy, nullable) void (^onShowHowToPlay)(void);

- (instancetype)initWithStore:(PPAppStore *)store
                        audio:(PPAudioEngine *)audio NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithNibName:(nullable NSNibName)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

/// Re-reads every control from the store (and refreshes audio/camera status).
- (void)reloadFromStore;
/// Moves keyboard focus to the first audio slider.
- (void)focusFirstControl;

@end

NS_ASSUME_NONNULL_END
