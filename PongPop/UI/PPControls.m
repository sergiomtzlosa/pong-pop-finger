#import "PPControls.h"

@interface PPControlView ()
@property (nonatomic, readwrite) BOOL hovered;
@property (nonatomic, readwrite) BOOL pressed;
@property (nonatomic, readwrite) BOOL focusRingVisible;
@end

@implementation PPControlView {
    NSTrackingArea *_ppTrackingArea;
    BOOL _ppEnabled;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _ppEnabled = YES;
        self.wantsLayer = YES;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        [self setAccessibilityElement:YES];
    }
    return self;
}

- (BOOL)isFlipped { return NO; }
- (BOOL)acceptsFirstResponder { return _ppEnabled; }
- (BOOL)isEnabled { return _ppEnabled; }

- (void)setEnabled:(BOOL)enabled {
    if (_ppEnabled == enabled) return;
    _ppEnabled = enabled;
    if (!enabled) {
        self.pressed = NO;
        if (self.window.firstResponder == self) [self.window makeFirstResponder:nil];
    }
    self.needsDisplay = YES;
}

- (void)setHovered:(BOOL)hovered {
    if (_hovered == hovered) return;
    _hovered = hovered;
    self.needsDisplay = YES;
}

- (void)setPressed:(BOOL)pressed {
    if (_pressed == pressed) return;
    _pressed = pressed;
    self.needsDisplay = YES;
}

- (BOOL)becomeFirstResponder {
    self.focusRingVisible = YES;
    self.needsDisplay = YES;
    return YES;
}

- (BOOL)resignFirstResponder {
    self.focusRingVisible = NO;
    self.pressed = NO;
    self.needsDisplay = YES;
    return [super resignFirstResponder];
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_ppTrackingArea) [self removeTrackingArea:_ppTrackingArea];
    NSTrackingAreaOptions opts = NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect;
    _ppTrackingArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect options:opts owner:self userInfo:nil];
    [self addTrackingArea:_ppTrackingArea];
}

- (void)mouseEntered:(NSEvent *)event {
    [super mouseEntered:event];
    if (!_ppEnabled) return;
    self.hovered = YES;
}

- (void)mouseExited:(NSEvent *)event {
    [super mouseExited:event];
    self.hovered = NO;
    self.pressed = NO;
}

- (void)mouseDown:(NSEvent *)event {
    if (!_ppEnabled) return;
    [self.window makeFirstResponder:self];
    self.pressed = YES;
}

- (void)mouseDragged:(NSEvent *)event {
    if (!_ppEnabled) return;
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    self.pressed = NSPointInRect(p, self.bounds);
}

- (void)mouseUp:(NSEvent *)event {
    if (!_ppEnabled) { self.pressed = NO; return; }
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    BOOL inside = NSPointInRect(p, self.bounds);
    BOOL wasPressed = self.pressed;
    self.pressed = NO;
    if (wasPressed && inside) [self performPress];
}

- (void)performPress {
    if (!_ppEnabled) return;
    [self activateControl];
}

- (BOOL)activateControl {
    return NO;
}

- (void)announceAccessibilityValueChanged {
    NSAccessibilityPostNotification(self, NSAccessibilityValueChangedNotification);
}

- (void)setNeedsDisplaySafe {
    self.needsDisplay = YES;
}

- (void)keyDown:(NSEvent *)event {
    NSEventModifierFlags mods = event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
    if (event.keyCode == 48 && (mods == 0 || mods == NSEventModifierFlagShift)) {
        if (mods & NSEventModifierFlagShift) [self.window selectPreviousKeyView:self];
        else [self.window selectNextKeyView:self];
        return;
    }
    if ((event.keyCode == 36 || event.keyCode == 49 || event.keyCode == 76) &&
        (mods & ~NSEventModifierFlagShift) == 0) {
        if (_ppEnabled) [self performPress];
        return;
    }
    [self pp_forwardKeyDown:event];
}

- (void)pp_forwardKeyDown:(NSEvent *)event {
    NSResponder *next = self.nextResponder;
    if (next) [next keyDown:event];
    else [super keyDown:event];
}

- (BOOL)accessibilityPerformPress {
    if (!_ppEnabled) return NO;
    [self performPress];
    return YES;
}

@end

#pragma mark - PPButton

@implementation PPButton

- (instancetype)initWithTitle:(NSString *)title
                         icon:(PPIconType)icon
                      hasIcon:(BOOL)hasIcon
                        style:(PPButtonStyle)style {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        _title = [title copy] ?: @"";
        _icon = icon;
        _hasIcon = hasIcon;
        _style = style;
        _fontSize = 0.0;
        [self setAccessibilityRole:NSAccessibilityButtonRole];
        [self setAccessibilityLabel:_title.length > 0 ? _title : @"Button"];
    }
    return self;
}

