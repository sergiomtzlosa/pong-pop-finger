#import <Cocoa/Cocoa.h>
#import "PPAppStore.h"
#import "PPAudioEngine.h"
#import "PPGameTypes.h"

NS_ASSUME_NONNULL_BEGIN

@class PPGameViewController;

/// Root shell: neon backdrop with drifting glow orbs, the 220 pt sidebar
/// (brand, Play / How to Play / Settings, mute toggle, version) and the active
/// screen. During a match the game controller fills the whole root and the
/// sidebar + menu content are hidden.
@interface PPRootViewController : NSViewController

@property (nonatomic, strong, readonly) PPAppStore *store;
@property (nonatomic, strong, readonly) PPAudioEngine *audio;
@property (nonatomic, assign, readonly) BOOL isInGame;

- (instancetype)initWithStore:(PPAppStore *)store
                        audio:(PPAudioEngine *)audio NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithNibName:(nullable NSNibName)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

#pragma mark Navigation

- (void)showHome;
- (void)showHighScores;
- (void)showHowToPlay;
- (void)showSettings;

#pragma mark Commands (menu bar, shortcuts)

- (void)toggleMute;
/// In game: pause/resume. On Home: launches the selected mode. Elsewhere: back to Home.
- (void)handlePauseOrPlay;
/// In game: restarts when paused or game over.
- (void)handleRestart;
/// In game: ends the match and returns to Home. On other screens: returns to Home.
- (void)handleBackToMenu;

/// Presents the Camera Setup sheet (pauses music until it closes).
- (void)presentCameraSetup;

/// Moves keyboard focus to the primary control of the current screen.
- (void)focusCurrentScreen;

/// Stops any active match, camera capture and sheet without changing the UI.
/// Called when the app is terminating.
- (void)prepareForTermination;

#if DEBUG
/// Debug snapshot automation hooks (never compiled into Release).
- (void)debugStartGameWithMode:(PPGameMode)mode
                    difficulty:(PPDifficulty)difficulty
                      opponent:(PPOpponent)opponent;
- (nullable PPGameViewController *)debugGameViewController;
- (void)debugSelectHomeMode:(PPGameMode)mode;
- (BOOL)debugIsCameraSheetPresented;
#endif

@end

NS_ASSUME_NONNULL_END
