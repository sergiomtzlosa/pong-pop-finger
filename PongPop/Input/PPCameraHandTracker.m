#import "PPCameraHandTracker.h"
#import "PPInputMath.h"
#import <AppKit/AppKit.h>
#import <Vision/Vision.h>
#import <CoreMedia/CoreMedia.h>
#import <CoreVideo/CoreVideo.h>
#import <ImageIO/ImageIO.h>
#import <math.h>
#import <stdatomic.h>

#define PP_CAMERA_HAND_POINT_LIMIT 32
static char kPPSessionQueueKey;

static inline double PPUnitClamp(double v) {
    if (!isfinite(v)) return 0.5;
    return v < 0.0 ? 0.0 : (v > 1.0 ? 1.0 : v);
}

@interface PPCameraHandTracker () <AVCaptureVideoDataOutputSampleBufferDelegate>
@end

@implementation PPCameraHandTracker {
    NSString *_requestedDeviceID;
    NSString *_deviceID;
    NSString *_deviceName;
    PPCameraTrackerStatus _status;
    NSString *_statusMessage;
    AVCaptureVideoPreviewLayer *_previewLayer;

    // Real capture.
    AVCaptureSession *_session;
    AVCaptureVideoDataOutput *_output;
    AVCaptureDevice *_device;
    dispatch_queue_t _sessionQueue;
    dispatch_queue_t _outputQueue;
    dispatch_queue_t _videoQueue;
    VNDetectHumanHandPoseRequest *_handRequest;
    atomic_bool _processing;
    atomic_bool _capturing;
    atomic_long _runToken;
    atomic_long _activeToken;
    BOOL _wantsRunning;

    // Synthetic (Debug only).
    NSTimer *_syntheticTimer;
    double _syntheticStart;
}

+ (AVAuthorizationStatus)authorizationStatus {
    return [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo];
}

+ (NSArray<AVCaptureDevice *> *)discoverCameras {
    AVCaptureDeviceDiscoverySession *discovery =
        [AVCaptureDeviceDiscoverySession discoverySessionWithDeviceTypes:@[
            AVCaptureDeviceTypeBuiltInWideAngleCamera,
            AVCaptureDeviceTypeContinuityCamera,
            AVCaptureDeviceTypeExternal
        ]
                                                                mediaType:AVMediaTypeVideo
                                                                 position:AVCaptureDevicePositionUnspecified];
    NSArray<AVCaptureDevice *> *devices = discovery.devices;
    return devices ?: @[];
}

+ (BOOL)syntheticCameraEnabled {
#if DEBUG
    return [NSUserDefaults.standardUserDefaults boolForKey:@"PPSimulateCamera"];
#else
    return NO;
#endif
}

+ (void)openCameraPrivacySettings {
    NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Camera"];
    if (url) [[NSWorkspace sharedWorkspace] openURL:url];
}

- (instancetype)init {
    return [self initWithDeviceID:nil];
}

- (instancetype)initWithDeviceID:(nullable NSString *)deviceID {
    self = [super init];
    if (self) {
        _requestedDeviceID = [deviceID copy];
        _deviceID = [deviceID copy];
        _status = PPCameraTrackerStatusIdle;
        _sessionQueue = dispatch_queue_create("com.pongpop.camera.session", DISPATCH_QUEUE_SERIAL);
        dispatch_queue_set_specific(_sessionQueue, &kPPSessionQueueKey, &kPPSessionQueueKey, NULL);
        _outputQueue = dispatch_queue_create("com.pongpop.camera.output", DISPATCH_QUEUE_SERIAL);
        _videoQueue = dispatch_queue_create("com.pongpop.camera.vision", DISPATCH_QUEUE_SERIAL);
        atomic_init(&_processing, false);
        atomic_init(&_capturing, false);
        atomic_init(&_runToken, 0);
        atomic_init(&_activeToken, 0);
#if DEBUG
        _synthetic = [PPCameraHandTracker syntheticCameraEnabled];
#else
        _synthetic = NO;
#endif
        if (!_synthetic) {
            _session = [[AVCaptureSession alloc] init];
            _session.sessionPreset = AVCaptureSessionPreset640x480;
            _handRequest = [[VNDetectHumanHandPoseRequest alloc] init];
            _handRequest.maximumHandCount = 2;
        }
    }
    return self;
}

