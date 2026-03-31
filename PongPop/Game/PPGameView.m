#import "PPGameView.h"
#import "PPTheme.h"
#import "PPViewport.h"
#import <QuartzCore/QuartzCore.h>

static NSCursor *PPHiddenCursor(void) {
    static NSCursor *cursor = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(1.0, 1.0)];
        cursor = [[NSCursor alloc] initWithImage:image hotSpot:NSZeroPoint];
    });
    return cursor;
}

@implementation PPGameView {
    CADisplayLink *_displayLink;
    double _lastTimestamp;
    NSTrackingArea *_trackingArea;
    BOOL _pointerInside;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;
        self.layer.backgroundColor = [PPTheme ink].CGColor;
        self.layer.masksToBounds = YES;
        _renderer = [[PPGameRenderer alloc] init];
        memset(&_snapshot, 0, sizeof(_snapshot));
        _interpolationAlpha = 0.0;
        self.accessibilityRole = NSAccessibilityGroupRole;
        self.accessibilityLabel = @"Game arena";
    }
    return self;
}

- (void)dealloc {
    [_displayLink invalidate];
    _displayLink = nil;
}

- (BOOL)isOpaque { return YES; }
- (BOOL)isFlipped { return NO; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)becomeFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(nullable NSEvent *)event { return YES; }

- (void)setSnapshot:(PPGameSnapshot)snapshot {
    _snapshot = snapshot;
}

- (void)setInterpolationAlpha:(double)interpolationAlpha {
    _interpolationAlpha = interpolationAlpha;
}

#pragma mark - Display link lifecycle

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (self.window) {
        CGFloat scale = self.window.backingScaleFactor;
        self.renderer.displayScale = scale > 0.5 ? scale : 2.0;
        [self startDisplayLinkIfNeeded];
    } else {
        [self stopDisplayLink];
        [NSCursor.arrowCursor set];
    }
}

- (void)viewDidChangeBackingProperties {
    [super viewDidChangeBackingProperties];
    CGFloat scale = self.window ? self.window.backingScaleFactor : 2.0;
    self.renderer.displayScale = scale > 0.5 ? scale : 2.0;
    self.needsDisplay = YES;
}

- (void)startDisplayLinkIfNeeded {
    if (_displayLink || !self.window) return;
    _lastTimestamp = 0.0;
    _displayLink = [self displayLinkWithTarget:self selector:@selector(pp_displayLinkFired:)];
    // 120 Hz simulation stays fixed; presentation prefers 60 fps with headroom
    // up to 120 on ProMotion displays.
    _displayLink.preferredFrameRateRange = CAFrameRateRangeMake(30.0, 120.0, 60.0);
    [_displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)stopDisplayLink {
    [_displayLink invalidate];
    _displayLink = nil;
    _lastTimestamp = 0.0;
}

- (void)pp_displayLinkFired:(CADisplayLink *)link {
    (void)link;
    double now = CACurrentMediaTime();
    double dt = (_lastTimestamp > 0.0) ? (now - _lastTimestamp) : (1.0 / 60.0);
    _lastTimestamp = now;
    if (!isfinite(dt) || dt < 0.0) dt = 0.0;
    if (dt > 0.1) dt = 0.1;
    [self.delegate gameView:self didTickWithDelta:dt timestamp:now];
    self.needsDisplay = YES;
}

#pragma mark - Drawing

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    [self.renderer renderInContext:ctx viewSize:self.bounds.size snapshot:_snapshot alpha:_interpolationAlpha];
}

#pragma mark - Camera preview overlay

- (void)setPreviewLayer:(nullable AVCaptureVideoPreviewLayer *)previewLayer {
    if (_previewLayer == previewLayer) return;
    [_previewLayer removeFromSuperlayer];
    _previewLayer = previewLayer;
    if (previewLayer) {
        previewLayer.cornerRadius = 10.0;
        previewLayer.masksToBounds = YES;
        previewLayer.borderWidth = 1.5;
        previewLayer.borderColor = PPColorHex(0x35F2FF, 0.65).CGColor;
        previewLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
        [self.layer addSublayer:previewLayer];
    }
    [self pp_layoutPreview];
}

