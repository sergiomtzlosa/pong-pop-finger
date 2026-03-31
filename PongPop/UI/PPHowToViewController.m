#import "PPHowToViewController.h"
#import "PPControls.h"
#import "PPTheme.h"
#import "PPScrollPage.h"

static void PPHowToDrawText(NSString *text, CGRect rect, NSFont *font, NSColor *color,
                            NSTextAlignment alignment, NSLineBreakMode lineBreak, CGFloat kern,
                            CGFloat lineSpacing) {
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

static void PPHowToDrawTextCenteredY(NSString *text, CGRect rect, NSFont *font, NSColor *color,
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

/// Shrinks a single-line font until `text` fits `width` (down to `minSize`).
static NSFont *PPHowToFittedTextFont(NSString *text, CGFloat width, CGFloat preferredSize,
                                     CGFloat minSize, NSFontWeight weight, CGFloat kern) {
    for (CGFloat size = preferredSize; size >= minSize; size -= 0.5) {
        NSFont *font = [PPTheme textFontOfSize:size weight:weight];
        NSDictionary *attrs = @{ NSFontAttributeName: font, NSKernAttributeName: @(kern) };
        CGFloat w = [text boundingRectWithSize:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)
                                       options:NSStringDrawingUsesLineFragmentOrigin
                                    attributes:attrs].size.width;
        if (w <= width) return font;
    }
    return [PPTheme textFontOfSize:minSize weight:weight];
}

static void PPHowToDrawPanel(CGContextRef ctx, CGRect bounds, NSColor *accent) {
    CGRect r = CGRectInset(bounds, 1.0, 1.0);
    if (r.size.width < 12.0 || r.size.height < 12.0) return;
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0.0, -8.0), 24.0, PPColorHex(0x000000, 0.35).CGColor);
    PPDrawVerticalGradient(ctx, r, 20.0, PPColorHex(0x16234D, 0.95), PPColorHex(0x0D1636, 0.95));
    CGContextRestoreGState(ctx);
    PPDrawRoundedRect(ctx, CGRectInset(r, 0.5, 0.5), 19.5, nil,
                      [accent ?: [PPTheme cyan] colorWithAlphaComponent:0.22], 1.1);
}

#pragma mark - Control card

@interface PPHowToCardView : NSView
@property (nonatomic, assign) PPIconType icon;
@property (nonatomic, copy) NSString *titleText;
@property (nonatomic, copy) NSString *subtitleText;
@property (nonatomic, strong) NSColor *accent;
@property (nonatomic, copy) NSArray<NSArray<NSString *> *> *rows;
- (instancetype)initWithIcon:(PPIconType)icon
                       title:(NSString *)title
                    subtitle:(NSString *)subtitle
                      accent:(NSColor *)accent
                        rows:(NSArray<NSArray<NSString *> *> *)rows;
@end

@implementation PPHowToCardView

- (instancetype)initWithIcon:(PPIconType)icon
                       title:(NSString *)title
                    subtitle:(NSString *)subtitle
                      accent:(NSColor *)accent
                        rows:(NSArray<NSArray<NSString *> *> *)rows {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        _icon = icon;
        _titleText = [title copy];
        _subtitleText = [subtitle copy];
        _accent = accent;
        _rows = rows;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.accessibilityRole = NSAccessibilityGroupRole;
        self.accessibilityLabel = [NSString stringWithFormat:@"%@ controls. %@", title, subtitle];
    }
    return self;
}

