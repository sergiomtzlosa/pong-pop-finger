#import <XCTest/XCTest.h>
#import <Cocoa/Cocoa.h>

#import "PPAppStore.h"
#import "PPAudioEngine.h"
#import "PPControls.h"

NS_ASSUME_NONNULL_BEGIN

#pragma mark - Runtime ivar access

/// Finds an instance variable on `object`'s class or any superclass.
/// Returns NULL only if `object` is nil or the ivar does not exist.
void *_Nullable PPAppIvarPtr(id object, const char *ivarName);
void PPAppSetObjIvar(id object, const char *ivarName, id _Nullable value);

/// Reads/writes a scalar or struct ivar as an lvalue.
#define PP_APP_SCALAR(obj, type, ivar) (*(type *)PPAppIvarPtr((obj), #ivar))
/// Reads an object ivar by loading the pointer stored in the slot (without
/// transferring ownership out of the owner).
#define PP_APP_OBJ(obj, type, ivar) \
    ((type)(*(__unsafe_unretained id *)(PPAppIvarPtr((obj), #ivar))))

#pragma mark - View tree lookups

NSArray<NSView *> *PPAppAllSubviews(NSView *root);
NSArray<PPButton *> *PPAppButtons(NSView *root);
PPButton *_Nullable PPAppButtonWithTitle(NSView *root, NSString *title);
PPButton *_Nullable PPAppButtonWithAccessibilityLabel(NSView *root, NSString *label);
NSArray<NSTextField *> *PPAppLabels(NSView *root);
NSTextField *_Nullable PPAppLabelWithString(NSView *root, NSString *text);
NSTextField *_Nullable PPAppLabelContaining(NSView *root, NSString *substring);
NSArray<NSView *> *PPAppViewsWithAccessibilityLabelContaining(NSView *root, NSString *substring);
NSView *_Nullable PPAppViewWithAccessibilityLabel(NSView *root, NSString *label);

#pragma mark - Events and run loop

NSEvent *PPAppKeyEvent(NSEventType type,
                       unsigned short keyCode,
                       NSString *characters,
                       NSEventModifierFlags modifiers);
BOOL PPAppSpinRunLoop(NSTimeInterval seconds);
BOOL PPAppSpinUntil(BOOL (^condition)(void), NSTimeInterval timeout);

#pragma mark - Base test case

/// Base class for hosted application tests.
///
/// Every test gets a fresh isolated NSUserDefaults suite, a PPAppStore backed
/// by that suite and a brand-new PPAudioEngine that is never started. Tests
/// may create their own windows via `-makeTestWindowWithController:size:`;
/// those windows are closed during tearDown and never touch the host app's
/// real window. Cleanup blocks run first, in LIFO order.
@interface PPAppTestCase : XCTestCase

@property (nonatomic, strong, readonly) PPAppStore *store;
@property (nonatomic, strong, readonly) PPAudioEngine *audio;
@property (nonatomic, copy, readonly) NSString *defaultsSuiteName;
@property (nonatomic, strong, readonly) NSMutableArray<NSWindow *> *testWindows;
@property (nonatomic, strong, readonly) NSMutableArray<void (^)(void)> *cleanupBlocks;

/// Runs after the test, before tracked windows are destroyed. LIFO order.
- (void)addCleanupBlock:(void (^)(void))block;
- (void)trackTestWindow:(NSWindow *)window;
- (void)destroyTrackedWindows;

/// Creates a window hosting `controller`, makes it key and orders it front.
- (NSWindow *)makeTestWindowWithController:(NSViewController *)controller size:(NSSize)size;

/// Spins the main run loop briefly so GCD main-queue blocks and timers fire.
- (void)drainMainQueue;

- (NSEvent *)keyDownEventWithKeyCode:(unsigned short)keyCode
                          characters:(NSString *)characters
                           modifiers:(NSEventModifierFlags)modifiers;
- (NSEvent *)keyUpEventWithKeyCode:(unsigned short)keyCode
                        characters:(NSString *)characters
                         modifiers:(NSEventModifierFlags)modifiers;

/// Renders a view hierarchy into a bitmap and reports how many distinct
/// quantized colors it contains (a blank/uniform render yields 1).
- (NSBitmapImageRep *)renderViewToBitmap:(NSView *)view;
- (NSInteger)distinctColorCountInBitmap:(NSBitmapImageRep *)rep;
- (BOOL)bitmapHasDistinctContent:(NSBitmapImageRep *)rep;

@end

NS_ASSUME_NONNULL_END
