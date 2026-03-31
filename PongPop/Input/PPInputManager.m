#import "PPInputManager.h"
#import "PPInputMath.h"
#import "PPTuning.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static BOOL PPIsMovementKeyCode(unsigned short code) {
    switch (code) {
        case PPKeyA:
        case PPKeyS:
        case PPKeyD:
        case PPKeyW:
        case PPKeyLeft:
        case PPKeyRight:
        case PPKeyDown:
        case PPKeyUp:
            return YES;
        default:
            return NO;
    }
}

@interface PPInputManager () <PPCameraHandTrackerDelegate>
@end

@implementation PPInputManager {
    __weak PPAppStore *_store;
    PPGameConfig _config;
    BOOL _twoPlayer;
    BOOL _hasConfig;

    PPControlSource _activeSource;
    PPControlSource _effectiveSource;
    PPControlSource _lastNonCameraSource;

    BOOL _held[128];

    // Pointer (mouse) input.
    BOOL _pointerValid;
    double _pointerTarget01;

    // Camera input.
    PPCameraHandTracker *_cameraTracker;
    PPCameraTrackerStatus _cameraStatus;
    NSString *_cameraStatusMessage;
    BOOL _cameraFallbackActive;
    BOOL _fallbackNotified;
    BOOL _cameraEverRan;
    PPCalibration _calibration;
    NSString *_calibrationDeviceID;
    PPOneEuroFilter _cameraFilter;
    double _cameraTarget01;
    BOOL _hasCameraTarget;
    BOOL _latestSampleTracked;
    BOOL _previousSampleTracked;
    double _lastSampleTime;
    PPHandLossState _handLoss;
    PPHandLossStatus _handLossStatus;
    BOOL _handTrackedNow;
}

- (instancetype)initWithStore:(PPAppStore *)store
                     delegate:(nullable id<PPInputManagerDelegate>)delegate {
    self = [super init];
    if (self) {
        _store = store;
        _delegate = delegate;
        NSInteger src = store.controlSource;
        if (src < 0 || src > 2) src = 0;
        _activeSource = (PPControlSource)src;
        _effectiveSource = _activeSource;
        _lastNonCameraSource = (_activeSource == PPControlSourceCamera) ? PPControlSourceKeyboard : _activeSource;
        _pointerTarget01 = 0.5;
        _cameraTarget01 = 0.5;
        _calibration = PPCalibrationDefault();
        PPOneEuroFilterInit(&_cameraFilter, 1.5, 0.45, 1.0);
        PPHandLossReset(&_handLoss);
        _handLossStatus = PPHandLossStatusActive;
    }
    return self;
}

#pragma mark - Read-only state

- (PPControlSource)activeSource { return _activeSource; }
- (PPControlSource)effectiveSource { return _effectiveSource; }
- (BOOL)isLocal2P { return _twoPlayer; }
- (BOOL)usesHorizontalAxis { return _config.mode == PPGameModeBreakout; }
- (BOOL)cameraActive {
    return _hasConfig && !_twoPlayer && _activeSource == PPControlSourceCamera && !_cameraFallbackActive;
}
- (BOOL)cameraFallbackActive { return _cameraFallbackActive; }
- (PPCameraTrackerStatus)cameraStatus { return _cameraStatus; }
- (NSString *)cameraStatusMessage { return _cameraStatusMessage; }
- (PPHandLossStatus)handLossStatus { return _handLossStatus; }
- (BOOL)handTracked { return _handTrackedNow; }
- (PPCameraHandTracker *)cameraTracker { return _cameraTracker; }
- (double)cameraTarget01 { return _cameraTarget01; }
- (BOOL)hasPointer { return _pointerValid; }

- (PPCameraPillStyle)pillStyle {
    if (!_hasConfig || _twoPlayer || _activeSource != PPControlSourceCamera) return PPCameraPillHidden;
    if (_cameraFallbackActive) return PPCameraPillFallback;
    switch (_cameraStatus) {
        case PPCameraTrackerStatusPermissionDenied:
        case PPCameraTrackerStatusPermissionRestricted:
        case PPCameraTrackerStatusNoCamera:
            return PPCameraPillFallback;
        case PPCameraTrackerStatusDeviceDisconnected:
        case PPCameraTrackerStatusFailed:
            return PPCameraPillWarning;
        default:
            break;
    }
    if (_cameraEverRan) {
        if (_handLossStatus == PPHandLossStatusLost) return PPCameraPillWarning;
        if (_handLossStatus == PPHandLossStatusWarning) return PPCameraPillWarning;
    }
    return PPCameraPillActive;
}

