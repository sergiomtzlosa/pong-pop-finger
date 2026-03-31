#import "PPAppTestSupport.h"
#import <objc/runtime.h>
#import <math.h>

#pragma mark - Runtime ivar access

static Ivar PPAppFindIvar(id object, const char *ivarName) {
    if (!object || !ivarName) return NULL;
    for (Class cls = object_getClass(object); cls != Nil; cls = class_getSuperclass(cls)) {
        Ivar ivar = class_getInstanceVariable(cls, ivarName);
        if (ivar) return ivar;
    }
    return NULL;
}

void * _Nullable PPAppIvarPtr(id object, const char *ivarName) {
    Ivar ivar = PPAppFindIvar(object, ivarName);
    NSCAssert(ivar != NULL, @"Missing ivar %s on %@", ivarName ?: "(null)", object);
    if (!ivar) return NULL;
    return (uint8_t *)(__bridge void *)object + ivar_getOffset(ivar);
}

void PPAppSetObjIvar(id object, const char *ivarName, id _Nullable value) {
    Ivar ivar = PPAppFindIvar(object, ivarName);
    NSCAssert(ivar != NULL, @"Missing ivar %s on %@", ivarName ?: "(null)", object);
    if (!ivar) return;
    object_setIvar(object, ivar, value);
}

#pragma mark - View tree lookups

static void PPAppCollectSubviews(NSView *view, NSMutableArray<NSView *> *out) {
    if (!view) return;
    [out addObject:view];
    for (NSView *subview in view.subviews) {
        PPAppCollectSubviews(subview, out);
    }
}

NSArray<NSView *> *PPAppAllSubviews(NSView *root) {
    NSMutableArray<NSView *> *out = [NSMutableArray array];
    PPAppCollectSubviews(root, out);
    return out;
}

NSArray<PPButton *> *PPAppButtons(NSView *root) {
    NSMutableArray<PPButton *> *out = [NSMutableArray array];
    for (NSView *view in PPAppAllSubviews(root)) {
        if ([view isKindOfClass:[PPButton class]]) [(NSMutableArray *)out addObject:(PPButton *)view];
    }
    return out;
}

PPButton *PPAppButtonWithTitle(NSView *root, NSString *title) {
    for (PPButton *button in PPAppButtons(root)) {
        if ([button.title isEqualToString:title]) return button;
    }
    return nil;
}

PPButton *PPAppButtonWithAccessibilityLabel(NSView *root, NSString *label) {
    for (PPButton *button in PPAppButtons(root)) {
        if ([[button accessibilityLabel] isEqualToString:label]) return button;
    }
    return nil;
}

NSArray<NSTextField *> *PPAppLabels(NSView *root) {
    NSMutableArray<NSTextField *> *out = [NSMutableArray array];
    for (NSView *view in PPAppAllSubviews(root)) {
        if ([view isKindOfClass:[NSTextField class]]) [(NSMutableArray *)out addObject:(NSTextField *)view];
    }
    return out;
}

NSTextField *PPAppLabelWithString(NSView *root, NSString *text) {
    if (!text) return nil;
    for (NSTextField *label in PPAppLabels(root)) {
        if ([label.stringValue isEqualToString:text]) return label;
    }
    return nil;
}

NSTextField *PPAppLabelContaining(NSView *root, NSString *substring) {
    if (substring.length == 0) return nil;
    for (NSTextField *label in PPAppLabels(root)) {
        if ([label.stringValue containsString:substring]) return label;
    }
    return nil;
}

NSArray<NSView *> *PPAppViewsWithAccessibilityLabelContaining(NSView *root, NSString *substring) {
    NSMutableArray<NSView *> *out = [NSMutableArray array];
    if (substring.length == 0) return out;
    for (NSView *view in PPAppAllSubviews(root)) {
        if (![view respondsToSelector:@selector(accessibilityLabel)]) continue;
        NSString *label = [view accessibilityLabel];
        if ([label isKindOfClass:[NSString class]] && [(NSString *)label containsString:substring]) {
            [out addObject:view];
        }
    }
    return out;
}

