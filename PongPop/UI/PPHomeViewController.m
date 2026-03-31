#import "PPHomeViewController.h"
#import "PPControls.h"
#import "PPTheme.h"
#import "PPInputManager.h"
#import <math.h>

static void PPHomeDrawText(NSString *text, CGRect rect, NSFont *font, NSColor *color,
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

static void PPHomeDrawTextCenteredY(NSString *text, CGRect rect, NSFont *font, NSColor *color,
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

static NSColor *PPHomeAccentForMode(PPGameMode mode) {
    switch (mode) {
        case PPGameModeClassic: return [PPTheme cyan];
        case PPGameModeBreakout: return [PPTheme magenta];
        default: return [PPTheme amber];
    }
}

/// Shrinks a single-line font until `text` fits `width` (down to `minSize`).
static NSFont *PPHomeFittedFont(NSString *text, CGFloat width, CGFloat preferredSize,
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

static NSString *PPHomeFormatInt(int value) {
    NSNumberFormatter *f = [[NSNumberFormatter alloc] init];
    f.numberStyle = NSNumberFormatterDecimalStyle;
    f.groupingSeparator = @",";
    f.groupingSize = 3;
    f.usesGroupingSeparator = YES;
    return [f stringFromNumber:@(value)] ?: [NSString stringWithFormat:@"%d", value];
}

#pragma mark - Drawn building blocks

/// Rounded translucent panel used behind the launch panel and record boxes.
@interface PPHomePanelView : NSView
@property (nonatomic, strong, nullable) NSColor *accent;
@property (nonatomic, assign) CGFloat radius;
@property (nonatomic, assign) BOOL subtle;
@end

@implementation PPHomePanelView
- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _radius = 22.0;
        _accent = [PPTheme cyan];
        self.translatesAutoresizingMaskIntoConstraints = NO;
    }
    return self;
}
- (BOOL)isOpaque { return NO; }
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGRect r = CGRectInset(self.bounds, 1.0, 1.0);
    if (r.size.width < 12.0 || r.size.height < 12.0) return;
    CGContextSaveGState(ctx);
    if (!self.subtle) {
        CGContextSetShadowWithColor(ctx, CGSizeMake(0.0, -10.0), 30.0, PPColorHex(0x000000, 0.42).CGColor);
    }
    NSColor *top = self.subtle ? PPColorHex(0x1A2853, 0.78) : PPColorHex(0x172450, 0.96);
    NSColor *bottom = self.subtle ? PPColorHex(0x101939, 0.78) : PPColorHex(0x0D1636, 0.96);
    PPDrawVerticalGradient(ctx, r, self.radius, top, bottom);
    CGContextRestoreGState(ctx);
    NSColor *stroke = self.subtle ? PPColorHex(0xFFFFFF, 0.09)
                                  : [self.accent ?: [PPTheme cyan] colorWithAlphaComponent:0.28];
    PPDrawRoundedRect(ctx, CGRectInset(r, 0.5, 0.5), self.radius - 0.5, nil, stroke, 1.2);
    if (!self.subtle) {
        NSColor *accent = self.accent ?: [PPTheme cyan];
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 9.0, [accent colorWithAlphaComponent:0.65].CGColor);
        PPDrawRoundedRect(ctx, CGRectMake(CGRectGetMidX(r) - 36.0, CGRectGetMaxY(r) - 8.0, 72.0, 3.0),
                          1.5, [accent colorWithAlphaComponent:0.9], nil, 0.0);
        CGContextRestoreGState(ctx);
    }
}
@end

/// Small rounded callout that contains the live control hint and camera note.
@interface PPHomeHintBox : NSView
@property (nonatomic, strong) NSColor *accent;
@end

@implementation PPHomeHintBox
- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _accent = [PPTheme cyan];
        self.translatesAutoresizingMaskIntoConstraints = NO;
    }
    return self;
}
- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGRect r = CGRectInset(self.bounds, 0.5, 0.5);
    PPDrawRoundedRect(ctx, r, 13.0, PPColorHex(0x0A1230, 0.72), PPColorHex(0xFFFFFF, 0.07), 1.0);
    PPDrawRoundedRect(ctx, CGRectMake(r.origin.x + 2.0, r.origin.y + 11.0, 3.0, r.size.height - 22.0),
                      1.5, [self.accent colorWithAlphaComponent:0.9], nil, 0.0);
}
@end

#pragma mark - Mode card

@interface PPModeCardView : PPControlView
@property (nonatomic, assign) PPGameMode mode;
@property (nonatomic, assign, getter=isSelected) BOOL selected;
@property (nonatomic, copy) NSString *recordText;
@property (nonatomic, copy, nullable) void (^onSelect)(PPGameMode mode);
- (instancetype)initWithMode:(PPGameMode)mode;
@end

@implementation PPModeCardView