- (void)dealloc {
    [_syntheticTimer invalidate];
    _syntheticTimer = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self];

    AVCaptureSession *session = _session;
    AVCaptureVideoDataOutput *output = _output;
    _session = nil;
    _output = nil;
    if (!session) return;

    // Never capture self in the cleanup block: this is the last reference.
    void (^cleanup)(void) = ^{
        [output setSampleBufferDelegate:nil queue:nil];
        if (session.isRunning) [session stopRunning];
        [session beginConfiguration];
        for (AVCaptureInput *input in session.inputs) [session removeInput:input];
        for (AVCaptureOutput *out in session.outputs) [session removeOutput:out];
        [session commitConfiguration];
    };
    if (dispatch_get_specific(&kPPSessionQueueKey) != NULL) {
        cleanup();
    } else {
        dispatch_sync(_sessionQueue, cleanup);
    }
}

- (PPCameraTrackerStatus)status { return _status; }
- (NSString *)statusMessage { return _statusMessage; }
- (BOOL)isRunning { return _status == PPCameraTrackerStatusRunning; }
- (NSString *)deviceID { return _deviceID; }
- (NSString *)deviceName { return _deviceName; }
- (AVCaptureVideoPreviewLayer *)previewLayer { return _previewLayer; }

#pragma mark - Status helpers

- (void)setStatus:(PPCameraTrackerStatus)status message:(nullable NSString *)message {
    BOOL changed = (_status != status) || !((_statusMessage == message) || [_statusMessage isEqualToString:message]);
    _status = status;
    _statusMessage = [message copy];
    if (changed) {
        id<PPCameraHandTrackerDelegate> delegate = self.delegate;
        [delegate cameraTracker:self didUpdateStatus:status message:_statusMessage];
    }
}

- (void)deliverSample:(PPHandSample)sample {
    id<PPCameraHandTrackerDelegate> delegate = self.delegate;
    [delegate cameraTracker:self didProduceSample:sample];
}

#pragma mark - Public start/stop (main thread)

- (void)start {
    if (_synthetic) {
        [self startSynthetic];
        return;
    }
    _wantsRunning = YES;
    long token = atomic_fetch_add(&_runToken, 1) + 1;

    AVCaptureDevice *device = [self resolveDevice];
    if (!device) {
        _wantsRunning = NO;
        [self setStatus:PPCameraTrackerStatusNoCamera
                 message:@"No camera found. Connect a camera or use Keyboard / Mouse controls."];
        return;
    }
    _device = device;
    _deviceID = device.uniqueID;
    _deviceName = device.localizedName;

    AVAuthorizationStatus auth = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo];
    if (auth == AVAuthorizationStatusNotDetermined) {
        [self setStatus:PPCameraTrackerStatusRequestingPermission message:@"Waiting for camera permission…"];
        __weak PPCameraHandTracker *weakSelf = self;
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo
                                 completionHandler:^(BOOL granted) {
            dispatch_async(dispatch_get_main_queue(), ^{
                PPCameraHandTracker *strongSelf = weakSelf;
                if (!strongSelf) return;
                if (atomic_load(&strongSelf->_runToken) != token || !strongSelf->_wantsRunning) return;
                if (granted) {
                    [strongSelf beginCapture];
                } else {
                    strongSelf->_wantsRunning = NO;
                    [strongSelf setStatus:PPCameraTrackerStatusPermissionDenied
                                  message:@"Camera access is off. Enable it in System Settings → Privacy & Security → Camera."];
                }
            });
        }];
        return;
    }
    if (auth == AVAuthorizationStatusDenied) {
        _wantsRunning = NO;
        [self setStatus:PPCameraTrackerStatusPermissionDenied
                 message:@"Camera access is off. Enable it in System Settings → Privacy & Security → Camera."];
        return;
    }
    if (auth == AVAuthorizationStatusRestricted) {
        _wantsRunning = NO;
        [self setStatus:PPCameraTrackerStatusPermissionRestricted
                 message:@"Camera access is restricted on this Mac."];
        return;
    }
    [self beginCapture];
}