- (void)setTitle:(NSString *)title {
    _title = [title copy] ?: @"";
    if (_title.length > 0) [self setAccessibilityLabel:_title];
    [self invalidateIntrinsicContentSize];
    self.needsDisplay = YES;
}

- (void)setTitle:(NSString *)title icon:(PPIconType)icon hasIcon:(BOOL)hasIcon {
    _icon = icon;
    _hasIcon = hasIcon;
    self.title = title;
}

- (void)setStyle:(PPButtonStyle)style { _style = style; self.needsDisplay = YES; }
- (void)setSelected:(BOOL)selected { _selected = selected; self.needsDisplay = YES; }
- (void)setHero:(BOOL)hero { _hero = hero; [self invalidateIntrinsicContentSize]; self.needsDisplay = YES; }
- (void)setCompact:(BOOL)compact { _compact = compact; [self invalidateIntrinsicContentSize]; self.needsDisplay = YES; }
- (void)setHasIcon:(BOOL)hasIcon { _hasIcon = hasIcon; [self invalidateIntrinsicContentSize]; self.needsDisplay = YES; }
- (void)setIcon:(PPIconType)icon { _icon = icon; self.needsDisplay = YES; }
- (void)setFontSize:(CGFloat)fontSize { _fontSize = fontSize; [self invalidateIntrinsicContentSize]; self.needsDisplay = YES; }
- (void)setEnabled:(BOOL)enabled { [super setEnabled:enabled]; }

- (NSFont *)buttonFont {
    if (_fontSize > 0) return [PPTheme textFontOfSize:_fontSize weight:NSFontWeightSemibold];
    if (_hero) return [PPTheme displayFontOfSize:18.0 weight:NSFontWeightBold];
    if (_style == PPButtonStyleNav) return [PPTheme textFontOfSize:14.5 weight:NSFontWeightSemibold];
    if (_compact) return [PPTheme textFontOfSize:12.5 weight:NSFontWeightSemibold];
    return [PPTheme textFontOfSize:14.0 weight:NSFontWeightSemibold];
}

- (CGFloat)iconSize {
    if (_hero) return 20.0;
    if (_style == PPButtonStyleNav) return 18.0;
    if (_compact) return 15.0;
    return 17.0;
}

- (NSSize)intrinsicContentSize {
    NSFont *font = [self buttonFont];
    CGFloat titleW = _title.length > 0 ? ceil([_title sizeWithAttributes:@{ NSFontAttributeName: font }].width) : 0.0;
    CGFloat iconW = _hasIcon ? [self iconSize] + (_title.length > 0 ? 8.0 : 0.0) : 0.0;
    CGFloat content = titleW + iconW;
    CGFloat hPad = _hero ? 28.0 : (_compact ? 12.0 : (_style == PPButtonStyleNav ? 14.0 : 18.0));
    CGFloat h = _hero ? 54.0 : (_compact ? 34.0 : (_style == PPButtonStyleNav ? 46.0 : 44.0));
    CGFloat w;
    if (_style == PPButtonStyleNav) w = 190.0;
    else if (_title.length == 0 && _hasIcon) w = h;
    else w = MAX(72.0, content + hPad * 2.0);
    return NSMakeSize(w, h);
}

- (void)mouseEntered:(NSEvent *)event {
    BOOL wasHovered = self.hovered;
    [super mouseEntered:event];
    if (!wasHovered && self.hovered && self.enabled && _style != PPButtonStyleGhost) {
        PPPostUISound(PPAudioSfxUIHover, 0.35f);
    }
}

- (BOOL)activateControl {
    PPPostUISound(PPAudioSfxUIClick, 0.55f);
    if (self.onPress) self.onPress(self);
    return YES;
}

