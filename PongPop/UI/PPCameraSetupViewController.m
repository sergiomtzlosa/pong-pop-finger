#import "PPCameraSetupViewController.h"
#import "PPControls.h"
#import "PPTheme.h"
#import "PPGameChrome.h"
#import "PPCameraHandTracker.h"
#import "PPInputMath.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static const NSTimeInterval kPPCalibrationDuration = 5.0;
#define PP_CAL_MAX_SAMPLES 1024

#pragma mark - Drawing helpers

static void PPCamDrawText(NSString *text, CGRect rect, NSFont *font, NSColor *color,
                          NSTextAlignment alignment, NSLineBreakMode lineBreak, CGFloat kern, CGFloat lineSpacing) {
    if (text.length == 0) return;
    NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
    ps.alignment = alignment;
    ps.lineBreakMode = lineBreak;
    ps.lineSpacing = lineSpacing;
    NSDictionary *attrs = @{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: color,
        NSParagraphStyleAttributeName: ps,
        NSKernAttributeName: @(kern),
    };
    [text drawWithRect:rect
               options:NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingTruncatesLastVisibleLine
            attributes:attrs];
}

static void PPCamDrawTextCenteredY(NSString *text, CGRect rect, NSFont *font, NSColor *color,
                                   NSTextAlignment alignment, NSLineBreakMode lineBreak, CGFloat kern) {
    if (text.length == 0) return;
    NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
    ps.alignment = alignment;
    ps.lineBreakMode = lineBreak;
    NSDictionary *attrs = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: color,
                             NSParagraphStyleAttributeName: ps, NSKernAttributeName: @(kern) };
    CGRect measured = [text boundingRectWithSize:CGSizeMake(rect.size.width, 200.0)
                                         options:NSStringDrawingUsesLineFragmentOrigin
                                      attributes:attrs];
    rect.origin.y = round(CGRectGetMidY(rect) - measured.size.height * 0.5);
    rect.size.height = ceil(measured.size.height) + 2.0;
    [text drawWithRect:rect options:NSStringDrawingUsesLineFragmentOrigin attributes:attrs];
}

#pragma mark - Sheet background

@interface PPCameraSheetBackgroundView : NSView
@end

@implementation PPCameraSheetBackgroundView
- (BOOL)isOpaque { return YES; }
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    PPDrawAppBackground(ctx, self.bounds.size);
    // Extra darkening band behind the bottom bar for legibility.
    CGContextSetFillColorWithColor(ctx, PPColorHex(0x070B1F, 0.55).CGColor);
    CGContextFillRect(ctx, CGRectMake(0.0, 0.0, self.bounds.size.width, 44.0));
    CGContextSetFillColorWithColor(ctx, PPColorHex(0xFFFFFF, 0.06).CGColor);
    CGContextFillRect(ctx, CGRectMake(0.0, 44.0, self.bounds.size.width, 1.0));
}
@end

#pragma mark - Preview placeholder

@interface PPCameraPlaceholderView : NSView
@property (nonatomic, copy) NSString *titleText;
@property (nonatomic, copy) NSString *subtitleText;
@property (nonatomic, strong) NSColor *accent;
@property (nonatomic, assign) PPIconType icon;
@end

@implementation PPCameraPlaceholderView
- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _titleText = @"";
        _subtitleText = @"";
        _accent = [PPTheme cyan];
        _icon = PPIconCamera;
        self.translatesAutoresizingMaskIntoConstraints = NO;
    }
    return self;
}
- (BOOL)isOpaque { return NO; }
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGRect b = self.bounds;
    if (b.size.width < 40.0 || b.size.height < 40.0) return;
    CGContextSaveGState(ctx);
    PPDrawVerticalGradient(ctx, b, 0.0, PPColorHex(0x0C1536, 1.0), PPColorHex(0x070C22, 1.0));
    // Subtle dot grid so the empty preview still reads as an arena surface.
    CGContextSetFillColorWithColor(ctx, PPColorHex(0x8FB4FF, 0.10).CGColor);
    for (CGFloat gy = 14.0; gy < b.size.height - 8.0; gy += 22.0) {
        for (CGFloat gx = 14.0; gx < b.size.width - 8.0; gx += 22.0) {
            CGContextFillEllipseInRect(ctx, CGRectMake(gx - 1.0, gy - 1.0, 2.0, 2.0));
        }
    }
    CGContextRestoreGState(ctx);

    CGFloat cx = CGRectGetMidX(b), cy = CGRectGetMidY(b);
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    NSArray *glowColors = @[ (id)[self.accent colorWithAlphaComponent:0.22].CGColor,
                             (id)[self.accent colorWithAlphaComponent:0.0].CGColor ];
    CGGradientRef glow = CGGradientCreateWithColors(space, (__bridge CFArrayRef)glowColors, NULL);
    CGPoint gc = CGPointMake(cx, cy);
    CGContextDrawRadialGradient(ctx, glow, gc, 0.0, gc, MIN(b.size.width, b.size.height) * 0.48, 0);
    CGGradientRelease(glow);
    CGColorSpaceRelease(space);

    CGRect tile = CGRectMake(cx - 36.0, cy + 4.0, 72.0, 72.0);
    PPDrawRoundedRect(ctx, tile, 20.0, [self.accent colorWithAlphaComponent:0.14],
                      [self.accent colorWithAlphaComponent:0.50], 1.4);
    PPDrawIcon(ctx, CGRectInset(tile, 20.0, 20.0), self.icon, self.accent, 2.2);

    PPCamDrawTextCenteredY(self.titleText, CGRectMake(30.0, cy - 38.0, b.size.width - 60.0, 24.0),
                           [PPTheme displayFontOfSize:18.0 weight:NSFontWeightBold], [PPTheme textPrimary],
                           NSTextAlignmentCenter, NSLineBreakByTruncatingTail, 0.0);
    PPCamDrawText(self.subtitleText, CGRectMake(44.0, cy - 86.0, b.size.width - 88.0, 44.0),
                  [PPTheme textFontOfSize:12.5 weight:NSFontWeightMedium], [PPTheme textMuted],
                  NSTextAlignmentCenter, NSLineBreakByWordWrapping, 0.0, 2.0);
}
@end

#pragma mark - Overlay (whole-hand marker + calibration target)

@interface PPCameraOverlayView : NSView
@property (nonatomic, assign) BOOL tracked;
@property (nonatomic, assign) CGPoint anchor;    // normalized, origin bottom-left, mirrored
@property (nonatomic, assign) BOOL showTarget;
@property (nonatomic, assign) CGPoint target;     // normalized
@property (nonatomic, assign) BOOL showHint;
@property (nonatomic, copy) NSString *hintText;
@property (nonatomic, assign) BOOL synthetic;
@end

