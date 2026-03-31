#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <AVFoundation/AVFoundation.h>
#import "PPAppStore.h"
#import "PPGameTypes.h"
#import "PPCameraHandTracker.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, PPControlSource) {
    PPControlSourceKeyboard = 0,
    PPControlSourceMouse = 1,
    PPControlSourceCamera = 2,
};

typedef NS_ENUM(NSInteger, PPCameraPillStyle) {
    PPCameraPillHidden = 0,
    PPCameraPillActive,   // cyan: tracking / starting
    PPCameraPillWarning,  // amber: hand lost / camera problem
    PPCameraPillFallback, // muted: running on keyboard or mouse fallback
};

/// Physical key codes used for gameplay (layout independent).
enum {
    PPKeyA = 0,
    PPKeyS = 1,
    PPKeyD = 2,
    PPKeyW = 13,
    PPKeyR = 15,
    PPKeyP = 35,
    PPKeyM = 46,
    PPKeySpace = 49,
    PPKeyEscape = 53,
    PPKeyLeft = 123,
    PPKeyRight = 124,
    PPKeyDown = 125,
    PPKeyUp = 126,
};

@class PPInputManager;

@protocol PPInputManagerDelegate <NSObject>
/// Camera pill / fallback / hand loss state changed.
- (void)inputManagerDidUpdateState:(PPInputManager *)manager;
/// Hand has been missing for ~2 s while using the camera: auto-pause now.
- (void)inputManagerDidDetectHandLoss:(PPInputManager *)manager;
/// A tracked hand returned after a warning / loss.
- (void)inputManagerDidReacquireHand:(PPInputManager *)manager;
@optional
- (void)inputManager:(PPInputManager *)manager
    didUpdateCameraPreviewLayer:(nullable AVCaptureVideoPreviewLayer *)previewLayer;
- (void)inputManager:(PPInputManager *)manager didReceiveHandSample:(PPHandSample)sample;
/// Camera could not deliver tracking; the manager has fallen back to the last
/// non-camera source (keyboard by default). Called once per fallback.
- (void)inputManager:(PPInputManager *)manager didFallbackWithMessage:(NSString *)message;
@end

/// Owns per-game input: held keys, pointer mapping, camera tracker lifecycle,
/// calibration mapping, One Euro smoothing and the hand-loss state machine.
/// Main-thread only. Only the selected source drives the solo paddle.
@interface PPInputManager : NSObject

@property (nonatomic, weak, nullable) id<PPInputManagerDelegate> delegate;
/// Source chosen for this game (from settings; forced to Keyboard for 2P).
@property (nonatomic, readonly) PPControlSource activeSource;
/// Source actually driving the paddle after any camera fallback.
@property (nonatomic, readonly) PPControlSource effectiveSource;
@property (nonatomic, readonly) BOOL cameraActive;        // camera chosen, not fallen back
@property (nonatomic, readonly) BOOL cameraFallbackActive;
@property (nonatomic, readonly) PPCameraTrackerStatus cameraStatus;
@property (nonatomic, readonly, copy, nullable) NSString *cameraStatusMessage;
@property (nonatomic, readonly) PPHandLossStatus handLossStatus;
@property (nonatomic, readonly) BOOL handTracked;
@property (nonatomic, readonly) PPCameraPillStyle pillStyle;
@property (nonatomic, readonly, copy, nullable) NSString *pillText;
@property (nonatomic, readonly) BOOL usesHorizontalAxis;
@property (nonatomic, readonly) BOOL isLocal2P;
/// Live tracker while a camera game is active (for optional in-game preview).
@property (nonatomic, strong, readonly, nullable) PPCameraHandTracker *cameraTracker;
/// Last camera-filtered paddle target in [0, 1] (0.5 before the first sample).
@property (nonatomic, readonly) double cameraTarget01;

- (instancetype)initWithStore:(PPAppStore *)store
                     delegate:(nullable id<PPInputManagerDelegate>)delegate NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

- (void)beginGameWithConfig:(PPGameConfig)config;
- (void)endGame;

- (void)clearHeldKeys;
/// Returns YES when the event is a gameplay movement key (consume it, no beep).
- (BOOL)handleKeyDown:(NSEvent *)event;
- (BOOL)handleKeyUp:(NSEvent *)event;

/// Pointer position in logical world coordinates (1280x720, origin bottom-left).
- (void)updateMouseWithWorldX:(double)worldX worldY:(double)worldY;
- (void)resetMousePointer;
- (BOOL)hasPointer;

/// Call once per display tick while a camera game is active. Steps the
/// hand-loss state machine (hold <= 0.25 s, warn, lost at 2 s) and triggers
/// delegate callbacks on transitions.
- (void)updateHandLossWithDelta:(double)dt;

/// Builds the per-tick input from the currently active source.
- (PPInputState)currentInputState;

@end

NS_ASSUME_NONNULL_END