- (void)drawMiniArenaInRect:(CGRect)r vertical:(BOOL)vertical accent:(NSColor *)accent {
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    PPDrawRoundedRect(ctx, r, 10.0, PPColorHex(0x09112C, 0.95), PPColorHex(0xFFFFFF, 0.09), 1.0);
    CGContextSaveGState(ctx);
    CGPathRef clip = CGPathCreateWithRoundedRect(CGRectInset(r, 1.5, 1.5), 9.0, 9.0, NULL);
    CGContextAddPath(ctx, clip);
    CGContextClip(ctx);
    // Subtle dot grid.
    CGContextSetFillColorWithColor(ctx, PPColorHex(0xA9C4FF, 0.12).CGColor);
    for (CGFloat gy = r.origin.y + 8.0; gy < CGRectGetMaxY(r) - 3.0; gy += 9.0) {
        for (CGFloat gx = r.origin.x + 8.0; gx < CGRectGetMaxX(r) - 3.0; gx += 9.0) {
            CGContextFillEllipseInRect(ctx, CGRectMake(gx - 0.7, gy - 0.7, 1.4, 1.4));
        }
    }
    CGContextRestoreGState(ctx);
    CGPathRelease(clip);

    CGPoint mid = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
    // Dashed centre line.
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, PPColorHex(0xFFFFFF, 0.14).CGColor);
    CGContextSetLineWidth(ctx, 1.2);
    CGFloat dash[2] = { 4.0, 5.0 };
    CGContextSetLineDash(ctx, 0, dash, 2);
    if (vertical) {
        CGContextMoveToPoint(ctx, mid.x, r.origin.y + 6.0);
        CGContextAddLineToPoint(ctx, mid.x, CGRectGetMaxY(r) - 6.0);
    } else {
        CGContextMoveToPoint(ctx, r.origin.x + 6.0, mid.y);
        CGContextAddLineToPoint(ctx, CGRectGetMaxX(r) - 6.0, mid.y);
    }
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);

    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    if (vertical) {
        // Paddle on the left + vertical double arrow.
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 6.0, [accent colorWithAlphaComponent:0.7].CGColor);
        PPDrawRoundedRect(ctx, CGRectMake(r.origin.x + 10.0, mid.y - 12.0, 5.0, 24.0), 2.5, accent, nil, 0);
        CGContextRestoreGState(ctx);
        CGFloat ax = r.origin.x + 25.0;
        CGFloat top = mid.y + 15.0, bot = mid.y - 15.0;
        CGContextSetStrokeColorWithColor(ctx, PPColorHex(0xF4F7FF, 0.9).CGColor);
        CGContextSetLineWidth(ctx, 1.8);
        CGContextMoveToPoint(ctx, ax, bot + 4.0);
        CGContextAddLineToPoint(ctx, ax, top - 4.0);
        CGContextStrokePath(ctx);
        CGContextMoveToPoint(ctx, ax - 4.0, top - 5.0);
        CGContextAddLineToPoint(ctx, ax, top);
        CGContextAddLineToPoint(ctx, ax + 4.0, top - 5.0);
        CGContextStrokePath(ctx);
        CGContextMoveToPoint(ctx, ax - 4.0, bot + 5.0);
        CGContextAddLineToPoint(ctx, ax, bot);
        CGContextAddLineToPoint(ctx, ax + 4.0, bot + 5.0);
        CGContextStrokePath(ctx);
        CGContextSetFillColorWithColor(ctx, PPColorHex(0xF4F7FF, 0.95).CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(ax - 2.2, mid.y - 2.2, 4.4, 4.4));
        // Ball.
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 6.0, PPColorHex(0x35F2FF, 0.8).CGColor);
        CGContextSetFillColorWithColor(ctx, [NSColor whiteColor].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(r.origin.x + r.size.width * 0.68 - 3.5, mid.y + 4.0 - 3.5, 7.0, 7.0));
        CGContextRestoreGState(ctx);
    } else {
        // Paddle at the bottom + horizontal double arrow.
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 6.0, [accent colorWithAlphaComponent:0.7].CGColor);
        PPDrawRoundedRect(ctx, CGRectMake(mid.x - 17.0, r.origin.y + 9.0, 34.0, 5.0), 2.5, accent, nil, 0);
        CGContextRestoreGState(ctx);
        CGFloat ay = r.origin.y + 25.0;
        CGFloat left = mid.x - 19.0, right = mid.x + 19.0;
        CGContextSetStrokeColorWithColor(ctx, PPColorHex(0xF4F7FF, 0.9).CGColor);
        CGContextSetLineWidth(ctx, 1.8);
        CGContextMoveToPoint(ctx, left + 4.0, ay);
        CGContextAddLineToPoint(ctx, right - 4.0, ay);
        CGContextStrokePath(ctx);
        CGContextMoveToPoint(ctx, left + 5.0, ay + 4.0);
        CGContextAddLineToPoint(ctx, left, ay);
        CGContextAddLineToPoint(ctx, left + 5.0, ay - 4.0);
        CGContextStrokePath(ctx);
        CGContextMoveToPoint(ctx, right - 5.0, ay + 4.0);
        CGContextAddLineToPoint(ctx, right, ay);
        CGContextAddLineToPoint(ctx, right - 5.0, ay - 4.0);
        CGContextStrokePath(ctx);
        CGContextSetFillColorWithColor(ctx, PPColorHex(0xF4F7FF, 0.95).CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(mid.x - 2.2, ay - 2.2, 4.4, 4.4));
        // Ball.
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 6.0, PPColorHex(0x35F2FF, 0.8).CGColor);
        CGContextSetFillColorWithColor(ctx, [NSColor whiteColor].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(mid.x + 5.0 - 3.5, r.origin.y + r.size.height * 0.68 - 3.5, 7.0, 7.0));
        CGContextRestoreGState(ctx);
    }
    CGContextSetLineCap(ctx, kCGLineCapButt);
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGRect bounds = self.bounds;
    if (bounds.size.width < 60.0 || bounds.size.height < 120.0) return;
    PPHowToDrawPanel(ctx, bounds, self.accent);

    CGRect body = CGRectInset(bounds, 1.0, 1.0);
    CGFloat left = CGRectGetMinX(body) + 16.0;
    CGFloat right = CGRectGetMaxX(body) - 16.0;
    CGFloat top = CGRectGetMaxY(body);
    CGFloat usableW = right - left;

    // Header: icon tile + title + subtitle.
    CGRect tile = CGRectMake(left, top - 16.0 - 42.0, 42.0, 42.0);
    PPDrawRoundedRect(ctx, tile, 12.0, [self.accent colorWithAlphaComponent:0.16],
                      [self.accent colorWithAlphaComponent:0.50], 1.2);
    PPDrawIcon(ctx, CGRectInset(tile, 9.0, 9.0), self.icon, self.accent, 2.0);
    PPHowToDrawTextCenteredY(self.titleText,
                             CGRectMake(CGRectGetMaxX(tile) + 11.0, top - 16.0 - 25.0, usableW - 53.0, 26.0),
                             [PPTheme displayFontOfSize:20.0 weight:NSFontWeightBold], [PPTheme textPrimary],
                             NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 0.0);
    PPHowToDrawTextCenteredY(self.subtitleText,
                             CGRectMake(CGRectGetMaxX(tile) + 11.0, top - 16.0 - 42.0, usableW - 53.0, 16.0),
                             [PPTheme textFontOfSize:10.5 weight:NSFontWeightBold], self.accent,
                             NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 1.0);

    // Diagram: two mini arenas with axis arrows.
    CGFloat diaTop = top - 72.0;
    CGFloat gap = 14.0;
    CGFloat miniW = floor((usableW - gap) * 0.5);
    CGFloat miniH = 60.0;
    CGRect mini1 = CGRectMake(left, diaTop - miniH, miniW, miniH);
    CGRect mini2 = CGRectMake(left + miniW + gap, diaTop - miniH, usableW - miniW - gap, miniH);
    [self drawMiniArenaInRect:mini1 vertical:YES accent:self.accent];
    [self drawMiniArenaInRect:mini2 vertical:NO accent:[PPTheme magenta]];
    PPHowToDrawTextCenteredY(@"↕ UP / DOWN", CGRectMake(mini1.origin.x, diaTop - miniH - 17.0, mini1.size.width, 14.0),
                             [PPTheme textFontOfSize:9.5 weight:NSFontWeightBold], [PPTheme textMuted],
                             NSTextAlignmentCenter, NSLineBreakByTruncatingTail, 0.6);
    PPHowToDrawTextCenteredY(@"↔ LEFT / RIGHT", CGRectMake(mini2.origin.x, diaTop - miniH - 17.0, mini2.size.width, 14.0),
                             [PPTheme textFontOfSize:9.5 weight:NSFontWeightBold], [PPTheme textMuted],
                             NSTextAlignmentCenter, NSLineBreakByTruncatingTail, 0.6);

    // Rows.
    CGFloat rowTop = diaTop - miniH - 34.0;
    CGFloat rowH = 29.0;
    for (NSUInteger i = 0; i < self.rows.count; i++) {
        NSArray<NSString *> *row = self.rows[i];
        if (row.count < 2) continue;
        CGFloat y = rowTop - (CGFloat)i * rowH;
        if (y - rowH < CGRectGetMinY(body) + 2.0) break;
        PPHowToDrawTextCenteredY(row[0], CGRectMake(left, y - 12.0, usableW, 12.0),
                                 PPHowToFittedTextFont(row[0], usableW, 9.5, 8.5, NSFontWeightBold, 1.1),
                                 [PPTheme textMuted],
                                 NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 1.1);
        PPHowToDrawTextCenteredY(row[1], CGRectMake(left, y - 27.0, usableW, 17.0),
                                 PPHowToFittedTextFont(row[1], usableW, 12.5, 10.0, NSFontWeightSemibold, 0.0),
                                 [PPTheme textPrimary],
                                 NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 0.0);
    }
}