@implementation PPCameraOverlayView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _anchor = CGPointMake(0.5, 0.5);
        _target = CGPointMake(0.5, 0.5);
        _hintText = @"";
        self.translatesAutoresizingMaskIntoConstraints = NO;
    }
    return self;
}

- (BOOL)isOpaque { return NO; }

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGRect b = self.bounds;
    if (b.size.width < 60.0 || b.size.height < 60.0) return;
    CGFloat W = b.size.width, H = b.size.height;

    // Rounded frame border.
    PPDrawRoundedRect(ctx, CGRectInset(b, 0.75, 0.75), 17.5, nil, PPColorHex(0x35F2FF, 0.30), 1.5);

    // Calibration target reticle.
    if (self.showTarget) {
        CGPoint p = CGPointMake(self.target.x * W, self.target.y * H);
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        NSArray *cols = @[ (id)[[PPTheme amber] colorWithAlphaComponent:0.42].CGColor,
                           (id)[[PPTheme amber] colorWithAlphaComponent:0.0].CGColor ];
        CGGradientRef grad = CGGradientCreateWithColors(space, (__bridge CFArrayRef)cols, NULL);
        CGContextDrawRadialGradient(ctx, grad, p, 0.0, p, 56.0, 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(space);

        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 12.0, [[PPTheme amber] colorWithAlphaComponent:0.75].CGColor);
        CGContextSetStrokeColorWithColor(ctx, [PPTheme amber].CGColor);
        CGContextSetLineWidth(ctx, 3.0);
        CGContextStrokeEllipseInRect(ctx, CGRectMake(p.x - 22.0, p.y - 22.0, 44.0, 44.0));
        CGContextRestoreGState(ctx);
        CGContextSetStrokeColorWithColor(ctx, PPColorHex(0xFFF3D6, 0.92).CGColor);
        CGContextSetLineWidth(ctx, 2.0);
        CGContextStrokeEllipseInRect(ctx, CGRectMake(p.x - 11.0, p.y - 11.0, 22.0, 22.0));
        CGContextMoveToPoint(ctx, p.x - 32.0, p.y);
        CGContextAddLineToPoint(ctx, p.x - 25.0, p.y);
        CGContextMoveToPoint(ctx, p.x + 25.0, p.y);
        CGContextAddLineToPoint(ctx, p.x + 32.0, p.y);
        CGContextMoveToPoint(ctx, p.x, p.y - 32.0);
        CGContextAddLineToPoint(ctx, p.x, p.y - 25.0);
        CGContextMoveToPoint(ctx, p.x, p.y + 25.0);
        CGContextAddLineToPoint(ctx, p.x, p.y + 32.0);
        CGContextStrokePath(ctx);
        CGContextSetFillColorWithColor(ctx, [PPTheme amber].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(p.x - 4.0, p.y - 4.0, 8.0, 8.0));
    }

    // Whole-hand anchor marker.
    if (self.tracked) {
        CGPoint p = CGPointMake(PPClamp(self.anchor.x, 0.0, 1.0) * W, PPClamp(self.anchor.y, 0.0, 1.0) * H);
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        NSArray *cols = @[ (id)[[PPTheme cyan] colorWithAlphaComponent:0.45].CGColor,
                           (id)[[PPTheme cyan] colorWithAlphaComponent:0.0].CGColor ];
        CGGradientRef grad = CGGradientCreateWithColors(space, (__bridge CFArrayRef)cols, NULL);
        CGContextDrawRadialGradient(ctx, grad, p, 0.0, p, 42.0, 0);
        CGGradientRelease(grad);
        CGColorSpaceRelease(space);
        // Faint crosshair lines to preview the active axes.
        CGContextSaveGState(ctx);
        CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x35F2FF, 0.28).CGColor);
        CGContextSetLineWidth(ctx, 1.0);
        CGContextMoveToPoint(ctx, 8.0, p.y);
        CGContextAddLineToPoint(ctx, W - 8.0, p.y);
        CGContextMoveToPoint(ctx, p.x, 8.0);
        CGContextAddLineToPoint(ctx, p.x, H - 8.0);
        CGContextStrokePath(ctx);
        CGContextRestoreGState(ctx);

        CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x35F2FF, 0.85).CGColor);
        CGContextSetLineWidth(ctx, 1.8);
        CGContextStrokeEllipseInRect(ctx, CGRectMake(p.x - 17.0, p.y - 17.0, 34.0, 34.0));
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 12.0, [[PPTheme cyan] colorWithAlphaComponent:0.9].CGColor);
        CGContextSetFillColorWithColor(ctx, [PPTheme cyan].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(p.x - 8.0, p.y - 8.0, 16.0, 16.0));
        CGContextRestoreGState(ctx);
        CGContextSetFillColorWithColor(ctx, [NSColor whiteColor].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(p.x - 3.5, p.y - 3.5, 7.0, 7.0));
    } else if (self.showHint && self.hintText.length > 0) {
        CGRect pill = CGRectMake(CGRectGetMidX(b) - 132.0, CGRectGetMidY(b) - 18.0, 264.0, 36.0);
        PPDrawPill(ctx, pill, PPColorHex(0x070B1F, 0.74), PPColorHex(0xFFC857, 0.45));
        PPCamDrawTextCenteredY(self.hintText, CGRectInset(pill, 10.0, 0.0),
                               [PPTheme textFontOfSize:12.5 weight:NSFontWeightSemibold], [PPTheme textPrimary],
                               NSTextAlignmentCenter, NSLineBreakByTruncatingTail, 0.0);
    }

    if (self.synthetic) {
        CGRect tag = CGRectMake(12.0, H - 32.0, 148.0, 22.0);
        PPDrawPill(ctx, tag, PPColorHex(0x070B1F, 0.72), PPColorHex(0xFFC857, 0.55));
        PPCamDrawTextCenteredY(@"SYNTHETIC · DEBUG", CGRectInset(tag, 6.0, 0.0),
                               [PPTheme textFontOfSize:9.5 weight:NSFontWeightHeavy], [PPTheme amber],
                               NSTextAlignmentCenter, NSLineBreakByTruncatingTail, 1.0);
    }
}

@end

#pragma mark - Axis meter

@interface PPAxisMeterView : NSView
@property (nonatomic, copy) NSString *titleText;
@property (nonatomic, strong) NSColor *accent;
@property (nonatomic, assign) BOOL active;
@property (nonatomic, assign) double raw;
@property (nonatomic, assign) double mapped;
@property (nonatomic, assign) double low;
@property (nonatomic, assign) double high;
@end

