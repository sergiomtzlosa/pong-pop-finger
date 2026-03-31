#import <Cocoa/Cocoa.h>
#import "PPTheme.h"

NS_ASSUME_NONNULL_BEGIN

/// Base class for custom-drawn, keyboard-focusable controls. Non-flipped.
@interface PPControlView : NSView
@property (nonatomic, getter=isEnabled) BOOL enabled;
@property (nonatomic, assign, readonly) BOOL hovered;
@property (nonatomic, assign, readonly) BOOL pressed;
@property (nonatomic, assign, readonly) BOOL focusRingVisible;
/// Called when the control is activated (Return/Space/accessibility press).
- (void)performPress;
/// Subclasses override to handle activation; return YES if handled.
- (BOOL)activateControl;
- (void)announceAccessibilityValueChanged;
- (void)setNeedsDisplaySafe;
@end

typedef NS_ENUM(NSInteger, PPButtonStyle) {
    PPButtonStylePrimary = 0,
    PPButtonStyleSecondary,
    PPButtonStyleGhost,
    PPButtonStyleDanger,
    PPButtonStyleNav,
};

@interface PPButton : PPControlView
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) PPIconType icon;
@property (nonatomic, assign) BOOL hasIcon;
@property (nonatomic, assign) PPButtonStyle style;
@property (nonatomic, assign) BOOL selected;
@property (nonatomic, assign) BOOL hero;
@property (nonatomic, assign, getter=isCompact) BOOL compact;
@property (nonatomic, assign) CGFloat fontSize;
@property (nonatomic, copy, nullable) void (^onPress)(PPButton *button);
- (instancetype)initWithTitle:(NSString *)title
                         icon:(PPIconType)icon
                      hasIcon:(BOOL)hasIcon
                        style:(PPButtonStyle)style;
- (void)setTitle:(NSString *)title icon:(PPIconType)icon hasIcon:(BOOL)hasIcon;
@end

@interface PPSegmentedControl : PPControlView
@property (nonatomic, copy) NSArray<NSString *> *items;
@property (nonatomic, assign) NSInteger selectedIndex;
@property (nonatomic, copy, nullable) void (^onChange)(NSInteger index);
- (instancetype)initWithItems:(NSArray<NSString *> *)items;
- (void)setSelectedIndex:(NSInteger)index notify:(BOOL)notify;
@end

@interface PPSlider : PPControlView
/// 0...100
@property (nonatomic, assign) double value;
@property (nonatomic, copy, nullable) void (^onChange)(double value, BOOL finished);
- (instancetype)initWithValue:(double)value;
- (void)setValue:(double)value notify:(BOOL)notify;
@end

@interface PPToggleSwitch : PPControlView
@property (nonatomic, assign, getter=isOn) BOOL on;
@property (nonatomic, copy, nullable) void (^onChange)(BOOL on);
- (instancetype)initWithOn:(BOOL)on;
- (void)setOn:(BOOL)on notify:(BOOL)notify;
@end

/// On/off pill button used in Settings rows ("On"/"Off" style toggles can use this).
@interface PPPillButton : PPControlView
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) BOOL selected;
@property (nonatomic, copy, nullable) void (^onPress)(PPPillButton *button);
- (instancetype)initWithTitle:(NSString *)title selected:(BOOL)selected;
@end

#pragma mark - Convenience factories

NSTextField *PPMakeLabel(NSString *text, NSFont *font, NSColor *color);
NSTextField *PPMakeWrappingLabel(NSString *text, NSFont *font, NSColor *color);
/// Uppercase, letter-spaced section label.
NSTextField *PPMakeSectionLabel(NSString *text);
NSStackView *PPMakeStack(NSUserInterfaceLayoutOrientation orientation, CGFloat spacing);

NS_ASSUME_NONNULL_END