- (NSString *)pillText {
    if ([self pillStyle] == PPCameraPillHidden) return nil;
    if (_cameraFallbackActive) {
        return (_effectiveSource == PPControlSourceMouse) ? @"Mouse fallback" : @"Keyboard fallback";
    }
    switch (_cameraStatus) {
        case PPCameraTrackerStatusPermissionDenied:
        case PPCameraTrackerStatusPermissionRestricted:
            return @"Camera off";
        case PPCameraTrackerStatusNoCamera:
            return @"No camera";
        case PPCameraTrackerStatusDeviceDisconnected:
            return @"Camera disconnected";
        case PPCameraTrackerStatusFailed:
            return @"Camera error";
        case PPCameraTrackerStatusRequestingPermission:
            return @"Camera permission…";
        case PPCameraTrackerStatusStarting:
        case PPCameraTrackerStatusIdle:
            return @"Camera starting…";
        case PPCameraTrackerStatusRunning:
        default:
            break;
    }
    if (_cameraEverRan) {
        if (_handLossStatus == PPHandLossStatusLost) return @"Hand lost";
        if (_handLossStatus == PPHandLossStatusWarning) return @"Show your hand";
    }
    return @"Camera · Tracking";
}

#pragma mark - Game lifecycle

- (void)beginGameWithConfig:(PPGameConfig)config {
    [self stopCameraTracker];
    _config = config;
    _hasConfig = YES;
    _twoPlayer = (config.mode == PPGameModeClassic && config.opponent == PPOpponentLocal2P);
    [self clearHeldKeys];
    [self resetMousePointer];

    _cameraFallbackActive = NO;
    _fallbackNotified = NO;
    _cameraEverRan = NO;
    _cameraStatus = PPCameraTrackerStatusIdle;
    _cameraStatusMessage = nil;
    _hasCameraTarget = NO;
    _cameraTarget01 = 0.5;
    _latestSampleTracked = NO;
    _previousSampleTracked = NO;
    _lastSampleTime = 0.0;
    _handTrackedNow = NO;
    PPHandLossReset(&_handLoss);
    _handLossStatus = PPHandLossStatusActive;
    PPOneEuroFilterInit(&_cameraFilter, 1.5, 0.45, 1.0);
    _calibration = PPCalibrationDefault();
    _calibrationDeviceID = nil;

    NSInteger src = _store ? _store.controlSource : PPControlSourceKeyboard;
    if (src < 0 || src > 2) src = 0;
    _activeSource = (PPControlSource)src;
    if (_activeSource != PPControlSourceCamera) _lastNonCameraSource = _activeSource;

    if (_twoPlayer) {
        _effectiveSource = PPControlSourceKeyboard;
        return;
    }
    if (_activeSource == PPControlSourceCamera) {
        NSString *deviceID = _store.cameraDeviceID;
        _calibrationDeviceID = deviceID;
        _calibration = _store ? [_store calibrationForDeviceID:deviceID] : PPCalibrationDefault();
        PPCameraHandTracker *tracker = [[PPCameraHandTracker alloc] initWithDeviceID:deviceID];
        tracker.delegate = self;
        _cameraTracker = tracker;
        _cameraStatus = PPCameraTrackerStatusIdle;
        // Set the effective source before starting so a synchronous camera
        // failure can fall back without being overwritten afterwards.
        _effectiveSource = PPControlSourceCamera;
        [tracker start];
        [self notifyStateChanged];
        return;
    }
    _effectiveSource = _activeSource;
}

- (void)endGame {
    [self stopCameraTracker];
    [self clearHeldKeys];
    [self resetMousePointer];
    _hasConfig = NO;
    _twoPlayer = NO;
    _cameraFallbackActive = NO;
    _cameraStatus = PPCameraTrackerStatusIdle;
    _cameraStatusMessage = nil;
    _handLossStatus = PPHandLossStatusActive;
    _handTrackedNow = NO;
    _hasCameraTarget = NO;
}

- (void)stopCameraTracker {
    PPCameraHandTracker *tracker = _cameraTracker;
    _cameraTracker = nil;
    if (tracker) {
        // Mirror the tracker's own stop-time preview notification before the
        // delegate is detached, so any displayed preview layer is cleared.
        id<PPInputManagerDelegate> delegate = self.delegate;
        if ([delegate respondsToSelector:@selector(inputManager:didUpdateCameraPreviewLayer:)]) {
            [delegate inputManager:self didUpdateCameraPreviewLayer:nil];
        }
        tracker.delegate = nil;
        [tracker stop];
    }
    _cameraEverRan = NO;
}