- (instancetype)initWithMode:(PPGameMode)mode {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        _mode = mode;
        _recordText = @"";
        [self setAccessibilityRole:NSAccessibilityRadioButtonRole];
        [self setAccessibilityLabel:[NSString stringWithFormat:@"%@. %@", [PPTheme nameForMode:mode], [PPTheme taglineForMode:mode]]];
        [self setAccessibilityValue:@NO];
        [self setAccessibilityHelp:@"Press to select this mode."];
    }
    return self;
}

- (BOOL)isAccessibilityElement { return YES; }

- (void)setSelected:(BOOL)selected {
    if (_selected == selected) return;
    _selected = selected;
    [self setAccessibilityValue:@(_selected ? 1 : 0)];
    [self setAccessibilityHelp:_selected ? @"Selected. Press to configure this mode." : @"Press to select this mode."];
    self.needsDisplay = YES;
}

- (void)setRecordText:(NSString *)recordText {
    _recordText = [recordText copy] ?: @"";
    self.needsDisplay = YES;
}

- (BOOL)activateControl {
    PPPostUISound(PPAudioSfxUIClick, 0.45f);
    if (self.onSelect) self.onSelect(self.mode);
    return YES;
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGRect body = CGRectInset(self.bounds, 3.0, 3.0);
    CGFloat W = body.size.width, H = body.size.height;
    if (W < 40.0 || H < 40.0) return;
    CGFloat left = CGRectGetMinX(body), right = CGRectGetMaxX(body);
    CGFloat top = CGRectGetMaxY(body), bottom = CGRectGetMinY(body);
    BOOL sel = self.selected;
    BOOL hover = self.hovered && self.enabled;
    NSColor *accent = PPHomeAccentForMode(self.mode);

    // Card body.
    CGContextSaveGState(ctx);
    if (sel) CGContextSetShadowWithColor(ctx, CGSizeZero, 20.0, [accent colorWithAlphaComponent:0.30].CGColor);
    else CGContextSetShadowWithColor(ctx, CGSizeMake(0.0, -6.0), 16.0, PPColorHex(0x000000, 0.30).CGColor);
    NSColor *topColor = sel ? PPColorHex(0x1D2F63, 0.99) : PPColorHex(0x141F45, 0.95);
    NSColor *bottomColor = sel ? PPColorHex(0x0E193C, 0.99) : PPColorHex(0x0C1430, 0.95);
    if (hover && !sel) { topColor = PPColorHex(0x18264F, 0.97); bottomColor = PPColorHex(0x0E1838, 0.97); }
    PPDrawVerticalGradient(ctx, body, 20.0, topColor, bottomColor);
    CGContextRestoreGState(ctx);

    NSColor *stroke = sel ? [accent colorWithAlphaComponent:0.88]
                    : (hover ? [accent colorWithAlphaComponent:0.50] : PPColorHex(0xFFFFFF, 0.10));
    PPDrawRoundedRect(ctx, CGRectInset(body, 0.5, 0.5), 19.5, nil, stroke, sel ? 1.7 : 1.1);
    if (sel) {
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 9.0, [accent colorWithAlphaComponent:0.7].CGColor);
        PPDrawRoundedRect(ctx, CGRectMake(CGRectGetMidX(body) - 26.0, top - 7.0, 52.0, 3.0), 1.5, accent, nil, 0.0);
        CGContextRestoreGState(ctx);
    }
    if (self.pressed) {
        PPDrawRoundedRect(ctx, body, 20.0, PPColorHex(0xFFFFFF, 0.05), nil, 0.0);
    }

    // Vector art.
    CGFloat artH = 74.0;
    CGRect artRect = CGRectMake(left + 11.0, top - 11.0 - artH, W - 22.0, artH);
    PPDrawModeArt(ctx, artRect, self.mode, sel);

    // Title + selection check.
    CGFloat titleCenterY = CGRectGetMinY(artRect) - 17.0;
    CGFloat checkD = 20.0;
    CGRect checkRect = CGRectMake(right - 12.0 - checkD, titleCenterY - checkD * 0.5, checkD, checkD);
    CGFloat titleMaxX = CGRectGetMinX(checkRect) - 6.0;
    PPHomeDrawTextCenteredY([PPTheme nameForMode:self.mode],
                            CGRectMake(left + 14.0, titleCenterY - 16.0, titleMaxX - (left + 14.0), 32.0),
                            [PPTheme displayFontOfSize:20.0 weight:NSFontWeightBold], [PPTheme textPrimary],
                            NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 0.0);
    if (sel) {
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 7.0, [accent colorWithAlphaComponent:0.6].CGColor);
        CGContextSetFillColorWithColor(ctx, accent.CGColor);
        CGContextFillEllipseInRect(ctx, checkRect);
        CGContextRestoreGState(ctx);
        PPDrawIcon(ctx, CGRectInset(checkRect, 4.5, 4.5), PPIconCheck, [PPTheme ink], 2.4);
    } else {
        CGContextSetStrokeColorWithColor(ctx, PPColorHex(0xFFFFFF, hover ? 0.36 : 0.20).CGColor);
        CGContextSetLineWidth(ctx, 1.4);
        CGContextStrokeEllipseInRect(ctx, CGRectInset(checkRect, 0.7, 0.7));
    }

    // Tagline.
    CGFloat tagY = titleCenterY - 15.0 - 8.0;
    NSString *tagline = [PPTheme taglineForMode:self.mode];
    NSFont *tagFont = PPHomeFittedFont(tagline, W - 28.0, 11.5, 9.0, NSFontWeightBold, 0.9);
    PPHomeDrawTextCenteredY(tagline,
                            CGRectMake(left + 14.0, tagY - 9.0, W - 28.0, 18.0),
                            tagFont,
                            sel ? accent : [accent colorWithAlphaComponent:0.82],
                            NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 0.9);

    // Description (up to two lines).
    NSString *desc = @"";
    switch (self.mode) {
        case PPGameModeClassic: desc = @"First to 7. Every paddle hit adds speed and spin."; break;
        case PPGameModeBreakout: desc = @"Three brick levels, pickups and armored rows."; break;
        default: desc = @"60 seconds. Hit lit wall zones for combo points."; break;
    }
    CGFloat descTop = tagY - 9.0 - 6.0;
    PPHomeDrawText(desc, CGRectMake(left + 14.0, descTop - 32.0, W - 28.0, 32.0),
                   [PPTheme textFontOfSize:11.5 weight:NSFontWeightMedium], [PPTheme textMuted],
                   NSTextAlignmentLeft, NSLineBreakByWordWrapping, 0.1, 1.5);

    // Record footer.
    CGFloat footerY = bottom + 12.0;
    CGContextSetFillColorWithColor(ctx, PPColorHex(0xFFFFFF, 0.07).CGColor);
    CGContextFillRect(ctx, CGRectMake(left + 14.0, footerY + 20.0, W - 28.0, 1.0));
    CGRect trophyRect = CGRectMake(left + 14.0, footerY + 1.0, 13.0, 13.0);
    PPDrawIcon(ctx, trophyRect, PPIconTrophy, sel ? accent : PPColorHex(0x9BA8C9, 0.85), 1.5);
    NSFont *recordFont = PPHomeFittedFont(self.recordText, W - 33.0 - 14.0, 11.0, 8.5, NSFontWeightBold, 0.7);
    PPHomeDrawTextCenteredY(self.recordText,
                            CGRectMake(left + 33.0, footerY - 2.0, W - 33.0 - 14.0, 20.0),
                            recordFont,
                            sel ? [PPTheme textPrimary] : [PPTheme textMuted],
                            NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 0.7);

    if (self.focusRingVisible && self.enabled) {
        CGPathRef p = CGPathCreateWithRoundedRect(CGRectInset(self.bounds, 0.5, 0.5), 22.0, 22.0, NULL);
        CGContextAddPath(ctx, p);
        CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x9FFAFF, 0.98).CGColor);
        CGContextSetLineWidth(ctx, 2.2);
        CGContextStrokePath(ctx);
        CGPathRelease(p);
    }
}

