#import "PPViewport.h"
#import <math.h>

PPViewport PPViewportMake(double viewW, double viewH, double worldW, double worldH) {
    PPViewport vp;
    vp.viewW = viewW > 1.0 ? viewW : 1.0;
    vp.viewH = viewH > 1.0 ? viewH : 1.0;
    vp.worldW = worldW > 1.0 ? worldW : 1280.0;
    vp.worldH = worldH > 1.0 ? worldH : 720.0;
    double sx = vp.viewW / vp.worldW;
    double sy = vp.viewH / vp.worldH;
    vp.scale = sx < sy ? sx : sy;
    vp.offsetX = (vp.viewW - vp.worldW * vp.scale) * 0.5;
    vp.offsetY = (vp.viewH - vp.worldH * vp.scale) * 0.5;
    return vp;
}

CGPoint PPViewportWorldToView(PPViewport vp, double wx, double wy) {
    return CGPointMake(vp.offsetX + wx * vp.scale, vp.offsetY + wy * vp.scale);
}

CGPoint PPViewportViewToWorld(PPViewport vp, double vx, double vy) {
    double s = vp.scale > 1e-9 ? vp.scale : 1.0;
    return CGPointMake((vx - vp.offsetX) / s, (vy - vp.offsetY) / s);
}

CGRect PPViewportWorldRectInView(PPViewport vp) {
    return CGRectMake(vp.offsetX, vp.offsetY, vp.worldW * vp.scale, vp.worldH * vp.scale);
}