@implementation PPAxisMeterView
- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _titleText = @"";
        _accent = [PPTheme cyan];
        _low = PP_CALIBRATION_DEFAULT_LOW;
        _high = PP_CALIBRATION_DEFAULT_HIGH;
        _raw = 0.5;
        _mapped = 0.5;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.accessibilityRole = NSAccessibilityStaticTextRole;
    }
    return self;
}
- (BOOL)isOpaque { return NO; }

- (void)updateAccessibilityLabel {
    NSString *value = self.active ? [NSString stringWithFormat:@"%ld percent", (long)llround(self.mapped * 100.0)] : @"no hand";
    self.accessibilityLabel = [NSString stringWithFormat:@"%@ position: %@", self.titleText, value];
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGRect b = self.bounds;
    if (b.size.width < 60.0 || b.size.height < 36.0) return;
    CGFloat W = b.size.width;

    // Header: title + mapped percent.
    PPCamDrawTextCenteredY(self.titleText, CGRectMake(0.0, b.size.height - 18.0, W - 50.0, 16.0),
                           [PPTheme textFontOfSize:10.0 weight:NSFontWeightBold], [PPTheme textMuted],
                           NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 1.0);
    NSString *pct = self.active ? [NSString stringWithFormat:@"%ld%%", (long)llround(self.mapped * 100.0)] : @"—";
    PPCamDrawTextCenteredY(pct, CGRectMake(W - 54.0, b.size.height - 18.0, 54.0, 16.0),
                           [PPTheme monoFontOfSize:12.0 weight:NSFontWeightBold],
                           self.active ? [PPTheme textPrimary] : [PPTheme textMuted],
                           NSTextAlignmentRight, NSLineBreakByTruncatingTail, 0.0);

    // Track represents the full raw camera range [0, 1].
    CGFloat trackX = 8.0, trackW = W - 16.0, trackY = 22.0, trackH = 8.0;
    CGRect track = CGRectMake(trackX, trackY, trackW, trackH);
    PPDrawRoundedRect(ctx, track, 4.0, PPColorHex(0x0A1230, 0.95), PPColorHex(0xFFFFFF, 0.10), 1.0);

    double lo = PPClamp(MIN(self.low, self.high), 0.0, 1.0);
    double hi = PPClamp(MAX(self.low, self.high), 0.0, 1.0);
    CGRect range = CGRectMake(trackX + trackW * lo, trackY - 1.0, MAX(2.0, trackW * (hi - lo)), trackH + 2.0);
    CGContextSaveGState(ctx);
    CGPathRef clip = CGPathCreateWithRoundedRect(track, 4.0, 4.0, NULL);
    CGContextAddPath(ctx, clip);
    CGContextClip(ctx);
    PPDrawVerticalGradient(ctx, range, 0.0, [self.accent colorWithAlphaComponent:0.38],
                           [self.accent colorWithAlphaComponent:0.18]);
    CGContextRestoreGState(ctx);
    CGPathRelease(clip);

    // Calibration boundary ticks.
    CGContextSetStrokeColorWithColor(ctx, [self.accent colorWithAlphaComponent:0.85].CGColor);
    CGContextSetLineWidth(ctx, 1.5);
    double edges[2] = { lo, hi };
    for (int ei = 0; ei < 2; ei++) {
        CGFloat x = trackX + trackW * (CGFloat)edges[ei];
        CGContextMoveToPoint(ctx, x, trackY - 3.0);
        CGContextAddLineToPoint(ctx, x, trackY + trackH + 3.0);
    }
    CGContextStrokePath(ctx);

    // Centre marker.
    CGContextSetFillColorWithColor(ctx, PPColorHex(0xFFFFFF, 0.20).CGColor);
    CGContextFillRect(ctx, CGRectMake(trackX + trackW * 0.5 - 0.5, trackY, 1.0, trackH));

    // Knob at the raw position.
    CGFloat rawX = trackX + trackW * (CGFloat)PPClamp(self.raw, 0.0, 1.0);
    CGFloat knobR = 7.0;
    CGRect knob = CGRectMake(rawX - knobR, trackY + trackH * 0.5 - knobR, knobR * 2.0, knobR * 2.0);
    CGContextSaveGState(ctx);
    if (self.active) {
        CGContextSetShadowWithColor(ctx, CGSizeZero, 8.0, [self.accent colorWithAlphaComponent:0.85].CGColor);
    }
    CGContextSetFillColorWithColor(ctx, (self.active ? [NSColor whiteColor] : PPColorHex(0x9BA8C9, 0.55)).CGColor);
    CGContextFillEllipseInRect(ctx, knob);
    CGContextRestoreGState(ctx);
    CGContextSetFillColorWithColor(ctx, (self.active ? self.accent : PPColorHex(0x9BA8C9, 0.5)).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectInset(knob, 3.0, 3.0));

    // Range captions.
    NSString *rangeText = [NSString stringWithFormat:@"range %ld–%ld%%", (long)llround(lo * 100.0), (long)llround(hi * 100.0)];
    PPCamDrawTextCenteredY(rangeText, CGRectMake(0.0, 0.0, W, 14.0),
                           [PPTheme textFontOfSize:9.5 weight:NSFontWeightSemibold], PPColorHex(0x9BA8C9, 0.85),
                           NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 0.5);
    PPCamDrawTextCenteredY(@"0 → 100%", CGRectMake(W - 80.0, 0.0, 80.0, 14.0),
                           [PPTheme textFontOfSize:9.5 weight:NSFontWeightSemibold], PPColorHex(0x9BA8C9, 0.65),
                           NSTextAlignmentRight, NSLineBreakByTruncatingTail, 0.3);
}
@end

#pragma mark - Preview container

@interface PPCameraPreviewContainerView : NSView
@end

@implementation PPCameraPreviewContainerView
- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.wantsLayer = YES;
        self.layer.cornerRadius = 18.0;
        self.layer.masksToBounds = YES;
        self.layer.backgroundColor = PPColorHex(0x070C22, 1.0).CGColor;
        [self setAccessibilityRole:NSAccessibilityGroupRole];
        [self setAccessibilityLabel:@"Camera preview with whole-hand marker and calibration target"];
    }
    return self;
}
@end

#pragma mark - Privacy lock badge

@interface PPLockBadgeView : NSView
@end