@end

#pragma mark - Home view controller

@implementation PPHomeViewController {
    BOOL _twoPlayer;
    BOOL _reloading;
    BOOL _didLoadInitialMode;
    PPGameMode _selectedMode;

    NSTextField *_subtitleLabel;
    NSStackView *_cardsRow;
    NSMutableArray<PPModeCardView *> *_cards;

    PPHomePanelView *_panel;
    NSTextField *_panelTitleLabel;
    NSStackView *_difficultyRow;
    NSStackView *_opponentRow;
    NSStackView *_sourceRow;
    PPSegmentedControl *_difficultyControl;
    PPSegmentedControl *_opponentControl;
    PPSegmentedControl *_sourceControl;
    PPHomeHintBox *_hintBox;
    NSTextField *_hintLabel;
    NSTextField *_cameraNoteLabel;

    PPHomePanelView *_summaryBox;
    NSTextField *_summaryTitleLabel;
    NSTextField *_summaryPrimaryLabel;
    NSTextField *_summarySecondaryLabel;
    PPButton *_cameraSetupButton;
    PPButton *_playButton;
    NSTextField *_playHintLabel;
}

- (instancetype)initWithStore:(PPAppStore *)store {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _store = store;
        _selectedMode = PPGameModeClassic;
        _twoPlayer = NO;
        _cards = [NSMutableArray array];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (PPGameMode)selectedMode { return _selectedMode; }

#pragma mark - View setup

- (void)loadView {
    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 1060, 760)];
    root.translatesAutoresizingMaskIntoConstraints = NO;
    self.view = root;

    NSTextField *title = PPMakeLabel(@"Pick your arena", [PPTheme displayFontOfSize:36.0 weight:NSFontWeightHeavy], [PPTheme textPrimary]);
    title.accessibilityRole = PPHeadingAccessibilityRole();
    _subtitleLabel = PPMakeLabel(@"Three neon arcade modes. Play with your keyboard, mouse, or whole-hand camera tracking.",
                                 [PPTheme textFontOfSize:13.5 weight:NSFontWeightMedium], [PPTheme textMuted]);
    [root addSubview:title];
    [root addSubview:_subtitleLabel];

    _cardsRow = PPMakeStack(NSUserInterfaceLayoutOrientationHorizontal, 14.0);
    _cardsRow.distribution = NSStackViewDistributionFillEqually;
    _cardsRow.alignment = NSLayoutAttributeTop;
    __weak PPHomeViewController *weakSelf = self;
    for (NSInteger m = PPGameModeClassic; m <= PPGameModeBlitz; m++) {
        PPModeCardView *card = [[PPModeCardView alloc] initWithMode:(PPGameMode)m];
        card.translatesAutoresizingMaskIntoConstraints = NO;
        card.onSelect = ^(PPGameMode mode) { [weakSelf selectMode:mode]; };
        [card.heightAnchor constraintEqualToConstant:212.0].active = YES;
        [_cardsRow addArrangedSubview:card];
        [_cards addObject:card];
    }
    [root addSubview:_cardsRow];

    _panel = [[PPHomePanelView alloc] initWithFrame:NSZeroRect];
    [root addSubview:_panel];
    [self buildLaunchPanel];

    [NSLayoutConstraint activateConstraints:@[
        [title.topAnchor constraintEqualToAnchor:root.topAnchor constant:12.0],
        [title.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:32.0],
        [title.trailingAnchor constraintLessThanOrEqualToAnchor:root.trailingAnchor constant:-32.0],
        [_subtitleLabel.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:1.0],
        [_subtitleLabel.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [_subtitleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:root.trailingAnchor constant:-32.0],

        [_cardsRow.topAnchor constraintEqualToAnchor:_subtitleLabel.bottomAnchor constant:12.0],
        [_cardsRow.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:32.0],
        [_cardsRow.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-32.0],
        [_cardsRow.heightAnchor constraintEqualToConstant:212.0],

        [_panel.topAnchor constraintEqualToAnchor:_cardsRow.bottomAnchor constant:14.0],
        [_panel.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:32.0],
        [_panel.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-32.0],
        [_panel.bottomAnchor constraintEqualToAnchor:root.bottomAnchor constant:-14.0],
        [_panel.heightAnchor constraintGreaterThanOrEqualToConstant:296.0],
    ]];
}

