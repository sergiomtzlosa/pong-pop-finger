#import "PPAppTestSupport.h"
#import "PPCameraSetupViewController.h"
#import "PPCameraHandTracker.h"
#import "PPControls.h"
#import "PPTheme.h"
#import "PPInputMath.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

#pragma mark - Sheet test hooks

@interface PPCameraSetupViewController (PPCameraSetupTestHooks)
- (void)calibratePressed;
- (void)finishCalibration;
- (void)refreshLiveState;
- (void)stopTimer;
- (void)cameraTracker:(PPCameraHandTracker *)tracker
      didUpdateStatus:(PPCameraTrackerStatus)status
              message:(nullable NSString *)message;
- (void)cameraTracker:(PPCameraHandTracker *)tracker didProduceSample:(PPHandSample)sample;
- (void)cameraTracker:(PPCameraHandTracker *)tracker
    didUpdatePreviewLayer:(nullable AVCaptureVideoPreviewLayer *)previewLayer;
- (void)announce:(NSString *)text;
@end

#pragma mark - Recording controller

@interface PPRecordingCameraSetupViewController : PPCameraSetupViewController
@property (nonatomic, strong) NSMutableArray<NSString *> *announcements;
@end

@implementation PPRecordingCameraSetupViewController

- (void)announce:(NSString *)text {
    if (!self.announcements) self.announcements = [NSMutableArray array];
    if (text) [self.announcements addObject:[text copy]];
    [super announce:text];
}

@end

#pragma mark - Private view declarations (implemented in the app target)

@interface PPCameraOverlayView : NSView
@property (nonatomic, assign) BOOL tracked;
@property (nonatomic, assign) CGPoint anchor;
@property (nonatomic, assign) BOOL showTarget;
@property (nonatomic, assign) CGPoint target;
@end

@interface PPAxisMeterView : NSView
@property (nonatomic, copy) NSString *titleText;
@property (nonatomic, assign) BOOL active;
@property (nonatomic, assign) double raw;
@property (nonatomic, assign) double mapped;
@property (nonatomic, assign) double low;
@property (nonatomic, assign) double high;
@end

#pragma mark - Tests

@interface PPCameraSetupViewControllerTests : PPAppTestCase
@end

@implementation PPCameraSetupViewControllerTests

#pragma mark - Helpers

static PPHandSample PPMakeTrackedSample(double x, double y) {
    PPHandSample s;
    memset(&s, 0, sizeof(s));
    s.x = x;
    s.y = y;
    s.confidence = 0.95;
    s.timestamp = CACurrentMediaTime();
    s.tracked = YES;
    return s;
}

- (PPRecordingCameraSetupViewController *)makeSheet {
    PPRecordingCameraSetupViewController *sheet =
        [[PPRecordingCameraSetupViewController alloc] initWithStore:self.store];
    NSWindow *window = [self makeTestWindowWithController:sheet size:NSMakeSize(820.0, 560.0)];
    XCTAssertNotNil(window);
    [self addCleanupBlock:^{
        [sheet viewWillDisappear];
    }];
    // Guarded by _didAppear: ensures the sheet lifecycle ran even if AppKit
    // has not delivered appearance callbacks yet in the test host.
    [sheet viewDidAppear];
    // Freeze the 20 Hz UI timer so tests drive samples deterministically.
    [sheet stopTimer];

    PPCameraHandTracker *tracker = PP_APP_OBJ(sheet, PPCameraHandTracker *, _tracker);
    XCTAssertNotNil(tracker);
    XCTAssertTrue(tracker.isSynthetic);
    XCTAssertTrue(tracker.isRunning);
    XCTAssertEqualObjects(tracker.deviceID, @"synthetic-camera");
    return sheet;
}

- (PPCalibration)calibrationOfSheet:(PPCameraSetupViewController *)sheet {
    return *(PPCalibration *)PPAppIvarPtr(sheet, "_calibration");
}

