#import "PPTheme.h"
#import "PPAppStore.h"

NSNotificationName const PPPlayUISoundNotification = @"PPPlayUISoundNotification";

NSColor *PPColorHex(uint32_t hex, CGFloat alpha) {
    CGFloat r = (CGFloat)((hex >> 16) & 0xFF) / 255.0;
    CGFloat g = (CGFloat)((hex >> 8) & 0xFF) / 255.0;
    CGFloat b = (CGFloat)(hex & 0xFF) / 255.0;
    return [NSColor colorWithSRGBRed:r green:g blue:b alpha:alpha];
}

BOOL PPReduceMotionForMode(NSInteger mode) {
    if (mode == 1) return YES;   // Always On
    if (mode == 2) return NO;    // Off
    return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
}

@implementation PPTheme

+ (NSColor *)ink { return PPColorHex(0x070B1F, 1.0); }
+ (NSColor *)deepNavy { return PPColorHex(0x101935, 1.0); }
+ (NSColor *)panel { return PPColorHex(0x151F44, 1.0); }
+ (NSColor *)panelRaised { return PPColorHex(0x1C2956, 1.0); }
+ (NSColor *)cardBackground { return PPColorHex(0x121B3D, 1.0); }
+ (NSColor *)cyan { return PPColorHex(0x35F2FF, 1.0); }
+ (NSColor *)magenta { return PPColorHex(0xFF3D9A, 1.0); }
+ (NSColor *)lime { return PPColorHex(0xB8FF4A, 1.0); }
+ (NSColor *)amber { return PPColorHex(0xFFC857, 1.0); }
+ (NSColor *)textPrimary { return PPColorHex(0xF4F7FF, 1.0); }
+ (NSColor *)textMuted { return PPColorHex(0x9BA8C9, 1.0); }
+ (NSColor *)stroke { return [NSColor colorWithWhite:1.0 alpha:0.09]; }
+ (NSColor *)danger { return PPColorHex(0xFF5C7A, 1.0); }

+ (NSFont *)displayFontOfSize:(CGFloat)size weight:(NSFontWeight)weight {
    NSFont *base = [NSFont systemFontOfSize:size weight:weight];
    NSFontDescriptor *desc = [base.fontDescriptor fontDescriptorWithDesign:NSFontDescriptorSystemDesignRounded];
    NSFont *font = desc ? [NSFont fontWithDescriptor:desc size:size] : nil;
    return font ?: base;
}

+ (NSFont *)textFontOfSize:(CGFloat)size weight:(NSFontWeight)weight {
    NSFont *base = [NSFont systemFontOfSize:size weight:weight];
    NSFontDescriptor *desc = [base.fontDescriptor fontDescriptorWithDesign:NSFontDescriptorSystemDesignRounded];
    return desc ? ([NSFont fontWithDescriptor:desc size:size] ?: base) : base;
}

+ (NSFont *)monoFontOfSize:(CGFloat)size weight:(NSFontWeight)weight {
    return [NSFont monospacedDigitSystemFontOfSize:size weight:weight];
}

+ (NSString *)nameForMode:(PPGameMode)mode {
    switch (mode) {
        case PPGameModeClassic: return @"Classic Pong";
        case PPGameModeBreakout: return @"Brick Breaker";
        default: return @"Blitz";
    }
}

+ (NSString *)taglineForMode:(PPGameMode)mode {
    switch (mode) {
        case PPGameModeClassic: return @"First to 7. Beat the AI or a friend.";
        case PPGameModeBreakout: return @"Smash bricks. Catch power-ups.";
        default: return @"60 seconds. Stack combos.";
    }
}

+ (NSString *)difficultyName:(PPDifficulty)difficulty {
    switch (difficulty) {
        case PPDifficultyEasy: return @"Easy";
        case PPDifficultyHard: return @"Hard";
        default: return @"Normal";
    }
}

+ (NSString *)sourceName:(NSInteger)source {
    switch (source) {
        case 1: return @"Mouse";
        case 2: return @"Camera";
        default: return @"Keyboard";
    }
}

@end

#pragma mark - Drawing helpers

static CGPathRef PPCreateRoundedPath(CGRect rect, CGFloat radius) {
    CGFloat r = MIN(radius, MIN(rect.size.width, rect.size.height) * 0.5);
    return CGPathCreateWithRoundedRect(rect, r, r, NULL);
}