- (NSStackView *)rowWithTitle:(NSString *)title control:(NSView *)control {
    NSTextField *label = PPMakeLabel(title, [PPTheme textFontOfSize:13.0 weight:NSFontWeightMedium], [PPTheme textMuted]);
    [label.widthAnchor constraintEqualToConstant:86.0].active = YES;
    NSStackView *row = PPMakeStack(NSUserInterfaceLayoutOrientationHorizontal, 10.0);
    row.alignment = NSLayoutAttributeCenterY;
    [row addArrangedSubview:label];
    [row addArrangedSubview:control];
    [row.heightAnchor constraintEqualToConstant:38.0].active = YES;
    return row;
}

- (void)buildLaunchPanel {
    __weak PPHomeViewController *weakSelf = self;

    _panelTitleLabel = PPMakeLabel(@"Classic Pong", [PPTheme displayFontOfSize:24.0 weight:NSFontWeightHeavy], [PPTheme textPrimary]);
    _panelTitleLabel.accessibilityRole = PPHeadingAccessibilityRole();

    _difficultyControl = [[PPSegmentedControl alloc] initWithItems:@[ @"Easy", @"Normal", @"Hard" ]];
    [_difficultyControl setAccessibilityLabel:@"Difficulty"];
    _difficultyControl.onChange = ^(NSInteger index) {
        PPHomeViewController *ss = weakSelf;
        if (ss && (NSInteger)ss.store.difficulty != index) ss.store.difficulty = (PPDifficulty)index;
    };
    _opponentControl = [[PPSegmentedControl alloc] initWithItems:@[ @"1P vs AI", @"2P Local" ]];
    [_opponentControl setAccessibilityLabel:@"Opponent"];
    _opponentControl.onChange = ^(NSInteger index) { [weakSelf opponentChangedTo2P:(index == 1)]; };
    _sourceControl = [[PPSegmentedControl alloc] initWithItems:@[ @"Keyboard", @"Mouse", @"Camera" ]];
    [_sourceControl setAccessibilityLabel:@"Control source"];
    _sourceControl.onChange = ^(NSInteger index) {
        PPHomeViewController *ss = weakSelf;
        if (ss && ss.store.controlSource != index) ss.store.controlSource = index;
    };

    _difficultyRow = [self rowWithTitle:@"Difficulty" control:_difficultyControl];
    _opponentRow = [self rowWithTitle:@"Opponent" control:_opponentControl];
    _sourceRow = [self rowWithTitle:@"Controls" control:_sourceControl];
    // Hint + camera privacy note.
    _hintBox = [[PPHomeHintBox alloc] initWithFrame:NSZeroRect];
    _hintLabel = PPMakeWrappingLabel(@"", [PPTheme textFontOfSize:12.5 weight:NSFontWeightSemibold], [PPTheme textPrimary]);
    _cameraNoteLabel = PPMakeWrappingLabel(@"Privacy: video stays on this Mac, is never saved or sent, and is only used to track your hand. Permission is requested when you press Play.",
                                           [PPTheme textFontOfSize:11.5 weight:NSFontWeightMedium], [PPTheme textMuted]);
    NSStackView *hintStack = PPMakeStack(NSUserInterfaceLayoutOrientationVertical, 4.0);
    hintStack.alignment = NSLayoutAttributeLeading;
    [hintStack addArrangedSubview:_hintLabel];
    [hintStack addArrangedSubview:_cameraNoteLabel];
    [_hintBox addSubview:hintStack];
    [NSLayoutConstraint activateConstraints:@[
        [hintStack.topAnchor constraintEqualToAnchor:_hintBox.topAnchor constant:10.0],
        [hintStack.bottomAnchor constraintEqualToAnchor:_hintBox.bottomAnchor constant:-10.0],
        [hintStack.leadingAnchor constraintEqualToAnchor:_hintBox.leadingAnchor constant:14.0],
        [hintStack.trailingAnchor constraintEqualToAnchor:_hintBox.trailingAnchor constant:-10.0],
        [_hintLabel.widthAnchor constraintEqualToAnchor:hintStack.widthAnchor],
        [_cameraNoteLabel.widthAnchor constraintEqualToAnchor:hintStack.widthAnchor],
    ]];

    NSStackView *left = PPMakeStack(NSUserInterfaceLayoutOrientationVertical, 6.0);
    left.alignment = NSLayoutAttributeLeading;
    [left addArrangedSubview:PPMakeSectionLabel(@"Match setup")];
    [left addArrangedSubview:_panelTitleLabel];
    [left setCustomSpacing:4.0 afterView:_panelTitleLabel];
    [left addArrangedSubview:_difficultyRow];
    [left addArrangedSubview:_opponentRow];
    [left addArrangedSubview:_sourceRow];
    [left addArrangedSubview:_hintBox];
    _hintBox.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [_difficultyRow.widthAnchor constraintEqualToAnchor:left.widthAnchor],
        [_opponentRow.widthAnchor constraintEqualToAnchor:left.widthAnchor],
        [_sourceRow.widthAnchor constraintEqualToAnchor:left.widthAnchor],
        [_hintBox.widthAnchor constraintEqualToAnchor:left.widthAnchor],
    ]];

    // Right column: record summary + Play.
    NSStackView *right = PPMakeStack(NSUserInterfaceLayoutOrientationVertical, 8.0);
    right.alignment = NSLayoutAttributeLeading;

    _summaryBox = [[PPHomePanelView alloc] initWithFrame:NSZeroRect];
    _summaryBox.subtle = YES;
    _summaryBox.radius = 16.0;
    _summaryTitleLabel = PPMakeSectionLabel(@"Your record");
    _summaryPrimaryLabel = PPMakeLabel(@"", [PPTheme displayFontOfSize:18.0 weight:NSFontWeightHeavy], [PPTheme textPrimary]);
    _summaryPrimaryLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _summarySecondaryLabel = PPMakeWrappingLabel(@"", [PPTheme textFontOfSize:12.0 weight:NSFontWeightMedium], [PPTheme textMuted]);
    _summarySecondaryLabel.maximumNumberOfLines = 2;
    NSStackView *summaryStack = PPMakeStack(NSUserInterfaceLayoutOrientationVertical, 4.0);
    summaryStack.alignment = NSLayoutAttributeLeading;
    [summaryStack addArrangedSubview:_summaryTitleLabel];
    [summaryStack addArrangedSubview:_summaryPrimaryLabel];
    [summaryStack addArrangedSubview:_summarySecondaryLabel];
    [_summaryBox addSubview:summaryStack];
    [NSLayoutConstraint activateConstraints:@[
        [summaryStack.topAnchor constraintEqualToAnchor:_summaryBox.topAnchor constant:13.0],
        [summaryStack.bottomAnchor constraintEqualToAnchor:_summaryBox.bottomAnchor constant:-13.0],
        [summaryStack.leadingAnchor constraintEqualToAnchor:_summaryBox.leadingAnchor constant:14.0],
        [summaryStack.trailingAnchor constraintEqualToAnchor:_summaryBox.trailingAnchor constant:-14.0],
        [_summaryPrimaryLabel.widthAnchor constraintEqualToAnchor:summaryStack.widthAnchor],
        [_summarySecondaryLabel.widthAnchor constraintEqualToAnchor:summaryStack.widthAnchor],
    ]];

    NSView *spacer = [[NSView alloc] initWithFrame:NSZeroRect];
    spacer.translatesAutoresizingMaskIntoConstraints = NO;
    [spacer setContentHuggingPriority:1.0 forOrientation:NSLayoutConstraintOrientationVertical];
    [spacer setContentCompressionResistancePriority:1.0 forOrientation:NSLayoutConstraintOrientationVertical];
    [spacer.heightAnchor constraintGreaterThanOrEqualToConstant:4.0].active = YES;
    [spacer.widthAnchor constraintEqualToConstant:1.0].active = YES;

    _cameraSetupButton = [[PPButton alloc] initWithTitle:@"Set Up & Calibrate Camera…" icon:PPIconCamera hasIcon:YES style:PPButtonStyleGhost];
    _cameraSetupButton.onPress = ^(PPButton *b) {
        (void)b;
        PPHomeViewController *ss = weakSelf;
        if (ss && ss.onOpenCameraSetup) ss.onOpenCameraSetup();
    };
    [_cameraSetupButton setAccessibilityHelp:@"Open the camera preview and five-second calibration sheet."];

    _playButton = [[PPButton alloc] initWithTitle:@"Play Classic Pong" icon:PPIconPlay hasIcon:YES style:PPButtonStylePrimary];
    _playButton.hero = YES;
    _playButton.onPress = ^(PPButton *b) {
        (void)b;
        [weakSelf launchSelectedMode];
    };
    _playHintLabel = PPMakeLabel(@"Press Return to launch", [PPTheme textFontOfSize:11.5 weight:NSFontWeightMedium], PPColorHex(0x9BA8C9, 0.86));
    _playHintLabel.alignment = NSTextAlignmentCenter;

    [right addArrangedSubview:PPMakeSectionLabel(@"Ready to play")];
    [right addArrangedSubview:_summaryBox];
    [right addArrangedSubview:spacer];
    [right addArrangedSubview:_cameraSetupButton];
    [right addArrangedSubview:_playButton];
    [right addArrangedSubview:_playHintLabel];
    [right setCustomSpacing:12.0 afterView:spacer];
    [right setCustomSpacing:5.0 afterView:_playButton];
    _playButton.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [_summaryBox.widthAnchor constraintEqualToAnchor:right.widthAnchor],
        [_cameraSetupButton.widthAnchor constraintEqualToAnchor:right.widthAnchor],
        [_playButton.widthAnchor constraintEqualToAnchor:right.widthAnchor],
        [_playButton.heightAnchor constraintEqualToConstant:56.0],
        [_playHintLabel.widthAnchor constraintEqualToAnchor:right.widthAnchor],
    ]];

    [_panel addSubview:left];
    [_panel addSubview:right];
    [NSLayoutConstraint activateConstraints:@[
        [left.topAnchor constraintEqualToAnchor:_panel.topAnchor constant:20.0],
        [left.leadingAnchor constraintEqualToAnchor:_panel.leadingAnchor constant:26.0],
        [left.trailingAnchor constraintEqualToAnchor:right.leadingAnchor constant:-22.0],
        [left.bottomAnchor constraintLessThanOrEqualToAnchor:_panel.bottomAnchor constant:-14.0],
        [right.topAnchor constraintEqualToAnchor:_panel.topAnchor constant:20.0],
        [right.trailingAnchor constraintEqualToAnchor:_panel.trailingAnchor constant:-22.0],
        [right.bottomAnchor constraintEqualToAnchor:_panel.bottomAnchor constant:-16.0],
        [right.widthAnchor constraintEqualToConstant:236.0],
    ]];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(storeDidChange:)
                                                 name:PPAppStoreDidChangeNotification
                                               object:_store];
    [self reloadFromStore];
}

