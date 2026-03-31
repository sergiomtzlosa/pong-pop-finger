#import <Cocoa/Cocoa.h>
#import "PPAppStore.h"
#import "PPAudioEngine.h"
#import "PPRootViewController.h"

NS_ASSUME_NONNULL_BEGIN

/// Owns the store, audio engine, window and root shell; installs the
/// programmatic menu bar and routes menu commands to the root controller.
@interface PPAppDelegate : NSObject <NSApplicationDelegate, NSMenuItemValidation>

@property (nonatomic, strong, readonly) PPAppStore *store;
@property (nonatomic, strong, readonly) PPAudioEngine *audio;
@property (nonatomic, strong, readonly) PPRootViewController *rootViewController;

/// Main-menu commands routed to the root controller.
- (void)menuSettings:(nullable id)sender;
- (void)menuPlayPause:(nullable id)sender;
- (void)menuRestart:(nullable id)sender;
- (void)menuMute:(nullable id)sender;
- (void)menuHighScores:(nullable id)sender;
- (void)menuBackToMenu:(nullable id)sender;
- (void)menuHowToPlay:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