@implementation PPLockBadgeView
- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) self.translatesAutoresizingMaskIntoConstraints = NO;
    return self;
}
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    PPDrawIcon(ctx, CGRectInset(self.bounds, 1.0, 1.0), PPIconLock, [PPTheme lime], 1.6);
}
@end

#pragma mark - Calibration target path

/// 5-second guided sweep: centre → X left/right → centre → Y down/up → centre.
/// Sinusoidal motion starts and ends at the centre (no jumps) and dwells at
/// the extremes so the 5th/95th percentile bounds capture the real reach.
static CGPoint PPCameraCalibrationTarget(NSTimeInterval t) {
    double x = 0.5, y = 0.5;
    if (t >= 0.30 && t < 2.30) {
        double p = (t - 0.30) / 2.0;
        x = 0.5 + 0.43 * sin(2.0 * M_PI * p);
    } else if (t >= 2.60 && t < 4.60) {
        double p = (t - 2.60) / 2.0;
        y = 0.5 + 0.43 * sin(2.0 * M_PI * p);
    }
    return CGPointMake(PPClamp(x, 0.0, 1.0), PPClamp(y, 0.0, 1.0));
}

#pragma mark - Camera setup view controller

@interface PPCameraSetupViewController () <PPCameraHandTrackerDelegate>
@end

@implementation PPCameraSetupViewController {
    PPCameraHandTracker *_tracker;
    AVCaptureVideoPreviewLayer *_previewLayer;

    PPCameraPreviewContainerView *_previewContainer;
    PPCameraOverlayView *_overlay;
    PPCameraPlaceholderView *_placeholder;
    PPStatusPillView *_statusPill;
    NSTextField *_statusMessageLabel;
    PPAxisMeterView *_xMeter;
    PPAxisMeterView *_yMeter;
    NSTextField *_calibrationLabel;
    NSTextField *_hintLabel;
    PPButton *_calibrateButton;
    PPButton *_resetButton;
    PPButton *_privacyButton;
    PPButton *_doneButton;

    NSTimer *_timer;
    PPCameraTrackerStatus _trackerStatus;
    NSString *_trackerMessage;
    PPCalibration _calibration;
    PPHandSample _latestSample;
    BOOL _hasSample;
    NSTimeInterval _lastSampleTime;

    BOOL _calibrating;
    NSTimeInterval _calibrationStart;
    CGPoint _targetPoint;
    double _calibXs[PP_CAL_MAX_SAMPLES];
    double _calibYs[PP_CAL_MAX_SAMPLES];
    size_t _calibCount;

    BOOL _didAppear;
    BOOL _closed;
    BOOL _closeInProgress;
}

- (instancetype)initWithStore:(PPAppStore *)store {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _store = store;
        _calibration = PPCalibrationDefault();
        _trackerStatus = PPCameraTrackerStatusIdle;
    }
    return self;
}

- (void)dealloc {
    [_timer invalidate];
    _timer = nil;
    _tracker.delegate = nil;
    [_tracker stop];
}

#pragma mark - View setup