- (void)viewDidAppear {
    [super viewDidAppear];
    [self reloadFromStore];
}

- (void)storeDidChange:(NSNotification *)note {
    (void)note;
    [self reloadFromStore];
}

#pragma mark - State

- (void)opponentChangedTo2P:(BOOL)twoPlayer {
    if (_twoPlayer == twoPlayer) return;
    _twoPlayer = twoPlayer;
    [self refreshUI];
}

- (void)selectMode:(PPGameMode)mode {
    if (mode < PPGameModeClassic || mode > PPGameModeBlitz) return;
    _selectedMode = mode;
    [_store.defaults setInteger:(NSInteger)mode forKey:@"com.pongpop.ui.lastMode"];
    [self refreshUI];
}

- (void)reloadFromStore {
    if (_reloading) return;
    _reloading = YES;
    if (!_didLoadInitialMode) {
        _didLoadInitialMode = YES;
        NSInteger saved = [_store.defaults integerForKey:@"com.pongpop.ui.lastMode"];
        if (saved >= PPGameModeClassic && saved <= PPGameModeBlitz) _selectedMode = (PPGameMode)saved;
    }
    [_difficultyControl setSelectedIndex:(NSInteger)_store.difficulty notify:NO];
    if (_twoPlayer) {
        [_opponentControl setSelectedIndex:1 notify:NO];
    } else {
        [_opponentControl setSelectedIndex:0 notify:NO];
    }
    _reloading = NO;
    [self refreshUI];
}

