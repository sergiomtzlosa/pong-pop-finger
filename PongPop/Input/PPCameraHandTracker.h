#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, PPCameraTrackerStatus) {
    PPCameraTrackerStatusIdle = 0,
    PPCameraTrackerStatusStarting,
    PPCameraTrackerStatusRequestingPermission,
    PPCameraTrackerStatusRunning,
    PPCameraTrackerStatusNoCamera,
    PPCameraTrackerStatusPermissionDenied,
    PPCameraTrackerStatusPermissionRestricted,
    PPCameraTrackerStatusDeviceDisconnected,
    PPCameraTrackerStatusFailed,
};

/// A single whole-hand observation. Coordinates are normalized in [0, 1] with
/// origin at the bottom-left. `x` is already mirrored (1 - rawX) so the value
/// matches the mirrored preview and "move hand right -> paddle right".
typedef struct {
    double x;
    double y;
    double confidence;
    double timestamp; // CACurrentMediaTime() seconds
    BOOL tracked;
} PPHandSample;

@class PPCameraHandTracker;

@protocol PPCameraHandTrackerDelegate <NSObject>
/// Always delivered on the main thread.
- (void)cameraTracker:(PPCameraHandTracker *)tracker
      didUpdateStatus:(PPCameraTrackerStatus)status
              message:(nullable NSString *)message;
/// Always delivered on the main thread (at most ~30 Hz).
- (void)cameraTracker:(PPCameraHandTracker *)tracker didProduceSample:(PPHandSample)sample;
@optional
/// Main thread. The mirrored preview layer for the active capture session, or
/// nil when capture stops or the tracker is synthetic.
- (void)cameraTracker:(PPCameraHandTracker *)tracker
    didUpdatePreviewLayer:(nullable AVCaptureVideoPreviewLayer *)previewLayer;
@end

/// Captures the default (or selected) camera, runs Vision's hand-pose request
/// on a serial queue and reports a confidence-weighted anchor across confident
/// landmarks of the highest-confidence hand (the center of the whole hand).
/// Authorization is only requested when `start` is called from an explicit
/// user action. In DEBUG builds, the launch argument `-PPSimulateCamera YES`
/// swaps in a deterministic synthetic hand-pose generator so the whole camera
/// pipeline can be exercised without TCC permission.
@interface PPCameraHandTracker : NSObject

@property (nonatomic, weak, nullable) id<PPCameraHandTrackerDelegate> delegate;
@property (nonatomic, readonly) PPCameraTrackerStatus status;
@property (nonatomic, readonly, copy, nullable) NSString *statusMessage;
@property (nonatomic, readonly) BOOL isRunning;
@property (nonatomic, readonly, getter=isSynthetic) BOOL synthetic;
@property (nonatomic, readonly, copy, nullable) NSString *deviceID;
@property (nonatomic, readonly, copy, nullable) NSString *deviceName;
/// Mirrored preview layer for the current session (main thread), if any.
@property (nonatomic, strong, readonly, nullable) AVCaptureVideoPreviewLayer *previewLayer;

+ (AVAuthorizationStatus)authorizationStatus;
+ (NSArray<AVCaptureDevice *> *)discoverCameras;
+ (BOOL)syntheticCameraEnabled;
+ (void)openCameraPrivacySettings;

- (instancetype)initWithDeviceID:(nullable NSString *)deviceID NS_DESIGNATED_INITIALIZER;
- (instancetype)init;

/// Explicit user action. Requests permission when undetermined, then starts
/// capture. Status and samples are reported through the delegate on main.
- (void)start;
- (void)stop;

@end

NS_ASSUME_NONNULL_END