void PPDrawRoundedRect(CGContextRef ctx, CGRect rect, CGFloat radius,
                       NSColor *fill, NSColor *stroke, CGFloat lineWidth) {
    if (rect.size.width <= 0 || rect.size.height <= 0) return;
    CGPathRef path = PPCreateRoundedPath(rect, radius);
    if (fill) {
        CGContextAddPath(ctx, path);
        CGContextSetFillColorWithColor(ctx, fill.CGColor);
        CGContextFillPath(ctx);
    }
    if (stroke && lineWidth > 0) {
        CGContextAddPath(ctx, path);
        CGContextSetStrokeColorWithColor(ctx, stroke.CGColor);
        CGContextSetLineWidth(ctx, lineWidth);
        CGContextStrokePath(ctx);
    }
    CGPathRelease(path);
}

void PPDrawVerticalGradient(CGContextRef ctx, CGRect rect, CGFloat radius,
                            NSColor *topColor, NSColor *bottomColor) {
    if (rect.size.width <= 0 || rect.size.height <= 0) return;
    CGContextSaveGState(ctx);
    CGPathRef path = PPCreateRoundedPath(rect, radius);
    CGContextAddPath(ctx, path);
    CGContextClip(ctx);
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    NSArray *colors = @[ (id)topColor.CGColor, (id)bottomColor.CGColor ];
    CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, NULL);
    CGPoint start = CGPointMake(CGRectGetMidX(rect), CGRectGetMaxY(rect));
    CGPoint end = CGPointMake(CGRectGetMidX(rect), CGRectGetMinY(rect));
    CGContextDrawLinearGradient(ctx, gradient, start, end, 0);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(space);
    CGPathRelease(path);
    CGContextRestoreGState(ctx);
}

void PPDrawGlowRoundedRect(CGContextRef ctx, CGRect rect, CGFloat radius,
                           NSColor *fill, NSColor *glowColor, CGFloat blur) {
    if (rect.size.width <= 0 || rect.size.height <= 0) return;
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeZero, blur, glowColor.CGColor);
    PPDrawRoundedRect(ctx, rect, radius, fill, nil, 0);
    CGContextRestoreGState(ctx);
}

void PPDrawPill(CGContextRef ctx, CGRect rect, NSColor * _Nullable fill, NSColor * _Nullable stroke) {
    PPDrawRoundedRect(ctx, rect, rect.size.height * 0.5, fill, stroke, 1.0);
}

void PPDrawLogoMark(CGContextRef ctx, CGRect rect) {
    CGContextSaveGState(ctx);
    CGPathRef path = PPCreateRoundedPath(rect, rect.size.width * 0.26);
    CGContextAddPath(ctx, path);
    CGContextClip(ctx);
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    NSArray *colors = @[ (id)[PPTheme magenta].CGColor, (id)[PPTheme cyan].CGColor ];
    CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, NULL);
    CGPoint start = CGPointMake(CGRectGetMinX(rect), CGRectGetMaxY(rect));
    CGPoint end = CGPointMake(CGRectGetMaxX(rect), CGRectGetMinY(rect));
    CGContextDrawLinearGradient(ctx, gradient, start, end, 0);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(space);
    CGPathRelease(path);
    CGContextRestoreGState(ctx);

    NSColor *ink = [PPTheme ink];
    CGFloat u = rect.size.width / 24.0;
    CGContextSetFillColorWithColor(ctx, ink.CGColor);
    // Stylized paddle + ball forming a "P" pop.
    CGRect paddle = CGRectMake(CGRectGetMinX(rect) + 6.0 * u, CGRectGetMinY(rect) + 5.0 * u, 3.2 * u, 14.0 * u);
    PPDrawRoundedRect(ctx, paddle, 1.6 * u, ink, nil, 0);
    CGContextFillEllipseInRect(ctx, CGRectMake(CGRectGetMinX(rect) + 10.5 * u, CGRectGetMinY(rect) + 11.5 * u, 7.0 * u, 7.0 * u));
    CGContextSetFillColorWithColor(ctx, [NSColor whiteColor].CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(CGRectGetMinX(rect) + 12.2 * u, CGRectGetMinY(rect) + 13.0 * u, 2.2 * u, 2.2 * u));
}