- (NSString *)recordTextForMode:(PPGameMode)mode {
    if (mode == PPGameModeClassic) {
        NSInteger wins = [_store classicWinsForDifficulty:_store.difficulty];
        NSInteger losses = [_store classicLossesForDifficulty:_store.difficulty];
        NSInteger best = [_store classicBestRallyForDifficulty:_store.difficulty];
        if (wins + losses == 0) return [NSString stringWithFormat:@"NO WINS YET · BEST RALLY %ld", (long)best];
        return [NSString stringWithFormat:@"BEST RALLY %ld · %ld WINS", (long)best, (long)wins];
    }
    if (mode == PPGameModeBreakout) {
        NSInteger best = [_store breakoutBestScore];
        if (best <= 0) return @"NO SCORE YET · 3 LEVELS";
        return [NSString stringWithFormat:@"BEST %@ · LEVEL %ld", PPHomeFormatInt((int)best), (long)MAX(1, [_store breakoutBestLevel])];
    }
    PPDifficulty d = _store.difficulty;
    NSInteger best = [_store blitzBestScoreForDifficulty:d];
    NSInteger combo = [_store blitzBestComboForDifficulty:d];
    if (best <= 0) return @"NO SCORE YET · 60 SEC";
    return [NSString stringWithFormat:@"BEST %@ · COMBO ×%ld", PPHomeFormatInt((int)best), (long)MAX(1, combo)];
}

