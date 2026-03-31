#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// A vertically scrolling page. Callers append sections to `contentStack`
/// (vertical, leading aligned); each section should be constrained to the
/// stack's width so wrapping labels lay out correctly.
@interface PPScrollPageView : NSView

@property (nonatomic, strong, readonly) NSStackView *contentStack;
@property (nonatomic, strong, readonly) NSScrollView *scrollView;

- (instancetype)initWithHorizontalMargin:(CGFloat)hMargin
                          verticalMargin:(CGFloat)vMargin
                        maxContentWidth:(CGFloat)maxWidth;

/// Optional block invoked whenever the page is resized (for width-dependent redraws).
@property (nonatomic, copy, nullable) void (^onLayout)(void);

@end

NS_ASSUME_NONNULL_END