- (void)stop {
    _wantsRunning = NO;
    atomic_fetch_add(&_runToken, 1);
    if (_synthetic) {
        [self stopSynthetic];
        return;
    }
    [self removeCaptureObservers];
    atomic_store(&_capturing, false);
    atomic_store(&_activeToken, 0);
    AVCaptureVideoPreviewLayer *layer = _previewLayer;
    _previewLayer = nil;
    if (layer) {
        layer.session = nil;
        id<PPCameraHandTrackerDelegate> delegate = self.delegate;
        if ([delegate respondsToSelector:@selector(cameraTracker:didUpdatePreviewLayer:)]) {
            [delegate cameraTracker:self didUpdatePreviewLayer:nil];
        }
    }

    // Cleanup is always queued so it cannot race an in-flight configure block.
    // The run token invalidates any configure/sample/failure path still in flight.
    dispatch_async(_sessionQueue, ^{
        AVCaptureSession *session = self->_session;
        AVCaptureVideoDataOutput *output = self->_output;
        self->_output = nil;
        [output setSampleBufferDelegate:nil queue:nil];
        if (session.isRunning) [session stopRunning];
        [session beginConfiguration];
        for (AVCaptureInput *input in session.inputs) [session removeInput:input];
        for (AVCaptureOutput *out in session.outputs) [session removeOutput:out];
        [session commitConfiguration];
    });
    _device = nil;
    [self setStatus:PPCameraTrackerStatusIdle message:nil];
}

- (AVCaptureDevice *)resolveDevice {
    NSArray<AVCaptureDevice *> *devices = [PPCameraHandTracker discoverCameras];
    if (_requestedDeviceID.length > 0) {
        for (AVCaptureDevice *d in devices) {
            if ([d.uniqueID isEqualToString:_requestedDeviceID]) return d;
        }
    }
    AVCaptureDevice *systemDefault = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
    if (systemDefault) return systemDefault;
    return devices.firstObject;
}

#pragma mark - Real capture

- (void)beginCapture {
    if (!_wantsRunning || !_device) return;
    [self setStatus:PPCameraTrackerStatusStarting message:@"Starting camera…"];

    AVCaptureDevice *device = _device;
    long token = atomic_load(&_runToken);
    [self removeCaptureObservers];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(deviceWasDisconnected:)
                                                 name:AVCaptureDeviceWasDisconnectedNotification
                                               object:device];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(sessionRuntimeError:)
                                                 name:AVCaptureSessionRuntimeErrorNotification
                                               object:_session];

    dispatch_async(_sessionQueue, ^{
        AVCaptureSession *session = self->_session;
        if (atomic_load(&self->_runToken) != token) return;
        [session beginConfiguration];
        for (AVCaptureInput *input in session.inputs) [session removeInput:input];
        for (AVCaptureOutput *out in session.outputs) [session removeOutput:out];

        if (atomic_load(&self->_runToken) != token) {
            [session commitConfiguration];
            return;
        }

        NSError *error = nil;
        AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:device error:&error];
        if (!input || ![session canAddInput:input]) {
            NSString *message = !input
                ? [NSString stringWithFormat:@"Could not open the camera (%@).", error.localizedDescription ?: @"unknown error"]
                : @"The selected camera cannot be used for capture.";
            [session commitConfiguration];
            dispatch_async(dispatch_get_main_queue(), ^{
                [self failWithToken:token message:message];
            });
            return;
        }
        [session addInput:input];

        AVCaptureVideoDataOutput *output = [[AVCaptureVideoDataOutput alloc] init];
        output.alwaysDiscardsLateVideoFrames = YES;
        output.videoSettings = @{ (NSString *)kCVPixelBufferPixelFormatTypeKey : @(kCVPixelFormatType_32BGRA) };
        [output setSampleBufferDelegate:self queue:self->_outputQueue];
        if (![session canAddOutput:output]) {
            // Drop the input we just added so a failed configure leaves no partial state.
            [session removeInput:input];
            [session commitConfiguration];
            dispatch_async(dispatch_get_main_queue(), ^{
                [self failWithToken:token message:@"The selected camera does not provide video frames."];
            });
            return;
        }
        [session addOutput:output];
        [session commitConfiguration];

        if (atomic_load(&self->_runToken) != token) return;
        self->_output = output;
        atomic_store(&self->_processing, false);
        atomic_store(&self->_activeToken, token);
        atomic_store(&self->_capturing, true);
        [session startRunning];
        if (atomic_load(&self->_runToken) != token) {
            atomic_store(&self->_capturing, false);
            atomic_store(&self->_activeToken, 0);
            [session stopRunning];
            return;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (atomic_load(&self->_runToken) != token || !self->_wantsRunning) return;
            AVCaptureVideoPreviewLayer *layer = [[AVCaptureVideoPreviewLayer alloc] initWithSession:session];
            layer.videoGravity = AVLayerVideoGravityResizeAspect;
            AVCaptureConnection *connection = layer.connection;
            if (connection.isVideoMirroringSupported) {
                connection.automaticallyAdjustsVideoMirroring = NO;
                connection.videoMirrored = YES;
            }
            self->_previewLayer = layer;
            [self setStatus:PPCameraTrackerStatusRunning message:@"Tracking"];
            id<PPCameraHandTrackerDelegate> delegate = self.delegate;
            if ([delegate respondsToSelector:@selector(cameraTracker:didUpdatePreviewLayer:)]) {
                [delegate cameraTracker:self didUpdatePreviewLayer:layer];
            }
        });
    });
}