- (void)notifyStateChanged {
    id<PPInputManagerDelegate> delegate = self.delegate;
    [delegate inputManagerDidUpdateState:self];
}

#pragma mark - Keyboard

- (void)clearHeldKeys {
    memset(_held, 0, sizeof(_held));
}

- (BOOL)handleKeyDown:(NSEvent *)event {
    unsigned short code = event.keyCode;
    if (code >= 128) return NO;
    if (!PPIsMovementKeyCode(code)) return NO;
    // Re-assert on auto-repeat too: pausing clears held keys, and macOS only
    // sends repeats (not a fresh key-down) until the key is released.
    _held[code] = YES;
    return YES;
}

- (BOOL)handleKeyUp:(NSEvent *)event {
    unsigned short code = event.keyCode;
    if (code >= 128) return NO;
    _held[code] = NO;
    return PPIsMovementKeyCode(code);
}

- (double)soloKeyDirection {
    if (_config.mode == PPGameModeBreakout) {
        double right = (_held[PPKeyD] || _held[PPKeyRight]) ? 1.0 : 0.0;
        double left = (_held[PPKeyA] || _held[PPKeyLeft]) ? 1.0 : 0.0;
        return right - left;
    }
    double up = (_held[PPKeyW] || _held[PPKeyUp]) ? 1.0 : 0.0;
    double down = (_held[PPKeyS] || _held[PPKeyDown]) ? 1.0 : 0.0;
    return up - down;
}

- (double)p1KeyDirection {
    double up = _held[PPKeyW] ? 1.0 : 0.0;
    double down = _held[PPKeyS] ? 1.0 : 0.0;
    return up - down;
}

- (double)p2KeyDirection {
    double up = _held[PPKeyUp] ? 1.0 : 0.0;
    double down = _held[PPKeyDown] ? 1.0 : 0.0;
    return up - down;
}

#pragma mark - Pointer

- (void)resetMousePointer {
    _pointerValid = NO;
    _pointerTarget01 = 0.5;
}

- (void)updateMouseWithWorldX:(double)worldX worldY:(double)worldY {
    if (!_hasConfig) return;
    double t;
    if (_config.mode == PPGameModeBreakout) {
        t = (worldX - PP_FIELD_LEFT) / (PP_FIELD_RIGHT - PP_FIELD_LEFT);
    } else {
        t = (worldY - PP_FIELD_BOTTOM) / (PP_FIELD_TOP - PP_FIELD_BOTTOM);
    }
    if (!isfinite(t)) t = 0.5;
    _pointerTarget01 = PPClamp(t, 0.0, 1.0);
    _pointerValid = YES;
}

#pragma mark - Camera delegate

- (void)cameraTracker:(PPCameraHandTracker *)tracker
      didUpdateStatus:(PPCameraTrackerStatus)status
              message:(nullable NSString *)message {
    if (tracker != _cameraTracker) return;
    _cameraStatus = status;
    _cameraStatusMessage = [message copy];

    // Calibrations are keyed by the resolved device ID so the system-default
    // camera still finds its own calibration.
    NSString *resolvedID = tracker.deviceID;
    if (resolvedID.length > 0 && ![resolvedID isEqualToString:_calibrationDeviceID ?: @""]) {
        _calibrationDeviceID = resolvedID;
        _calibration = _store ? [_store calibrationForDeviceID:resolvedID] : PPCalibrationDefault();
    }
    if (status == PPCameraTrackerStatusRunning) {
        _cameraEverRan = YES;
    }

    BOOL failure = (status == PPCameraTrackerStatusNoCamera ||
                    status == PPCameraTrackerStatusPermissionDenied ||
                    status == PPCameraTrackerStatusPermissionRestricted ||
                    status == PPCameraTrackerStatusDeviceDisconnected ||
                    status == PPCameraTrackerStatusFailed);
    if (failure && !_twoPlayer && _activeSource == PPControlSourceCamera && !_cameraFallbackActive) {
        [self activateFallbackWithMessage:message ?: @"Camera unavailable."];
        return;
    }
    [self notifyStateChanged];
}