void PPDrawAppBackground(CGContextRef ctx, CGSize size) {
    CGContextSaveGState(ctx);
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    NSArray *baseColors = @[ (id)PPColorHex(0x0B1230, 1.0).CGColor, (id)PPColorHex(0x070B1F, 1.0).CGColor ];
    CGGradientRef base = CGGradientCreateWithColors(space, (__bridge CFArrayRef)baseColors, NULL);
    CGContextDrawLinearGradient(ctx, base, CGPointMake(size.width * 0.5, size.height), CGPointMake(size.width * 0.5, 0), 0);
    CGGradientRelease(base);

    // Soft cyan glow in the upper right.
    NSArray *cyanColors = @[ (id)PPColorHex(0x35F2FF, 0.14).CGColor, (id)PPColorHex(0x35F2FF, 0.0).CGColor ];
    CGGradientRef cyanGrad = CGGradientCreateWithColors(space, (__bridge CFArrayRef)cyanColors, NULL);
    CGFloat r1 = MAX(size.width, size.height) * 0.55;
    CGPoint c1 = CGPointMake(size.width * 0.92, size.height * 0.95);
    CGContextDrawRadialGradient(ctx, cyanGrad, c1, 0, c1, r1, 0);
    CGGradientRelease(cyanGrad);

    // Soft magenta glow in the lower left.
    NSArray *magColors = @[ (id)PPColorHex(0xFF3D9A, 0.10).CGColor, (id)PPColorHex(0xFF3D9A, 0.0).CGColor ];
    CGGradientRef magGrad = CGGradientCreateWithColors(space, (__bridge CFArrayRef)magColors, NULL);
    CGPoint c2 = CGPointMake(size.width * 0.08, size.height * 0.05);
    CGContextDrawRadialGradient(ctx, magGrad, c2, 0, c2, r1 * 0.8, 0);
    CGGradientRelease(magGrad);

    // Fine diagonal grid, very subtle.
    CGContextSetStrokeColorWithColor(ctx, [NSColor colorWithWhite:1.0 alpha:0.022].CGColor);
    CGContextSetLineWidth(ctx, 1.0);
    CGFloat spacing = 46.0;
    for (CGFloat x = -size.height; x < size.width + size.height; x += spacing) {
        CGContextMoveToPoint(ctx, x, 0);
        CGContextAddLineToPoint(ctx, x + size.height, size.height);
    }
    CGContextStrokePath(ctx);
    CGColorSpaceRelease(space);
    CGContextRestoreGState(ctx);
}

#pragma mark - Vector icons

static void PPStrokeLine(CGContextRef ctx, CGFloat x1, CGFloat y1, CGFloat x2, CGFloat y2) {
    CGContextMoveToPoint(ctx, x1, y1);
    CGContextAddLineToPoint(ctx, x2, y2);
    CGContextStrokePath(ctx);
}