@end

#pragma mark - Shortcuts table

@interface PPShortcutsView : NSView
@property (nonatomic, copy) NSArray<NSArray<NSString *> *> *rows;
@end

@implementation PPShortcutsView
- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.accessibilityRole = NSAccessibilityGroupRole;
        _rows = @[
            @[ @"Space", @"Serve or launch immediately. Also resumes from pause." ],
            @[ @"Esc  or  P", @"Pause or resume the match." ],
            @[ @"R", @"Restart the match — available from pause or game over." ],
            @[ @"M", @"Mute or unmute all game audio." ],
            @[ @"Cmd + ,", @"Open Settings from anywhere." ],
            @[ @"Tab  ·  Shift+Tab  ·  Return", @"Move focus between controls, then activate." ],
            @[ @"Ctrl+Cmd+F  ·  Cmd+W  ·  Cmd+Q", @"Enter full screen · close the window · quit." ],
        ];
        NSMutableString *ax = [NSMutableString stringWithString:@"Keyboard shortcuts. "];
        for (NSArray<NSString *> *row in _rows) {
            if (row.count >= 2) [ax appendFormat:@"%@: %@ ", row[0], row[1]];
        }
        self.accessibilityLabel = ax;
    }
    return self;
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGRect bounds = self.bounds;
    if (bounds.size.width < 100.0) return;
    PPHowToDrawPanel(ctx, bounds, [PPTheme cyan]);
    CGFloat left = CGRectGetMinX(bounds) + 22.0;
    CGFloat right = CGRectGetMaxX(bounds) - 22.0;
    CGFloat top = CGRectGetMaxY(bounds) - 12.0;
    CGFloat keyW = MIN(228.0, floor((right - left) * 0.40));
    CGFloat rowH = 30.0;
    for (NSUInteger i = 0; i < self.rows.count; i++) {
        NSArray<NSString *> *row = self.rows[i];
        if (row.count < 2) continue;
        CGFloat rowBottom = top - (CGFloat)(i + 1) * rowH;
        if (i > 0) {
            CGContextSetFillColorWithColor(ctx, PPColorHex(0xFFFFFF, 0.06).CGColor);
            CGContextFillRect(ctx, CGRectMake(left, top - (CGFloat)i * rowH, right - left, 1.0));
        }
        PPHowToDrawTextCenteredY(row[0], CGRectMake(left, rowBottom, keyW - 12.0, rowH),
                                 [PPTheme monoFontOfSize:12.0 weight:NSFontWeightSemibold], [PPTheme cyan],
                                 NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 0.0);
        PPHowToDrawTextCenteredY(row[1], CGRectMake(left + keyW, rowBottom, right - left - keyW, rowH),
                                 [PPTheme textFontOfSize:12.5 weight:NSFontWeightMedium], PPColorHex(0xE8EDFF, 0.95),
                                 NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 0.0);
    }
}
@end