- (void)drawRect:(NSRect)dirtyRect {
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    CGRect bounds = self.bounds;
    CGRect body = CGRectInset(bounds, 2.0, 2.0);
    if (body.size.width <= 4 || body.size.height <= 4) return;
    CGFloat radius = _style == PPButtonStyleNav ? 12.0 : 13.0;
    BOOL enabled = self.enabled;
    BOOL hover = self.hovered && enabled;
    BOOL pressed = self.pressed && enabled;

    CGContextSaveGState(ctx);
    if (_style == PPButtonStyleNav) {
        radius = 12.0;
        if (_selected) {
            PPDrawVerticalGradient(ctx, body, radius, PPColorHex(0x35F2FF, 0.22), PPColorHex(0x35F2FF, 0.08));
            CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x35F2FF, 0.40).CGColor);
            CGContextSetLineWidth(ctx, 1.0);
            CGPathRef p = CGPathCreateWithRoundedRect(body, radius, radius, NULL);
            CGContextAddPath(ctx, p);
            CGContextStrokePath(ctx);
            CGPathRelease(p);
            CGContextSetShadowWithColor(ctx, CGSizeZero, 8.0, PPColorHex(0x35F2FF, 0.7).CGColor);
            PPDrawRoundedRect(ctx, CGRectMake(body.origin.x + 3.0, body.origin.y + 11.0, 3.5, body.size.height - 22.0), 1.75, [PPTheme cyan], nil, 0);
            CGContextSetShadowWithColor(ctx, CGSizeZero, 0, NULL);
        } else if (hover) {
            PPDrawRoundedRect(ctx, body, radius, [NSColor colorWithWhite:1.0 alpha:0.06], nil, 0);
        }
    } else if (_style == PPButtonStylePrimary) {
        if (enabled) {
            NSColor *top = PPColorHex(0x62F7FF, 1.0);
            NSColor *bottom = PPColorHex(0x22D6EE, 1.0);
            if (pressed) { top = PPColorHex(0x4ADDE8, 1.0); bottom = PPColorHex(0x19B8CF, 1.0); }
            CGContextSaveGState(ctx);
            CGContextSetShadowWithColor(ctx, CGSizeZero, pressed ? 6.0 : 14.0, PPColorHex(0x35F2FF, hover ? 0.50 : 0.36).CGColor);
            PPDrawVerticalGradient(ctx, body, radius, top, bottom);
            CGContextRestoreGState(ctx);
            PPDrawRoundedRect(ctx, CGRectInset(body, 0.5, 0.5), radius, nil, [NSColor colorWithWhite:1.0 alpha:0.28], 1.0);
            if (hover) PPDrawRoundedRect(ctx, body, radius, [NSColor colorWithWhite:1.0 alpha:0.08], nil, 0);
        } else {
            PPDrawRoundedRect(ctx, body, radius, PPColorHex(0x1A2445, 1.0), PPColorHex(0x2B3961, 1.0), 1.0);
        }
    } else if (_style == PPButtonStyleSecondary) {
        NSColor *top = PPColorHex(0x223264, 0.96);
        NSColor *bottom = PPColorHex(0x16224A, 0.96);
        if (!enabled) { top = PPColorHex(0x141C38, 0.9); bottom = top; }
        else if (pressed) { top = PPColorHex(0x19264E, 0.98); bottom = top; }
        else if (hover) { top = PPColorHex(0x2A3D76, 0.98); bottom = PPColorHex(0x1B2A58, 0.98); }
        PPDrawVerticalGradient(ctx, body, radius, top, bottom);
        NSColor *border = !enabled ? PPColorHex(0xFFFFFF, 0.06)
                         : (_selected ? PPColorHex(0x35F2FF, 0.75)
                         : (hover ? PPColorHex(0x35F2FF, 0.55) : PPColorHex(0xFFFFFF, 0.13)));
        CGContextSetStrokeColorWithColor(ctx, border.CGColor);
        CGContextSetLineWidth(ctx, _selected ? 1.6 : 1.0);
        CGPathRef p = CGPathCreateWithRoundedRect(CGRectInset(body, 0.5, 0.5), radius, radius, NULL);
        CGContextAddPath(ctx, p);
        CGContextStrokePath(ctx);
        CGPathRelease(p);
    } else if (_style == PPButtonStyleGhost) {
        if (hover) PPDrawRoundedRect(ctx, body, radius, [NSColor colorWithWhite:1.0 alpha:0.06], nil, 0);
        if (pressed) PPDrawRoundedRect(ctx, body, radius, [NSColor colorWithWhite:0.0 alpha:0.14], nil, 0);
    } else if (_style == PPButtonStyleDanger) {
        NSColor *fill = PPColorHex(0xFF3D9A, hover ? 0.22 : 0.14);
        if (pressed) fill = PPColorHex(0xFF3D9A, 0.30);
        PPDrawRoundedRect(ctx, body, radius, fill, PPColorHex(0xFF3D9A, hover ? 0.80 : 0.50), 1.2);
    }
    CGContextSetShadowWithColor(ctx, CGSizeZero, 0, NULL);

    // Content colors.
    NSColor *textColor, *iconColor;
    if (!enabled) {
        textColor = PPColorHex(0x9BA8C9, 0.45);
        iconColor = textColor;
    } else if (_style == PPButtonStylePrimary) {
        textColor = PPColorHex(0x06102A, 1.0);
        iconColor = textColor;
    } else if (_style == PPButtonStyleDanger) {
        textColor = PPColorHex(0xFFE6F1, 1.0);
        iconColor = [PPTheme magenta];
    } else if (_style == PPButtonStyleNav) {
        textColor = _selected ? [PPTheme textPrimary] : (hover ? [PPTheme textPrimary] : [PPTheme textMuted]);
        iconColor = _selected ? [PPTheme cyan] : (hover ? [PPTheme cyan] : [PPTheme textMuted]);
    } else if (_style == PPButtonStyleGhost) {
        textColor = hover ? [PPTheme textPrimary] : [PPTheme textMuted];
        iconColor = textColor;
    } else {
        textColor = hover ? [PPTheme textPrimary] : PPColorHex(0xE7EDFF, 1.0);
        iconColor = _selected ? [PPTheme cyan] : (hover ? [PPTheme cyan] : PPColorHex(0xC6D2F5, 1.0));
    }

    NSFont *font = [self buttonFont];
    NSDictionary *attrs = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: textColor };
    NSSize titleSize = _title.length > 0 ? [_title sizeWithAttributes:attrs] : NSZeroSize;
    CGFloat iconSize = [self iconSize];
    CGFloat gap = (_hasIcon && _title.length > 0) ? 8.0 : 0.0;
    CGFloat contentW = (_hasIcon ? iconSize : 0.0) + gap + titleSize.width;
    CGFloat startX;
    if (_style == PPButtonStyleNav) {
        startX = body.origin.x + 20.0;
    } else {
        startX = round(CGRectGetMidX(body) - contentW * 0.5);
    }
    CGFloat midY = CGRectGetMidY(body);
    if (_hasIcon) {
        CGRect iconRect = CGRectMake(startX, round(midY - iconSize * 0.5), iconSize, iconSize);
        PPDrawIcon(ctx, iconRect, _icon, iconColor, 2.0);
    }
    if (_title.length > 0) {
        NSPoint pt = NSMakePoint(round(startX + (_hasIcon ? iconSize + gap : 0.0)),
                                 round(midY - titleSize.height * 0.5));
        [_title drawAtPoint:pt withAttributes:attrs];
    }

    if (self.focusRingVisible && enabled) {
        CGRect ring = CGRectInset(bounds, 1.0, 1.0);
        CGPathRef p = CGPathCreateWithRoundedRect(ring, radius + 1.5, radius + 1.5, NULL);
        CGContextAddPath(ctx, p);
        CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x9FFAFF, 0.98).CGColor);
        CGContextSetLineWidth(ctx, 2.0);
        CGContextStrokePath(ctx);
        CGPathRelease(p);
    }
    CGContextRestoreGState(ctx);
}

