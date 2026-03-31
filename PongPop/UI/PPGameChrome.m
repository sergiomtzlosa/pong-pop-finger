#import "PPGameChrome.h"
#import "PPTheme.h"

#pragma mark - PPStatusPillView

@implementation PPStatusPillView {
    NSString *_title;
    NSColor *_accent;
    CGFloat _fontSize;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _title = @"";
        _accent = [PPTheme cyan];
        _fontSize = 11.5;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        [self setAccessibilityRole:NSAccessibilityStaticTextRole];
        [self setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
        [self setContentCompressionResistancePriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    }
    return self;
}

- (NSString *)title { return _title; }
- (NSColor *)accent { return _accent; }

- (void)setTitle:(NSString *)title accent:(NSColor *)accent {
    title = title ?: @"";
    accent = accent ?: [PPTheme cyan];
    BOOL changed = ![_title isEqualToString:title] || (_accent != accent && ![_accent isEqual:accent]);
    _title = [title copy];
    _accent = accent;
    [self setAccessibilityLabel:_title];
    if (changed) {
        [self invalidateIntrinsicContentSize];
        self.needsDisplay = YES;
    }
}

- (void)setHidden:(BOOL)hidden {
    BOOL was = self.isHidden;
    [super setHidden:hidden];
    if (was != hidden) [self invalidateIntrinsicContentSize];
}

- (NSSize)intrinsicContentSize {
    if (self.isHidden || _title.length == 0) return NSMakeSize(0.0, 0.0);
    NSFont *font = [PPTheme textFontOfSize:_fontSize weight:NSFontWeightSemibold];
    CGFloat tw = ceil([_title sizeWithAttributes:@{ NSFontAttributeName: font }].width);
    return NSMakeSize(tw + 34.0, 28.0);
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    if (_title.length == 0) return;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    CGRect r = CGRectInset(self.bounds, 1.0, 1.0);
    if (r.size.width < 8.0 || r.size.height < 8.0) return;
    CGContextSaveGState(ctx);
    PPDrawPill(ctx, r, [_accent colorWithAlphaComponent:0.15], [_accent colorWithAlphaComponent:0.55]);
    CGFloat dotS = 8.0;
    CGRect dot = CGRectMake(r.origin.x + 10.0, CGRectGetMidY(r) - dotS * 0.5, dotS, dotS);
    CGContextSetFillColorWithColor(ctx, _accent.CGColor);
    CGContextFillEllipseInRect(ctx, dot);
    NSFont *font = [PPTheme textFontOfSize:_fontSize weight:NSFontWeightSemibold];
    NSDictionary *attrs = @{ NSFontAttributeName: font, NSForegroundColorAttributeName: _accent };
    NSSize ts = [_title sizeWithAttributes:attrs];
    [_title drawAtPoint:NSMakePoint(r.origin.x + 24.0, round(CGRectGetMidY(r) - ts.height * 0.5))
         withAttributes:attrs];
    CGContextRestoreGState(ctx);
}

@end

#pragma mark - PPTagView

@implementation PPTagView {
    NSString *_text;
    NSColor *_color;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _text = @"";
        _color = [PPTheme lime];
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.hidden = YES;
        [self setAccessibilityRole:NSAccessibilityStaticTextRole];
    }
    return self;
}

- (void)setText:(NSString *)text color:(NSColor *)color {
    _text = [text copy] ?: @"";
    _color = color ?: [PPTheme lime];
    [self setAccessibilityLabel:_text];
    [self invalidateIntrinsicContentSize];
    self.needsDisplay = YES;
}

- (NSSize)intrinsicContentSize {
    if (_text.length == 0) return NSMakeSize(0.0, 0.0);
    NSDictionary *attrs = @{ NSFontAttributeName: [PPTheme textFontOfSize:11.0 weight:NSFontWeightHeavy], NSKernAttributeName: @1.2 };
    CGFloat tw = ceil([_text sizeWithAttributes:attrs].width);
    return NSMakeSize(tw + 26.0, 26.0);
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    if (_text.length == 0 || self.isHidden) return;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    CGRect r = CGRectInset(self.bounds, 1.0, 1.0);
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeZero, 10.0, [_color colorWithAlphaComponent:0.55].CGColor);
    PPDrawPill(ctx, r, _color, nil);
    CGContextRestoreGState(ctx);
    NSDictionary *attrs = @{ NSFontAttributeName: [PPTheme textFontOfSize:11.0 weight:NSFontWeightHeavy],
                             NSForegroundColorAttributeName: [PPTheme ink], NSKernAttributeName: @1.2 };
    NSSize ts = [_text sizeWithAttributes:attrs];
    [_text drawAtPoint:NSMakePoint(round(CGRectGetMidX(r) - ts.width * 0.5), round(CGRectGetMidY(r) - ts.height * 0.5))
        withAttributes:attrs];
}

