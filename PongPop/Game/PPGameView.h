#import <Cocoa/Cocoa.h>
#import <AVFoundation/AVFoundation.h>
#import "PPGameTypes.h"
#import "PPGameRenderer.h"

@class PPGameView;

NS_ASSUME_NONNULL_BEGIN

@protocol PPGameViewDelegate <NSObject>
/// Called once per display-link frame. `delta` is clamped to [0, 0.1] seconds.
- (void)gameView:(PPGameView *)view didTickWithDelta:(double)delta timestamp:(double)timestamp;
/// Unhandled key events (keyboard shortcuts, movement keys, Space/Esc/P/R/M).
- (void)gameView:(PPGameView *)view keyDown:(NSEvent *)event;
- (void)gameView:(PPGameView *)view keyUp:(NSEvent *)event;
/// Pointer position in logical world coordinates (1280x720, origin bottom-left).
- (void)gameView:(PPGameView *)view mouseMovedToWorldPoint:(CGPoint)worldPoint;
- (void)gameViewMouseDown:(PPGameView *)view;
- (void)gameViewMouseExited:(PPGameView *)view;
@end

/// Layer-backed arena view. Owns the CADisplayLink and forwards input; drawing
/// is delegated to `PPGameRenderer`. Non-flipped so view and world share a
/// bottom-left origin.
@interface PPGameView : NSView

@property (nonatomic, weak, nullable) id<PPGameViewDelegate> delegate;
@property (nonatomic, strong, readonly) PPGameRenderer *renderer;
@property (nonatomic, assign) PPGameSnapshot snapshot;
@property (nonatomic, assign) double interpolationAlpha;

/// YES while the pointer should drive the paddle and the cursor is hidden
/// over the arena (mouse control during active play). NO otherwise.
@property (nonatomic, assign) BOOL pointerTrackingActive;

/// Optional mirrored camera preview shown during play (off by default).
@property (nonatomic, strong, nullable) AVCaptureVideoPreviewLayer *previewLayer;
@property (nonatomic, assign) BOOL previewVisible;

- (void)startDisplayLinkIfNeeded;
- (void)stopDisplayLink;

@end

NS_ASSUME_NONNULL_END
