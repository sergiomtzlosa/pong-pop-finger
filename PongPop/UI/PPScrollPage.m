#import "PPScrollPage.h"

@interface PPFlippedView : NSView
@end

@implementation PPFlippedView
- (BOOL)isFlipped { return YES; }
@end

@implementation PPScrollPageView {
    CGFloat _hMargin;
    CGFloat _vMargin;
    CGFloat _maxWidth;
    PPFlippedView *_docView;
    NSLayoutConstraint *_stackWidth;
    NSLayoutConstraint *_stackLeading;
    CGFloat _lastContentWidth;
    CGFloat _lastDocHeight;
    CGFloat _lastLeading;
}

- (instancetype)initWithHorizontalMargin:(CGFloat)hMargin
                          verticalMargin:(CGFloat)vMargin
                        maxContentWidth:(CGFloat)maxWidth {
    self = [super initWithFrame:NSZeroRect];
    if (self) {
        _hMargin = hMargin;
        _vMargin = vMargin;
        _maxWidth = maxWidth;

        _scrollView = [[NSScrollView alloc] initWithFrame:self.bounds];
        _scrollView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
        _scrollView.drawsBackground = NO;
        _scrollView.borderType = NSNoBorder;
        _scrollView.hasVerticalScroller = YES;
        _scrollView.hasHorizontalScroller = NO;
        _scrollView.autohidesScrollers = YES;
        _scrollView.scrollerStyle = NSScrollerStyleOverlay;
        _scrollView.horizontalScrollElasticity = NSScrollElasticityNone;
        _scrollView.verticalScrollElasticity = NSScrollElasticityAutomatic;
        [self addSubview:_scrollView];

        _docView = [[PPFlippedView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
        _docView.autoresizingMask = NSViewNotSizable;
        _scrollView.documentView = _docView;

        _contentStack = [[NSStackView alloc] initWithFrame:NSZeroRect];
        _contentStack.orientation = NSUserInterfaceLayoutOrientationVertical;
        _contentStack.alignment = NSLayoutAttributeLeading;
        _contentStack.spacing = 18.0;
        _contentStack.translatesAutoresizingMaskIntoConstraints = NO;
        [_docView addSubview:_contentStack];
        _stackWidth = [_contentStack.widthAnchor constraintEqualToConstant:600.0];
        _stackLeading = [_contentStack.leadingAnchor constraintEqualToAnchor:_docView.leadingAnchor constant:_hMargin];
        [NSLayoutConstraint activateConstraints:@[
            [_contentStack.topAnchor constraintEqualToAnchor:_docView.topAnchor constant:_vMargin],
            _stackLeading,
            _stackWidth,
        ]];
        _lastContentWidth = -1.0;
        _lastDocHeight = -1.0;
        _lastLeading = -1.0;
    }
    return self;
}

- (BOOL)isFlipped { return NO; }

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    self.needsLayout = YES;
}

- (void)setFrameSize:(NSSize)newSize {
    [super setFrameSize:newSize];
    self.needsLayout = YES;
}

- (void)layout {
    [super layout];
    NSRect bounds = self.bounds;
    if (bounds.size.width < 10.0 || bounds.size.height < 10.0) return;

    CGFloat viewportW = bounds.size.width;
    CGFloat cw = viewportW - _hMargin * 2.0;
    if (_maxWidth > 0.0) cw = MIN(cw, _maxWidth);
    if (cw < 120.0) cw = MAX(120.0, viewportW - _hMargin * 2.0);
    CGFloat leading = round((viewportW - cw) * 0.5);

    BOOL changed = NO;
    if (fabs(cw - _lastContentWidth) > 0.25) {
        _lastContentWidth = cw;
        _stackWidth.constant = cw;
        changed = YES;
    }
    if (fabs(leading - _lastLeading) > 0.25) {
        _lastLeading = leading;
        _stackLeading.constant = leading;
        changed = YES;
    }
    if (changed) {
        [_docView setNeedsLayout:YES];
        [_docView layoutSubtreeIfNeeded];
    }

    CGFloat contentH = NSHeight(_contentStack.frame);
    if (contentH < 1.0) {
        contentH = [_contentStack fittingSize].height;
    }
    CGFloat docH = MAX(ceil(contentH + _vMargin * 2.0), bounds.size.height);
    if (fabs(docH - _lastDocHeight) > 0.25 || fabs(viewportW - _docView.frame.size.width) > 0.25) {
        _lastDocHeight = docH;
        _docView.frame = NSMakeRect(0.0, 0.0, viewportW, docH);
        [_docView setNeedsLayout:YES];
        [_docView layoutSubtreeIfNeeded];
    }
    if (self.onLayout) self.onLayout();
}

@end