- (void)failWithToken:(long)token message:(NSString *)message {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self failWithToken:token message:message];
        });
        return;
    }
    if (!_wantsRunning || atomic_load(&_runToken) != token) return;
    _wantsRunning = NO;
    atomic_fetch_add(&_runToken, 1);
    atomic_store(&_capturing, false);
    atomic_store(&_activeToken, 0);
    [self removeCaptureObservers];
    [self setStatus:PPCameraTrackerStatusFailed message:message];
}

- (void)removeCaptureObservers {
    [[NSNotificationCenter defaultCenter] removeObserver:self
                                                    name:AVCaptureDeviceWasDisconnectedNotification
                                                  object:nil];
    [[NSNotificationCenter defaultCenter] removeObserver:self
                                                    name:AVCaptureSessionRuntimeErrorNotification
                                                  object:nil];
}

- (void)deviceWasDisconnected:(NSNotification *)note {
    void (^handle)(void) = ^{
        if (!self->_wantsRunning) return;
        [self stop];
        [self setStatus:PPCameraTrackerStatusDeviceDisconnected
                 message:@"The camera was disconnected. Choose another camera or use keyboard controls."];
    };
    if (NSThread.isMainThread) handle();
    else dispatch_async(dispatch_get_main_queue(), handle);
}

- (void)sessionRuntimeError:(NSNotification *)note {
    void (^handle)(void) = ^{
        if (!self->_wantsRunning) return;
        [self stop];
        [self setStatus:PPCameraTrackerStatusFailed
                 message:@"Camera capture stopped unexpectedly. Try again or use keyboard controls."];
    };
    if (NSThread.isMainThread) handle();
    else dispatch_async(dispatch_get_main_queue(), handle);
}

#pragma mark - Frame capture & Vision

- (void)captureOutput:(AVCaptureOutput *)output
didOutputSampleBuffer:(CMSampleBufferRef)sampleBuffer
       fromConnection:(AVCaptureConnection *)connection {
    (void)output;
    (void)connection;
    if (!atomic_load(&_capturing)) return;
    // Drop frames (never queue them) when Vision is still busy with a prior frame.
    if (atomic_exchange(&_processing, true)) return;

    long token = atomic_load(&_activeToken);
    if (token == 0 || token != atomic_load(&_runToken)) {
        atomic_store(&_processing, false);
        return;
    }

    CVPixelBufferRef pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer);
    if (!pixelBuffer) {
        atomic_store(&_processing, false);
        return;
    }
    CVPixelBufferRetain(pixelBuffer);

    dispatch_async(_videoQueue, ^{
        if (atomic_load(&self->_runToken) != token || !atomic_load(&self->_capturing)) {
            CVPixelBufferRelease(pixelBuffer);
            atomic_store(&self->_processing, false);
            return;
        }
        VNDetectHumanHandPoseRequest *request = self->_handRequest;
        VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCVPixelBuffer:pixelBuffer
                                                                                  orientation:kCGImagePropertyOrientationUp
                                                                                      options:@{}];
        NSError *error = nil;
        BOOL ran = [handler performRequests:@[request] error:&error];
        double bestConfidence = 0.0;
        double rawX = 0.5, rawY = 0.5;
        BOOL found = NO;
        if (ran) {
            PPHandPoint points[PP_CAMERA_HAND_POINT_LIMIT];
            for (VNHumanHandPoseObservation *observation in request.results) {
                NSError *jointError = nil;
                NSDictionary<VNHumanHandPoseObservationJointName, VNRecognizedPoint *> *joints =
                    [observation recognizedPointsForJointsGroupName:VNHumanHandPoseObservationJointsGroupNameAll
                                                              error:&jointError];
                if (!joints) continue;
                size_t pointCount = 0;
                for (NSString *name in joints) {
                    if (pointCount >= PP_CAMERA_HAND_POINT_LIMIT) break;
                    VNRecognizedPoint *point = joints[name];
                    if (!point) continue;
                    points[pointCount].x = point.location.x;
                    points[pointCount].y = point.location.y;
                    points[pointCount].confidence = point.confidence;
                    pointCount++;
                }
                // Whole-hand anchor: a confidence-weighted centroid across all
                // confidently detected joints of the hand.
                PPHandAnchor anchor = PPHandAnchorFromPoints(points, pointCount, PP_HAND_MIN_CONFIDENCE);
                if (anchor.valid && (!found || anchor.confidence > bestConfidence)) {
                    bestConfidence = anchor.confidence;
                    rawX = anchor.x;
                    rawY = anchor.y;
                    found = YES;
                }
            }
        }
        CVPixelBufferRelease(pixelBuffer);
        atomic_store(&self->_processing, false);

        if (!atomic_load(&self->_capturing) ||
            atomic_load(&self->_runToken) != token ||
            atomic_load(&self->_activeToken) != token) return;

        PPHandSample sample;
        memset(&sample, 0, sizeof(sample));
        sample.x = found ? PPUnitClamp(1.0 - rawX) : 0.5;
        sample.y = found ? PPUnitClamp(rawY) : 0.5;
        sample.confidence = found ? bestConfidence : 0.0;
        sample.timestamp = CACurrentMediaTime();
        sample.tracked = found;

        dispatch_async(dispatch_get_main_queue(), ^{
            if (!self->_wantsRunning || atomic_load(&self->_runToken) != token ||
                atomic_load(&self->_activeToken) != token) return;
            [self deliverSample:sample];
        });
    });
}