#pragma mark - Camera tips

@interface PPCameraTipsView : NSView
@end

@implementation PPCameraTipsView
- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.accessibilityRole = NSAccessibilityGroupRole;
        self.accessibilityLabel = @"Camera tips. Even front lighting. Keep your whole hand 40 to 80 centimetres from the camera. Keep it fully inside the frame. Use relaxed, steady motion. Video is processed locally and never saved or sent.";
    }
    return self;
}
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGRect bounds = self.bounds;
    if (bounds.size.width < 100.0) return;
    PPHowToDrawPanel(ctx, bounds, [PPTheme lime]);
    CGFloat left = CGRectGetMinX(bounds) + 22.0;
    CGFloat right = CGRectGetMaxX(bounds) - 22.0;
    CGFloat top = CGRectGetMaxY(bounds) - 16.0;
    CGFloat colGap = 22.0;
    CGFloat colW = floor((right - left - colGap) * 0.5);
    NSArray<NSArray<NSString *> *> *tips = @[
        @[ @"Even, front lighting", @"Face a window or lamp. Avoid strong backlight behind you." ],
        @[ @"40–80 cm from the camera", @"Keep your whole hand comfortably inside the frame." ],
        @[ @"Whole hand visible", @"Hold your whole hand in view — the camera follows its center." ],
        @[ @"Relaxed motion", @"Steady moves stay smooth and jitter-free." ],
    ];
    for (NSUInteger i = 0; i < tips.count; i++) {
        CGFloat cx = left + (CGFloat)(i % 2) * (colW + colGap);
        CGFloat cyTop = top - (CGFloat)(i / 2) * 46.0;
        CGRect bullet = CGRectMake(cx, cyTop - 8.0, 8.0, 8.0);
        CGContextSetFillColorWithColor(ctx, [PPTheme lime].CGColor);
        CGContextFillEllipseInRect(ctx, bullet);
        PPHowToDrawText(tips[i][0], CGRectMake(cx + 16.0, cyTop - 16.0, colW - 16.0, 18.0),
                        [PPTheme textFontOfSize:13.0 weight:NSFontWeightBold], [PPTheme textPrimary],
                        NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 0.0, 0.0);
        PPHowToDrawText(tips[i][1], CGRectMake(cx + 16.0, cyTop - 39.0, colW - 16.0, 30.0),
                        [PPTheme textFontOfSize:11.5 weight:NSFontWeightMedium], [PPTheme textMuted],
                        NSTextAlignmentLeft, NSLineBreakByWordWrapping, 0.0, 1.0);
    }
    // Privacy footer.
    CGFloat footerY = CGRectGetMinY(bounds) + 14.0;
    CGContextSetFillColorWithColor(ctx, PPColorHex(0xFFFFFF, 0.07).CGColor);
    CGContextFillRect(ctx, CGRectMake(left, footerY + 24.0, right - left, 1.0));
    CGRect lockRect = CGRectMake(left, footerY + 4.0, 13.0, 13.0);
    PPDrawIcon(ctx, lockRect, PPIconLock, [PPTheme lime], 1.5);
    PPHowToDrawTextCenteredY(@"Video is processed locally on this Mac — never saved, sent, or used to identify you.",
                             CGRectMake(left + 20.0, footerY, right - left - 20.0, 20.0),
                             [PPTheme textFontOfSize:11.5 weight:NSFontWeightSemibold], PPColorHex(0xC8D4F2, 0.95),
                             NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 0.0);
}
@end