@end

#pragma mark - PPHudBarView

@implementation PPHudBarView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) self.translatesAutoresizingMaskIntoConstraints = NO;
    return self;
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    CGRect b = self.bounds;
    PPDrawVerticalGradient(ctx, b, 0.0, PPColorHex(0x0D1639, 0.98), PPColorHex(0x080D24, 0.97));
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0.0, -2.0), 8.0, PPColorHex(0x35F2FF, 0.45).CGColor);
    CGContextSetFillColorWithColor(ctx, PPColorHex(0x35F2FF, 0.30).CGColor);
    CGContextFillRect(ctx, CGRectMake(0.0, 0.0, b.size.width, 1.5));
    CGContextRestoreGState(ctx);
}

@end

#pragma mark - PPGameResult

@implementation PPGameResult
@end

#pragma mark - Overlay base

@interface PPOverlayPanelView : NSView
@end

@implementation PPOverlayPanelView
- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) self.translatesAutoresizingMaskIntoConstraints = NO;
    return self;
}
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    CGRect r = CGRectInset(self.bounds, 1.0, 1.0);
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0.0, -8.0), 34.0, PPColorHex(0x000000, 0.55).CGColor);
    PPDrawRoundedRect(ctx, r, 24.0, PPColorHex(0x0E1739, 0.97), nil, 0.0);
    CGContextRestoreGState(ctx);
    PPDrawRoundedRect(ctx, r, 24.0, nil, PPColorHex(0xFFFFFF, 0.12), 1.5);
    // Top accent line.
    PPDrawRoundedRect(ctx, CGRectMake(CGRectGetMidX(r) - 44.0, CGRectGetMaxY(r) - 11.0, 88.0, 3.0),
                      1.5, PPColorHex(0x35F2FF, 0.85), nil, 0.0);
}
@end

@implementation PPOverlayBaseView