@end

#pragma mark - PPSegmentedControl

@implementation PPSegmentedControl {
    BOOL _dragging;
}

- (instancetype)initWithItems:(NSArray<NSString *> *)items {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        _items = [items copy] ?: @[];
        _selectedIndex = 0;
        [self setAccessibilityRole:NSAccessibilityRadioGroupRole];
    }
    return self;
}

- (NSSize)intrinsicContentSize {
    return NSMakeSize(MAX(120.0, _items.count * 92.0 + 4.0), 38.0);
}

- (void)setItems:(NSArray<NSString *> *)items {
    _items = [items copy] ?: @[];
    if (_selectedIndex >= (NSInteger)_items.count) _selectedIndex = MAX(0, (NSInteger)_items.count - 1);
    [self invalidateIntrinsicContentSize];
    self.needsDisplay = YES;
}

- (void)setSelectedIndex:(NSInteger)selectedIndex {
    [self setSelectedIndex:selectedIndex notify:NO];
}

- (void)setSelectedIndex:(NSInteger)index notify:(BOOL)notify {
    if (_items.count == 0) { _selectedIndex = 0; return; }
    index = MAX(0, MIN((NSInteger)_items.count - 1, index));
    BOOL changed = index != _selectedIndex;
    _selectedIndex = index;
    self.needsDisplay = YES;
    [self setAccessibilityValue:_items[(NSUInteger)index]];
    if (changed) {
        if (notify) {
            PPPostUISound(PPAudioSfxUIClick, 0.45f);
            if (self.onChange) self.onChange(index);
        }
        [self announceAccessibilityValueChanged];
    }
}

- (NSInteger)indexForPoint:(NSPoint)p {
    if (_items.count == 0) return 0;
    CGFloat w = self.bounds.size.width - 4.0;
    CGFloat t = (p.x - 2.0) / MAX(w, 1.0);
    NSInteger idx = (NSInteger)floor(t * (CGFloat)_items.count);
    return MAX(0, MIN((NSInteger)_items.count - 1, idx));
}

- (void)mouseDown:(NSEvent *)event {
    if (!self.enabled) return;
    [self.window makeFirstResponder:self];
    _dragging = YES;
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    [self setSelectedIndex:[self indexForPoint:p] notify:YES];
}

- (void)mouseDragged:(NSEvent *)event {
    if (!self.enabled || !_dragging) return;
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    NSInteger idx = [self indexForPoint:p];
    if (idx != _selectedIndex) [self setSelectedIndex:idx notify:YES];
}

- (void)mouseUp:(NSEvent *)event {
    _dragging = NO;
}

- (void)keyDown:(NSEvent *)event {
    if (event.keyCode == 123 || event.keyCode == 124) {
        NSInteger dir = (event.keyCode == 124) ? 1 : -1;
        [self setSelectedIndex:_selectedIndex + dir notify:YES];
        return;
    }
    [super keyDown:event];
}