- (NSString *)hintForMode:(PPGameMode)mode source:(NSInteger)source twoPlayer:(BOOL)twoPlayer {
    if (mode == PPGameModeClassic && twoPlayer) {
        return @"Local 2P uses the keyboard: Player 1 moves with W / S, Player 2 with ↑ / ↓. Space serves.";
    }
    if (mode == PPGameModeClassic) {
        if (source == PPControlSourceMouse) return @"Move the pointer up / down over the arena. Click or press Space to serve.";
        if (source == PPControlSourceCamera) return @"Move your whole hand up / down. Keep it 40–80 cm from the camera.";
        return @"Move with W / S or ↑ / ↓. Space serves; every paddle hit adds speed and spin.";
    }
    if (mode == PPGameModeBreakout) {
        if (source == PPControlSourceMouse) return @"Move the pointer left / right over the arena. Click or press Space to launch.";
        if (source == PPControlSourceCamera) return @"Move your whole hand left / right. Clear bricks without a paddle touch to build combos.";
        return @"Move with A / D or ← / →. Space launches the ball; clear every brick to advance.";
    }
    if (source == PPControlSourceMouse) return @"Move the pointer up / down over the arena. Hit the lit right-wall zones to score.";
    if (source == PPControlSourceCamera) return @"Move your whole hand up / down. Hit the lit wall zones; misses cost 3 seconds.";
    return @"Move with W / S or ↑ / ↓. Bounce the ball into the lit right-wall zones for 100 × combo.";
}