void PPDrawIcon(CGContextRef ctx, CGRect rect, PPIconType icon, NSColor *color, CGFloat lineWidth) {
    if (rect.size.width <= 1 || rect.size.height <= 1) return;
    CGContextSaveGState(ctx);
    CGFloat s = MIN(rect.size.width, rect.size.height) / 24.0;
    CGContextTranslateCTM(ctx, CGRectGetMidX(rect) - 12.0 * s, CGRectGetMidY(rect) - 12.0 * s);
    CGContextScaleCTM(ctx, s, s);
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);
    CGContextSetFillColorWithColor(ctx, color.CGColor);
    CGContextSetLineWidth(ctx, lineWidth);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);

    switch (icon) {
        case PPIconPlay: {
            CGContextMoveToPoint(ctx, 8, 5);
            CGContextAddLineToPoint(ctx, 19.5, 12);
            CGContextAddLineToPoint(ctx, 8, 19);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
            break;
        }
        case PPIconBook: {
            CGContextMoveToPoint(ctx, 4, 5.2);
            CGContextAddCurveToPoint(ctx, 7, 4.2, 10, 5.2, 12, 7.0);
            CGContextAddCurveToPoint(ctx, 14, 5.2, 17, 4.2, 20, 5.2);
            CGContextAddLineToPoint(ctx, 20, 18.6);
            CGContextAddCurveToPoint(ctx, 17, 17.6, 14, 18.6, 12, 20.4);
            CGContextAddCurveToPoint(ctx, 10, 18.6, 7, 17.6, 4, 18.6);
            CGContextClosePath(ctx);
            CGContextStrokePath(ctx);
            PPStrokeLine(ctx, 12, 7, 12, 20);
            PPStrokeLine(ctx, 7, 9.5, 9.5, 10.2);
            PPStrokeLine(ctx, 7, 13, 9.5, 13.7);
            PPStrokeLine(ctx, 14.5, 10.2, 17, 9.5);
            PPStrokeLine(ctx, 14.5, 13.7, 17, 13);
            break;
        }
        case PPIconGear: {
            CGContextAddArc(ctx, 12, 12, 4.2, 0, M_PI * 2.0, 0);
            CGContextStrokePath(ctx);
            CGContextAddArc(ctx, 12, 12, 1.7, 0, M_PI * 2.0, 0);
            CGContextFillPath(ctx);
            for (int i = 0; i < 8; i++) {
                CGFloat a = (CGFloat)i * (CGFloat)M_PI / 4.0;
                PPStrokeLine(ctx, 12 + cos(a) * 6.4, 12 + sin(a) * 6.4,
                             12 + cos(a) * 9.2, 12 + sin(a) * 9.2);
            }
            break;
        }
        case PPIconSpeakerOn:
        case PPIconSpeakerOff: {
            CGContextMoveToPoint(ctx, 3.5, 9.2);
            CGContextAddLineToPoint(ctx, 7.5, 9.2);
            CGContextAddLineToPoint(ctx, 12.5, 5.0);
            CGContextAddLineToPoint(ctx, 12.5, 19.0);
            CGContextAddLineToPoint(ctx, 7.5, 14.8);
            CGContextAddLineToPoint(ctx, 3.5, 14.8);
            CGContextClosePath(ctx);
            CGContextStrokePath(ctx);
            if (icon == PPIconSpeakerOn) {
                CGContextAddArc(ctx, 13, 12, 3.4, -0.85, 0.85, 0);
                CGContextStrokePath(ctx);
                CGContextAddArc(ctx, 13, 12, 6.4, -0.85, 0.85, 0);
                CGContextStrokePath(ctx);
            } else {
                PPStrokeLine(ctx, 15.5, 9.2, 20.5, 14.8);
                PPStrokeLine(ctx, 20.5, 9.2, 15.5, 14.8);
            }
            break;
        }
        case PPIconCamera: {
            PPDrawRoundedRect(ctx, CGRectMake(3.0, 6.0, 18.0, 12.5), 3.0, nil, color, lineWidth);
            CGContextMoveToPoint(ctx, 8.0, 18.5);
            CGContextAddLineToPoint(ctx, 9.6, 20.8);
            CGContextAddLineToPoint(ctx, 14.4, 20.8);
            CGContextAddLineToPoint(ctx, 16.0, 18.5);
            CGContextStrokePath(ctx);
            CGContextAddArc(ctx, 12, 12.2, 3.6, 0, M_PI * 2.0, 0);
            CGContextStrokePath(ctx);
            CGContextAddArc(ctx, 12, 12.2, 1.2, 0, M_PI * 2.0, 0);
            CGContextFillPath(ctx);
            break;
        }
        case PPIconKeyboard: {
            PPDrawRoundedRect(ctx, CGRectMake(2.5, 5.5, 19.0, 13.0), 2.8, nil, color, lineWidth);
            static const CGFloat kx[4] = { 6.2, 10.0, 13.8, 17.6 };
            for (int r = 0; r < 2; r++) {
                for (int i = 0; i < 4; i++) {
                    CGContextFillEllipseInRect(ctx, CGRectMake(kx[i] - 0.9, 13.0 - r * 3.1 - 0.9, 1.8, 1.8));
                }
            }
            PPStrokeLine(ctx, 8, 7.8, 16, 7.8);
            break;
        }
        case PPIconMouse: {
            PPDrawRoundedRect(ctx, CGRectMake(7.0, 3.0, 10.0, 18.0), 5.0, nil, color, lineWidth);
            PPStrokeLine(ctx, 12, 14.5, 12, 19.5);
            PPStrokeLine(ctx, 7.5, 14.5, 16.5, 14.5);
            break;
        }
        case PPIconTrophy: {
            CGContextMoveToPoint(ctx, 7.5, 4.5);
            CGContextAddLineToPoint(ctx, 16.5, 4.5);
            CGContextAddLineToPoint(ctx, 16.0, 11.5);
            CGContextAddCurveToPoint(ctx, 15.5, 15.0, 13.8, 16.0, 12.0, 16.3);
            CGContextAddCurveToPoint(ctx, 10.2, 16.0, 8.5, 15.0, 8.0, 11.5);
            CGContextClosePath(ctx);
            CGContextStrokePath(ctx);
            CGContextAddArc(ctx, 6.8, 9.8, 3.0, M_PI * 0.5, M_PI * 1.5, 0);
            CGContextStrokePath(ctx);
            CGContextAddArc(ctx, 17.2, 9.8, 3.0, -M_PI * 0.5, M_PI * 0.5, 1);
            CGContextStrokePath(ctx);
            PPStrokeLine(ctx, 12, 16.3, 12, 19.8);
            PPStrokeLine(ctx, 8.0, 20.0, 16.0, 20.0);
            PPStrokeLine(ctx, 9.8, 17.8, 14.2, 17.8);
            break;
        }
        case PPIconPause: {
            PPDrawRoundedRect(ctx, CGRectMake(6.5, 5.0, 3.6, 14.0), 1.6, color, nil, 0);
            PPDrawRoundedRect(ctx, CGRectMake(13.9, 5.0, 3.6, 14.0), 1.6, color, nil, 0);
            break;
        }
        case PPIconRestart: {
            CGContextAddArc(ctx, 12, 12, 7.2, -M_PI * 0.25, M_PI * 1.35, 0);
            CGContextStrokePath(ctx);
            CGContextMoveToPoint(ctx, 17.0, 4.6);
            CGContextAddLineToPoint(ctx, 17.8, 8.6);
            CGContextAddLineToPoint(ctx, 13.8, 8.0);
            CGContextStrokePath(ctx);
            break;
        }
        case PPIconBack: {
            PPStrokeLine(ctx, 19, 12, 5, 12);
            CGContextMoveToPoint(ctx, 11, 6);
            CGContextAddLineToPoint(ctx, 5, 12);
            CGContextAddLineToPoint(ctx, 11, 18);
            CGContextStrokePath(ctx);
            break;
        }
        case PPIconCheck: {
            CGContextMoveToPoint(ctx, 5, 12.4);
            CGContextAddLineToPoint(ctx, 10, 17.4);
            CGContextAddLineToPoint(ctx, 19.2, 7.0);
            CGContextStrokePath(ctx);
            break;
        }
        case PPIconLock: {
            PPDrawRoundedRect(ctx, CGRectMake(5.0, 4.0, 14.0, 10.8), 2.6, nil, color, lineWidth);
            CGContextAddArc(ctx, 12, 14.8, 3.8, 0, M_PI, 0);
            CGContextStrokePath(ctx);
            CGContextFillEllipseInRect(ctx, CGRectMake(10.8, 8.6, 2.4, 2.4));
            PPStrokeLine(ctx, 12, 9.8, 12, 11.8);
            break;
        }
        case PPIconBolt: {
            CGContextMoveToPoint(ctx, 13.2, 2.5);
            CGContextAddLineToPoint(ctx, 5.0, 13.8);
            CGContextAddLineToPoint(ctx, 11.0, 13.8);
            CGContextAddLineToPoint(ctx, 9.0, 21.5);
            CGContextAddLineToPoint(ctx, 19.0, 10.0);
            CGContextAddLineToPoint(ctx, 13.0, 10.0);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
            break;
        }
        case PPIconBrick: {
            PPDrawRoundedRect(ctx, CGRectMake(3.0, 5.0, 18.0, 14.0), 2.0, nil, color, lineWidth);
            PPStrokeLine(ctx, 3.5, 9.7, 20.5, 9.7);
            PPStrokeLine(ctx, 3.5, 14.3, 20.5, 14.3);
            PPStrokeLine(ctx, 9.0, 14.3, 9.0, 19.0);
            PPStrokeLine(ctx, 15.0, 14.3, 15.0, 19.0);
            PPStrokeLine(ctx, 12.0, 5.0, 12.0, 9.7);
            PPStrokeLine(ctx, 6.0, 9.7, 6.0, 14.3);
            PPStrokeLine(ctx, 18.0, 9.7, 18.0, 14.3);
            break;
        }
        case PPIconTarget: {
            CGContextAddArc(ctx, 12, 12, 8.4, 0, M_PI * 2.0, 0);
            CGContextStrokePath(ctx);
            CGContextAddArc(ctx, 12, 12, 4.6, 0, M_PI * 2.0, 0);
            CGContextStrokePath(ctx);
            CGContextFillEllipseInRect(ctx, CGRectMake(10.4, 10.4, 3.2, 3.2));
            break;
        }
        case PPIconPong: {
            PPDrawRoundedRect(ctx, CGRectMake(4.0, 6.5, 2.8, 11.0), 1.3, color, nil, 0);
            PPDrawRoundedRect(ctx, CGRectMake(17.2, 8.0, 2.8, 11.0), 1.3, color, nil, 0);
            CGContextFillEllipseInRect(ctx, CGRectMake(10.4, 10.8, 3.6, 3.6));
            break;
        }
        case PPIconClose: {
            PPStrokeLine(ctx, 6, 6, 18, 18);
            PPStrokeLine(ctx, 18, 6, 6, 18);
            break;
        }
        case PPIconWarning: {
            CGContextMoveToPoint(ctx, 12, 3.5);
            CGContextAddLineToPoint(ctx, 21.5, 20.0);
            CGContextAddLineToPoint(ctx, 2.5, 20.0);
            CGContextClosePath(ctx);
            CGContextStrokePath(ctx);
            PPStrokeLine(ctx, 12, 9.0, 12, 14.2);
            CGContextFillEllipseInRect(ctx, CGRectMake(11.0, 16.0, 2.0, 2.0));
            break;
        }
        case PPIconArrowUpDown: {
            PPStrokeLine(ctx, 8.5, 5.5, 8.5, 18.5);
            CGContextMoveToPoint(ctx, 5.2, 9.0);
            CGContextAddLineToPoint(ctx, 8.5, 5.5);
            CGContextAddLineToPoint(ctx, 11.8, 9.0);
            CGContextStrokePath(ctx);
            PPStrokeLine(ctx, 15.5, 5.5, 15.5, 18.5);
            CGContextMoveToPoint(ctx, 12.2, 15.0);
            CGContextAddLineToPoint(ctx, 15.5, 18.5);
            CGContextAddLineToPoint(ctx, 18.8, 15.0);
            CGContextStrokePath(ctx);
            break;
        }
        case PPIconArrowLeftRight: {
            PPStrokeLine(ctx, 5.5, 8.5, 18.5, 8.5);
            CGContextMoveToPoint(ctx, 9.0, 5.2);
            CGContextAddLineToPoint(ctx, 5.5, 8.5);
            CGContextAddLineToPoint(ctx, 9.0, 11.8);
            CGContextStrokePath(ctx);
            PPStrokeLine(ctx, 5.5, 15.5, 18.5, 15.5);
            CGContextMoveToPoint(ctx, 15.0, 12.2);
            CGContextAddLineToPoint(ctx, 18.5, 15.5);
            CGContextAddLineToPoint(ctx, 15.0, 18.8);
            CGContextStrokePath(ctx);
            break;
        }
        case PPIconArrowRight: {
            PPStrokeLine(ctx, 5, 12, 19, 12);
            CGContextMoveToPoint(ctx, 13, 6);
            CGContextAddLineToPoint(ctx, 19, 12);
            CGContextAddLineToPoint(ctx, 13, 18);
            CGContextStrokePath(ctx);
            break;
        }
        case PPIconSparkle: {
            CGContextMoveToPoint(ctx, 12, 3);
            CGContextAddCurveToPoint(ctx, 12.6, 9.4, 14.6, 11.4, 21, 12);
            CGContextAddCurveToPoint(ctx, 14.6, 12.6, 12.6, 14.6, 12, 21);
            CGContextAddCurveToPoint(ctx, 11.4, 14.6, 9.4, 12.6, 3, 12);
            CGContextAddCurveToPoint(ctx, 9.4, 11.4, 11.4, 9.4, 12, 3);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
            break;
        }
    }
    CGContextRestoreGState(ctx);
}

