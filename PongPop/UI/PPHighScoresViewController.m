#import "PPHighScoresViewController.h"
#import "PPControls.h"
#import "PPTheme.h"
#import "PPScrollPage.h"

static NSString *PPRecordsFormat(NSInteger value) {
    static NSNumberFormatter *formatter = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSNumberFormatter alloc] init];
        formatter.numberStyle = NSNumberFormatterDecimalStyle;
        formatter.usesGroupingSeparator = YES;
        formatter.groupingSeparator = @",";
        formatter.groupingSize = 3;
    });
    return [formatter stringFromNumber:@(value)] ?: [NSString stringWithFormat:@"%ld", (long)value];
}

static void PPRecordsDrawText(NSString *text, CGRect rect, NSFont *font, NSColor *color,
                              NSTextAlignment alignment, NSLineBreakMode lineBreak, CGFloat kern) {
    if (text.length == 0) return;
    NSMutableParagraphStyle *ps = [[NSMutableParagraphStyle alloc] init];
    ps.alignment = alignment;
    ps.lineBreakMode = lineBreak;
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

static void PPRecordsDrawTextCenteredY(NSString *text, CGRect rect, NSFont *font, NSColor *color,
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

static void PPRecordsDrawCard(CGContextRef ctx, CGRect bounds, NSColor *accent) {
    CGRect r = CGRectInset(bounds, 1.0, 1.0);
    if (r.size.width < 12.0 || r.size.height < 12.0) return;
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(0.0, -8.0), 24.0, PPColorHex(0x000000, 0.32).CGColor);
    PPDrawVerticalGradient(ctx, r, 18.0, PPColorHex(0x16234D, 0.95), PPColorHex(0x0D1636, 0.95));
    CGContextRestoreGState(ctx);
    PPDrawRoundedRect(ctx, CGRectInset(r, 0.5, 0.5), 17.5, nil,
                      [(accent ?: [PPTheme cyan]) colorWithAlphaComponent:0.22], 1.1);
}

#pragma mark - Summary tile

@interface PPRecordTileView : NSView
@property (nonatomic, copy) NSString *titleText;
@property (nonatomic, copy) NSString *valueText;
@property (nonatomic, copy) NSString *captionText;
@property (nonatomic, strong) NSColor *accent;
@property (nonatomic, assign) PPIconType icon;
- (void)updateTitle:(NSString *)title
              value:(NSString *)value
            caption:(NSString *)caption
             accent:(NSColor *)accent
               icon:(PPIconType)icon;
@end

@implementation PPRecordTileView

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _titleText = @"";
        _valueText = @"—";
        _captionText = @"";
        _accent = [PPTheme cyan];
        _icon = PPIconTrophy;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.accessibilityRole = NSAccessibilityStaticTextRole;
    }
    return self;
}

- (BOOL)isOpaque { return NO; }

- (void)updateTitle:(NSString *)title
              value:(NSString *)value
            caption:(NSString *)caption
             accent:(NSColor *)accent
               icon:(PPIconType)icon {
    _titleText = [title copy] ?: @"";
    _valueText = [value copy] ?: @"—";
    _captionText = [caption copy] ?: @"";
    _accent = accent ?: [PPTheme cyan];
    _icon = icon;
    self.accessibilityLabel = [NSString stringWithFormat:@"%@: %@. %@", _titleText, _valueText, _captionText];
    [self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGRect b = self.bounds;
    if (b.size.width < 80.0 || b.size.height < 60.0) return;
    PPRecordsDrawCard(ctx, b, self.accent);

    CGRect iconTile = CGRectMake(18.0, b.size.height - 50.0, 34.0, 34.0);
    PPDrawRoundedRect(ctx, iconTile, 10.0, [self.accent colorWithAlphaComponent:0.16],
                      [self.accent colorWithAlphaComponent:0.45], 1.0);
    PPDrawIcon(ctx, CGRectInset(iconTile, 8.0, 8.0), self.icon, self.accent, 1.8);

    PPRecordsDrawTextCenteredY(self.titleText.uppercaseString,
                               CGRectMake(60.0, b.size.height - 46.0, b.size.width - 76.0, 26.0),
                               [PPTheme textFontOfSize:10.0 weight:NSFontWeightHeavy], self.accent,
                               NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 1.3);

    BOOL hasRecord = ![self.valueText isEqualToString:@"—"];
    PPRecordsDrawText(self.valueText,
                      CGRectMake(18.0, 34.0, b.size.width - 36.0, 42.0),
                      [PPTheme monoFontOfSize:32.0 weight:NSFontWeightBold],
                      hasRecord ? [PPTheme textPrimary] : PPColorHex(0x6F7DA3, 0.9),
                      NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 0.0);
    PPRecordsDrawText(self.captionText,
                      CGRectMake(18.0, 14.0, b.size.width - 36.0, 18.0),
                      [PPTheme textFontOfSize:11.5 weight:NSFontWeightMedium], [PPTheme textMuted],
                      NSTextAlignmentLeft, NSLineBreakByTruncatingTail, 0.0);
}

@end

#pragma mark - Card + row

@interface PPRecordCardView : NSView
@property (nonatomic, strong) NSColor *accent;
@property (nonatomic, strong, readonly) NSStackView *stack;
- (instancetype)initWithAccent:(NSColor *)accent;
- (void)addRow:(NSView *)row;
@end

@implementation PPRecordCardView

- (instancetype)initWithAccent:(NSColor *)accent {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        _accent = accent ?: [PPTheme cyan];
        self.translatesAutoresizingMaskIntoConstraints = NO;
        _stack = [[NSStackView alloc] initWithFrame:NSZeroRect];
        _stack.orientation = NSUserInterfaceLayoutOrientationVertical;
        _stack.alignment = NSLayoutAttributeLeading;
        _stack.spacing = 0.0;
        _stack.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_stack];
        [NSLayoutConstraint activateConstraints:@[
            [_stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:4.0],
            [_stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-4.0],
            [_stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        ]];
    }
    return self;
}