- (void)refreshUI {
    if (!_playButton) return;
    PPDifficulty difficulty = _store.difficulty;
    NSColor *accent = PPHomeAccentForMode(_selectedMode);

    // Cards.
    for (PPModeCardView *card in _cards) {
        card.selected = (card.mode == _selectedMode);
        card.recordText = [self recordTextForMode:card.mode];
    }

    // Panel frame.
    _panel.accent = accent;
    _panel.needsDisplay = YES;
    _panelTitleLabel.stringValue = [PPTheme nameForMode:_selectedMode];

    BOOL showDifficulty = (_selectedMode != PPGameModeBreakout);
    BOOL showOpponent = (_selectedMode == PPGameModeClassic);
    BOOL twoPlayer = (_selectedMode == PPGameModeClassic && _twoPlayer);
    BOOL keyboardOnly = twoPlayer;
    _difficultyRow.hidden = !showDifficulty;
    _opponentRow.hidden = !showOpponent;
    _difficultyControl.enabled = showDifficulty;
    _opponentControl.enabled = showOpponent;
    if (!_reloading) {
        [_difficultyControl setSelectedIndex:(NSInteger)difficulty notify:NO];
        [_opponentControl setSelectedIndex:_twoPlayer ? 1 : 0 notify:NO];
    }

    NSInteger storedSource = _store.controlSource;
    NSInteger shownSource = keyboardOnly ? PPControlSourceKeyboard : (NSInteger)storedSource;
    [_sourceControl setSelectedIndex:(shownSource <= 2 ? shownSource : 0) notify:NO];
    _sourceControl.enabled = !keyboardOnly;
    if (keyboardOnly) [_sourceControl setAccessibilityHelp:@"Local 2P uses the keyboard only."];

    BOOL usingCamera = (!keyboardOnly && storedSource == PPControlSourceCamera);
    _hintBox.accent = accent;
    _hintBox.needsDisplay = YES;
    _hintLabel.stringValue = [self hintForMode:_selectedMode source:shownSource twoPlayer:twoPlayer];
    _cameraNoteLabel.hidden = !usingCamera;
    _cameraSetupButton.hidden = !usingCamera;

    // Record summary.
    NSString *summaryTitle = @"YOUR RECORD";
    NSString *primary = @"";
    NSString *secondary = @"";
    if (_selectedMode == PPGameModeClassic && twoPlayer) {
        summaryTitle = @"LOCAL 2P";
        primary = @"Head-to-head on one keyboard";
        secondary = @"Player 1: W / S  ·  Player 2: ↑ / ↓  ·  First to 7 wins.";
    } else if (_selectedMode == PPGameModeClassic) {
        NSInteger wins = [_store classicWinsForDifficulty:difficulty];
        NSInteger losses = [_store classicLossesForDifficulty:difficulty];
        NSInteger best = [_store classicBestRallyForDifficulty:difficulty];
        summaryTitle = [NSString stringWithFormat:@"CLASSIC PONG  ·  %@", [[PPTheme difficultyName:difficulty] uppercaseString]];
        if (wins + losses == 0) {
            primary = @"No matches played yet";
            secondary = @"First to 7 points. Win a match to start your record.";
        } else {
            primary = [NSString stringWithFormat:@"Best rally %ld", (long)best];
            secondary = [NSString stringWithFormat:@"%ld wins  ·  %ld losses  ·  Best rally %ld", (long)wins, (long)losses, (long)best];
        }
    } else if (_selectedMode == PPGameModeBreakout) {
        NSInteger best = [_store breakoutBestScore];
        NSInteger level = MAX(1, [_store breakoutBestLevel]);
        summaryTitle = @"BRICK BREAKER  ·  SOLO";
        if (best <= 0) {
            primary = @"No high score yet";
            secondary = @"3 levels  ·  3 lives  ·  Wide Paddle and Multi-Ball pickups.";
        } else {
            primary = [NSString stringWithFormat:@"High score %@", PPHomeFormatInt((int)best)];
            secondary = [NSString stringWithFormat:@"Best level %ld of %d  ·  3 lives per run", (long)MIN(level, PP_BREAKOUT_LEVELS), PP_BREAKOUT_LEVELS];
        }
    } else {
        NSInteger best = [_store blitzBestScoreForDifficulty:difficulty];
        NSInteger combo = [_store blitzBestComboForDifficulty:difficulty];
        summaryTitle = [NSString stringWithFormat:@"BLITZ  ·  %@", [[PPTheme difficultyName:difficulty] uppercaseString]];
        if (best <= 0) {
            primary = @"No high score yet";
            secondary = @"60-second score attack  ·  Misses cost 3 seconds.";
        } else {
            primary = [NSString stringWithFormat:@"High score %@", PPHomeFormatInt((int)best)];
            secondary = [NSString stringWithFormat:@"Best combo ×%ld  ·  60-second score attack", (long)MAX(1, combo)];
        }
    }
    _summaryTitleLabel.stringValue = summaryTitle.uppercaseString;
    _summaryPrimaryLabel.stringValue = primary;
    _summarySecondaryLabel.stringValue = secondary;
    _summaryBox.accessibilityLabel = [NSString stringWithFormat:@"%@. %@. %@", summaryTitle, primary, secondary];

    [_playButton setTitle:[NSString stringWithFormat:@"Play %@", [PPTheme nameForMode:_selectedMode]] icon:PPIconPlay hasIcon:YES];
    [_playButton setAccessibilityHelp:[self hintForMode:_selectedMode source:shownSource twoPlayer:twoPlayer]];
    _playHintLabel.stringValue = usingCamera ? @"Camera permission is requested on Play" : @"Press Return to launch";
}

#pragma mark - Actions

- (void)launchSelectedMode {
    if (!self.onPlay) return;
    PPDifficulty difficulty = _store.difficulty;
    PPOpponent opponent = (_selectedMode == PPGameModeClassic && _twoPlayer) ? PPOpponentLocal2P : PPOpponentAI;
    self.onPlay(_selectedMode, difficulty, opponent);
}

- (void)focusPlayButton {
    NSWindow *window = self.view.window;
    if (window && _playButton) [window makeFirstResponder:_playButton];
}

- (void)keyDown:(NSEvent *)event {
    // Route unhandled keys back to the play button (e.g. when no control has focus).
    if (_playButton && !(event.modifierFlags & NSEventModifierFlagCommand)) {
        unsigned short code = event.keyCode;
        if (code == 36 || code == 49 || code == 76) {
            [self launchSelectedMode];
            return;
        }
    }
    [super keyDown:event];
}

@end
