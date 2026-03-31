#import <Cocoa/Cocoa.h>
#import "PPControls.h"

NS_ASSUME_NONNULL_BEGIN

#pragma mark - HUD helpers

/// Small drawn status pill (camera status, badges).
@interface PPStatusPillView : NSView
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, strong, readonly) NSColor *accent;
- (void)setTitle:(NSString *)title accent:(NSColor *)accent;
@end

/// Solid accent pill, used for the "NEW BEST!" badge.
@interface PPTagView : NSView
- (void)setText:(NSString *)text color:(NSColor *)color;
@end

/// Slim translucent HUD bar background with a glowing bottom edge.
@interface PPHudBarView : NSView
@end

#pragma mark - Game-over model

@interface PPGameResult : NSObject
@property (nonatomic, copy) NSString *headline;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy, nullable) NSString *badgeText;
@property (nonatomic, copy) NSArray<NSString *> *statTitles;
@property (nonatomic, copy) NSArray<NSString *> *statValues;
@property (nonatomic, assign) BOOL positive;
@end

#pragma mark - Overlays

/// Shared blurred scrim + centered panel implementation for game overlays.
@interface PPOverlayBaseView : NSView
@property (nonatomic, strong, readonly) NSView *panel;
@property (nonatomic, strong, readonly) NSStackView *stack;
@property (nonatomic, assign, readonly) CGFloat contentWidth;
- (instancetype)initWithPanelWidth:(CGFloat)panelWidth;
- (void)addArranged:(NSView *)view;
- (NSTextField *)centeredLabel:(NSString *)text font:(NSFont *)font color:(NSColor *)color wrapping:(BOOL)wrapping;
- (void)addSpacer:(CGFloat)height;
@end

/// Blurred scrim + centered panel shown while the match is paused.
@interface PPPauseOverlayView : PPOverlayBaseView
@property (nonatomic, strong, readonly) PPButton *resumeButton;
@property (nonatomic, strong, readonly) PPButton *restartButton;
@property (nonatomic, strong, readonly) PPButton *settingsButton;
@property (nonatomic, strong, readonly) PPButton *quitButton;
@property (nonatomic, copy, nullable) void (^onResume)(void);
@property (nonatomic, copy, nullable) void (^onRestart)(void);
@property (nonatomic, copy, nullable) void (^onSettings)(void);
@property (nonatomic, copy, nullable) void (^onQuit)(void);
- (instancetype)initWithSubtitle:(NSString *)subtitle controlsSummary:(NSString *)summary;
/// Shows an amber notice (for example the hand-lost prompt) or hides it with nil.
- (void)setMessage:(nullable NSString *)message;
- (void)focusDefaultButton;
@end

/// Result panel shown when a match ends.
@interface PPGameOverOverlayView : PPOverlayBaseView
@property (nonatomic, strong, readonly) PPButton *playAgainButton;
@property (nonatomic, strong, readonly) PPButton *changeModeButton;
@property (nonatomic, copy, nullable) void (^onPlayAgain)(void);
@property (nonatomic, copy, nullable) void (^onChangeMode)(void);
- (void)configureWithResult:(PPGameResult *)result;
- (void)focusDefaultButton;
@end

NS_ASSUME_NONNULL_END