- (void)drawRect:(NSRect)dirtyRect {
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    CGRect bounds = self.bounds;
    CGRect body = CGRectInset(bounds, 2.0, 2.0);
    if (body.size.width <= 6 || body.size.height <= 6) return;
    CGContextSaveGState(ctx);
    PPDrawRoundedRect(ctx, body, 12.0, PPColorHex(0x0A1230, 0.95), PPColorHex(0xFFFFFF, 0.09), 1.0);
    NSUInteger count = _items.count;
    if (count > 0) {
        CGFloat segW = (body.size.width - 6.0) / (CGFloat)count;
        for (NSUInteger i = 0; i < count; i++) {
            CGRect seg = CGRectMake(body.origin.x + 3.0 + segW * (CGFloat)i, body.origin.y + 3.0, segW, body.size.height - 6.0);
            BOOL sel = ((NSInteger)i == _selectedIndex);
            if (sel) {
                CGRect pill = CGRectInset(seg, 1.0, 0.5);
                CGContextSaveGState(ctx);
                CGContextSetShadowWithColor(ctx, CGSizeZero, 7.0, PPColorHex(0x35F2FF, self.enabled ? 0.40 : 0.15).CGColor);
                PPDrawVerticalGradient(ctx, pill, 9.0, PPColorHex(0x35F2FF, 0.32), PPColorHex(0x35F2FF, 0.12));
                CGContextRestoreGState(ctx);
                CGPathRef path = CGPathCreateWithRoundedRect(CGRectInset(pill, 0.5, 0.5), 8.5, 8.5, NULL);
                CGContextAddPath(ctx, path);
                CGContextSetStrokeColorWithColor(ctx, (self.enabled ? PPColorHex(0x35F2FF, 0.75) : PPColorHex(0xFFFFFF, 0.15)).CGColor);
                CGContextSetLineWidth(ctx, 1.1);
                CGContextStrokePath(ctx);
                CGPathRelease(path);
            }
            NSString *label = _items[i];
            NSFont *font = [PPTheme textFontOfSize:13.0 weight:(sel ? NSFontWeightBold : NSFontWeightMedium)];
            NSColor *color = !self.enabled ? PPColorHex(0x9BA8C9, 0.5)
                            : (sel ? [PPTheme textPrimary] : [PPTheme textMuted]);
            NSDictionary *attrs = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: color };
            NSSize ts = [label sizeWithAttributes:attrs];
            [label drawAtPoint:NSMakePoint(round(CGRectGetMidX(seg) - ts.width * 0.5), round(CGRectGetMidY(seg) - ts.height * 0.5))
                withAttributes:attrs];
        }
    }
    if (self.focusRingVisible && self.enabled) {
        CGPathRef p = CGPathCreateWithRoundedRect(CGRectInset(bounds, 1.0, 1.0), 13.5, 13.5, NULL);
        CGContextAddPath(ctx, p);
        CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x9FFAFF, 0.98).CGColor);
        CGContextSetLineWidth(ctx, 2.0);
        CGContextStrokePath(ctx);
        CGPathRelease(p);
    }
    CGContextRestoreGState(ctx);
}

@end

#pragma mark - PPSlider

@implementation PPSlider {
    BOOL _dragging;
}

- (instancetype)initWithValue:(double)value {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        _value = PPClamp(value, 0.0, 100.0);
        [self setAccessibilityRole:NSAccessibilitySliderRole];
        [self setAccessibilityMinValue:@0.0];
        [self setAccessibilityMaxValue:@100.0];
        [self setAccessibilityValue:@(_value)];
    }
    return self;
}

- (NSSize)intrinsicContentSize {
    return NSMakeSize(220.0, 32.0);
}

- (void)setValue:(double)value {
    [self setValue:value notify:NO];
}

- (void)setValue:(double)value notify:(BOOL)notify {
    if (!isfinite(value)) return;
    value = PPClamp(value, 0.0, 100.0);
    BOOL changed = fabs(value - _value) > 0.001;
    _value = value;
    [self setAccessibilityValue:@(_value)];
    self.needsDisplay = YES;
    if (changed) {
        if (notify) {
            if (self.onChange) self.onChange(_value, NO);
        }
        [self announceAccessibilityValueChanged];
    }
}

- (CGRect)trackRect {
    CGRect b = self.bounds;
    return CGRectMake(b.origin.x + 12.0, CGRectGetMidY(b) - 4.0, MAX(10.0, b.size.width - 24.0), 8.0);
}

- (double)valueForPointX:(CGFloat)x {
    CGRect track = [self trackRect];
    double t = (x - CGRectGetMinX(track)) / MAX(1.0, CGRectGetWidth(track));
    return PPClamp(t, 0.0, 1.0) * 100.0;
}

- (void)beginDragAtEvent:(NSEvent *)event {
    NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
    [self setValue:[self valueForPointX:p.x] notify:YES];
}

