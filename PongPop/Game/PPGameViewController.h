#import <Cocoa/Cocoa.h>
#import "PPAppStore.h"
#import "PPAudioEngine.h"
#import "PPGameTypes.h"

NS_ASSUME_NONNULL_BEGIN

/// Owns one match: fixed-step session loop (driven by PPGameView's display
/// link), input manager, HUD, pause/game-over overlays, audio routing and
/// record persistence. The sidebar is hidden while this controller is shown.
@interface PPGameViewController : NSViewController

@property (nonatomic, strong, readonly) PPAppStore *store;
@property (nonatomic, strong, readonly) PPAudioEngine *audio;
@property (nonatomic, assign, readonly) PPGameMode mode;
@property (nonatomic, assign, readonly) PPDifficulty difficulty;
@property (nonatomic, assign, readonly) PPOpponent opponent;

/// Navigation callbacks wired by the root controller.
@property (nonatomic, copy, nullable) void (^onExitToMenu)(void);
@property (nonatomic, copy, nullable) void (^onChangeMode)(void);
@property (nonatomic, copy, nullable) void (^onOpenSettings)(void);

- (instancetype)initWithStore:(PPAppStore *)store
                        audio:(PPAudioEngine *)audio
                         mode:(PPGameMode)mode
                   difficulty:(PPDifficulty)difficulty
                     opponent:(PPOpponent)opponent;

/// Menu / shortcut commands.
- (void)togglePause;
- (void)toggleMute;
/// Restarts only when paused or game over; ignored mid-rally.
- (void)restartMatch;

/// Stops timers, camera capture and audio routing. Must be called before the
/// controller is removed; safe to call more than once.
- (void)shutdown;

@end

NS_ASSUME_NONNULL_END