- (void)loadView {
    PPCameraSheetBackgroundView *root = [[PPCameraSheetBackgroundView alloc] initWithFrame:NSMakeRect(0.0, 0.0, 820.0, 560.0)];
    self.view = root;
    self.preferredContentSize = NSMakeSize(820.0, 560.0);

    _tracker = [[PPCameraHandTracker alloc] initWithDeviceID:_store.cameraDeviceID];
    _tracker.delegate = self;
    _calibration = [_store calibrationForDeviceID:_store.cameraDeviceID];

    __weak PPCameraSetupViewController *weakSelf = self;

    // Header.
    NSTextField *title = PPMakeLabel(@"Camera Setup", [PPTheme displayFontOfSize:28.0 weight:NSFontWeightHeavy], [PPTheme textPrimary]);
    title.accessibilityRole = PPHeadingAccessibilityRole();
    NSTextField *subtitle = PPMakeLabel(@"Mirrored preview  ·  whole-hand tracking  ·  One Euro smoothing",
                                        [PPTheme textFontOfSize:12.0 weight:NSFontWeightMedium], [PPTheme textMuted]);
    subtitle.lineBreakMode = NSLineBreakByTruncatingTail;
    _doneButton = [[PPButton alloc] initWithTitle:@"Done" icon:PPIconCheck hasIcon:YES style:PPButtonStylePrimary];
    _doneButton.onPress = ^(PPButton *b) {
        (void)b;
        [weakSelf closeSheet];
    };
    [_doneButton setAccessibilityHelp:@"Close Camera Setup and return to the game."];
    [root addSubview:title];
    [root addSubview:subtitle];
    [root addSubview:_doneButton];

    // Preview container + placeholder + overlay.
    _previewContainer = [[PPCameraPreviewContainerView alloc] initWithFrame:NSZeroRect];
    [root addSubview:_previewContainer];
    _placeholder = [[PPCameraPlaceholderView alloc] initWithFrame:NSZeroRect];
    [_previewContainer addSubview:_placeholder];
    _overlay = [[PPCameraOverlayView alloc] initWithFrame:NSZeroRect];
    _overlay.synthetic = _tracker.isSynthetic;
    [_previewContainer addSubview:_overlay];

    _hintLabel = PPMakeWrappingLabel(@"Tip: face a window or lamp, keep your whole hand 40–80 cm from the camera, and move naturally in view. Calibration stores four numbers per camera on this Mac.",
                                     [PPTheme textFontOfSize:11.5 weight:NSFontWeightMedium], [PPTheme textMuted]);
    _hintLabel.maximumNumberOfLines = 2;
    [root addSubview:_hintLabel];

    // Right column.
    NSStackView *right = PPMakeStack(NSUserInterfaceLayoutOrientationVertical, 7.0);
    right.alignment = NSLayoutAttributeLeading;
    [root addSubview:right];

    _statusPill = [[PPStatusPillView alloc] initWithFrame:NSZeroRect];
    [_statusPill setTitle:@"Starting camera" accent:[PPTheme cyan]];
    [right addArrangedSubview:_statusPill];

    _statusMessageLabel = PPMakeWrappingLabel(@"", [PPTheme textFontOfSize:12.0 weight:NSFontWeightMedium], PPColorHex(0xE8EDFF, 0.95));
    _statusMessageLabel.maximumNumberOfLines = 3;
    [right addArrangedSubview:_statusMessageLabel];
    [right setCustomSpacing:3.0 afterView:_statusMessageLabel];

    NSTextField *liveTitle = PPMakeSectionLabel(@"Live position");
    [right addArrangedSubview:liveTitle];
    [right setCustomSpacing:2.0 afterView:liveTitle];

    NSTextField *axisNote = PPMakeWrappingLabel(@"Classic Pong & Blitz move vertically (Y). Brick Breaker moves horizontally (X).",
                                                [PPTheme textFontOfSize:11.0 weight:NSFontWeightMedium], [PPTheme textMuted]);
    axisNote.maximumNumberOfLines = 2;
    [right addArrangedSubview:axisNote];
    [right setCustomSpacing:2.0 afterView:axisNote];

    _xMeter = [[PPAxisMeterView alloc] initWithFrame:NSZeroRect];
    _xMeter.titleText = @"X AXIS  ·  BRICK BREAKER";
    _xMeter.accent = [PPTheme magenta];
    [right addArrangedSubview:_xMeter];
    [right setCustomSpacing:1.0 afterView:_xMeter];

    _yMeter = [[PPAxisMeterView alloc] initWithFrame:NSZeroRect];
    _yMeter.titleText = @"Y AXIS  ·  CLASSIC PONG · BLITZ";
    _yMeter.accent = [PPTheme cyan];
    [right addArrangedSubview:_yMeter];
    [right setCustomSpacing:3.0 afterView:_yMeter];

    _calibrationLabel = PPMakeWrappingLabel(@"Guided calibration maps the range you can comfortably reach to the full paddle. Press Calibrate and follow the glowing target for 5 seconds.",
                                            [PPTheme textFontOfSize:11.5 weight:NSFontWeightMedium], [PPTheme textMuted]);
    _calibrationLabel.maximumNumberOfLines = 4;
    [right addArrangedSubview:_calibrationLabel];
    [right setCustomSpacing:4.0 afterView:_calibrationLabel];

    _calibrateButton = [[PPButton alloc] initWithTitle:@"Calibrate (5 s)" icon:PPIconTarget hasIcon:YES style:PPButtonStyleSecondary];
    _calibrateButton.compact = YES;
    _calibrateButton.onPress = ^(PPButton *b) {
        (void)b;
        [weakSelf calibratePressed];
    };
    [_calibrateButton setAccessibilityHelp:@"Starts the five-second guided calibration sweep."];
    _resetButton = [[PPButton alloc] initWithTitle:@"Reset" icon:PPIconRestart hasIcon:YES style:PPButtonStyleGhost];
    _resetButton.compact = YES;
    _resetButton.onPress = ^(PPButton *b) {
        (void)b;
        [weakSelf resetCalibrationPressed];
    };
    [_resetButton setAccessibilityHelp:@"Restores the default 15 to 85 percent range."];
    NSStackView *buttonRow = PPMakeStack(NSUserInterfaceLayoutOrientationHorizontal, 8.0);
    buttonRow.alignment = NSLayoutAttributeCenterY;
    [buttonRow addArrangedSubview:_calibrateButton];
    [buttonRow addArrangedSubview:_resetButton];
    [right addArrangedSubview:buttonRow];

    for (NSView *v in @[ _statusMessageLabel, axisNote, _xMeter, _yMeter, _calibrationLabel, buttonRow ]) {
        [v.widthAnchor constraintEqualToAnchor:right.widthAnchor].active = YES;
    }
    [_xMeter.heightAnchor constraintEqualToConstant:56.0].active = YES;
    [_yMeter.heightAnchor constraintEqualToConstant:56.0].active = YES;
    [_calibrateButton.widthAnchor constraintEqualToConstant:172.0].active = YES;
    [_calibrateButton.heightAnchor constraintEqualToConstant:36.0].active = YES;
    [_resetButton.widthAnchor constraintEqualToConstant:94.0].active = YES;
    [_resetButton.heightAnchor constraintEqualToConstant:36.0].active = YES;

    // Bottom bar: privacy line + optional "Open Privacy Settings".
    PPLockBadgeView *lock = [[PPLockBadgeView alloc] initWithFrame:NSZeroRect];
    NSTextField *privacyLine = PPMakeLabel(@"Video is processed locally and never saved or sent.",
                                           [PPTheme textFontOfSize:12.0 weight:NSFontWeightSemibold], PPColorHex(0xC8D4F2, 0.95));
    _privacyButton = [[PPButton alloc] initWithTitle:@"Open Privacy Settings" icon:PPIconGear hasIcon:YES style:PPButtonStyleSecondary];
    _privacyButton.compact = YES;
    _privacyButton.onPress = ^(PPButton *b) {
        (void)b;
        [PPCameraHandTracker openCameraPrivacySettings];
    };
    _privacyButton.hidden = YES;
    [root addSubview:lock];
    [root addSubview:privacyLine];
    [root addSubview:_privacyButton];

    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:root.topAnchor constant:16.0],
        [title.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:22.0],
        [title.trailingAnchor constraintLessThanOrEqualToAnchor:_doneButton.leadingAnchor constant:-14.0],
        [subtitle.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:0.0],
        [subtitle.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [subtitle.trailingAnchor constraintLessThanOrEqualToAnchor:_doneButton.leadingAnchor constant:-14.0],
        [_doneButton.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-22.0],
        [_doneButton.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
        [_doneButton.widthAnchor constraintEqualToConstant:110.0],
        [_doneButton.heightAnchor constraintEqualToConstant:38.0],

        [_previewContainer.topAnchor constraintEqualToAnchor:subtitle.bottomAnchor constant:12.0],
        [_previewContainer.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:22.0],
        [_previewContainer.widthAnchor constraintEqualToConstant:480.0],
        [_previewContainer.heightAnchor constraintEqualToConstant:360.0],

        [_placeholder.topAnchor constraintEqualToAnchor:_previewContainer.topAnchor],
        [_placeholder.bottomAnchor constraintEqualToAnchor:_previewContainer.bottomAnchor],
        [_placeholder.leadingAnchor constraintEqualToAnchor:_previewContainer.leadingAnchor],
        [_placeholder.trailingAnchor constraintEqualToAnchor:_previewContainer.trailingAnchor],
        [_overlay.topAnchor constraintEqualToAnchor:_previewContainer.topAnchor],
        [_overlay.bottomAnchor constraintEqualToAnchor:_previewContainer.bottomAnchor],
        [_overlay.leadingAnchor constraintEqualToAnchor:_previewContainer.leadingAnchor],
        [_overlay.trailingAnchor constraintEqualToAnchor:_previewContainer.trailingAnchor],

        [_hintLabel.topAnchor constraintEqualToAnchor:_previewContainer.bottomAnchor constant:10.0],
        [_hintLabel.leadingAnchor constraintEqualToAnchor:_previewContainer.leadingAnchor constant:2.0],
        [_hintLabel.trailingAnchor constraintEqualToAnchor:_previewContainer.trailingAnchor constant:-2.0],
        [_hintLabel.bottomAnchor constraintLessThanOrEqualToAnchor:root.bottomAnchor constant:-50.0],

        [right.topAnchor constraintEqualToAnchor:_previewContainer.topAnchor],
        [right.leadingAnchor constraintEqualToAnchor:_previewContainer.trailingAnchor constant:18.0],
        [right.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-22.0],
        [right.bottomAnchor constraintLessThanOrEqualToAnchor:root.bottomAnchor constant:-50.0],

        [lock.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:22.0],
        [lock.bottomAnchor constraintEqualToAnchor:root.bottomAnchor constant:-15.0],
        [lock.widthAnchor constraintEqualToConstant:15.0],
        [lock.heightAnchor constraintEqualToConstant:15.0],
        [privacyLine.leadingAnchor constraintEqualToAnchor:lock.trailingAnchor constant:6.0],
        [privacyLine.centerYAnchor constraintEqualToAnchor:lock.centerYAnchor],
        [_privacyButton.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-22.0],
        [_privacyButton.centerYAnchor constraintEqualToAnchor:lock.centerYAnchor],
        [privacyLine.trailingAnchor constraintLessThanOrEqualToAnchor:_privacyButton.leadingAnchor constant:-10.0],
    ]];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self refreshStatusUI];
}

