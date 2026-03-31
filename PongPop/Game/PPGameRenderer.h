#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "PPGameTypes.h"

NS_ASSUME_NONNULL_BEGIN

/// Core Graphics renderer for the 1280x720 logical arena. It never mutates
/// game rules: it reads `PPGameSnapshot`, plays fixed-pool particle/trail
/// effects and draws everything through a `PPViewport`. Effects are driven
/// only by drained simulation events and render deltas.
@interface PPGameRenderer : NSObject

/// Disables screen shake and flashes and thins out particles. Gameplay is
/// never affected.
@property (nonatomic, assign) BOOL reduceMotion;
/// Backing scale used to size the cached backdrop bitmap (e.g. 1.0 or 2.0).
@property (nonatomic, assign) CGFloat displayScale;
/// Debug-only text (FPS, simulation state) drawn in the arena's top-left.
@property (nonatomic, copy, nullable) NSString *debugOverlayText;

/// Clears trails, flashes, shake and announcements.
- (void)reset;
/// Feeds a drained simulation event into visual effects.
- (void)handleEvent:(PPGameEvent)event snapshot:(PPGameSnapshot)snapshot;
/// Advances effect timers by a render delta (seconds).
- (void)updateWithDelta:(double)delta;
/// Draws one frame. `alpha` in [0, 1] interpolates previous -> current positions.
- (void)renderInContext:(CGContextRef)ctx
               viewSize:(CGSize)viewSize
               snapshot:(PPGameSnapshot)snapshot
                  alpha:(double)alpha;

@end

NS_ASSUME_NONNULL_END