- (void)assertCalibration:(PPCalibration)cal matchesLowX:(double)lowX highX:(double)highX
                     lowY:(double)lowY highY:(double)highY line:(unsigned int)line {
    XCTAssertTrue(cal.calibrated, @"line %u", line);
    XCTAssertEqualWithAccuracy(cal.lowX, lowX, 1e-9, @"line %u", line);
    XCTAssertEqualWithAccuracy(cal.highX, highX, 1e-9, @"line %u", line);
    XCTAssertEqualWithAccuracy(cal.lowY, lowY, 1e-9, @"line %u", line);
    XCTAssertEqualWithAccuracy(cal.highY, highY, 1e-9, @"line %u", line);
}

#pragma mark - Calibration

- (void)testFailedCalibrationKeepsPreviouslySavedCalibration {
    PPCalibration saved = { 0.20, 0.78, 0.24, 0.80, YES };
    [self.store setCalibration:saved forDeviceID:@"synthetic-camera"];

    PPRecordingCameraSetupViewController *sheet = [self makeSheet];
    NSTextField *label = PP_APP_OBJ(sheet, NSTextField *, _calibrationLabel);
    PPCameraOverlayView *overlay = PP_APP_OBJ(sheet, PPCameraOverlayView *, _overlay);

    PPCalibration loaded = [self calibrationOfSheet:sheet];
    [self assertCalibration:loaded matchesLowX:0.20 highX:0.78 lowY:0.24 highY:0.80 line:__LINE__];

    [sheet calibratePressed];
    XCTAssertTrue(PP_APP_SCALAR(sheet, BOOL, _calibrating));
    XCTAssertEqual(PP_APP_SCALAR(sheet, size_t, _calibCount), (size_t)0);
    XCTAssertTrue(overlay.showTarget);
    XCTAssertTrue(label.textColor == [PPTheme amber] || [label.textColor isEqual:[PPTheme amber]]);

    // Zero tracked calibration samples -> range rejection, never a reset.
    [sheet finishCalibration];
    XCTAssertFalse(PP_APP_SCALAR(sheet, BOOL, _calibrating));
    XCTAssertFalse(overlay.showTarget);

    PPCalibration kept = [self.store calibrationForDeviceID:@"synthetic-camera"];
    [self assertCalibration:kept matchesLowX:0.20 highX:0.78 lowY:0.24 highY:0.80 line:__LINE__];
    PPCalibration live = [self calibrationOfSheet:sheet];
    [self assertCalibration:live matchesLowX:0.20 highX:0.78 lowY:0.24 highY:0.80 line:__LINE__];

    XCTAssertEqualObjects(label.stringValue,
        @"Not enough range detected — your saved calibration (X 20–78% · Y 24–80%) was kept. Try again with brighter light and a full sweep.");
    XCTAssertTrue([label.textColor isEqual:[PPTheme amber]]);
    XCTAssertEqualObjects(sheet.announcements.lastObject,
                          @"Calibration could not detect enough range. Your previous calibration was kept.");
    XCTAssertEqual(sheet.announcements.count, (NSUInteger)1);
}