- (void)viewDidAppear {
    [super viewDidAppear];
    if (_didAppear) return;
    _didAppear = YES;
    [self startTimer];
    [self refreshStatusUI];
    [_tracker start];
    [self refreshStatusUI];
    NSWindow *window = self.view.window;
    if (window && _doneButton) [window makeFirstResponder:_doneButton];
}

- (void)viewWillDisappear {
    [super viewWillDisappear];
    [self stopTimer];
    if (_calibrating) {
        _calibrating = NO;
        _overlay.showTarget = NO;
        [_overlay setNeedsDisplay:YES];
    }
    _tracker.delegate = nil;
    [_tracker stop];
    if (_previewLayer) {
        [_previewLayer removeFromSuperlayer];
        _previewLayer = nil;
    }
    [self notifyClosedIfNeeded];
}

- (void)viewDidLayout {
    [super viewDidLayout];
    if (_previewLayer) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _previewLayer.frame = _previewContainer.bounds;
        [CATransaction commit];
    }
}

#pragma mark - Timer

- (void)startTimer {
    if (_timer) return;
    __weak PPCameraSetupViewController *weakSelf = self;
    _timer = [NSTimer timerWithTimeInterval:0.05 repeats:YES block:^(NSTimer *timer) {
        (void)timer;
        [weakSelf tick];
    }];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
}

- (void)stopTimer {
    [_timer invalidate];
    _timer = nil;
}

- (void)tick {
    if (_closed || !_didAppear) return;
    double now = CACurrentMediaTime();
    if (_calibrating) {
        double elapsed = now - _calibrationStart;
        if (elapsed >= kPPCalibrationDuration) {
            [self finishCalibration];
        } else {
            _targetPoint = PPCameraCalibrationTarget(elapsed);
            _overlay.target = _targetPoint;
            double remaining = MAX(0.0, kPPCalibrationDuration - elapsed);
            NSString *title = [NSString stringWithFormat:@"Calibrating… %.1f s", remaining];
            if (![_calibrateButton.title isEqualToString:title]) {
                [_calibrateButton setTitle:title icon:PPIconTarget hasIcon:YES];
            }
            _calibrationLabel.stringValue = (elapsed > 4.35)
                ? @"Almost done — hold your hand steady…"
                : @"Follow the glowing target with the center of your hand — left ↔ right, then up ↕ down.";
            _calibrationLabel.textColor = [PPTheme amber];
            [_overlay setNeedsDisplay:YES];
        }
    }
    [self refreshLiveState];
}

#pragma mark - Closing

- (void)notifyClosedIfNeeded {
    if (_closed) return;
    _closed = YES;
    if (self.onClose) self.onClose();
}

- (void)closeSheet {
    if (_closeInProgress) return;
    _closeInProgress = YES;
    [self notifyClosedIfNeeded];
    NSViewController *presenting = self.presentingViewController;
    if (presenting) [presenting dismissViewController:self];
    else [self dismissController:nil];
}

- (void)cancelOperation:(id)sender {
    (void)sender;
    [self closeSheet];
}

- (void)keyDown:(NSEvent *)event {
    if (event.keyCode == 53) {
        [self closeSheet];
        return;
    }
    [super keyDown:event];
}

- (void)announce:(NSString *)text {
    if (text.length == 0 || !self.view) return;
    NSAccessibilityPostNotificationWithUserInfo(self.view, NSAccessibilityAnnouncementRequestedNotification, @{
        NSAccessibilityAnnouncementKey: text,
        NSAccessibilityPriorityKey: @(NSAccessibilityPriorityMedium),
    });
}

#pragma mark - Live state

- (void)refreshLiveState {
    double now = CACurrentMediaTime();
    BOOL running = (_trackerStatus == PPCameraTrackerStatusRunning);
    BOOL fresh = running && _hasSample && _latestSample.tracked && (now - _lastSampleTime) <= 0.35;

    BOOL hint = running && !fresh && !_calibrating && !_tracker.isSynthetic;
    BOOL overlayChanged = (_overlay.tracked != fresh) || (_overlay.showHint != hint) ||
                          (_overlay.showTarget != _calibrating) || _calibrating;
    _overlay.tracked = fresh;
    _overlay.anchor = CGPointMake(_latestSample.x, _latestSample.y);
    _overlay.showHint = hint;
    _overlay.hintText = @"Show your whole hand";
    _overlay.showTarget = _calibrating;
    _overlay.target = _targetPoint;
    // A fresh hand moves even while `tracked` stays YES, so redraw the
    // marker on every fresh tick rather than only on state transitions.
    if (overlayChanged || fresh) [_overlay setNeedsDisplay:YES];

    double rawX = _hasSample ? PPClamp(_latestSample.x, 0.0, 1.0) : 0.5;
    double rawY = _hasSample ? PPClamp(_latestSample.y, 0.0, 1.0) : 0.5;
    _xMeter.low = _calibration.lowX;
    _xMeter.high = _calibration.highX;
    _yMeter.low = _calibration.lowY;
    _yMeter.high = _calibration.highY;
    _xMeter.raw = rawX;
    _yMeter.raw = rawY;
    _xMeter.mapped = PPAxisMap(rawX, _calibration.lowX, _calibration.highX);
    _yMeter.mapped = PPAxisMap(rawY, _calibration.lowY, _calibration.highY);
    _xMeter.active = fresh;
    _yMeter.active = fresh;
    [_xMeter updateAccessibilityLabel];
    [_yMeter updateAccessibilityLabel];
    [_xMeter setNeedsDisplay:YES];
    [_yMeter setNeedsDisplay:YES];

    [self refreshStatusUIWithFresh:fresh];
}