#pragma mark - Troubleshooting

@interface PPTroubleshootingView : NSView
@end

@implementation PPTroubleshootingView
- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.accessibilityRole = NSAccessibilityGroupRole;
        self.accessibilityLabel = @"Troubleshooting. Camera sees no hand: face a window or lamp, keep your whole hand 40 to 80 centimetres away and hold it in view. Camera permission is off: enable Pong Pop in System Settings, Privacy and Security, Camera, then reopen Camera Setup. No sound: press M to unmute, check the volume sliders, and confirm the audio engine is running in Settings. Tracking feels off: re-run the five second calibration or reset it in Camera Setup; calibration is stored per camera.";
    }
    return self;
}
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGRect bounds = self.bounds;
    if (bounds.size.width < 100.0) return;
    PPHowToDrawPanel(ctx, bounds, [PPTheme amber]);
    CGFloat left = CGRectGetMinX(bounds) + 22.0;
    CGFloat right = CGRectGetMaxX(bounds) - 22.0;
    CGFloat top = CGRectGetMaxY(bounds) - 16.0;
    CGFloat colGap = 22.0;
    CGFloat colW = floor((right - left - colGap) * 0.5);
    NSArray<NSArray<NSString *> *> *items = @[
        @[ @"Camera sees no hand", @"Face a window or lamp, keep your whole hand 40–80 cm away, and hold it inside the frame." ],
        @[ @"Camera permission is off", @"Open System Settings → Privacy & Security → Camera, enable Pong Pop, then reopen Camera Setup." ],
        @[ @"No sound", @"Press M to unmute, check the volume sliders, and confirm the audio engine says Running in Settings." ],
        @[ @"Tracking feels off", @"Re-run the 5-second calibration or reset it in Camera Setup. Calibration is stored per camera." ],
    ];
    for (NSUInteger i = 0; i < items.count; i++) {
        CGFloat cx = left + (CGFloat)(i % 2) * (colW + colGap);
        CGFloat cyTop = top - (CGFloat)(i / 2) * 60.0;
        CGRect bullet = CGRectMake(cx, cyTop - 8.0, 8.0, 8.0);
        CGContextSetFillColorWithColor(ctx, [PPTheme amber].CGColor);
        CGContextFillEllipseInRect(ctx, bullet);
        PPHowToDrawText(items[i][0], CGRectMake(cx + 16.0, cyTop - 17.0, colW - 16.0, 18.0),
                        [PPTheme textFontOfSize:12.5 weight:NSFontWeightBold], [PPTheme textPrimary],
                        NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 0.0, 0.0);
        PPHowToDrawText(items[i][1], CGRectMake(cx + 16.0, cyTop - 53.0, colW - 16.0, 34.0),
                        [PPTheme textFontOfSize:11.0 weight:NSFontWeightMedium], [PPTheme textMuted],
                        NSTextAlignmentLeft, NSLineBreakByWordWrapping, 0.0, 1.0);
    }
}
@end