- (void)addRow:(NSView *)row {
    [_stack addArrangedSubview:row];
    [row.widthAnchor constraintEqualToAnchor:_stack.widthAnchor].active = YES;
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    PPRecordsDrawCard(ctx, self.bounds, self.accent);
}

@end

@interface PPRecordRowView : NSView
@property (nonatomic, strong, readonly) NSTextField *titleLabel;
@property (nonatomic, strong, readonly) NSTextField *primaryLabel;
@property (nonatomic, strong, readonly) NSTextField *secondaryLabel;
- (instancetype)initWithTitle:(NSString *)title
                      primary:(NSString *)primary
                    secondary:(NSString *)secondary;
@end

@implementation PPRecordRowView

- (instancetype)initWithTitle:(NSString *)title
                      primary:(NSString *)primary
                    secondary:(NSString *)secondary {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;

        NSTextField *titleLabel = PPMakeLabel(title, [PPTheme textFontOfSize:13.0 weight:NSFontWeightSemibold], [PPTheme textPrimary]);
        titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [titleLabel setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
        _titleLabel = titleLabel;
        [self addSubview:titleLabel];

        NSTextField *primaryLabel = PPMakeLabel(primary, [PPTheme monoFontOfSize:14.0 weight:NSFontWeightBold], [PPTheme textPrimary]);
        primaryLabel.alignment = NSTextAlignmentRight;
        primaryLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _primaryLabel = primaryLabel;
        [self addSubview:primaryLabel];

        NSTextField *secondaryLabel = PPMakeLabel(secondary, [PPTheme textFontOfSize:11.5 weight:NSFontWeightMedium], [PPTheme textMuted]);
        secondaryLabel.alignment = NSTextAlignmentRight;
        secondaryLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _secondaryLabel = secondaryLabel;
        [self addSubview:secondaryLabel];

        [NSLayoutConstraint activateConstraints:@[
            [titleLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:20.0],
            [titleLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [titleLabel.trailingAnchor constraintLessThanOrEqualToAnchor:primaryLabel.leadingAnchor constant:-14.0],

            [primaryLabel.trailingAnchor constraintEqualToAnchor:secondaryLabel.leadingAnchor constant:-18.0],
            [primaryLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [primaryLabel.widthAnchor constraintGreaterThanOrEqualToConstant:96.0],

            [secondaryLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-20.0],
            [secondaryLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [secondaryLabel.widthAnchor constraintEqualToConstant:152.0],

            [self.heightAnchor constraintGreaterThanOrEqualToConstant:48.0],
        ]];
    }
    return self;
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    if (!ctx) return;
    CGContextSetFillColorWithColor(ctx, PPColorHex(0xFFFFFF, 0.06).CGColor);
    CGContextFillRect(ctx, CGRectMake(20.0, 0.0, MAX(0.0, self.bounds.size.width - 40.0), 1.0));
}

@end

#pragma mark - View controller

@implementation PPHighScoresViewController {
    PPScrollPageView *_page;
    BOOL _didBuild;

    PPRecordTileView *_rallyTile;
    PPRecordTileView *_breakoutTile;
    PPRecordTileView *_blitzTile;

    PPRecordCardView *_emptyCard;
    PPButton *_emptyPlayButton;

    NSMutableArray<PPRecordRowView *> *_classicRows;
    PPRecordRowView *_breakoutScoreRow;
    PPRecordRowView *_breakoutLevelRow;
    NSMutableArray<PPRecordRowView *> *_blitzRows;

    PPButton *_playButton;
}

- (instancetype)initWithStore:(PPAppStore *)store {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _store = store;
        _classicRows = [NSMutableArray array];
        _blitzRows = [NSMutableArray array];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark View setup

- (void)loadView {
    _page = [[PPScrollPageView alloc] initWithHorizontalMargin:32.0 verticalMargin:16.0 maxContentWidth:1000.0];
    self.view = _page;
    NSStackView *stack = _page.contentStack;
    stack.spacing = 14.0;

    NSTextField *title = PPMakeLabel(@"High Scores", [PPTheme displayFontOfSize:36.0 weight:NSFontWeightHeavy], [PPTheme textPrimary]);
    title.accessibilityRole = PPHeadingAccessibilityRole();
    [self addFullWidth:title];

    NSTextField *sub = PPMakeWrappingLabel(@"Personal bests from every mode, saved locally on this Mac. A new record is written the moment a match ends.",
                                           [PPTheme textFontOfSize:13.5 weight:NSFontWeightMedium], [PPTheme textMuted]);
    [self addFullWidth:sub];
    [stack setCustomSpacing:4.0 afterView:title];
    [stack setCustomSpacing:18.0 afterView:sub];

    // Summary tiles.
    NSStackView *tiles = PPMakeStack(NSUserInterfaceLayoutOrientationHorizontal, 14.0);
    tiles.distribution = NSStackViewDistributionFillEqually;
    tiles.alignment = NSLayoutAttributeTop;
    _rallyTile = [[PPRecordTileView alloc] initWithFrame:NSZeroRect];
    _breakoutTile = [[PPRecordTileView alloc] initWithFrame:NSZeroRect];
    _blitzTile = [[PPRecordTileView alloc] initWithFrame:NSZeroRect];
    for (PPRecordTileView *tile in @[ _rallyTile, _breakoutTile, _blitzTile ]) {
        [tile.heightAnchor constraintEqualToConstant:124.0].active = YES;
        [tiles addArrangedSubview:tile];
    }
    [self addFullWidth:tiles];
    [stack setCustomSpacing:18.0 afterView:tiles];

    [self buildEmptyState];
    [self buildClassicSection];
    [self buildBreakoutSection];
    [self buildBlitzSection];

    // Footer actions.
    __weak PPHighScoresViewController *weakSelf = self;
    _playButton = [[PPButton alloc] initWithTitle:@"Play a Match" icon:PPIconPlay hasIcon:YES style:PPButtonStylePrimary];
    _playButton.hero = YES;
    _playButton.onPress = ^(PPButton *b) {
        (void)b;
        PPHighScoresViewController *ss = weakSelf;
        if (ss && ss.onPlay) ss.onPlay();
    };
    [_playButton setAccessibilityHelp:@"Returns to the Play screen where you can pick a mode."];
    [_playButton.widthAnchor constraintEqualToConstant:220.0].active = YES;
    [_playButton.heightAnchor constraintEqualToConstant:50.0].active = YES;

    NSTextField *resetHint = PPMakeWrappingLabel(@"Tip: reset every record any time in Settings → Gameplay. Settings and camera calibration are kept.",
                                                [PPTheme textFontOfSize:11.5 weight:NSFontWeightMedium], [PPTheme textMuted]);
    NSStackView *actions = PPMakeStack(NSUserInterfaceLayoutOrientationHorizontal, 16.0);
    actions.alignment = NSLayoutAttributeCenterY;
    [actions addArrangedSubview:_playButton];
    [actions addArrangedSubview:resetHint];
    [resetHint setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    [self addFullWidth:actions];
    [actions.heightAnchor constraintGreaterThanOrEqualToConstant:50.0].active = YES;
}

- (void)buildEmptyState {
    _emptyCard = [[PPRecordCardView alloc] initWithAccent:[PPTheme amber]];
    NSTextField *title = PPMakeLabel(@"Your first record is waiting",
                                     [PPTheme displayFontOfSize:17.0 weight:NSFontWeightBold], [PPTheme textPrimary]);
    NSTextField *sub = PPMakeWrappingLabel(@"Play Classic Pong, Brick Breaker or Blitz to set a personal best. Wins, best rallies, high scores and best combos all appear here.",
                                          [PPTheme textFontOfSize:12.0 weight:NSFontWeightMedium], [PPTheme textMuted]);
    NSStackView *text = PPMakeStack(NSUserInterfaceLayoutOrientationVertical, 2.0);
    text.alignment = NSLayoutAttributeLeading;
    [text addArrangedSubview:title];
    [text addArrangedSubview:sub];
    [sub.widthAnchor constraintEqualToAnchor:text.widthAnchor].active = YES;

    __weak PPHighScoresViewController *weakSelf = self;
    _emptyPlayButton = [[PPButton alloc] initWithTitle:@"Play" icon:PPIconPlay hasIcon:YES style:PPButtonStyleSecondary];
    _emptyPlayButton.compact = YES;
    _emptyPlayButton.onPress = ^(PPButton *b) {
        (void)b;
        PPHighScoresViewController *ss = weakSelf;
        if (ss && ss.onPlay) ss.onPlay();
    };

    NSView *row = [[NSView alloc] initWithFrame:NSZeroRect];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:text];
    [row addSubview:_emptyPlayButton];
    [NSLayoutConstraint activateConstraints:@[
        [text.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:20.0],
        [text.topAnchor constraintEqualToAnchor:row.topAnchor constant:14.0],
        [text.bottomAnchor constraintEqualToAnchor:row.bottomAnchor constant:-14.0],
        [text.trailingAnchor constraintLessThanOrEqualToAnchor:_emptyPlayButton.leadingAnchor constant:-16.0],
        [_emptyPlayButton.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-20.0],
        [_emptyPlayButton.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [_emptyPlayButton.widthAnchor constraintEqualToConstant:120.0],
        [_emptyPlayButton.heightAnchor constraintEqualToConstant:36.0],
    ]];
    [_emptyCard addRow:row];
    [self addFullWidth:_emptyCard];
    [_page.contentStack setCustomSpacing:18.0 afterView:_emptyCard];
}

- (void)buildClassicSection {
    NSStackView *stack = _page.contentStack;
    NSTextField *label = [self sectionLabel:@"Classic Pong" accent:[PPTheme cyan]];
    [self addFullWidth:label];
    [stack setCustomSpacing:8.0 afterView:label];

    PPRecordCardView *card = [[PPRecordCardView alloc] initWithAccent:[PPTheme cyan]];
    for (NSInteger d = PPDifficultyEasy; d <= PPDifficultyHard; d++) {
        PPRecordRowView *row = [[PPRecordRowView alloc] initWithTitle:[PPTheme difficultyName:(PPDifficulty)d]
                                                             primary:@"0 W · 0 L"
                                                           secondary:@"Best rally 0"];
        [_classicRows addObject:row];
        [card addRow:row];
    }
    [self addFullWidth:card];
    [stack setCustomSpacing:18.0 afterView:card];
}

- (void)buildBreakoutSection {
    NSStackView *stack = _page.contentStack;
    NSTextField *label = [self sectionLabel:@"Brick Breaker" accent:[PPTheme magenta]];
    [self addFullWidth:label];
    [stack setCustomSpacing:8.0 afterView:label];

    PPRecordCardView *card = [[PPRecordCardView alloc] initWithAccent:[PPTheme magenta]];
    _breakoutScoreRow = [[PPRecordRowView alloc] initWithTitle:@"High score" primary:@"0" secondary:@"Three levels · one paddle"];
    _breakoutLevelRow = [[PPRecordRowView alloc] initWithTitle:@"Best level" primary:@"—" secondary:@"All Clear at level 3"];
    [card addRow:_breakoutScoreRow];
    [card addRow:_breakoutLevelRow];
    [self addFullWidth:card];
    [stack setCustomSpacing:18.0 afterView:card];
}

- (void)buildBlitzSection {
    NSStackView *stack = _page.contentStack;
    NSTextField *label = [self sectionLabel:@"Blitz" accent:[PPTheme amber]];
    [self addFullWidth:label];
    [stack setCustomSpacing:8.0 afterView:label];

    PPRecordCardView *card = [[PPRecordCardView alloc] initWithAccent:[PPTheme amber]];
    for (NSInteger d = PPDifficultyEasy; d <= PPDifficultyHard; d++) {
        PPRecordRowView *row = [[PPRecordRowView alloc] initWithTitle:[PPTheme difficultyName:(PPDifficulty)d]
                                                             primary:@"0"
                                                           secondary:@"Best combo ×0"];
        [_blitzRows addObject:row];
        [card addRow:row];
    }
    [self addFullWidth:card];
    [stack setCustomSpacing:20.0 afterView:card];
}

- (NSTextField *)sectionLabel:(NSString *)text accent:(NSColor *)accent {
    NSTextField *label = PPMakeLabel(text.uppercaseString,
                                     [PPTheme textFontOfSize:10.5 weight:NSFontWeightHeavy], accent);
    return label;
}

- (void)addFullWidth:(NSView *)view {
    NSStackView *stack = _page.contentStack;
    [stack addArrangedSubview:view];
    [view.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;
}

#pragma mark - Lifecycle

- (void)viewDidLoad {
    [super viewDidLoad];
    _didBuild = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(storeDidChange:)
                                                 name:PPAppStoreDidChangeNotification
                                               object:_store];
    [self reloadFromStore];
}

- (void)viewDidAppear {
    [super viewDidAppear];
    _page.needsLayout = YES;
    [self reloadFromStore];
}

- (void)storeDidChange:(NSNotification *)note {
    (void)note;
    [self reloadFromStore];
}

#pragma mark - Records

- (void)reloadFromStore {
    if (!_didBuild) return;

    NSInteger bestRally = 0;
    NSInteger classicWins = 0, classicLosses = 0;
    for (NSInteger d = PPDifficultyEasy; d <= PPDifficultyHard; d++) {
        NSInteger wins = [_store classicWinsForDifficulty:(PPDifficulty)d];
        NSInteger losses = [_store classicLossesForDifficulty:(PPDifficulty)d];
        NSInteger rally = [_store classicBestRallyForDifficulty:(PPDifficulty)d];
        classicWins += wins;
        classicLosses += losses;
        bestRally = MAX(bestRally, rally);

        PPRecordRowView *row = _classicRows[(NSUInteger)d];
        row.primaryLabel.stringValue = [NSString stringWithFormat:@"%ld W · %ld L", (long)wins, (long)losses];
        row.secondaryLabel.stringValue = [NSString stringWithFormat:@"Best rally %ld", (long)rally];
    }

    NSInteger breakoutScore = [_store breakoutBestScore];
    NSInteger breakoutLevel = [_store breakoutBestLevel];
    _breakoutScoreRow.primaryLabel.stringValue = PPRecordsFormat(breakoutScore);
    _breakoutLevelRow.primaryLabel.stringValue = breakoutLevel > 0
        ? [NSString stringWithFormat:@"Level %ld", (long)breakoutLevel]
        : @"—";

    NSInteger blitzBest = 0, blitzCombo = 0;
    for (NSInteger d = PPDifficultyEasy; d <= PPDifficultyHard; d++) {
        NSInteger score = [_store blitzBestScoreForDifficulty:(PPDifficulty)d];
        NSInteger combo = [_store blitzBestComboForDifficulty:(PPDifficulty)d];
        blitzBest = MAX(blitzBest, score);
        blitzCombo = MAX(blitzCombo, combo);
        PPRecordRowView *row = _blitzRows[(NSUInteger)d];
        row.primaryLabel.stringValue = PPRecordsFormat(score);
        row.secondaryLabel.stringValue = [NSString stringWithFormat:@"Best combo ×%ld", (long)combo];
    }

    [_rallyTile updateTitle:@"Best rally"
                      value:(bestRally > 0 ? [NSString stringWithFormat:@"%ld", (long)bestRally] : @"—")
                    caption:(bestRally > 0 ? @"Classic Pong · any difficulty" : @"No record yet")
                     accent:[PPTheme cyan]
                       icon:PPIconPong];
    [_breakoutTile updateTitle:@"Brick Breaker"
                         value:(breakoutScore > 0 ? PPRecordsFormat(breakoutScore) : @"—")
                       caption:(breakoutLevel > 0 ? [NSString stringWithFormat:@"Best level %ld of 3", (long)breakoutLevel] : @"No record yet")
                        accent:[PPTheme magenta]
                          icon:PPIconBrick];
    [_blitzTile updateTitle:@"Blitz"
                      value:(blitzBest > 0 ? PPRecordsFormat(blitzBest) : @"—")
                    caption:(blitzCombo > 0 ? [NSString stringWithFormat:@"Best combo ×%ld", (long)blitzCombo] : @"No record yet")
                     accent:[PPTheme amber]
                       icon:PPIconBolt];

    BOOL hasRecords = (classicWins + classicLosses + bestRally + breakoutScore + breakoutLevel + blitzBest + blitzCombo) > 0;
    _emptyCard.hidden = hasRecords;

    _page.needsLayout = YES;
}

- (void)focusPrimaryButton {
    NSWindow *window = self.view.window;
    if (window && _playButton) [window makeFirstResponder:_playButton];
}

@end