- (void)refreshStatusUI {
    double now = CACurrentMediaTime();
    BOOL running = (_trackerStatus == PPCameraTrackerStatusRunning);
    BOOL fresh = running && _hasSample && _latestSample.tracked && (now - _lastSampleTime) <= 0.35;
    [self refreshStatusUIWithFresh:fresh];
}

- (void)refreshStatusUIWithFresh:(BOOL)fresh {
    if (!_statusPill) return;
    NSString *pill = @"Starting camera";
    NSColor *color = [PPTheme cyan];
    NSString *message = @"Preparing the camera preview and hand tracking.";
    BOOL showPrivacy = NO;
    NSString *placeholderTitle = @"Starting camera…";
    NSString *placeholderSub = @"Preparing the camera preview.";
    PPIconType placeholderIcon = PPIconCamera;
    BOOL canCalibrate = NO;
    BOOL synthetic = _tracker.isSynthetic;

    switch (_trackerStatus) {
        case PPCameraTrackerStatusIdle:
        case PPCameraTrackerStatusStarting:
            pill = @"Starting camera"; color = [PPTheme cyan];
            break;
        case PPCameraTrackerStatusRequestingPermission:
            pill = @"Waiting for permission"; color = [PPTheme amber];
            message = @"Approve camera access in the system prompt to see the live preview.";
            placeholderTitle = @"Waiting for permission";
            placeholderSub = @"Approve camera access in the system prompt. The preview starts automatically.";
            placeholderIcon = PPIconLock;
            break;
        case PPCameraTrackerStatusRunning:
            canCalibrate = YES;
            if (synthetic) {
                pill = fresh ? @"Tracking" : @"No hand detected";
                color = fresh ? [PPTheme cyan] : [PPTheme amber];
                message = fresh ? @"Synthetic hand tracking is live. Try Calibrate to exercise the full flow."
                                : @"Synthetic camera is active — waiting for the generator.";
                placeholderTitle = @"Synthetic camera preview";
                placeholderSub = @"Debug hand-pose generator — no real camera is used.";
                placeholderIcon = PPIconSparkle;
            } else if (fresh) {
                pill = @"Tracking"; color = [PPTheme cyan];
                message = @"Tracking your whole hand. The preview is mirrored: move right and the marker moves right.";
            } else {
                pill = @"No hand detected"; color = [PPTheme amber];
                message = @"Show your whole hand inside the preview frame, 40–80 cm from the camera.";
                placeholderTitle = @"Waiting for preview";
                placeholderSub = @"Camera frames have not arrived yet.";
            }
            break;
        case PPCameraTrackerStatusNoCamera:
            pill = @"No camera"; color = [PPTheme amber];
            message = _trackerMessage ?: @"No camera found. Connect a camera or use Keyboard / Mouse controls.";
            placeholderTitle = @"No camera found";
            placeholderSub = @"Connect a camera, or use Keyboard / Mouse controls in the game.";
            placeholderIcon = PPIconWarning;
            break;
        case PPCameraTrackerStatusPermissionDenied:
            pill = @"Camera access off"; color = [PPTheme amber];
            showPrivacy = YES;
            message = _trackerMessage ?: @"Camera access is off. Enable it in System Settings → Privacy & Security → Camera.";
            placeholderTitle = @"Camera access is off";
            placeholderSub = @"Use Open Privacy Settings below to allow Pong Pop, then reopen Camera Setup.";
            placeholderIcon = PPIconLock;
            break;
        case PPCameraTrackerStatusPermissionRestricted:
            pill = @"Camera restricted"; color = [PPTheme amber];
            showPrivacy = YES;
            message = _trackerMessage ?: @"Camera access is restricted on this Mac.";
            placeholderTitle = @"Camera access is restricted";
            placeholderSub = @"Camera use is blocked by system policy on this Mac.";
            placeholderIcon = PPIconLock;
            break;
        case PPCameraTrackerStatusDeviceDisconnected:
            pill = @"Camera disconnected"; color = [PPTheme amber];
            message = _trackerMessage ?: @"The camera was disconnected. Choose another camera in Settings or use keyboard controls.";
            placeholderTitle = @"Camera disconnected";
            placeholderSub = @"Reconnect the camera and reopen Camera Setup, or pick another camera in Settings.";
            placeholderIcon = PPIconWarning;
            break;
        case PPCameraTrackerStatusFailed:
        default:
            pill = @"Camera error"; color = [PPTheme amber];
            message = _trackerMessage ?: @"Camera capture could not start.";
            placeholderTitle = @"Camera unavailable";
            placeholderSub = _trackerMessage ?: @"Try again, choose another camera, or use keyboard controls.";
            placeholderIcon = PPIconWarning;
            break;
    }
    if (synthetic && _trackerStatus != PPCameraTrackerStatusRunning) {
        placeholderTitle = @"Synthetic camera";
        placeholderSub = @"Debug hand-pose generator — no real camera is used.";
        placeholderIcon = PPIconSparkle;
    }

    [_statusPill setTitle:pill accent:color];
    if (![_statusMessageLabel.stringValue isEqualToString:message]) _statusMessageLabel.stringValue = message;
    _privacyButton.hidden = !(showPrivacy && !synthetic);

    BOOL placeholderHidden = (_previewLayer != nil);
    if (_placeholder.hidden != placeholderHidden) {
        _placeholder.hidden = placeholderHidden;
        [_placeholder setNeedsDisplay:YES];
    }
    if (!placeholderHidden) {
        BOOL changed = ![_placeholder.titleText isEqualToString:placeholderTitle] ||
                       ![_placeholder.subtitleText isEqualToString:placeholderSub] ||
                       _placeholder.icon != placeholderIcon;
        if (changed) {
            _placeholder.titleText = placeholderTitle;
            _placeholder.subtitleText = placeholderSub;
            _placeholder.icon = placeholderIcon;
            _placeholder.accent = color;
            [_placeholder setNeedsDisplay:YES];
        }
    }

    BOOL calibrateEnabled = canCalibrate && !_calibrating;
    if (_calibrateButton.enabled != calibrateEnabled) _calibrateButton.enabled = calibrateEnabled;
    _resetButton.enabled = !_calibrating;
    if (!_calibrating) {
        NSString *title = @"Calibrate (5 s)";
        if (![_calibrateButton.title isEqualToString:title]) {
            [_calibrateButton setTitle:title icon:PPIconTarget hasIcon:YES];
        }
    }
}