- (void)finishDrag {
    if (!_dragging) return;
    _dragging = NO;
    if (self.onChange) self.onChange(_value, YES);
}

- (void)mouseDown:(NSEvent *)event {
    if (!self.enabled) return;
    [self.window makeFirstResponder:self];
    _dragging = YES;
    [self beginDragAtEvent:event];
}

- (void)mouseDragged:(NSEvent *)event {
    if (!self.enabled || !_dragging) return;
    [self beginDragAtEvent:event];
}

- (void)mouseUp:(NSEvent *)event {
    if (!_dragging) return;
    if (self.enabled) {
        NSPoint p = [self convertPoint:event.locationInWindow fromView:nil];
        if (NSPointInRect(p, self.bounds)) [self setValue:[self valueForPointX:p.x] notify:YES];
    }
    [self finishDrag];
}

- (void)keyDown:(NSEvent *)event {
    if (!self.enabled) { [super keyDown:event]; return; }
    double delta = 0.0;
    switch (event.keyCode) {
        case 123: delta = -5.0; break;   // left
        case 124: delta = 5.0; break;    // right
        case 125: delta = -5.0; break;   // down
        case 126: delta = 5.0; break;    // up
        case 115: [self setValue:0.0 notify:YES]; if (self.onChange) self.onChange(_value, YES); return;   // home
        case 119: [self setValue:100.0 notify:YES]; if (self.onChange) self.onChange(_value, YES); return; // end
        case 116: delta = 5.0; break;    // page up
        case 121: delta = -5.0; break;   // page down
        default: [super keyDown:event]; return;
    }
    [self setValue:_value + delta notify:YES];
    if (self.onChange) self.onChange(_value, YES);
}

- (void)drawRect:(NSRect)dirtyRect {
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    CGRect bounds = self.bounds;
    if (bounds.size.width < 8 || bounds.size.height < 8) return;
    CGContextSaveGState(ctx);

    CGRect track = [self trackRect];
    CGFloat trackH = 6.0;
    CGRect trackRect = CGRectMake(track.origin.x, CGRectGetMidY(track) - trackH * 0.5, track.size.width, trackH);
    PPDrawRoundedRect(ctx, trackRect, trackH * 0.5, PPColorHex(0x0A1230, 0.95), PPColorHex(0xFFFFFF, 0.10), 1.0);

    CGFloat t = (CGFloat)(_value / 100.0);
    CGFloat knobX = CGRectGetMinX(track) + t * CGRectGetWidth(track);
    CGFloat fillW = MAX(0.0, knobX - CGRectGetMinX(track));
    if (fillW > 1.0) {
        CGRect fill = CGRectMake(CGRectGetMinX(track), trackRect.origin.y, fillW, trackH);
        CGContextSaveGState(ctx);
        CGPathRef clip = CGPathCreateWithRoundedRect(trackRect, trackH * 0.5, trackH * 0.5, NULL);
        CGContextAddPath(ctx, clip);
        CGContextClip(ctx);
        if (self.enabled) {
            PPDrawVerticalGradient(ctx, fill, 0.0, PPColorHex(0x62F7FF, 1.0), PPColorHex(0x22D6EE, 1.0));
        } else {
            PPDrawRoundedRect(ctx, fill, 0.0, PPColorHex(0x9BA8C9, 0.35), nil, 0);
        }
        CGPathRelease(clip);
        CGContextRestoreGState(ctx);
    }

    CGFloat knobR = 9.0;
    CGRect knob = CGRectMake(knobX - knobR, CGRectGetMidY(track) - knobR, knobR * 2.0, knobR * 2.0);
    CGContextSaveGState(ctx);
    if (self.enabled) {
        CGContextSetShadowWithColor(ctx, CGSizeZero, self.hovered || _dragging ? 10.0 : 6.0,
                                    PPColorHex(0x35F2FF, self.hovered || _dragging ? 0.75 : 0.45).CGColor);
    }
    NSColor *knobFill = self.enabled ? [PPTheme textPrimary] : PPColorHex(0x9BA8C9, 0.5);
    CGContextSetFillColorWithColor(ctx, knobFill.CGColor);
    CGContextFillEllipseInRect(ctx, knob);
    CGContextRestoreGState(ctx);
    CGContextSetFillColorWithColor(ctx, (self.enabled ? [PPTheme cyan] : PPColorHex(0x9BA8C9, 0.4)).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectInset(knob, 4.0, 4.0));

    if (self.focusRingVisible && self.enabled) {
        CGPathRef p = CGPathCreateWithRoundedRect(CGRectInset(bounds, 1.5, 1.5), 10.0, 10.0, NULL);
        CGContextAddPath(ctx, p);
        CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x9FFAFF, 0.98).CGColor);
        CGContextSetLineWidth(ctx, 2.0);
        CGContextStrokePath(ctx);
        CGPathRelease(p);
    }
    CGContextRestoreGState(ctx);
}

@end