- (void)activateFallbackWithMessage:(NSString *)message {
    _cameraFallbackActive = YES;
    _effectiveSource = (_lastNonCameraSource == PPControlSourceCamera) ? PPControlSourceKeyboard : _lastNonCameraSource;
    PPHandLossReset(&_handLoss);
    _handLossStatus = PPHandLossStatusActive;
    _handTrackedNow = NO;
    [self notifyStateChanged];
    if (!_fallbackNotified) {
        _fallbackNotified = YES;
        id<PPInputManagerDelegate> delegate = self.delegate;
        if ([delegate respondsToSelector:@selector(inputManager:didFallbackWithMessage:)]) {
            [delegate inputManager:self didFallbackWithMessage:message];
        }
    }
}

- (void)cameraTracker:(PPCameraHandTracker *)tracker didProduceSample:(PPHandSample)sample {
    if (tracker != _cameraTracker) return;
    id<PPInputManagerDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputManager:didReceiveHandSample:)]) {
        [delegate inputManager:self didReceiveHandSample:sample];
    }
    if (_cameraFallbackActive) return;

    _latestSampleTracked = sample.tracked;
    _lastSampleTime = CACurrentMediaTime();

    if (!sample.tracked) {
        _previousSampleTracked = NO;
        return;
    }
    if (!_previousSampleTracked) {
        // Reacquired: jump to the new hand position instead of easing from stale data.
        PPOneEuroFilterReset(&_cameraFilter);
    }
    _previousSampleTracked = YES;

    BOOL horizontal = [self usesHorizontalAxis];
    double raw = horizontal ? sample.x : sample.y;
    double low = horizontal ? _calibration.lowX : _calibration.lowY;
    double high = horizontal ? _calibration.highX : _calibration.highY;
    double mapped = PPAxisMap(raw, low, high);
    double filtered = PPOneEuroFilterApply(&_cameraFilter, mapped, sample.timestamp);
    if (!isfinite(filtered)) filtered = mapped;
    _cameraTarget01 = PPClamp(filtered, 0.0, 1.0);
    _hasCameraTarget = YES;
}

- (void)cameraTracker:(PPCameraHandTracker *)tracker didUpdatePreviewLayer:(nullable AVCaptureVideoPreviewLayer *)previewLayer {
    if (tracker != _cameraTracker) return;
    id<PPInputManagerDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(inputManager:didUpdateCameraPreviewLayer:)]) {
        [delegate inputManager:self didUpdateCameraPreviewLayer:previewLayer];
    }
}

#pragma mark - Hand loss

- (void)updateHandLossWithDelta:(double)dt {
    if (![self cameraActive]) return;
    if (!_cameraEverRan) {
        // Wait for capture to actually start delivering frames before counting loss.
        _handTrackedNow = NO;
        return;
    }
    double now = CACurrentMediaTime();
    BOOL fresh = (_lastSampleTime > 0.0) && ((now - _lastSampleTime) <= 0.25);
    BOOL trackedNow = fresh && _latestSampleTracked;
    _handTrackedNow = trackedNow;

    PPHandLossStatus previous = _handLossStatus;
    _handLossStatus = PPHandLossStep(&_handLoss, trackedNow, dt);
    if (_handLossStatus == previous) return;

    [self notifyStateChanged];
    id<PPInputManagerDelegate> delegate = self.delegate;
    if (_handLossStatus == PPHandLossStatusLost) {
        [delegate inputManagerDidDetectHandLoss:self];
    } else if (_handLossStatus == PPHandLossStatusActive && previous != PPHandLossStatusActive) {
        [delegate inputManagerDidReacquireHand:self];
    }
}

#pragma mark - Per-tick input

- (PPInputState)currentInputState {
    PPInputState state = PPInputStateZero();
    if (!_hasConfig) return state;

    if (_twoPlayer) {
        state.axisDirection = [self p1KeyDirection];
        state.axisDirection2 = [self p2KeyDirection];
        return state;
    }

    PPControlSource effective = _cameraFallbackActive ? _effectiveSource : _activeSource;
    if (effective == PPControlSourceMouse) {
        state.targetDriven = YES;
        state.target01 = _pointerValid ? _pointerTarget01 : 0.5;
    } else if (effective == PPControlSourceCamera && !_cameraFallbackActive) {
        state.targetDriven = YES;
        state.target01 = _hasCameraTarget ? _cameraTarget01 : 0.5;
    } else {
        state.targetDriven = NO;
        state.axisDirection = [self soloKeyDirection];
    }
    return state;
}

@end