void PPDrawModeArt(CGContextRef ctx, CGRect rect, PPGameMode mode, BOOL selected) {
    if (rect.size.width < 20 || rect.size.height < 20) return;
    CGContextSaveGState(ctx);
    CGPathRef clip = PPCreateRoundedPath(rect, 14);
    CGContextAddPath(ctx, clip);
    CGContextClip(ctx);

    PPDrawVerticalGradient(ctx, rect, 14,
                           PPColorHex(0x0D1738, 1.0), PPColorHex(0x080D24, 1.0));

    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    NSColor *accentA = (mode == PPGameModeClassic) ? [PPTheme cyan]
                     : (mode == PPGameModeBreakout) ? [PPTheme magenta] : [PPTheme amber];
    NSColor *accentB = (mode == PPGameModeBreakout) ? [PPTheme cyan] : [PPTheme magenta];
    NSArray *gA = @[ (id)[accentA colorWithAlphaComponent:(selected ? 0.22 : 0.10)].CGColor,
                     (id)[accentA colorWithAlphaComponent:0.0].CGColor ];
    CGGradientRef gradA = CGGradientCreateWithColors(space, (__bridge CFArrayRef)gA, NULL);
    CGPoint cA = CGPointMake(CGRectGetMinX(rect) + rect.size.width * 0.15, CGRectGetMaxY(rect) - rect.size.height * 0.2);
    CGContextDrawRadialGradient(ctx, gradA, cA, 0, cA, rect.size.width * 0.65, 0);
    CGGradientRelease(gradA);
    NSArray *gB = @[ (id)[accentB colorWithAlphaComponent:(selected ? 0.16 : 0.07)].CGColor,
                     (id)[accentB colorWithAlphaComponent:0.0].CGColor ];
    CGGradientRef gradB = CGGradientCreateWithColors(space, (__bridge CFArrayRef)gB, NULL);
    CGPoint cB = CGPointMake(CGRectGetMaxX(rect) - rect.size.width * 0.12, CGRectGetMinY(rect) + rect.size.height * 0.2);
    CGContextDrawRadialGradient(ctx, gradB, cB, 0, cB, rect.size.width * 0.55, 0);
    CGGradientRelease(gradB);
    CGColorSpaceRelease(space);

    // Virtual 260 x 86 canvas, aspect-fit centered.
    CGFloat s = MIN(rect.size.width / 260.0, rect.size.height / 86.0);
    CGContextTranslateCTM(ctx, CGRectGetMidX(rect) - 130.0 * s, CGRectGetMidY(rect) - 43.0 * s);
    CGContextScaleCTM(ctx, s, s);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);

    NSColor *cyan = [PPTheme cyan];
    NSColor *magenta = [PPTheme magenta];
    NSColor *amber = [PPTheme amber];
    NSColor *lime = [PPTheme lime];

    if (mode == PPGameModeClassic) {
        // Center line.
        CGContextSetStrokeColorWithColor(ctx, [NSColor colorWithWhite:1.0 alpha:0.18].CGColor);
        CGContextSetLineWidth(ctx, 1.6);
        CGContextSetLineDash(ctx, 0, (CGFloat[]){ 4.0, 7.0 }, 2);
        CGContextMoveToPoint(ctx, 130, 8);
        CGContextAddLineToPoint(ctx, 130, 78);
        CGContextStrokePath(ctx);
        CGContextSetLineDash(ctx, 0, NULL, 0);

        // Left paddle.
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 9.0, [cyan colorWithAlphaComponent:0.75].CGColor);
        PPDrawRoundedRect(ctx, CGRectMake(20, 20, 7, 42), 3.5, cyan, nil, 0);
        CGContextRestoreGState(ctx);
        CGContextSetFillColorWithColor(ctx, [NSColor colorWithWhite:1.0 alpha:0.5].CGColor);
        PPDrawRoundedRect(ctx, CGRectMake(22, 24, 2, 34), 1.0, [NSColor colorWithWhite:1.0 alpha:0.45], nil, 0);

        // Right paddle (AI / P2).
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 9.0, [magenta colorWithAlphaComponent:0.7].CGColor);
        PPDrawRoundedRect(ctx, CGRectMake(233, 29, 7, 42), 3.5, magenta, nil, 0);
        CGContextRestoreGState(ctx);
        PPDrawRoundedRect(ctx, CGRectMake(235, 33, 2, 34), 1.0, [NSColor colorWithWhite:1.0 alpha:0.4], nil, 0);

        // Ball + fading trail.
        CGContextSetFillColorWithColor(ctx, [cyan colorWithAlphaComponent:0.18].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(101, 39, 6, 6));
        CGContextSetFillColorWithColor(ctx, [cyan colorWithAlphaComponent:0.36].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(112, 42.5, 7.5, 7.5));
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 10.0, [NSColor colorWithWhite:1.0 alpha:0.85].CGColor);
        CGContextSetFillColorWithColor(ctx, [NSColor whiteColor].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(128, 44, 10, 10));
        CGContextRestoreGState(ctx);
        // Little score dots.
        for (int i = 0; i < 3; i++) {
            CGContextSetFillColorWithColor(ctx, [cyan colorWithAlphaComponent:(i == 0 ? 0.95 : 0.35)].CGColor);
            CGContextFillEllipseInRect(ctx, CGRectMake(112 + i * 10, 74, 4, 4));
            CGContextSetFillColorWithColor(ctx, [magenta colorWithAlphaComponent:(i == 0 ? 0.95 : 0.35)].CGColor);
            CGContextFillEllipseInRect(ctx, CGRectMake(138 + i * 10, 74, 4, 4));
        }
    } else if (mode == PPGameModeBreakout) {
        NSArray<NSColor *> *rowColors = @[ cyan, magenta, amber, lime ];
        for (int row = 0; row < 3; row++) {
            int cols = (row == 2) ? 5 : 6;
            CGFloat startX = (row == 0) ? 46 : ((row == 1) ? 39 : 58);
            for (int col = 0; col < cols; col++) {
                CGRect b = CGRectMake(startX + col * 29.0, 58.0 - row * 12.5, 25.0, 8.5);
                NSColor *c = rowColors[(row + col) % rowColors.count];
                PPDrawRoundedRect(ctx, b, 2.2, [c colorWithAlphaComponent:0.88], nil, 0);
                PPDrawRoundedRect(ctx, CGRectInset(b, 2.0, 1.8), 1.0,
                                  [NSColor colorWithWhite:1.0 alpha:0.22], nil, 0);
            }
        }
        // Crack marks on an armored brick.
        CGContextSetStrokeColorWithColor(ctx, [NSColor colorWithWhite:1.0 alpha:0.55].CGColor);
        CGContextSetLineWidth(ctx, 1.2);
        CGContextMoveToPoint(ctx, 109, 63.5);
        CGContextAddLineToPoint(ctx, 112, 60.5);
        CGContextAddLineToPoint(ctx, 109.5, 58.5);
        CGContextStrokePath(ctx);

        // Paddle.
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 9.0, [magenta colorWithAlphaComponent:0.75].CGColor);
        PPDrawRoundedRect(ctx, CGRectMake(92, 10, 76, 7), 3.5, magenta, nil, 0);
        CGContextRestoreGState(ctx);
        PPDrawRoundedRect(ctx, CGRectMake(96, 12, 68, 2), 1.0, [NSColor colorWithWhite:1.0 alpha:0.4], nil, 0);

        // Ball + trail heading up to the bricks.
        CGContextSetFillColorWithColor(ctx, [cyan colorWithAlphaComponent:0.22].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(141, 26, 5, 5));
        CGContextSetFillColorWithColor(ctx, [cyan colorWithAlphaComponent:0.42].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(146, 31, 6.5, 6.5));
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 9.0, [cyan colorWithAlphaComponent:0.8].CGColor);
        CGContextSetFillColorWithColor(ctx, [NSColor whiteColor].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(151.5, 36.5, 9, 9));
        CGContextRestoreGState(ctx);
        // Tiny power-up capsule.
        PPDrawRoundedRect(ctx, CGRectMake(212, 34, 24, 10), 5.0, [lime colorWithAlphaComponent:0.85], nil, 0);
        PPDrawRoundedRect(ctx, CGRectMake(218, 37.5, 12, 3), 1.5, PPColorHex(0x0A1230, 0.85), nil, 0);
    } else {
        // Blitz: player paddle, arcing trajectory, targets on the right wall.
        CGContextSetStrokeColorWithColor(ctx, [NSColor colorWithWhite:1.0 alpha:0.14].CGColor);
        CGContextSetLineWidth(ctx, 2.0);
        CGContextMoveToPoint(ctx, 242, 8);
        CGContextAddLineToPoint(ctx, 242, 78);
        CGContextStrokePath(ctx);

        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 9.0, [cyan colorWithAlphaComponent:0.75].CGColor);
        PPDrawRoundedRect(ctx, CGRectMake(18, 26, 7, 40), 3.5, cyan, nil, 0);
        CGContextRestoreGState(ctx);
        PPDrawRoundedRect(ctx, CGRectMake(20, 30, 2, 32), 1.0, [NSColor colorWithWhite:1.0 alpha:0.4], nil, 0);

        // Sensor zones.
        NSArray<NSColor *> *zoneColors = @[ cyan, amber, magenta ];
        CGFloat zoneY[3] = { 17, 39, 61 };
        for (int i = 0; i < 3; i++) {
            NSColor *zc = zoneColors[i];
            CGContextSaveGState(ctx);
            CGContextSetShadowWithColor(ctx, CGSizeZero, 8.0, [zc colorWithAlphaComponent:0.7].CGColor);
            PPDrawRoundedRect(ctx, CGRectMake(231, zoneY[i], 12, 16), 4.0, zc, nil, 0);
            CGContextRestoreGState(ctx);
            PPDrawRoundedRect(ctx, CGRectMake(234.5, zoneY[i] + 3, 5, 10), 2.0,
                              [NSColor colorWithWhite:1.0 alpha:0.35], nil, 0);
        }

        // Dashed predicted path to the top zone.
        CGContextSetStrokeColorWithColor(ctx, [amber colorWithAlphaComponent:0.5].CGColor);
        CGContextSetLineWidth(ctx, 1.6);
        CGContextSetLineDash(ctx, 0, (CGFloat[]){ 3.5, 5.5 }, 2);
        CGContextMoveToPoint(ctx, 78, 30);
        CGContextAddCurveToPoint(ctx, 130, 34, 178, 58, 228, 69);
        CGContextStrokePath(ctx);
        CGContextSetLineDash(ctx, 0, NULL, 0);

        // Ball with trail.
        CGContextSetFillColorWithColor(ctx, [amber colorWithAlphaComponent:0.22].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(169, 51, 5.5, 5.5));
        CGContextSetFillColorWithColor(ctx, [amber colorWithAlphaComponent:0.45].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(178, 55, 6.5, 6.5));
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 9.0, [NSColor colorWithWhite:1.0 alpha:0.85].CGColor);
        CGContextSetFillColorWithColor(ctx, [NSColor whiteColor].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(188, 59, 9.5, 9.5));
        CGContextRestoreGState(ctx);

        // Sparkles around the wall targets.
        CGContextSetFillColorWithColor(ctx, [amber colorWithAlphaComponent:0.85].CGColor);
        for (int i = 0; i < 3; i++) {
            CGContextFillEllipseInRect(ctx, CGRectMake(222 + i * 6, 21 + i * 22, 2.4, 2.4));
        }
    }
    CGPathRelease(clip);
    CGContextRestoreGState(ctx);
}