NSView *PPAppViewWithAccessibilityLabel(NSView *root, NSString *label) {
    if (label.length == 0) return nil;
    for (NSView *view in PPAppAllSubviews(root)) {
        if (![view respondsToSelector:@selector(accessibilityLabel)]) continue;
        NSString *value = [view accessibilityLabel];
        if ([value isKindOfClass:[NSString class]] && [(NSString *)value isEqualToString:label]) return view;
    }
    return nil;
}

#pragma mark - Events and run loop

NSEvent *PPAppKeyEvent(NSEventType type,
                       unsigned short keyCode,
                       NSString *characters,
                       NSEventModifierFlags modifiers) {
    NSString *chars = characters ?: @"";
    return [NSEvent keyEventWithType:type
                            location:NSZeroPoint
                       modifierFlags:modifiers
                           timestamp:0.0
                        windowNumber:0
                             context:nil
                          characters:chars
         charactersIgnoringModifiers:chars
                           isARepeat:NO
                             keyCode:keyCode];
}

BOOL PPAppSpinRunLoop(NSTimeInterval seconds) {
    if (seconds <= 0.0) return YES;
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ([deadline timeIntervalSinceNow] > 0.0) {
        BOOL ran = [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode
                                         beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.005]];
        if (!ran) break;
    }
    return YES;
}

BOOL PPAppSpinUntil(BOOL (^condition)(void), NSTimeInterval timeout) {
    if (!condition) return NO;
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while (!condition()) {
        if ([deadline timeIntervalSinceNow] <= 0.0) return condition();
        [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode
                             beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.005]];
    }
    return YES;
}

#pragma mark - Base test case

@implementation PPAppTestCase

- (void)setUp {
    [super setUp];
    _defaultsSuiteName = [NSString stringWithFormat:@"com.pongpop.apptests.%@.%@",
                          NSStringFromClass([self class]),
                          NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:_defaultsSuiteName];
    [defaults removePersistentDomainForName:_defaultsSuiteName];
    [defaults synchronize];
    _store = [[PPAppStore alloc] initWithUserDefaults:defaults];
    _audio = [[PPAudioEngine alloc] init];
    _testWindows = [NSMutableArray array];
    _cleanupBlocks = [NSMutableArray array];
}

- (void)tearDown {
    [self runCleanupBlocks];
    [self destroyTrackedWindows];
    _store = nil;
    _audio = nil;
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:_defaultsSuiteName];
    [defaults removePersistentDomainForName:_defaultsSuiteName];
    [defaults synchronize];
    _defaultsSuiteName = @"";
    [super tearDown];
}

- (void)addCleanupBlock:(void (^)(void))block {
    if (!block) return;
    [self.cleanupBlocks addObject:[block copy]];
}

- (void)runCleanupBlocks {
    while (self.cleanupBlocks.count > 0) {
        void (^block)(void) = self.cleanupBlocks.lastObject;
        [self.cleanupBlocks removeLastObject];
        block();
    }
}

- (void)trackTestWindow:(NSWindow *)window {
    if (!window) return;
    if (![self.testWindows containsObject:window]) [self.testWindows addObject:window];
}

- (void)destroyTrackedWindows {
    NSArray<NSWindow *> *windows = [self.testWindows copy];
    [self.testWindows removeAllObjects];
    for (NSWindow *window in windows.reverseObjectEnumerator) {
        window.delegate = nil;
        NSWindow *sheet = window.attachedSheet;
        if (sheet) {
            [window endSheet:sheet returnCode:NSModalResponseCancel];
            [sheet orderOut:nil];
        }
        [window orderOut:nil];
        [window close];
    }
}