#pragma mark - Synthetic camera (Debug only)

#if DEBUG
- (void)startSynthetic {
    if (_syntheticTimer) return;
    _wantsRunning = YES;
    if (_deviceID.length == 0) _deviceID = @"synthetic-camera";
    _deviceName = @"Synthetic Camera (Debug)";
    _syntheticStart = CACurrentMediaTime();
    [self setStatus:PPCameraTrackerStatusRunning message:@"Synthetic camera · Debug"];
    id<PPCameraHandTrackerDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(cameraTracker:didUpdatePreviewLayer:)]) {
        [delegate cameraTracker:self didUpdatePreviewLayer:nil];
    }
    __weak PPCameraHandTracker *weakSelf = self;
    _syntheticTimer = [NSTimer timerWithTimeInterval:(1.0 / 30.0)
                                             repeats:YES
                                               block:^(NSTimer *timer) {
        PPCameraHandTracker *strongSelf = weakSelf;
        if (!strongSelf) { [timer invalidate]; return; }
        [strongSelf emitSyntheticSample];
    }];
    [NSRunLoop.mainRunLoop addTimer:_syntheticTimer forMode:NSRunLoopCommonModes];
    [self emitSyntheticSample];
}
#else
- (void)startSynthetic {
    [self setStatus:PPCameraTrackerStatusNoCamera message:@"Camera is unavailable."];
}
#endif

- (void)stopSynthetic {
    [_syntheticTimer invalidate];
    _syntheticTimer = nil;
    [self setStatus:PPCameraTrackerStatusIdle message:nil];
}

- (void)emitSyntheticSample {
#if DEBUG
    if (!_wantsRunning) return;
    double now = CACurrentMediaTime();
    double t = now - _syntheticStart;
    BOOL dropEnabled = [NSUserDefaults.standardUserDefaults boolForKey:@"PPSimulateCameraDrop"];
    BOOL dropping = NO;
    if (dropEnabled) {
        double phase = fmod(t, 14.0);
        dropping = (phase >= 9.0 && phase < 14.0);
    }
    PPHandSample sample;
    memset(&sample, 0, sizeof(sample));
    sample.timestamp = now;
    if (dropping) {
        sample.x = 0.5;
        sample.y = 0.5;
        sample.confidence = 0.0;
        sample.tracked = NO;
    } else {
        double x = 0.5 + 0.34 * sin(t * 1.10) + 0.045 * sin(t * 3.70 + 1.0);
        double y = 0.5 + 0.32 * sin(t * 0.83 + 0.6) + 0.040 * sin(t * 2.90);
        sample.x = PPUnitClamp(x);
        sample.y = PPUnitClamp(y);
        sample.confidence = 0.94 + 0.04 * sin(t * 5.0);
        sample.tracked = YES;
    }
    [self deliverSample:sample];
#endif
}

@end
