#import <Cocoa/Cocoa.h>
#import "PPAudioCore.h"
#import "PPGameTypes.h"

NS_ASSUME_NONNULL_BEGIN

/// Posted by custom controls so the app can play subtle procedural UI sounds.
extern NSNotificationName const PPPlayUISoundNotification;

static inline void PPPostUISound(PPAudioSfxKind kind, float param) {
    [[NSNotificationCenter defaultCenter] postNotificationName:PPPlayUISoundNotification
                                                        object:nil
                                                      userInfo:@{ @"kind": @(kind), @"param": @(param) }];
}

typedef NS_ENUM(NSInteger, PPIconType) {
    PPIconPlay = 0,
    PPIconBook,
    PPIconGear,
    PPIconSpeakerOn,
    PPIconSpeakerOff,
    PPIconCamera,
    PPIconKeyboard,
    PPIconMouse,
    PPIconTrophy,
    PPIconPause,
    PPIconRestart,
    PPIconBack,
    PPIconCheck,
    PPIconLock,
    PPIconBolt,
    PPIconBrick,
    PPIconTarget,
    PPIconPong,
    PPIconClose,
    PPIconWarning,
    PPIconArrowUpDown,
    PPIconArrowLeftRight,
    PPIconArrowRight,
    PPIconSparkle,
};

NSColor *PPColorHex(uint32_t hex, CGFloat alpha);
BOOL PPReduceMotionForMode(NSInteger mode);

/// Heading accessibility role. The AppKit constant is only declared for
/// macOS 26+, while "AXHeading" is the underlying role string on earlier systems.
static inline NSString *PPHeadingAccessibilityRole(void) {
    if (@available(macOS 26.0, *)) return NSAccessibilityHeadingRole;
    return @"AXHeading";
}

@interface PPTheme : NSObject

+ (NSColor *)ink;
+ (NSColor *)deepNavy;
+ (NSColor *)panel;
+ (NSColor *)panelRaised;
+ (NSColor *)cardBackground;
+ (NSColor *)cyan;
+ (NSColor *)magenta;
+ (NSColor *)lime;
+ (NSColor *)amber;
+ (NSColor *)textPrimary;
+ (NSColor *)textMuted;
+ (NSColor *)stroke;
+ (NSColor *)danger;

/// Rounded system design for headings / display numbers.
+ (NSFont *)displayFontOfSize:(CGFloat)size weight:(NSFontWeight)weight;
/// Rounded system font for body / labels.
+ (NSFont *)textFontOfSize:(CGFloat)size weight:(NSFontWeight)weight;
/// Monospaced-digit system font for scores, timers and counters.
+ (NSFont *)monoFontOfSize:(CGFloat)size weight:(NSFontWeight)weight;

+ (NSString *)nameForMode:(PPGameMode)mode;
+ (NSString *)taglineForMode:(PPGameMode)mode;
+ (NSString *)difficultyName:(PPDifficulty)difficulty;
+ (NSString *)sourceName:(NSInteger)source; // 0 keyboard, 1 mouse, 2 camera

@end

/// Fills a rounded rectangle. `stroke` and `lineWidth` may be zero/nil.
void PPDrawRoundedRect(CGContextRef ctx, CGRect rect, CGFloat radius,
                       NSColor * _Nullable fill, NSColor * _Nullable stroke, CGFloat lineWidth);
/// Vertical gradient inside a rounded rect (top color at maxY, bottom at minY).
void PPDrawVerticalGradient(CGContextRef ctx, CGRect rect, CGFloat radius,
                            NSColor *topColor, NSColor *bottomColor);
/// Fills a rounded rect with a soft outer glow (uses shadow).
void PPDrawGlowRoundedRect(CGContextRef ctx, CGRect rect, CGFloat radius,
                           NSColor *fill, NSColor *glowColor, CGFloat blur);
/// Draws a vector icon inside `rect` (non-flipped, origin bottom-left).
void PPDrawIcon(CGContextRef ctx, CGRect rect, PPIconType icon, NSColor *color, CGFloat lineWidth);
/// Full-window neon-arcade backdrop.
void PPDrawAppBackground(CGContextRef ctx, CGSize size);
/// Mode illustration for Home cards (non-flipped, origin bottom-left).
void PPDrawModeArt(CGContextRef ctx, CGRect rect, PPGameMode mode, BOOL selected);
/// App logo mark.
void PPDrawLogoMark(CGContextRef ctx, CGRect rect);
/// Draws a small rounded "pill" label, used by HUD/status views.
void PPDrawPill(CGContextRef ctx, CGRect rect, NSColor * _Nullable fill, NSColor * _Nullable stroke);

NS_ASSUME_NONNULL_END