#pragma mark - Calibration

- (void)calibratePressed {
    if (_calibrating) return;
    if (_trackerStatus != PPCameraTrackerStatusRunning) {
        _calibrationLabel.stringValue = @"The camera is not running yet. Check the status above, or use Keyboard / Mouse controls.";
        _calibrationLabel.textColor = [PPTheme amber];
        return;
    }
    _calibrating = YES;
    _calibrationStart = CACurrentMediaTime();
    _calibCount = 0;
    _targetPoint = CGPointMake(0.5, 0.5);
    _overlay.showTarget = YES;
    _overlay.target = _targetPoint;
    _overlay.showHint = NO;
    [_overlay setNeedsDisplay:YES];
    _calibrationLabel.stringValue = @"Follow the glowing target with the center of your hand — left ↔ right, then up ↕ down.";
    _calibrationLabel.textColor = [PPTheme amber];
    [self refreshStatusUI];
}

- (void)abortCalibrationWithMessage:(NSString *)message {
    _calibrating = NO;
    _overlay.showTarget = NO;
    [_overlay setNeedsDisplay:YES];
    if (message.length > 0) {
        _calibrationLabel.stringValue = message;
        _calibrationLabel.textColor = [PPTheme amber];
    }
}

- (void)finishCalibration {
    _calibrating = NO;
    _overlay.showTarget = NO;
    _overlay.target = _targetPoint;

    PPCalibration cal;
    BOOL ok = PPCalibrationFromSamples(_calibXs, _calibYs, _calibCount, &cal);
    NSString *deviceID = _tracker.deviceID.length > 0 ? _tracker.deviceID : _store.cameraDeviceID;
    if (ok) {
        [_store setCalibration:cal forDeviceID:deviceID];
        _calibration = cal;
        _calibrationLabel.stringValue = [NSString stringWithFormat:
            @"Calibration saved (X %ld–%ld%% · Y %ld–%ld%%). Paddle travel now spans your comfortable reach.",
            (long)llround(cal.lowX * 100.0), (long)llround(cal.highX * 100.0),
            (long)llround(cal.lowY * 100.0), (long)llround(cal.highY * 100.0)];
        _calibrationLabel.textColor = [PPTheme lime];
        [self announce:@"Calibration saved."];
    } else {
        // Never erase a previously saved calibration just because this attempt
        // failed; reload whatever is still stored and report which range was kept.
        _calibration = [_store calibrationForDeviceID:deviceID];
        if (_calibration.calibrated) {
            PPCalibration kept = _calibration;
            _calibrationLabel.stringValue = [NSString stringWithFormat:
                @"Not enough range detected — your saved calibration (X %ld–%ld%% · Y %ld–%ld%%) was kept. Try again with brighter light and a full sweep.",
                (long)llround(kept.lowX * 100.0), (long)llround(kept.highX * 100.0),
                (long)llround(kept.lowY * 100.0), (long)llround(kept.highY * 100.0)];
            _calibrationLabel.textColor = [PPTheme amber];
            [self announce:@"Calibration could not detect enough range. Your previous calibration was kept."];
        } else {
            _calibrationLabel.stringValue = @"Not enough range detected — the default 15–85% range was kept. Try again with brighter light and a full sweep.";
            _calibrationLabel.textColor = [PPTheme amber];
            [self announce:@"Calibration could not detect enough range. Default range kept."];
        }
    }
    [_overlay setNeedsDisplay:YES];
    [self refreshStatusUI];
    [self refreshLiveState];
}

- (void)resetCalibrationPressed {
    if (_calibrating) [self abortCalibrationWithMessage:@""];
    NSString *deviceID = _tracker.deviceID.length > 0 ? _tracker.deviceID : _store.cameraDeviceID;
    [_store resetCalibrationForDeviceID:deviceID];
    _calibration = PPCalibrationDefault();
    _calibrationLabel.stringValue = @"Calibration reset to defaults (raw range 15–85% on both axes).";
    _calibrationLabel.textColor = [PPTheme textMuted];
    [self refreshStatusUI];
    [self refreshLiveState];
    [self announce:@"Calibration reset to defaults."];
}

#pragma mark - PPCameraHandTrackerDelegate

- (void)cameraTracker:(PPCameraHandTracker *)tracker
      didUpdateStatus:(PPCameraTrackerStatus)status
              message:(nullable NSString *)message {
    if (tracker != _tracker || _closed) return;
    _trackerStatus = status;
    _trackerMessage = [message copy];
    if (status == PPCameraTrackerStatusRunning) {
        NSString *deviceID = tracker.deviceID.length > 0 ? tracker.deviceID : _store.cameraDeviceID;
        _calibration = [_store calibrationForDeviceID:deviceID];
    }
    if (status != PPCameraTrackerStatusRunning && _calibrating) {
        [self abortCalibrationWithMessage:@"Calibration stopped because the camera is no longer running."];
    }
    [self refreshStatusUI];
}

- (void)cameraTracker:(PPCameraHandTracker *)tracker didProduceSample:(PPHandSample)sample {
    if (tracker != _tracker || _closed) return;
    _latestSample = sample;
    _hasSample = YES;
    _lastSampleTime = CACurrentMediaTime();
    if (_calibrating && sample.tracked && _calibCount < PP_CAL_MAX_SAMPLES) {
        _calibXs[_calibCount] = PPClamp(sample.x, 0.0, 1.0);
        _calibYs[_calibCount] = PPClamp(sample.y, 0.0, 1.0);
        _calibCount += 1;
    }
}

- (void)cameraTracker:(PPCameraHandTracker *)tracker
    didUpdatePreviewLayer:(nullable AVCaptureVideoPreviewLayer *)previewLayer {
    if (tracker != _tracker || _closed) return;
    if (_previewLayer) {
        [_previewLayer removeFromSuperlayer];
        _previewLayer = nil;
    }
    _previewLayer = previewLayer;
    if (previewLayer) {
        previewLayer.videoGravity = AVLayerVideoGravityResizeAspect;
        previewLayer.frame = _previewContainer.bounds;
        [_previewContainer.layer insertSublayer:previewLayer atIndex:0];
    }
    [self refreshStatusUI];
}

@end