- (NSWindow *)makeTestWindowWithController:(NSViewController *)controller size:(NSSize)size {
    NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                              NSWindowStyleMaskResizable;
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0.0, 0.0, size.width, size.height)
                                                   styleMask:style
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
    window.releasedWhenClosed = NO;
    window.restorable = NO;
    window.contentViewController = controller;
    [window setContentSize:size];
    [self trackTestWindow:window];
    [window makeKeyAndOrderFront:nil];
    [window.contentView layoutSubtreeIfNeeded];
    return window;
}

- (void)drainMainQueue {
    PPAppSpinRunLoop(0.02);
}

- (NSEvent *)keyDownEventWithKeyCode:(unsigned short)keyCode
                          characters:(NSString *)characters
                           modifiers:(NSEventModifierFlags)modifiers {
    return PPAppKeyEvent(NSEventTypeKeyDown, keyCode, characters, modifiers);
}

- (NSEvent *)keyUpEventWithKeyCode:(unsigned short)keyCode
                        characters:(NSString *)characters
                         modifiers:(NSEventModifierFlags)modifiers {
    return PPAppKeyEvent(NSEventTypeKeyUp, keyCode, characters, modifiers);
}

- (NSBitmapImageRep *)renderViewToBitmap:(NSView *)view {
    XCTAssertNotNil(view, @"Cannot render a nil view");
    if (!view) return nil;
    NSRect bounds = view.bounds;
    NSInteger width = (NSInteger)ceil(NSWidth(bounds));
    NSInteger height = (NSInteger)ceil(NSHeight(bounds));
    XCTAssertGreaterThan(width, 0, @"View has zero width");
    XCTAssertGreaterThan(height, 0, @"View has zero height");
    if (width <= 0 || height <= 0) return nil;

    [view layoutSubtreeIfNeeded];
    [view displayIfNeeded];
    NSBitmapImageRep *rep = [view bitmapImageRepForCachingDisplayInRect:bounds];
    XCTAssertNotNil(rep, @"Could not allocate bitmap for view");
    if (!rep) return nil;
    [view cacheDisplayInRect:bounds toBitmapImageRep:rep];
    return rep;
}

- (NSInteger)distinctColorCountInBitmap:(NSBitmapImageRep *)rep {
    if (!rep) return 0;
    NSInteger width = rep.pixelsWide;
    NSInteger height = rep.pixelsHigh;
    if (width <= 0 || height <= 0) return 0;

    NSInteger stepX = MAX(1, width / 192);
    NSInteger stepY = MAX(1, height / 144);
    NSColorSpace *sRGB = [NSColorSpace sRGBColorSpace];
    NSMutableIndexSet *seen = [NSMutableIndexSet indexSet];
    for (NSInteger y = 0; y < height; y += stepY) {
        for (NSInteger x = 0; x < width; x += stepX) {
            NSColor *color = [rep colorAtX:x y:y];
            if (!color) continue;
            NSColor *converted = [color colorUsingColorSpace:sRGB] ?: [color colorUsingColorSpace:[NSColorSpace deviceRGBColorSpace]];
            if (!converted) continue;
            NSInteger r = (NSInteger)lrint(PPClamp(converted.redComponent, 0.0, 1.0) * 15.0);
            NSInteger g = (NSInteger)lrint(PPClamp(converted.greenComponent, 0.0, 1.0) * 15.0);
            NSInteger b = (NSInteger)lrint(PPClamp(converted.blueComponent, 0.0, 1.0) * 15.0);
            NSInteger a = (NSInteger)lrint(PPClamp(converted.alphaComponent, 0.0, 1.0) * 15.0);
            NSUInteger key = (NSUInteger)((r * 16 + g) * 16 + b) * 16 + (NSUInteger)a;
            [seen addIndex:key];
        }
    }
    return (NSInteger)seen.count;
}

- (BOOL)bitmapHasDistinctContent:(NSBitmapImageRep *)rep {
    // A blank/uniform bitmap has one color; real UI renders have dozens.
    return [self distinctColorCountInBitmap:rep] >= 8;
}

@end