- (instancetype)initWithPanelWidth:(CGFloat)panelWidth {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.wantsLayer = YES;
        self.accessibilityRole = NSAccessibilityGroupRole;
        _contentWidth = panelWidth - 72.0;

        NSVisualEffectView *effect = [[NSVisualEffectView alloc] initWithFrame:NSZeroRect];
        effect.translatesAutoresizingMaskIntoConstraints = NO;
        effect.material = NSVisualEffectMaterialHUDWindow;
        effect.blendingMode = NSVisualEffectBlendingModeWithinWindow;
        effect.state = NSVisualEffectStateActive;
        [self addSubview:effect];

        NSView *tint = [[NSView alloc] initWithFrame:NSZeroRect];
        tint.translatesAutoresizingMaskIntoConstraints = NO;
        tint.wantsLayer = YES;
        tint.layer.backgroundColor = [NSColor colorWithWhite:0.0 alpha:0.46].CGColor;
        [self addSubview:tint];

        _panel = [[PPOverlayPanelView alloc] initWithFrame:NSZeroRect];
        [self addSubview:_panel];

        _stack = PPMakeStack(NSUserInterfaceLayoutOrientationVertical, 12.0);
        _stack.alignment = NSLayoutAttributeCenterX;
        [_panel addSubview:_stack];

        [NSLayoutConstraint activateConstraints:@[
            [effect.topAnchor constraintEqualToAnchor:self.topAnchor],
            [effect.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [effect.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [effect.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [tint.topAnchor constraintEqualToAnchor:self.topAnchor],
            [tint.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [tint.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [tint.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_panel.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [_panel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_panel.widthAnchor constraintEqualToConstant:panelWidth],
            [_panel.topAnchor constraintGreaterThanOrEqualToAnchor:self.topAnchor constant:20.0],
            [_panel.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.leadingAnchor constant:20.0],
            [_stack.topAnchor constraintEqualToAnchor:_panel.topAnchor constant:32.0],
            [_stack.bottomAnchor constraintEqualToAnchor:_panel.bottomAnchor constant:-28.0],
            [_stack.leadingAnchor constraintEqualToAnchor:_panel.leadingAnchor constant:36.0],
            [_stack.trailingAnchor constraintEqualToAnchor:_panel.trailingAnchor constant:-36.0],
        ]];
    }
    return self;
}

- (void)addArranged:(NSView *)view {
    [self.stack addArrangedSubview:view];
}

- (NSTextField *)centeredLabel:(NSString *)text font:(NSFont *)font color:(NSColor *)color wrapping:(BOOL)wrapping {
    NSTextField *label = wrapping ? PPMakeWrappingLabel(text, font, color) : PPMakeLabel(text, font, color);
    label.alignment = NSTextAlignmentCenter;
    if (wrapping) {
        [label.widthAnchor constraintEqualToConstant:self.contentWidth].active = YES;
    }
    [self addArranged:label];
    return label;
}

- (void)addSpacer:(CGFloat)height {
    NSView *spacer = [[NSView alloc] initWithFrame:NSZeroRect];
    spacer.translatesAutoresizingMaskIntoConstraints = NO;
    [spacer.heightAnchor constraintEqualToConstant:height].active = YES;
    [spacer.widthAnchor constraintEqualToConstant:1.0].active = YES;
    [self addArranged:spacer];
}

@end

#pragma mark - Pause overlay

@implementation PPPauseOverlayView {
    NSTextField *_subtitleLabel;
    NSTextField *_messageLabel;
    NSTextField *_controlsLabel;
}

- (instancetype)initWithSubtitle:(NSString *)subtitle controlsSummary:(NSString *)summary {
    self = [super initWithPanelWidth:464.0];
    if (self) {
        self.accessibilityLabel = @"Pause menu";
        CGFloat cw = self.contentWidth;

        [self centeredLabel:@"PAUSED" font:[PPTheme displayFontOfSize:40.0 weight:NSFontWeightHeavy] color:[PPTheme textPrimary] wrapping:NO];
        _subtitleLabel = [self centeredLabel:subtitle font:[PPTheme textFontOfSize:13.5 weight:NSFontWeightSemibold] color:[PPTheme cyan] wrapping:NO];
        _messageLabel = [self centeredLabel:@"" font:[PPTheme textFontOfSize:13.0 weight:NSFontWeightMedium] color:[PPTheme amber] wrapping:YES];
        _messageLabel.hidden = YES;
        [self addSpacer:4.0];

        _resumeButton = [[PPButton alloc] initWithTitle:@"Resume" icon:PPIconPlay hasIcon:YES style:PPButtonStylePrimary];
        _resumeButton.hero = YES;
        __weak PPPauseOverlayView *weakSelf = self;
        _resumeButton.onPress = ^(PPButton *b) { (void)b; if (weakSelf.onResume) weakSelf.onResume(); };
        _restartButton = [[PPButton alloc] initWithTitle:@"Restart Match" icon:PPIconRestart hasIcon:YES style:PPButtonStyleSecondary];
        _restartButton.onPress = ^(PPButton *b) { (void)b; if (weakSelf.onRestart) weakSelf.onRestart(); };
        _settingsButton = [[PPButton alloc] initWithTitle:@"Settings" icon:PPIconGear hasIcon:YES style:PPButtonStyleGhost];
        _settingsButton.onPress = ^(PPButton *b) { (void)b; if (weakSelf.onSettings) weakSelf.onSettings(); };
        _quitButton = [[PPButton alloc] initWithTitle:@"Quit to Menu" icon:PPIconBack hasIcon:YES style:PPButtonStyleGhost];
        _quitButton.onPress = ^(PPButton *b) { (void)b; if (weakSelf.onQuit) weakSelf.onQuit(); };
        for (PPButton *b in @[_resumeButton, _restartButton, _settingsButton, _quitButton]) {
            b.translatesAutoresizingMaskIntoConstraints = NO;
            [b.widthAnchor constraintEqualToConstant:cw].active = YES;
            [self addArranged:b];
            [self.stack setCustomSpacing:8.0 afterView:b];
        }
        [self addSpacer:2.0];
        _controlsLabel = [self centeredLabel:summary font:[PPTheme textFontOfSize:12.0 weight:NSFontWeightMedium] color:[PPTheme textMuted] wrapping:YES];
        [self centeredLabel:@"Esc / P resume  ·  R restart  ·  M mute"
                       font:[PPTheme textFontOfSize:11.0 weight:NSFontWeightMedium]
                      color:PPColorHex(0x9BA8C9, 0.8) wrapping:NO];
    }
    return self;
}

- (void)setMessage:(nullable NSString *)message {
    _messageLabel.stringValue = message ?: @"";
    _messageLabel.hidden = (message.length == 0);
}

- (void)focusDefaultButton {
    NSWindow *window = self.window;
    if (window) [window makeFirstResponder:self.resumeButton];
}

@end

#pragma mark - Game-over overlay

@implementation PPGameOverOverlayView {
    NSTextField *_headlineLabel;
    NSTextField *_subtitleLabel;
    PPTagView *_badgeView;
    NSStackView *_statsRow;
    NSTextField *_hintLabel;
}

- (instancetype)init {
    self = [super initWithPanelWidth:540.0];
    if (self) {
        self.accessibilityLabel = @"Game over";
        _headlineLabel = [self centeredLabel:@"VICTORY" font:[PPTheme displayFontOfSize:44.0 weight:NSFontWeightHeavy]
                                       color:[PPTheme cyan] wrapping:NO];
        _badgeView = [[PPTagView alloc] initWithFrame:NSZeroRect];
        [self addArranged:_badgeView];
        _subtitleLabel = [self centeredLabel:@"" font:[PPTheme textFontOfSize:16.0 weight:NSFontWeightSemibold]
                                       color:[PPTheme textPrimary] wrapping:YES];
        [self addSpacer:2.0];

        _statsRow = PPMakeStack(NSUserInterfaceLayoutOrientationHorizontal, 10.0);
        _statsRow.distribution = NSStackViewDistributionFillEqually;
        _statsRow.alignment = NSLayoutAttributeTop;
        _statsRow.translatesAutoresizingMaskIntoConstraints = NO;
        [_statsRow.widthAnchor constraintEqualToConstant:self.contentWidth].active = YES;
        [self addArranged:_statsRow];
        [self addSpacer:6.0];

        __weak PPGameOverOverlayView *weakSelf = self;
        _playAgainButton = [[PPButton alloc] initWithTitle:@"Play Again" icon:PPIconRestart hasIcon:YES style:PPButtonStylePrimary];
        _playAgainButton.hero = YES;
        _playAgainButton.onPress = ^(PPButton *b) { (void)b; if (weakSelf.onPlayAgain) weakSelf.onPlayAgain(); };
        _changeModeButton = [[PPButton alloc] initWithTitle:@"Change Mode" icon:PPIconArrowRight hasIcon:YES style:PPButtonStyleSecondary];
        _changeModeButton.onPress = ^(PPButton *b) { (void)b; if (weakSelf.onChangeMode) weakSelf.onChangeMode(); };
        for (PPButton *b in @[_playAgainButton, _changeModeButton]) {
            b.translatesAutoresizingMaskIntoConstraints = NO;
            [b.widthAnchor constraintEqualToConstant:self.contentWidth].active = YES;
            [self addArranged:b];
        }
        [self.stack setCustomSpacing:8.0 afterView:_playAgainButton];
        _hintLabel = [self centeredLabel:@"Return play again  ·  Esc change mode"
                                    font:[PPTheme textFontOfSize:11.0 weight:NSFontWeightMedium]
                                   color:PPColorHex(0x9BA8C9, 0.8) wrapping:NO];
    }
    return self;
}

- (void)configureWithResult:(PPGameResult *)result {
    _headlineLabel.stringValue = result.headline.uppercaseString ?: @"GAME OVER";
    _headlineLabel.textColor = result.positive ? [PPTheme cyan] : [PPTheme magenta];
    _subtitleLabel.stringValue = result.subtitle ?: @"";
    if (result.badgeText.length > 0) {
        [_badgeView setText:result.badgeText color:[PPTheme lime]];
        _badgeView.hidden = NO;
    } else {
        _badgeView.hidden = YES;
    }
    for (NSView *v in [NSArray arrayWithArray:_statsRow.arrangedSubviews]) {
        [_statsRow removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    NSUInteger count = MIN(result.statTitles.count, result.statValues.count);
    for (NSUInteger i = 0; i < count; i++) {
        NSStackView *col = PPMakeStack(NSUserInterfaceLayoutOrientationVertical, 4.0);
        col.alignment = NSLayoutAttributeCenterX;
        NSTextField *value = PPMakeLabel(result.statValues[i], [PPTheme monoFontOfSize:23.0 weight:NSFontWeightBold], [PPTheme textPrimary]);
        value.alignment = NSTextAlignmentCenter;
        NSTextField *title = PPMakeSectionLabel(result.statTitles[i]);
        title.alignment = NSTextAlignmentCenter;
        [col addArrangedSubview:value];
        [col addArrangedSubview:title];
        // Fixed-height card behind each stat.
        NSView *card = [[NSView alloc] initWithFrame:NSZeroRect];
        card.translatesAutoresizingMaskIntoConstraints = NO;
        card.wantsLayer = YES;
        card.layer.backgroundColor = PPColorHex(0xFFFFFF, 0.045).CGColor;
        card.layer.cornerRadius = 12.0;
        card.layer.borderWidth = 1.0;
        card.layer.borderColor = PPColorHex(0xFFFFFF, 0.08).CGColor;
        [card addSubview:col];
        [NSLayoutConstraint activateConstraints:@[
            [col.topAnchor constraintEqualToAnchor:card.topAnchor constant:12.0],
            [col.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-12.0],
            [col.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:6.0],
            [col.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-6.0],
        ]];
        [_statsRow addArrangedSubview:card];
    }
    self.accessibilityLabel = [NSString stringWithFormat:@"%@. %@", result.headline ?: @"Game over", result.subtitle ?: @""];
}

- (void)focusDefaultButton {
    NSWindow *window = self.window;
    if (window) [window makeFirstResponder:self.playAgainButton];
}

@end