- (void)testFailedCalibrationWithoutSavedCalibrationKeepsDefault {
    PPRecordingCameraSetupViewController *sheet = [self makeSheet];
    PPCameraHandTracker *tracker = PP_APP_OBJ(sheet, PPCameraHandTracker *, _tracker);
    NSTextField *label = PP_APP_OBJ(sheet, NSTextField *, _calibrationLabel);
    PPCameraOverlayView *overlay = PP_APP_OBJ(sheet, PPCameraOverlayView *, _overlay);

    [sheet calibratePressed];
    // 7 valid finite pairs + 1 non-finite pair = 8 stored samples, but only 7
    // valid, so calibration still rejects and must keep the default range.
    for (int i = 0; i < 7; i++) {
        double t = (double)i / 6.0;
        [sheet cameraTracker:tracker didProduceSample:PPMakeTrackedSample(t, 1.0 - t)];
    }
    PPHandSample bad = PPMakeTrackedSample(NAN, 0.5);
    [sheet cameraTracker:tracker didProduceSample:bad];
    XCTAssertEqual(PP_APP_SCALAR(sheet, size_t, _calibCount), (size_t)8);
    XCTAssertTrue(overlay.showTarget);

    [sheet finishCalibration];
    XCTAssertFalse(PP_APP_SCALAR(sheet, BOOL, _calibrating));
    XCTAssertFalse(overlay.showTarget);

    PPCalibration stored = [self.store calibrationForDeviceID:@"synthetic-camera"];
    XCTAssertFalse(stored.calibrated);
    XCTAssertEqualWithAccuracy(stored.lowX, 0.15, 1e-12);
    XCTAssertEqualWithAccuracy(stored.highX, 0.85, 1e-12);
    XCTAssertEqualWithAccuracy(stored.lowY, 0.15, 1e-12);
    XCTAssertEqualWithAccuracy(stored.highY, 0.85, 1e-12);
    PPCalibration live = [self calibrationOfSheet:sheet];
    XCTAssertFalse(live.calibrated);
    XCTAssertEqualWithAccuracy(live.lowX, 0.15, 1e-12);
    XCTAssertEqualWithAccuracy(live.highX, 0.85, 1e-12);

    XCTAssertEqualObjects(label.stringValue,
        @"Not enough range detected — the default 15–85% range was kept. Try again with brighter light and a full sweep.");
    XCTAssertTrue([label.textColor isEqual:[PPTheme amber]]);
    XCTAssertEqualObjects(sheet.announcements.lastObject,
                          @"Calibration could not detect enough range. Default range kept.");
    XCTAssertEqual(sheet.announcements.count, (NSUInteger)1);
}

- (void)testSuccessfulCalibrationSavesForResolvedDevice {
    PPRecordingCameraSetupViewController *sheet = [self makeSheet];
    PPCameraHandTracker *tracker = PP_APP_OBJ(sheet, PPCameraHandTracker *, _tracker);
    NSTextField *label = PP_APP_OBJ(sheet, NSTextField *, _calibrationLabel);
    PPCameraOverlayView *overlay = PP_APP_OBJ(sheet, PPCameraOverlayView *, _overlay);

    [sheet calibratePressed];
    XCTAssertTrue(PP_APP_SCALAR(sheet, BOOL, _calibrating));
    for (int i = 0; i < 101; i++) {
        double t = (double)i / 100.0;
        [sheet cameraTracker:tracker didProduceSample:PPMakeTrackedSample(t, 1.0 - t)];
    }
    XCTAssertEqual(PP_APP_SCALAR(sheet, size_t, _calibCount), (size_t)101);
    [sheet finishCalibration];

    XCTAssertFalse(PP_APP_SCALAR(sheet, BOOL, _calibrating));
    XCTAssertFalse(overlay.showTarget);
    PPCalibration stored = [self.store calibrationForDeviceID:@"synthetic-camera"];
    [self assertCalibration:stored matchesLowX:0.05 highX:0.95 lowY:0.05 highY:0.95 line:__LINE__];
    PPCalibration live = [self calibrationOfSheet:sheet];
    [self assertCalibration:live matchesLowX:0.05 highX:0.95 lowY:0.05 highY:0.95 line:__LINE__];

    // Saved under the resolved tracker device ID, not the unresolved setting.
    XCTAssertFalse([self.store calibrationForDeviceID:nil].calibrated);
    XCTAssertEqualObjects(label.stringValue,
        @"Calibration saved (X 5–95% · Y 5–95%). Paddle travel now spans your comfortable reach.");
    XCTAssertTrue([label.textColor isEqual:[PPTheme lime]]);
    XCTAssertEqualObjects(sheet.announcements.lastObject, @"Calibration saved.");
    XCTAssertEqual(sheet.announcements.count, (NSUInteger)1);
}

#pragma mark - Live overlay

