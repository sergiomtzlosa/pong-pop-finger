#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// Aspect-fit mapping between a view and the 1280x720 logical world. Both
/// coordinate systems have their origin at the bottom-left.
typedef struct {
    double viewW;
    double viewH;
    double scale;
    double offsetX;
    double offsetY;
    double worldW;
    double worldH;
} PPViewport;

PPViewport PPViewportMake(double viewW, double viewH, double worldW, double worldH);
CGPoint PPViewportWorldToView(PPViewport vp, double wx, double wy);
CGPoint PPViewportViewToWorld(PPViewport vp, double vx, double vy);
/// The logical rect occupied by the world inside the view.
CGRect PPViewportWorldRectInView(PPViewport vp);

NS_ASSUME_NONNULL_END