#pragma mark - View controller

@implementation PPHowToViewController {
    PPScrollPageView *_page;
    NSStackView *_cardsRow;
    PPButton *_cameraButton;
    PPButton *_playButton;
}

- (void)loadView {
    _page = [[PPScrollPageView alloc] initWithHorizontalMargin:32.0 verticalMargin:16.0 maxContentWidth:1000.0];
    self.view = _page;
    NSStackView *stack = _page.contentStack;
    stack.spacing = 14.0;

    NSTextField *title = PPMakeLabel(@"How to Play", [PPTheme displayFontOfSize:36.0 weight:NSFontWeightHeavy], [PPTheme textPrimary]);
    title.accessibilityRole = PPHeadingAccessibilityRole();
    [self addFullWidth:title];

    NSTextField *sub = PPMakeWrappingLabel(@"Every mode works with the keyboard, the mouse, or the camera tracking your whole hand. Pick a control source on the Play screen — or switch it up between matches.",
                                           [PPTheme textFontOfSize:13.5 weight:NSFontWeightMedium], [PPTheme textMuted]);
    [self addFullWidth:sub];
    [stack setCustomSpacing:4.0 afterView:title];
    [stack setCustomSpacing:18.0 afterView:sub];

    NSTextField *controlsLabel = PPMakeSectionLabel(@"Controls");
    [self addFullWidth:controlsLabel];
    [stack setCustomSpacing:8.0 afterView:controlsLabel];

    _cardsRow = PPMakeStack(NSUserInterfaceLayoutOrientationHorizontal, 14.0);
    _cardsRow.distribution = NSStackViewDistributionFillEqually;
    _cardsRow.alignment = NSLayoutAttributeTop;

    PPHowToCardView *keyboardCard = [[PPHowToCardView alloc] initWithIcon:PPIconKeyboard
        title:@"Keyboard" subtitle:@"TACTILE · PRECISE"
        accent:[PPTheme cyan]
        rows:@[
            @[ @"CLASSIC · BLITZ", @"W / S or ↑ / ↓ to move" ],
            @[ @"BRICK BREAKER", @"A / D or ← / → to move" ],
            @[ @"CLASSIC LOCAL 2P", @"P1: W / S   ·   P2: ↑ / ↓" ],
            @[ @"LAUNCH · PAUSE", @"Space to serve · Esc or P to pause" ],
        ]];
    PPHowToCardView *mouseCard = [[PPHowToCardView alloc] initWithIcon:PPIconMouse
        title:@"Mouse" subtitle:@"POINT · GLIDE"
        accent:[PPTheme magenta]
        rows:@[
            @[ @"CLASSIC · BLITZ", @"Pointer up / down in the arena" ],
            @[ @"BRICK BREAKER", @"Pointer left / right in the arena" ],
            @[ @"LAUNCH / SERVE", @"Click or press Space" ],
            @[ @"CURSOR", @"Hidden only over the arena" ],
        ]];
    PPHowToCardView *cameraCard = [[PPHowToCardView alloc] initWithIcon:PPIconCamera
        title:@"Hand Camera" subtitle:@"WAVE · PLAY"
        accent:[PPTheme amber]
        rows:@[
            @[ @"CLASSIC · BLITZ", @"Whole hand up / down" ],
            @[ @"BRICK BREAKER", @"Whole hand left / right" ],
            @[ @"TRACKING", @"Mirrored preview · smoothed" ],
            @[ @"HAND LOST", @"Auto-pauses after 2 seconds" ],
        ]];
    for (PPHowToCardView *card in @[ keyboardCard, mouseCard, cameraCard ]) {
        [card.heightAnchor constraintEqualToConstant:300.0].active = YES;
        [_cardsRow addArrangedSubview:card];
    }
    [self addFullWidth:_cardsRow];
    [stack setCustomSpacing:18.0 afterView:_cardsRow];

    NSTextField *shortcutLabel = PPMakeSectionLabel(@"Shortcuts");
    [self addFullWidth:shortcutLabel];
    [stack setCustomSpacing:8.0 afterView:shortcutLabel];
    PPShortcutsView *shortcuts = [[PPShortcutsView alloc] initWithFrame:NSZeroRect];
    [shortcuts.heightAnchor constraintEqualToConstant:228.0].active = YES;
    [self addFullWidth:shortcuts];
    [stack setCustomSpacing:18.0 afterView:shortcuts];

    NSTextField *tipsLabel = PPMakeSectionLabel(@"Camera tips");
    [self addFullWidth:tipsLabel];
    [stack setCustomSpacing:8.0 afterView:tipsLabel];
    PPCameraTipsView *tips = [[PPCameraTipsView alloc] initWithFrame:NSZeroRect];
    [tips.heightAnchor constraintEqualToConstant:156.0].active = YES;
    [self addFullWidth:tips];
    [stack setCustomSpacing:18.0 afterView:tips];

    NSTextField *troubleLabel = PPMakeSectionLabel(@"Troubleshooting");
    [self addFullWidth:troubleLabel];
    [stack setCustomSpacing:8.0 afterView:troubleLabel];
    PPTroubleshootingView *trouble = [[PPTroubleshootingView alloc] initWithFrame:NSZeroRect];
    [trouble.heightAnchor constraintEqualToConstant:150.0].active = YES;
    [self addFullWidth:trouble];
    [stack setCustomSpacing:20.0 afterView:trouble];

    __weak PPHowToViewController *weakSelf = self;
    _cameraButton = [[PPButton alloc] initWithTitle:@"Set Up & Calibrate Camera…" icon:PPIconCamera hasIcon:YES style:PPButtonStyleSecondary];
    _cameraButton.onPress = ^(PPButton *b) { (void)b; if (weakSelf.onOpenCameraSetup) weakSelf.onOpenCameraSetup(); };
    _playButton = [[PPButton alloc] initWithTitle:@"Start Playing" icon:PPIconPlay hasIcon:YES style:PPButtonStylePrimary];
    _playButton.hero = YES;
    _playButton.onPress = ^(PPButton *b) { (void)b; if (weakSelf.onBackToPlay) weakSelf.onBackToPlay(); };
    NSStackView *actions = PPMakeStack(NSUserInterfaceLayoutOrientationHorizontal, 12.0);
    [actions addArrangedSubview:_cameraButton];
    [actions addArrangedSubview:_playButton];
    [_cameraButton.widthAnchor constraintEqualToConstant:260.0].active = YES;
    [_playButton.widthAnchor constraintEqualToConstant:200.0].active = YES;
    [_cameraButton.heightAnchor constraintEqualToConstant:46.0].active = YES;
    [_playButton.heightAnchor constraintEqualToConstant:50.0].active = YES;
    [stack addArrangedSubview:actions];
    [actions.heightAnchor constraintEqualToConstant:54.0].active = YES;
}

- (void)addFullWidth:(NSView *)view {
    NSStackView *stack = _page.contentStack;
    [stack addArrangedSubview:view];
    [view.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;
}

- (void)viewDidAppear {
    [super viewDidAppear];
    _page.needsLayout = YES;
}

- (void)reload {
    _page.needsLayout = YES;
}

- (void)focusPrimaryButton {
    NSWindow *window = self.view.window;
    if (window && _playButton) [window makeFirstResponder:_playButton];
}

@end