#pragma mark - PPToggleSwitch

@implementation PPToggleSwitch

- (instancetype)initWithOn:(BOOL)on {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        _on = on;
        [self setAccessibilityRole:NSAccessibilityCheckBoxRole];
        [self setAccessibilityValue:@(_on ? 1 : 0)];
    }
    return self;
}

- (NSSize)intrinsicContentSize {
    return NSMakeSize(54.0, 32.0);
}

- (void)setOn:(BOOL)on {
    [self setOn:on notify:NO];
}

- (void)setOn:(BOOL)on notify:(BOOL)notify {
    BOOL changed = (_on != on);
    _on = on;
    [self setAccessibilityValue:@(_on ? 1 : 0)];
    self.needsDisplay = YES;
    if (changed) {
        if (notify) {
            PPPostUISound(PPAudioSfxUIClick, 0.45f);
            if (self.onChange) self.onChange(_on);
        }
        [self announceAccessibilityValueChanged];
    }
}

- (BOOL)activateControl {
    if (!self.enabled) return NO;
    [self setOn:!_on notify:YES];
    return YES;
}

- (void)drawRect:(NSRect)dirtyRect {
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    CGRect bounds = self.bounds;
    if (bounds.size.width < 20 || bounds.size.height < 12) return;
    CGContextSaveGState(ctx);

    CGFloat h = MIN(28.0, bounds.size.height - 4.0);
    CGFloat w = MIN(50.0, bounds.size.width - 4.0);
    CGRect track = CGRectMake(CGRectGetMidX(bounds) - w * 0.5, CGRectGetMidY(bounds) - h * 0.5, w, h);
    NSColor *offFill = self.enabled ? PPColorHex(0x0B1432, 0.98) : PPColorHex(0x121A34, 0.9);
    NSColor *offStroke = self.enabled ? PPColorHex(0xFFFFFF, 0.16) : PPColorHex(0xFFFFFF, 0.07);
    if (_on && self.enabled) {
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 8.0, PPColorHex(0x35F2FF, 0.42).CGColor);
        PPDrawVerticalGradient(ctx, track, h * 0.5, PPColorHex(0x35F2FF, 0.85), PPColorHex(0x1DBBD9, 0.88));
        CGContextRestoreGState(ctx);
        PPDrawRoundedRect(ctx, CGRectInset(track, 0.5, 0.5), h * 0.5, nil, PPColorHex(0x9FFAFF, 0.55), 1.0);
    } else {
        PPDrawRoundedRect(ctx, track, h * 0.5, _on ? PPColorHex(0x35F2FF, 0.18) : offFill, offStroke, 1.0);
    }

    CGFloat knobD = h - 7.0;
    CGFloat knobX = _on ? (CGRectGetMaxX(track) - 3.5 - knobD) : (CGRectGetMinX(track) + 3.5);
    CGRect knob = CGRectMake(knobX, CGRectGetMidY(track) - knobD * 0.5, knobD, knobD);
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeZero, 3.0, [NSColor colorWithWhite:0.0 alpha:0.35].CGColor);
    CGContextSetFillColorWithColor(ctx, (_on && self.enabled ? [PPTheme ink] : PPColorHex(0xD7E0F7, self.enabled ? 0.95 : 0.45)).CGColor);
    CGContextFillEllipseInRect(ctx, knob);
    CGContextRestoreGState(ctx);

    if (self.focusRingVisible && self.enabled) {
        CGPathRef p = CGPathCreateWithRoundedRect(CGRectInset(track, -4.0, -4.0), h * 0.5 + 4.0, h * 0.5 + 4.0, NULL);
        CGContextAddPath(ctx, p);
        CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x9FFAFF, 0.98).CGColor);
        CGContextSetLineWidth(ctx, 2.0);
        CGContextStrokePath(ctx);
        CGPathRelease(p);
    }
    CGContextRestoreGState(ctx);
}

@end

#pragma mark - PPPillButton

@implementation PPPillButton

- (instancetype)initWithTitle:(NSString *)title selected:(BOOL)selected {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        _title = [title copy] ?: @"";
        _selected = selected;
        [self setAccessibilityRole:NSAccessibilityButtonRole];
        [self setAccessibilityLabel:_title];
        [self setAccessibilityValue:@(_selected ? 1 : 0)];
    }
    return self;
}

- (NSSize)intrinsicContentSize {
    NSFont *font = [PPTheme textFontOfSize:12.5 weight:NSFontWeightSemibold];
    CGFloat tw = ceil([_title sizeWithAttributes:@{ NSFontAttributeName: font }].width);
    return NSMakeSize(MAX(56.0, tw + 26.0), 32.0);
}

- (void)setTitle:(NSString *)title {
    _title = [title copy] ?: @"";
    [self setAccessibilityLabel:_title];
    [self invalidateIntrinsicContentSize];
    self.needsDisplay = YES;
}