- (void)testRefreshLiveStateRedrawsOverlayForEachFreshTrackedSample {
    PPRecordingCameraSetupViewController *sheet = [self makeSheet];
    PPCameraHandTracker *tracker = PP_APP_OBJ(sheet, PPCameraHandTracker *, _tracker);
    PPCameraOverlayView *overlay = PP_APP_OBJ(sheet, PPCameraOverlayView *, _overlay);
    PPAxisMeterView *xMeter = PP_APP_OBJ(sheet, PPAxisMeterView *, _xMeter);
    PPAxisMeterView *yMeter = PP_APP_OBJ(sheet, PPAxisMeterView *, _yMeter);

    [sheet cameraTracker:tracker didProduceSample:PPMakeTrackedSample(0.35, 0.65)];
    [sheet refreshLiveState];
    XCTAssertTrue(overlay.tracked);
    XCTAssertEqualWithAccuracy(overlay.anchor.x, 0.35, 1e-12);
    XCTAssertEqualWithAccuracy(overlay.anchor.y, 0.65, 1e-12);
    XCTAssertFalse(overlay.showTarget);

    // Clear the dirty flag, then deliver another fresh tracked sample WITHOUT
    // changing the tracked/hint/target booleans. The marker must still redraw.
    [overlay display];
    XCTAssertFalse(overlay.needsDisplay);
    [sheet cameraTracker:tracker didProduceSample:PPMakeTrackedSample(0.72, 0.28)];
    [sheet refreshLiveState];
    XCTAssertTrue(overlay.tracked);
    XCTAssertEqualWithAccuracy(overlay.anchor.x, 0.72, 1e-12);
    XCTAssertEqualWithAccuracy(overlay.anchor.y, 0.28, 1e-12);
    XCTAssertTrue(overlay.needsDisplay, @"Fresh hand movement must redraw even while already tracked");

    // Live meters follow the same fresh sample with default 15–85% calibration.
    XCTAssertTrue(xMeter.active);
    XCTAssertTrue(yMeter.active);
    XCTAssertEqualWithAccuracy(xMeter.raw, 0.72, 1e-12);
    XCTAssertEqualWithAccuracy(yMeter.raw, 0.28, 1e-12);
    XCTAssertEqualWithAccuracy(xMeter.low, 0.15, 1e-12);
    XCTAssertEqualWithAccuracy(xMeter.high, 0.85, 1e-12);
    XCTAssertEqualWithAccuracy(xMeter.mapped, (0.72 - 0.15) / 0.70, 1e-9);
    XCTAssertEqualWithAccuracy(yMeter.mapped, (0.28 - 0.15) / 0.70, 1e-9);
    XCTAssertEqualObjects([(NSView *)xMeter accessibilityLabel],
                          @"X AXIS  ·  BRICK BREAKER position: 81 percent");
    XCTAssertEqualObjects([(NSView *)yMeter accessibilityLabel],
                          @"Y AXIS  ·  CLASSIC PONG · BLITZ position: 19 percent");
}

#pragma mark - Preview layer

- (void)testPreviewLayerAttachesReplacesAndClears {
    PPRecordingCameraSetupViewController *sheet = [self makeSheet];
    PPCameraHandTracker *tracker = PP_APP_OBJ(sheet, PPCameraHandTracker *, _tracker);
    NSView *container = PP_APP_OBJ(sheet, NSView *, _previewContainer);
    NSView *placeholder = PP_APP_OBJ(sheet, NSView *, _placeholder);
    XCTAssertNotNil(container);
    XCTAssertNotNil(placeholder);

    AVCaptureVideoPreviewLayer *first = [[AVCaptureVideoPreviewLayer alloc] init];
    [sheet cameraTracker:tracker didUpdatePreviewLayer:first];
    XCTAssertTrue(first.superlayer == container.layer);
    XCTAssertTrue(placeholder.hidden);

    AVCaptureVideoPreviewLayer *second = [[AVCaptureVideoPreviewLayer alloc] init];
    [sheet cameraTracker:tracker didUpdatePreviewLayer:second];
    XCTAssertNil(first.superlayer);
    XCTAssertTrue(second.superlayer == container.layer);
    XCTAssertTrue(placeholder.hidden);

    [sheet cameraTracker:tracker didUpdatePreviewLayer:nil];
    XCTAssertNil(second.superlayer);
    XCTAssertFalse(placeholder.hidden);
}

@end