- (void)setPreviewVisible:(BOOL)previewVisible {
    _previewVisible = previewVisible;
    [self pp_layoutPreview];
}

- (void)pp_layoutPreview {
    if (!_previewLayer) return;
    BOOL show = _previewVisible && self.bounds.size.width > 360.0;
    _previewLayer.hidden = !show;
    if (!show) return;
    CGRect b = self.bounds;
    CGFloat w = MIN(200.0, b.size.width * 0.24);
    CGFloat h = w * 0.75;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _previewLayer.frame = CGRectMake(CGRectGetMaxX(b) - w - 16.0, CGRectGetMinY(b) + 16.0, w, h);
    [CATransaction commit];
}

- (void)layout {
    [super layout];
    [self pp_layoutPreview];
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    [self pp_layoutPreview];
}

#pragma mark - Cursor handling

- (void)setPointerTrackingActive:(BOOL)pointerTrackingActive {
    if (_pointerTrackingActive == pointerTrackingActive) return;
    _pointerTrackingActive = pointerTrackingActive;
    if (self.window) [self.window invalidateCursorRectsForView:self];
    if (!pointerTrackingActive) {
        [NSCursor.arrowCursor set];
    } else if (_pointerInside) {
        [PPHiddenCursor() set];
    }
}

- (void)resetCursorRects {
    [super resetCursorRects];
    if (_pointerTrackingActive) {
        [self addCursorRect:self.bounds cursor:PPHiddenCursor()];
    }
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_trackingArea) [self removeTrackingArea:_trackingArea];
    NSTrackingAreaOptions options = NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited |
                                    NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect;
    _trackingArea = [[NSTrackingArea alloc] initWithRect:self.bounds options:options owner:self userInfo:nil];
    [self addTrackingArea:_trackingArea];
}

- (CGPoint)pp_worldPointForEvent:(NSEvent *)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    PPViewport vp = PPViewportMake(self.bounds.size.width, self.bounds.size.height, PP_WORLD_W, PP_WORLD_H);
    return PPViewportViewToWorld(vp, p.x, p.y);
}

- (void)mouseEntered:(NSEvent *)event {
    _pointerInside = YES;
    if (_pointerTrackingActive) {
        [PPHiddenCursor() set];
        [self.delegate gameView:self mouseMovedToWorldPoint:[self pp_worldPointForEvent:event]];
    }
}

- (void)mouseExited:(NSEvent *)event {
    _pointerInside = NO;
    if (_pointerTrackingActive) [NSCursor.arrowCursor set];
    [self.delegate gameViewMouseExited:self];
}

- (void)mouseMoved:(NSEvent *)event {
    if (!_pointerTrackingActive) return;
    [self.delegate gameView:self mouseMovedToWorldPoint:[self pp_worldPointForEvent:event]];
}

- (void)mouseDragged:(NSEvent *)event {
    if (!_pointerTrackingActive) return;
    [self.delegate gameView:self mouseMovedToWorldPoint:[self pp_worldPointForEvent:event]];
}

- (void)mouseDown:(NSEvent *)event {
    (void)event;
    if (!self.window.isKeyWindow) {
        [self.window makeKeyAndOrderFront:nil];
    }
    [self.window makeFirstResponder:self];
    [self.delegate gameViewMouseDown:self];
    if (_pointerTrackingActive) {
        [self.delegate gameView:self mouseMovedToWorldPoint:[self pp_worldPointForEvent:event]];
    }
}

- (void)rightMouseDown:(NSEvent *)event {
    (void)event;
}

#pragma mark - Keyboard

- (void)keyDown:(NSEvent *)event {
    if (event.modifierFlags & NSEventModifierFlagCommand) {
        [super keyDown:event];
        return;
    }
    [self.delegate gameView:self keyDown:event];
}

- (void)keyUp:(NSEvent *)event {
    [self.delegate gameView:self keyUp:event];
}

@end