- (void)setSelected:(BOOL)selected {
    _selected = selected;
    [self setAccessibilityValue:@(_selected ? 1 : 0)];
    self.needsDisplay = YES;
}

- (BOOL)activateControl {
    PPPostUISound(PPAudioSfxUIClick, 0.45f);
    if (self.onPress) self.onPress(self);
    return YES;
}

- (void)drawRect:(NSRect)dirtyRect {
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    CGRect body = CGRectInset(self.bounds, 2.0, 2.0);
    if (body.size.width <= 4 || body.size.height <= 4) return;
    CGContextSaveGState(ctx);
    BOOL hover = self.hovered && self.enabled;
    CGFloat radius = body.size.height * 0.5;
    if (_selected) {
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 7.0, PPColorHex(0x35F2FF, self.enabled ? 0.40 : 0.12).CGColor);
        PPDrawVerticalGradient(ctx, body, radius, PPColorHex(0x35F2FF, 0.34), PPColorHex(0x35F2FF, 0.14));
        CGContextRestoreGState(ctx);
        PPDrawRoundedRect(ctx, CGRectInset(body, 0.5, 0.5), radius, nil,
                          PPColorHex(0x35F2FF, self.enabled ? (hover ? 0.95 : 0.72) : 0.25), 1.2);
    } else {
        NSColor *fill = hover ? PPColorHex(0xFFFFFF, 0.09) : PPColorHex(0xFFFFFF, 0.04);
        PPDrawRoundedRect(ctx, body, radius, fill, PPColorHex(0xFFFFFF, hover ? 0.20 : 0.11), 1.0);
    }
    NSColor *color = !self.enabled ? PPColorHex(0x9BA8C9, 0.45)
                    : (_selected ? [PPTheme textPrimary] : (hover ? [PPTheme textPrimary] : [PPTheme textMuted]));
    NSFont *font = [PPTheme textFontOfSize:12.5 weight:(_selected ? NSFontWeightBold : NSFontWeightSemibold)];
    NSDictionary *attrs = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: color };
    NSSize ts = [_title sizeWithAttributes:attrs];
    [_title drawAtPoint:NSMakePoint(round(CGRectGetMidX(body) - ts.width * 0.5),
                                    round(CGRectGetMidY(body) - ts.height * 0.5))
         withAttributes:attrs];
    if (self.focusRingVisible && self.enabled) {
        CGPathRef p = CGPathCreateWithRoundedRect(CGRectInset(self.bounds, 1.0, 1.0), radius + 1.5, radius + 1.5, NULL);
        CGContextAddPath(ctx, p);
        CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x9FFAFF, 0.98).CGColor);
        CGContextSetLineWidth(ctx, 2.0);
        CGContextStrokePath(ctx);
        CGPathRelease(p);
    }
    CGContextRestoreGState(ctx);
}

@end

#pragma mark - Convenience factories

NSTextField *PPMakeLabel(NSString *text, NSFont *font, NSColor *color) {
    NSTextField *label = [NSTextField labelWithString:text ?: @""];
    label.font = font;
    label.textColor = color;
    label.backgroundColor = NSColor.clearColor;
    label.bordered = NO;
    label.editable = NO;
    label.selectable = NO;
    label.drawsBackground = NO;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [label setContentCompressionResistancePriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationVertical];
    [label setContentHuggingPriority:NSLayoutPriorityDefaultHigh forOrientation:NSLayoutConstraintOrientationVertical];
    return label;
}

NSTextField *PPMakeWrappingLabel(NSString *text, NSFont *font, NSColor *color) {
    NSTextField *label = PPMakeLabel(text, font, color);
    label.maximumNumberOfLines = 0;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    label.usesSingleLineMode = NO;
    label.cell.wraps = YES;
    label.cell.scrollable = NO;
    [label setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    return label;
}

NSTextField *PPMakeSectionLabel(NSString *text) {
    NSString *upper = text.uppercaseString ?: @"";
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc] initWithString:upper attributes:@{
        NSFontAttributeName: [PPTheme textFontOfSize:11.0 weight:NSFontWeightBold],
        NSForegroundColorAttributeName: [PPTheme textMuted],
        NSKernAttributeName: @1.5,
    }];
    NSTextField *label = [NSTextField labelWithAttributedString:attr];
    label.backgroundColor = NSColor.clearColor;
    label.bordered = NO;
    label.editable = NO;
    label.selectable = NO;
    label.drawsBackground = NO;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    return label;
}

NSStackView *PPMakeStack(NSUserInterfaceLayoutOrientation orientation, CGFloat spacing) {
    NSStackView *stack = [[NSStackView alloc] initWithFrame:NSZeroRect];
    stack.orientation = orientation;
    stack.spacing = spacing;
    stack.alignment = (orientation == NSUserInterfaceLayoutOrientationVertical)
        ? NSLayoutAttributeLeading : NSLayoutAttributeCenterY;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    return stack;
}
