#import "PPGameRenderer.h"
#import "PPTheme.h"
#import "PPViewport.h"
#import <Cocoa/Cocoa.h>
#import <CoreText/CoreText.h>
#import <math.h>
#import <string.h>

enum { PP_FX_PARTICLES = 512, PP_FX_TRAIL_LEN = 16 };
static const double PP_FX_TRAIL_INTERVAL = 0.011;

typedef struct {
    double x, y, vx, vy;
    double life, maxLife;
    double size;
    double gravity, drag;
    float r, g, b;
    BOOL active;
} PPParticle;

typedef struct {
    double x[PP_FX_TRAIL_LEN];
    double y[PP_FX_TRAIL_LEN];
    int head;
    int count;
    double accum;
} PPTrail;

@interface PPAnnouncement : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) NSColor *color;
@property (nonatomic, assign) double age;
@property (nonatomic, assign) double duration;
@property (nonatomic, assign) CGFloat fontSize;
@end

@implementation PPAnnouncement
@end

static inline double PPFxLerp(double a, double b, double t) { return a + (b - a) * t; }
static inline double PPFxClamp(double v, double lo, double hi) { return v < lo ? lo : (v > hi ? hi : v); }

static inline uint64_t PPFxRandNext(uint64_t *state) {
    uint64_t z = (*state += 0x9E3779B97F4A7C15ULL);
    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
    return z ^ (z >> 31);
}

static inline double PPFxRand01(uint64_t *state) {
    return (double)(PPFxRandNext(state) >> 11) * (1.0 / 9007199254740992.0);
}

static void PPParticleColor(uint32_t hex, float *r, float *g, float *b) {
    *r = (float)((hex >> 16) & 0xFF) / 255.0f;
    *g = (float)((hex >> 8) & 0xFF) / 255.0f;
    *b = (float)(hex & 0xFF) / 255.0f;
}

static const uint32_t kPPFxHexCyan = 0x35F2FF;
static const uint32_t kPPFxHexMagenta = 0xFF3D9A;
static const uint32_t kPPFxHexAmber = 0xFFC857;
static const uint32_t kPPFxHexLime = 0xB8FF4A;
static const uint32_t kPPFxHexRed = 0xFF5C7A;
static const uint32_t kPPFxHexWhite = 0xFFFFFF;

// Brick face colors per row (top row first).
static const uint32_t kPPFxRowHex[PP_BREAKOUT_ROWS] = {
    0x35F2FF, 0xFF3D9A, 0xFFC857, 0xB8FF4A, 0xA78BFA, 0x5AA7FF
};

static NSColor *PPFxRowColor(int row, CGFloat alpha) {
    int idx = row % PP_BREAKOUT_ROWS;
    if (idx < 0) idx += PP_BREAKOUT_ROWS;
    return PPColorHex(kPPFxRowHex[idx], alpha);
}

/// Draws single-line CoreText centered (or left-aligned) at a baseline computed
/// from the line's typographic metrics. Works in y-up contexts.
static void PPDrawCTLine(CGContextRef ctx, NSString *text, NSFont *font, NSColor *color,
                         CGPoint center, BOOL centerHorizontally, BOOL centerVertically,
                         CGFloat kern, CGFloat scale) {
    if (text.length == 0) return;
    CGColorRef cg = color.CGColor;
    CFStringRef keys[3] = { kCTFontAttributeName, kCTForegroundColorAttributeName, kCTKernAttributeName };
    CFTypeRef values[3] = { (__bridge CFTypeRef)font, (CFTypeRef)cg, (__bridge CFTypeRef)@(kern) };
    CFDictionaryRef attrs = CFDictionaryCreate(kCFAllocatorDefault, (const void **)keys, (const void **)values, 3,
                                                &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFAttributedStringRef attrStr = CFAttributedStringCreate(kCFAllocatorDefault, (__bridge CFStringRef)text, attrs);
    CTLineRef line = CTLineCreateWithAttributedString(attrStr);
    CGFloat ascent = 0, descent = 0, leading = 0;
    double width = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
    CGFloat x = center.x;
    if (centerHorizontally) x -= (CGFloat)(width * 0.5);
    CGFloat baseline = center.y;
    if (centerVertically) baseline -= (ascent - descent) * 0.5;

    CGContextSaveGState(ctx);
    if (scale > 0.0 && fabs(scale - 1.0) > 1e-4) {
        CGContextTranslateCTM(ctx, center.x, center.y);
        CGContextScaleCTM(ctx, scale, scale);
        CGContextTranslateCTM(ctx, -center.x, -center.y);
    }
    CGContextSetTextMatrix(ctx, CGAffineTransformIdentity);
    CGContextSetTextPosition(ctx, x, baseline);
    CTLineDraw(line, ctx);
    CGContextRestoreGState(ctx);
    CFRelease(line);
    CFRelease(attrStr);
    CFRelease(attrs);
}

@implementation PPGameRenderer {
    PPParticle _particles[PP_FX_PARTICLES];
    int _particleCursor;
    uint64_t _fxRng;
    PPTrail _trails[PP_MAX_BALLS];

    double _time;
    double _shakeAmp;
    double _flashAlpha;
    float _flashR, _flashG, _flashB;
    double _paddleFlash[2];
    double _targetFlash[PP_BLITZ_TARGET_COUNT];
    double _comboPop;
    NSMutableArray<PPAnnouncement *> *_announcements;

    CGImageRef _backdrop;
    CGSize _backdropSize;
    CGFloat _backdropScale;

    PPGameSnapshot _lastSnapshot;
    BOOL _hasLastSnapshot;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _fxRng = 0x5050504F50464C58ULL;
        _displayScale = 2.0;
        _announcements = [NSMutableArray array];
        [self reset];
    }
    return self;
}

- (void)dealloc {
    if (_backdrop) {
        CGImageRelease(_backdrop);
        _backdrop = NULL;
    }
}

- (void)reset {
    memset(_particles, 0, sizeof(_particles));
    memset(_trails, 0, sizeof(_trails));
    _particleCursor = 0;
    _time = 0.0;
    _shakeAmp = 0.0;
    _flashAlpha = 0.0;
    _paddleFlash[0] = _paddleFlash[1] = 0.0;
    for (int i = 0; i < PP_BLITZ_TARGET_COUNT; i++) _targetFlash[i] = 0.0;
    _comboPop = 0.0;
    [_announcements removeAllObjects];
    _fxRng = 0x5050504F50464C58ULL;
    _hasLastSnapshot = NO;
}

#pragma mark - Effects

- (void)addAnnouncement:(NSString *)text color:(NSColor *)color duration:(double)duration fontSize:(CGFloat)fontSize {
    if (text.length == 0) return;
    for (PPAnnouncement *existing in _announcements) {
        if ([existing.text isEqualToString:text]) {
            existing.age = 0.0;
            existing.duration = duration;
            return;
        }
    }
    PPAnnouncement *a = [[PPAnnouncement alloc] init];
    a.text = text;
    a.color = color ?: [PPTheme textPrimary];
    a.age = 0.0;
    a.duration = duration;
    a.fontSize = fontSize > 0 ? fontSize : 34.0;
    [_announcements addObject:a];
    while (_announcements.count > 3) [_announcements removeObjectAtIndex:0];
}

- (void)spawnBurstAtX:(double)x y:(double)y count:(int)count hex:(uint32_t)hex
                speed:(double)speed life:(double)life size:(double)size
                 dirX:(double)dirX dirY:(double)dirY spread:(double)spread {
    if (self.reduceMotion) {
        count = MAX(3, count / 2);
        speed *= 0.65;
        size *= 0.85;
    }
    float r, g, b;
    PPParticleColor(hex, &r, &g, &b);
    double baseAngle = atan2(dirY, dirX);
    BOOL directional = (dirX != 0.0 || dirY != 0.0);
    for (int i = 0; i < count; i++) {
        PPParticle *p = &_particles[_particleCursor];
        _particleCursor = (_particleCursor + 1) % PP_FX_PARTICLES;
        double angle = directional ? baseAngle + (PPFxRand01(&_fxRng) - 0.5) * spread
                                    : PPFxRand01(&_fxRng) * 2.0 * M_PI;
        double sp = speed * (0.35 + PPFxRand01(&_fxRng) * 0.9);
        p->x = x + (PPFxRand01(&_fxRng) - 0.5) * 10.0;
        p->y = y + (PPFxRand01(&_fxRng) - 0.5) * 10.0;
        p->vx = cos(angle) * sp;
        p->vy = sin(angle) * sp;
        p->life = life * (0.55 + PPFxRand01(&_fxRng) * 0.75);
        p->maxLife = p->life;
        p->size = size * (0.6 + PPFxRand01(&_fxRng) * 0.9);
        p->gravity = 260.0;
        p->drag = 1.8;
        p->r = r; p->g = g; p->b = b;
        p->active = YES;
    }
}

- (void)addShake:(double)amount {
    if (self.reduceMotion) return;
    _shakeAmp = PPFxClamp(_shakeAmp + amount, 0.0, 9.0);
}

- (void)flashHex:(uint32_t)hex alpha:(double)alpha {
    if (self.reduceMotion) return;
    float r, g, b;
    PPParticleColor(hex, &r, &g, &b);
    if (alpha >= _flashAlpha) {
        _flashAlpha = PPFxClamp(alpha, 0.0, 0.5);
        _flashR = r; _flashG = g; _flashB = b;
    }
}

- (void)resetTrails {
    memset(_trails, 0, sizeof(_trails));
}

- (void)handleEvent:(PPGameEvent)event snapshot:(PPGameSnapshot)snapshot {
    double ex = event.x, ey = event.y;
    BOOL hasPos = isfinite(ex) && isfinite(ey) && (ex != 0.0 || ey != 0.0);
    switch (event.type) {
        case PPGameEventPaddleHit: {
            int paddle = event.intValue;
            _paddleFlash[paddle == 1 ? 1 : 0] = 1.0;
            uint32_t hex = (snapshot.mode == PPGameModeBreakout) ? kPPFxHexMagenta : (paddle == 1 ? kPPFxHexMagenta : kPPFxHexCyan);
            double dir = paddle == 1 ? -1.0 : 1.0;
            if (snapshot.mode == PPGameModeBreakout) {
                [self spawnBurstAtX:ex y:ey count:12 hex:hex speed:300 life:0.42 size:5.0 dirX:(event.value < 0 ? -0.6 : 0.6) dirY:1.0 spread:2.0];
            } else {
                [self spawnBurstAtX:ex y:ey count:14 hex:hex speed:340 life:0.40 size:5.0 dirX:dir dirY:0.0 spread:2.4];
            }
            [self addShake:1.0];
            break;
        }
        case PPGameEventWallHit: {
            double dx = 0, dy = -1;
            if (hasPos) {
                if (ey > PP_FIELD_TOP - 30.0) { dy = -1.0; dx = 0.0; }
                else if (ey < PP_FIELD_BOTTOM + 30.0) { dy = 1.0; dx = 0.0; }
                else if (ex > PP_FIELD_RIGHT - 40.0) { dx = -1.0; dy = 0.0; }
                else if (ex < PP_FIELD_LEFT + 40.0) { dx = 1.0; dy = 0.0; }
            }
            [self spawnBurstAtX:ex y:ey count:6 hex:kPPFxHexWhite speed:220 life:0.28 size:3.5 dirX:dx dirY:dy spread:1.8];
            break;
        }
        case PPGameEventBrickCracked: {
            uint32_t hex = kPPFxRowHex[((event.intValue % PP_BREAKOUT_ROWS) + PP_BREAKOUT_ROWS) % PP_BREAKOUT_ROWS];
            [self spawnBurstAtX:ex y:ey count:9 hex:hex speed:260 life:0.35 size:4.0 dirX:0 dirY:0 spread:0];
            [self addShake:0.5];
            break;
        }
        case PPGameEventBrickDestroyed: {
            int row = ((event.intValue % PP_BREAKOUT_ROWS) + PP_BREAKOUT_ROWS) % PP_BREAKOUT_ROWS;
            uint32_t hex = kPPFxRowHex[row];
            [self spawnBurstAtX:ex y:ey count:22 hex:hex speed:440 life:0.55 size:5.5 dirX:0 dirY:0 spread:0];
            [self spawnBurstAtX:ex y:ey count:8 hex:kPPFxHexWhite speed:320 life:0.38 size:3.5 dirX:0 dirY:0 spread:0];
            [self addShake:0.9];
            _comboPop = 1.0;
            break;
        }
        case PPGameEventPickupSpawned: {
            uint32_t hex = (event.intValue == PPPickupWide) ? kPPFxHexLime : kPPFxHexAmber;
            [self spawnBurstAtX:ex y:ey count:10 hex:hex speed:200 life:0.5 size:4.0 dirX:0 dirY:0 spread:0];
            [self addAnnouncement:(event.intValue == PPPickupWide ? @"WIDE PADDLE!" : @"MULTI-BALL!")
                            color:(event.intValue == PPPickupWide ? [PPTheme lime] : [PPTheme amber])
                         duration:1.1 fontSize:26.0];
            break;
        }
        case PPGameEventPickupCollected: {
            uint32_t hex = (event.intValue == PPPickupWide) ? kPPFxHexLime : kPPFxHexAmber;
            NSColor *color = (event.intValue == PPPickupWide) ? [PPTheme lime] : [PPTheme amber];
            [self spawnBurstAtX:ex y:ey count:26 hex:hex speed:480 life:0.6 size:5.0 dirX:0 dirY:0 spread:0];
            [self addAnnouncement:(event.intValue == PPPickupWide ? @"WIDE PADDLE · 12s" : @"MULTI-BALL!")
                            color:color duration:1.25 fontSize:30.0];
            [self addShake:1.5];
            break;
        }
        case PPGameEventTargetHit: {
            int combo = MAX(1, event.intValue);
            [self spawnBurstAtX:ex y:ey count:28 hex:kPPFxHexAmber speed:520 life:0.6 size:5.5 dirX:-1 dirY:0 spread:2.6];
            [self spawnBurstAtX:ex y:ey count:12 hex:kPPFxHexCyan speed:420 life:0.5 size:4.0 dirX:-1 dirY:0 spread:2.2];
            [self addAnnouncement:[NSString stringWithFormat:@"+%d  ×%d", (int)llround(event.value), combo]
                            color:[PPTheme amber] duration:1.0 fontSize:36.0];
            [self addShake:2.2];
            [self flashHex:kPPFxHexAmber alpha:0.10];
            _comboPop = 1.0;
            break;
        }
        case PPGameEventScore: {
            uint32_t hex = (event.intValue == 0) ? kPPFxHexCyan : kPPFxHexMagenta;
            [self spawnBurstAtX:PP_WORLD_W * 0.5 y:PP_WORLD_H * 0.5 count:30 hex:hex speed:620 life:0.75 size:5.5 dirX:0 dirY:0 spread:0];
            [self addShake:2.6];
            [self flashHex:hex alpha:0.08];
            [self resetTrails];
            break;
        }
        case PPGameEventLifeLost: {
            [self spawnBurstAtX:PP_WORLD_W * 0.5 y:120.0 count:34 hex:kPPFxHexRed speed:560 life:0.75 size:5.5 dirX:0 dirY:1 spread:2.0];
            [self addShake:4.0];
            [self flashHex:kPPFxHexRed alpha:0.12];
            [self resetTrails];
            break;
        }
        case PPGameEventLevelCleared: {
            [self spawnBurstAtX:PP_WORLD_W * 0.5 y:360.0 count:70 hex:kPPFxHexCyan speed:760 life:0.95 size:6.0 dirX:0 dirY:0 spread:0];
            [self spawnBurstAtX:PP_WORLD_W * 0.5 y:360.0 count:40 hex:kPPFxHexAmber speed:600 life:0.85 size:5.0 dirX:0 dirY:0 spread:0];
            [self addAnnouncement:[NSString stringWithFormat:@"LEVEL %d CLEARED  +%d", event.intValue, (int)llround(event.value)]
                            color:[PPTheme lime] duration:1.5 fontSize:36.0];
            [self addShake:4.5];
            [self flashHex:kPPFxHexWhite alpha:0.14];
            [self resetTrails];
            break;
        }
        case PPGameEventPlayerMiss: {
            [self spawnBurstAtX:PP_WORLD_W * 0.5 y:360.0 count:18 hex:kPPFxHexRed speed:420 life:0.5 size:5.0 dirX:1 dirY:0 spread:2.4];
            [self addAnnouncement:@"MISS  −3s" color:[PPTheme danger] duration:1.0 fontSize:32.0];
            [self addShake:3.0];
            [self flashHex:kPPFxHexRed alpha:0.10];
            [self resetTrails];
            break;
        }
        case PPGameEventBallLaunched: {
            [self spawnBurstAtX:ex y:ey count:10 hex:kPPFxHexWhite speed:240 life:0.35 size:3.5 dirX:0 dirY:0 spread:0];
            [self resetTrails];
            break;
        }
        case PPGameEventCountdownTick: {
            [self addShake:0.6];
            break;
        }
        case PPGameEventTimeWarning: {
            if (event.intValue <= 5) {
                [self addAnnouncement:[NSString stringWithFormat:@"%d", event.intValue]
                                color:[PPTheme amber] duration:0.8 fontSize:56.0];
            }
            break;
        }
        case PPGameEventMatchWon:
        case PPGameEventMatchLost:
        case PPGameEventTimeUp: {
            [self flashHex:(event.type == PPGameEventMatchLost ? kPPFxHexRed : kPPFxHexCyan) alpha:0.16];
            [self addShake:4.0];
            break;
        }
        default:
            break;
    }
}

- (void)updateWithDelta:(double)delta {
    double dt = delta;
    if (!isfinite(dt) || dt < 0.0) dt = 0.0;
    if (dt > 0.05) dt = 0.05;
    _time += dt;

    // Particles.
    for (int i = 0; i < PP_FX_PARTICLES; i++) {
        PPParticle *p = &_particles[i];
        if (!p->active) continue;
        double damp = exp(-p->drag * dt);
        p->vx *= damp;
        p->vy = p->vy * damp - p->gravity * dt;
        p->x += p->vx * dt;
        p->y += p->vy * dt;
        p->life -= dt;
        if (p->life <= 0.0) p->active = NO;
    }

    // Trails from the most recent snapshot while the ball is live.
    if (_hasLastSnapshot) {
        BOOL live = (_lastSnapshot.state == PPGameStatePlaying);
        for (int i = 0; i < PP_MAX_BALLS; i++) {
            PPTrail *tr = &_trails[i];
            BOOL active = (i < _lastSnapshot.ballCount) && _lastSnapshot.balls[i].active;
            if (!live || !active) {
                if (!active) tr->count = 0;
                continue;
            }
            tr->accum += dt;
            int guard = 0;
            while (tr->accum >= PP_FX_TRAIL_INTERVAL && guard < 4) {
                tr->accum -= PP_FX_TRAIL_INTERVAL;
                guard++;
                tr->x[tr->head] = _lastSnapshot.balls[i].x;
                tr->y[tr->head] = _lastSnapshot.balls[i].y;
                tr->head = (tr->head + 1) % PP_FX_TRAIL_LEN;
                if (tr->count < PP_FX_TRAIL_LEN) tr->count++;
            }
            if (tr->accum > 0.2) tr->accum = 0.0;
        }
    }

    // Decaying flashes and shake.
    double decay = exp(-dt * 9.0);
    _shakeAmp *= decay;
    if (_shakeAmp < 0.02) _shakeAmp = 0.0;
    _flashAlpha *= exp(-dt * 7.0);
    if (_flashAlpha < 0.004) _flashAlpha = 0.0;
    _paddleFlash[0] = MAX(0.0, _paddleFlash[0] - dt * 5.5);
    _paddleFlash[1] = MAX(0.0, _paddleFlash[1] - dt * 5.5);
    for (int i = 0; i < PP_BLITZ_TARGET_COUNT; i++) _targetFlash[i] = MAX(0.0, _targetFlash[i] - dt * 2.5);
    _comboPop = MAX(0.0, _comboPop - dt * 4.0);

    // Announcements.
    for (NSInteger i = (NSInteger)_announcements.count - 1; i >= 0; i--) {
        PPAnnouncement *a = _announcements[(NSUInteger)i];
        a.age += dt;
        if (a.age >= a.duration) [_announcements removeObjectAtIndex:(NSUInteger)i];
    }
}

#pragma mark - Backdrop cache

- (void)ensureBackdropForSize:(CGSize)size scale:(CGFloat)scale {
    if (!isfinite(size.width) || !isfinite(size.height) || size.width < 2 || size.height < 2) return;
    if (scale < 0.5) scale = 1.0;
    if (_backdrop && CGSizeEqualToSize(_backdropSize, size) && fabs(_backdropScale - scale) < 0.01) return;
    if (_backdrop) {
        CGImageRelease(_backdrop);
        _backdrop = NULL;
    }
    size_t pw = (size_t)llround(size.width * scale);
    size_t ph = (size_t)llround(size.height * scale);
    if (pw == 0 || ph == 0 || pw > 8192 || ph > 8192) return;
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef bctx = CGBitmapContextCreate(NULL, pw, ph, 8, 0, cs,
                                              (CGBitmapInfo)kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!bctx) return;
    CGContextScaleCTM(bctx, scale, scale);
    CGContextSetFillColorWithColor(bctx, [PPTheme ink].CGColor);
    CGContextFillRect(bctx, CGRectMake(0, 0, size.width, size.height));
    PPViewport vp = PPViewportMake(size.width, size.height, PP_WORLD_W, PP_WORLD_H);
    CGContextSaveGState(bctx);
    CGContextTranslateCTM(bctx, vp.offsetX, vp.offsetY);
    CGContextScaleCTM(bctx, vp.scale, vp.scale);
    [self pp_drawBackdropWorld:bctx];
    CGContextRestoreGState(bctx);
    _backdrop = CGBitmapContextCreateImage(bctx);
    CGContextRelease(bctx);
    _backdropSize = size;
    _backdropScale = scale;
}

- (void)pp_drawBackdropWorld:(CGContextRef)ctx {
    CGRect world = CGRectMake(0, 0, PP_WORLD_W, PP_WORLD_H);
    PPDrawVerticalGradient(ctx, world, 0.0, PPColorHex(0x0C1538, 1.0), PPColorHex(0x050817, 1.0));

    // Side lanes outside the rails.
    PPDrawVerticalGradient(ctx, CGRectMake(0, PP_FIELD_BOTTOM, PP_FIELD_LEFT, PP_FIELD_TOP - PP_FIELD_BOTTOM), 0.0,
                           PPColorHex(0x35F2FF, 0.11), PPColorHex(0x35F2FF, 0.015));
    PPDrawVerticalGradient(ctx, CGRectMake(PP_FIELD_RIGHT, PP_FIELD_BOTTOM, PP_WORLD_W - PP_FIELD_RIGHT, PP_FIELD_TOP - PP_FIELD_BOTTOM), 0.0,
                           PPColorHex(0xFF3D9A, 0.11), PPColorHex(0xFF3D9A, 0.015));
    CGContextSetFillColorWithColor(ctx, PPColorHex(0x05081A, 0.55).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, PP_FIELD_TOP, PP_WORLD_W, PP_WORLD_H - PP_FIELD_TOP));
    CGContextFillRect(ctx, CGRectMake(0, 0, PP_WORLD_W, PP_FIELD_BOTTOM));

    CGRect field = CGRectMake(PP_FIELD_LEFT, PP_FIELD_BOTTOM,
                              PP_FIELD_RIGHT - PP_FIELD_LEFT, PP_FIELD_TOP - PP_FIELD_BOTTOM);
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeZero, 24.0, PPColorHex(0x35F2FF, 0.24).CGColor);
    PPDrawVerticalGradient(ctx, field, 10.0, PPColorHex(0x0E1940, 1.0), PPColorHex(0x070C22, 1.0));
    CGContextRestoreGState(ctx);

    CGContextSaveGState(ctx);
    CGPathRef clip = CGPathCreateWithRoundedRect(field, 10.0, 10.0, NULL);
    CGContextAddPath(ctx, clip);
    CGContextClip(ctx);
    CGContextSetFillColorWithColor(ctx, PPColorHex(0xFFFFFF, 0.018).CGColor);
    for (int i = 0; i < 6; i++) {
        CGContextFillRect(ctx, CGRectMake(CGRectGetMinX(field), CGRectGetMinY(field) + 42.0 + i * 104.0,
                                          CGRectGetWidth(field), 1.5));
    }
    CGContextRestoreGState(ctx);
    CGPathRelease(clip);

    // Dot grid.
    CGContextSetFillColorWithColor(ctx, PPColorHex(0xA9C4FF, 0.085).CGColor);
    for (double gy = PP_FIELD_BOTTOM + 28.0; gy < PP_FIELD_TOP - 4.0; gy += 36.0) {
        for (double gx = PP_FIELD_LEFT + 28.0; gx < PP_FIELD_RIGHT - 4.0; gx += 36.0) {
            CGContextFillEllipseInRect(ctx, CGRectMake(gx - 1.1, gy - 1.1, 2.2, 2.2));
        }
    }

    // Center dashed line.
    CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x9FE8FF, 0.10).CGColor);
    CGContextSetLineWidth(ctx, 2.0);
    CGFloat dash[2] = { 12.0, 14.0 };
    CGContextSetLineDash(ctx, 0, dash, 2);
    CGContextMoveToPoint(ctx, PP_WORLD_W * 0.5, PP_FIELD_BOTTOM + 10.0);
    CGContextAddLineToPoint(ctx, PP_WORLD_W * 0.5, PP_FIELD_TOP - 10.0);
    CGContextStrokePath(ctx);
    CGContextSetLineDash(ctx, 0, NULL, 0);

    // Center emblems.
    CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x9FE8FF, 0.065).CGColor);
    CGContextSetLineWidth(ctx, 2.0);
    CGContextStrokeEllipseInRect(ctx, CGRectMake(PP_WORLD_W * 0.5 - 76.0, PP_WORLD_H * 0.5 - 76.0, 152.0, 152.0));
    CGContextSetFillColorWithColor(ctx, PPColorHex(0x9FE8FF, 0.08).CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(PP_WORLD_W * 0.5 - 5.0, PP_WORLD_H * 0.5 - 5.0, 10.0, 10.0));

    // Glowing rails.
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeZero, 10.0, PPColorHex(0x35F2FF, 0.55).CGColor);
    PPDrawRoundedRect(ctx, CGRectInset(field, -1.0, -1.0), 11.0, nil, PPColorHex(0x6EEBFF, 0.52), 2.0);
    CGContextRestoreGState(ctx);
    PPDrawRoundedRect(ctx, CGRectInset(field, 6.0, 6.0), 7.0, nil, PPColorHex(0xFFFFFF, 0.045), 1.0);

    // Corner brackets.
    CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x9FFAFF, 0.85).CGColor);
    CGContextSetLineWidth(ctx, 3.0);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    const double L = 30.0, o = 2.0;
    double xs[2] = { PP_FIELD_LEFT + o, PP_FIELD_RIGHT - o };
    double ys[2] = { PP_FIELD_BOTTOM + o, PP_FIELD_TOP - o };
    for (int ix = 0; ix < 2; ix++) {
        for (int iy = 0; iy < 2; iy++) {
            double sx = ix == 0 ? 1.0 : -1.0;
            double sy = iy == 0 ? 1.0 : -1.0;
            CGContextMoveToPoint(ctx, xs[ix] + sx * L, ys[iy]);
            CGContextAddLineToPoint(ctx, xs[ix], ys[iy]);
            CGContextAddLineToPoint(ctx, xs[ix], ys[iy] + sy * L);
            CGContextStrokePath(ctx);
        }
    }
    CGContextSetLineCap(ctx, kCGLineCapButt);

    // Rail tick marks.
    CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x9FE8FF, 0.16).CGColor);
    CGContextSetLineWidth(ctx, 1.5);
    for (int i = 1; i < 12; i++) {
        double tx = PP_FIELD_LEFT + (PP_FIELD_RIGHT - PP_FIELD_LEFT) * (double)i / 12.0;
        CGContextMoveToPoint(ctx, tx, PP_FIELD_TOP + 4.0);
        CGContextAddLineToPoint(ctx, tx, PP_FIELD_TOP + 11.0);
        CGContextMoveToPoint(ctx, tx, PP_FIELD_BOTTOM - 4.0);
        CGContextAddLineToPoint(ctx, tx, PP_FIELD_BOTTOM - 11.0);
    }
    CGContextStrokePath(ctx);
}

static NSColor *PPFxLighten(NSColor *color, CGFloat amount, CGFloat alpha) {
    NSColor *c = [color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]] ?: color;
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [c getRed:&r green:&g blue:&b alpha:&a];
    r = r + (1.0 - r) * amount;
    g = g + (1.0 - g) * amount;
    b = b + (1.0 - b) * amount;
    return [NSColor colorWithSRGBRed:MIN(1.0, r) green:MIN(1.0, g) blue:MIN(1.0, b) alpha:alpha];
}

static NSColor *PPFxDarken(NSColor *color, CGFloat amount, CGFloat alpha) {
    NSColor *c = [color colorUsingColorSpace:[NSColorSpace sRGBColorSpace]] ?: color;
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [c getRed:&r green:&g blue:&b alpha:&a];
    r *= (1.0 - amount);
    g *= (1.0 - amount);
    b *= (1.0 - amount);
    return [NSColor colorWithSRGBRed:MAX(0.0, r) green:MAX(0.0, g) blue:MAX(0.0, b) alpha:alpha];
}

#pragma mark - World drawing

- (void)pp_drawBlitzTargets:(CGContextRef)ctx snapshot:(PPGameSnapshot)snap {
    for (int i = 0; i < snap.targetCount && i < PP_BLITZ_TARGET_COUNT; i++) {
        PPTarget t = snap.targets[i];
        if (!t.active) continue;
        double pulse = self.reduceMotion ? 0.86 : (0.72 + 0.28 * sin(_time * 4.2 + i * 2.1));
        NSColor *base = (t.slot % 2 == 0) ? [PPTheme cyan] : [PPTheme amber];
        CGRect zone = CGRectMake(PP_FIELD_RIGHT - 5.0, t.y - t.halfHeight, 25.0, t.halfHeight * 2.0);

        // Chevrons pointing at the wall.
        CGContextSaveGState(ctx);
        CGContextSetStrokeColorWithColor(ctx, [base colorWithAlphaComponent:0.55 + 0.35 * pulse].CGColor);
        CGContextSetLineWidth(ctx, 3.0);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        for (int k = 0; k < 2; k++) {
            CGFloat cx = PP_FIELD_RIGHT - 22.0 - k * 12.0;
            CGContextMoveToPoint(ctx, cx - 5.0, t.y + 9.0);
            CGContextAddLineToPoint(ctx, cx + 2.0, t.y);
            CGContextAddLineToPoint(ctx, cx - 5.0, t.y - 9.0);
            CGContextStrokePath(ctx);
        }
        CGContextRestoreGState(ctx);

        // Wall sensor band.
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 14.0 + 6.0 * pulse, [base colorWithAlphaComponent:0.70 * pulse].CGColor);
        PPDrawVerticalGradient(ctx, zone, 8.0, [base colorWithAlphaComponent:0.95],
                               PPFxDarken(base, 0.35, 0.85));
        CGContextRestoreGState(ctx);
        PPDrawRoundedRect(ctx, CGRectInset(zone, 1.0, 1.0), 7.0, nil, PPColorHex(0xFFFFFF, 0.45 + 0.3 * pulse), 1.5);
        PPDrawRoundedRect(ctx, CGRectMake(CGRectGetMinX(zone) + 4.0, t.y - t.halfHeight + 8.0, 4.0, t.halfHeight * 2.0 - 16.0),
                          2.0, PPColorHex(0xFFFFFF, 0.55 * pulse + 0.2), nil, 0);
    }
}

- (void)pp_drawBricks:(CGContextRef)ctx snapshot:(PPGameSnapshot)snap {
    for (int i = 0; i < snap.brickCount && i < PP_MAX_BRICKS; i++) {
        PPBrick b = snap.bricks[i];
        if (!b.alive) continue;
        CGRect r = CGRectMake(b.x, b.y, b.w, b.h);
        NSColor *face = PPFxRowColor(b.row, 1.0);
        BOOL armored = b.maxHp > 1;
        BOOL cracked = b.hp < b.maxHp;

        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 7.0, [face colorWithAlphaComponent:cracked ? 0.35 : 0.28].CGColor);
        PPDrawVerticalGradient(ctx, r, 6.0, PPFxLighten(face, 0.34, 1.0), PPFxDarken(face, cracked ? 0.42 : 0.22, 1.0));
        CGContextRestoreGState(ctx);

        PPDrawRoundedRect(ctx, CGRectInset(r, 1.0, 1.0), 5.0, nil, PPColorHex(0xFFFFFF, 0.30), 1.0);
        PPDrawRoundedRect(ctx, CGRectInset(r, 4.0, 4.0), 3.5, nil, PPColorHex(0xFFFFFF, cracked ? 0.08 : 0.16), 1.0);
        // Glossy top strip.
        PPDrawRoundedRect(ctx, CGRectMake(b.x + 7.0, CGRectGetMaxY(r) - 7.0, b.w - 14.0, 3.0),
                          1.5, PPColorHex(0xFFFFFF, 0.35), nil, 0);

        if (armored) {
            // Metal frame + rivets for 2-HP bricks.
            PPDrawRoundedRect(ctx, CGRectInset(r, 2.0, 2.0), 4.5, nil, PPColorHex(0x061024, 0.55), 2.0);
            CGContextSetFillColorWithColor(ctx, PPColorHex(0xFFFFFF, 0.75).CGColor);
            CGFloat rivet = 2.4;
            CGContextFillEllipseInRect(ctx, CGRectMake(b.x + 7.0, b.y + 7.0, rivet * 2, rivet * 2));
            CGContextFillEllipseInRect(ctx, CGRectMake(CGRectGetMaxX(r) - 7.0 - rivet * 2, b.y + 7.0, rivet * 2, rivet * 2));
            CGContextFillEllipseInRect(ctx, CGRectMake(b.x + 7.0, CGRectGetMaxY(r) - 7.0 - rivet * 2, rivet * 2, rivet * 2));
            CGContextFillEllipseInRect(ctx, CGRectMake(CGRectGetMaxX(r) - 7.0 - rivet * 2, CGRectGetMaxY(r) - 7.0 - rivet * 2, rivet * 2, rivet * 2));
        }
        if (cracked) {
            CGFloat cx = CGRectGetMidX(r), cy = CGRectGetMidY(r);
            CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x040A1C, 0.9).CGColor);
            CGContextSetLineWidth(ctx, 2.2);
            CGContextSetLineCap(ctx, kCGLineCapRound);
            CGContextMoveToPoint(ctx, cx - b.w * 0.30, cy + b.h * 0.30);
            CGContextAddLineToPoint(ctx, cx - b.w * 0.10, cy + b.h * 0.06);
            CGContextAddLineToPoint(ctx, cx - b.w * 0.18, cy - b.h * 0.08);
            CGContextAddLineToPoint(ctx, cx - b.w * 0.02, cy - b.h * 0.32);
            CGContextStrokePath(ctx);
            CGContextMoveToPoint(ctx, cx + b.w * 0.06, cy + b.h * 0.32);
            CGContextAddLineToPoint(ctx, cx + b.w * 0.15, cy + b.h * 0.08);
            CGContextAddLineToPoint(ctx, cx + b.w * 0.31, cy + b.h * 0.03);
            CGContextStrokePath(ctx);
            CGContextSetLineCap(ctx, kCGLineCapButt);
        }
    }
}

- (void)pp_drawPickups:(CGContextRef)ctx snapshot:(PPGameSnapshot)snap {
    CGFloat fieldH = PP_FIELD_TOP - PP_FIELD_BOTTOM;
    for (int i = 0; i < snap.pickupCount && i < PP_MAX_PICKUPS; i++) {
        PPPickup p = snap.pickups[i];
        if (!p.active) continue;
        BOOL wide = (p.type == PPPickupWide);
        NSColor *c = wide ? [PPTheme lime] : [PPTheme amber];
        double pulse = self.reduceMotion ? 1.0 : (0.85 + 0.15 * sin(_time * 7.0 + i));
        // Soft vertical beam so falling capsules read clearly.
        PPDrawVerticalGradient(ctx, CGRectMake(p.x - 15.0, p.y, 30.0, MIN(150.0, PP_FIELD_TOP - p.y)), 0.0,
                               [c colorWithAlphaComponent:0.0], [c colorWithAlphaComponent:0.10 * pulse]);
        (void)fieldH;
        CGRect r = CGRectMake(p.x - PP_PICKUP_W * 0.5, p.y - PP_PICKUP_H * 0.5, PP_PICKUP_W, PP_PICKUP_H);
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 14.0, [c colorWithAlphaComponent:0.75 * pulse].CGColor);
        PPDrawVerticalGradient(ctx, r, PP_PICKUP_H * 0.5, PPFxLighten(c, 0.30, 0.98), PPFxDarken(c, 0.20, 0.98));
        CGContextRestoreGState(ctx);
        PPDrawRoundedRect(ctx, CGRectInset(r, 1.2, 1.2), PP_PICKUP_H * 0.5 - 1.0, nil, PPColorHex(0xFFFFFF, 0.65), 1.4);
        NSString *letter = wide ? @"W" : @"M";
        PPDrawCTLine(ctx, letter, [PPTheme displayFontOfSize:14.0 weight:NSFontWeightHeavy], [PPTheme ink],
                     CGPointMake(p.x, p.y), YES, YES, 0.0, 1.0);
    }
}

- (void)pp_drawTrails:(CGContextRef)ctx snapshot:(PPGameSnapshot)snap {
    CGContextSaveGState(ctx);
    CGContextSetBlendMode(ctx, kCGBlendModePlusLighter);
    for (int i = 0; i < snap.ballCount && i < PP_MAX_BALLS; i++) {
        if (!snap.balls[i].active) continue;
        PPTrail *tr = &_trails[i];
        int n = tr->count;
        for (int k = n - 1; k >= 0; k--) {
            int idx = (tr->head - 1 - k + PP_FX_TRAIL_LEN * 4) % PP_FX_TRAIL_LEN;
            double t = 1.0 - (double)k / (double)MAX(1, n);
            double radius = 1.8 + 8.2 * t;
            double alpha = 0.34 * t * t + 0.03;
            // Magenta (old) -> cyan (new).
            double cr = PPFxLerp(1.0, 0.21, t);
            double cg = PPFxLerp(0.30, 0.95, t);
            double cb = PPFxLerp(0.66, 1.0, t);
            CGContextSetRGBFillColor(ctx, (CGFloat)cr, (CGFloat)cg, (CGFloat)cb, (CGFloat)alpha);
            CGContextFillEllipseInRect(ctx, CGRectMake(tr->x[idx] - radius, tr->y[idx] - radius, radius * 2.0, radius * 2.0));
        }
    }
    CGContextRestoreGState(ctx);
}

- (void)pp_drawBalls:(CGContextRef)ctx snapshot:(PPGameSnapshot)snap alpha:(double)alpha {
    for (int i = 0; i < snap.ballCount && i < PP_MAX_BALLS; i++) {
        PPBall b = snap.balls[i];
        if (!b.active) continue;
        double x = PPFxLerp(b.prevX, b.x, alpha);
        double y = PPFxLerp(b.prevY, b.y, alpha);
        double r = b.radius > 1.0 ? b.radius : PP_BALL_RADIUS;
        CGRect rect = CGRectMake(x - r, y - r, r * 2.0, r * 2.0);

        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 18.0, PPColorHex(0x35F2FF, 0.9).CGColor);
        CGContextSetFillColorWithColor(ctx, [NSColor whiteColor].CGColor);
        CGContextFillEllipseInRect(ctx, rect);
        CGContextRestoreGState(ctx);

        // Coloured rim and inner glint.
        CGContextSetStrokeColorWithColor(ctx, PPColorHex(0x9FFAFF, 0.95).CGColor);
        CGContextSetLineWidth(ctx, 2.4);
        CGContextStrokeEllipseInRect(ctx, CGRectInset(rect, 0.5, 0.5));
        CGContextSetFillColorWithColor(ctx, PPColorHex(0x35F2FF, 0.35).CGColor);
        CGContextFillEllipseInRect(ctx, CGRectInset(rect, r * 0.45, r * 0.45));
        // Speed streak while moving fast.
        double speed = hypot(b.vx, b.vy);
        if (snap.state == PPGameStatePlaying && speed > 40.0) {
            double len = MIN(26.0, speed * 0.018);
            double ux = b.vx / speed, uy = b.vy / speed;
            CGContextSetLineCap(ctx, kCGLineCapRound);
            CGContextSetLineWidth(ctx, 3.0);
            CGContextSetStrokeColorWithColor(ctx, PPColorHex(0xFFFFFF, 0.55).CGColor);
            CGContextMoveToPoint(ctx, x, y);
            CGContextAddLineToPoint(ctx, x - ux * len, y - uy * len);
            CGContextStrokePath(ctx);
            CGContextSetLineCap(ctx, kCGLineCapButt);
        }
    }
}

- (void)pp_drawPaddles:(CGContextRef)ctx snapshot:(PPGameSnapshot)snap alpha:(double)alpha {
    for (int i = 0; i < snap.paddleCount && i < 2; i++) {
        PPPaddle p = snap.paddles[i];
        if (p.w <= 0.0 || p.h <= 0.0) continue;
        double x = PPFxLerp(p.prevX, p.x, alpha);
        double y = PPFxLerp(p.prevY, p.y, alpha);
        CGRect r = CGRectMake(x - p.w * 0.5, y - p.h * 0.5, p.w, p.h);
        CGFloat radius = MIN(10.0, MIN(p.w, p.h) * 0.5);

        NSColor *base = (snap.mode == PPGameModeBreakout)
            ? [PPTheme magenta]
            : (i == 0 ? [PPTheme cyan] : [PPTheme magenta]);
        NSColor *top = PPFxLighten(base, 0.42, 1.0);
        NSColor *bottom = PPFxDarken(base, 0.22, 1.0);
        BOOL wide = (snap.mode == PPGameModeBreakout && i == 0 && snap.wideActive);

        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 16.0, [base colorWithAlphaComponent:0.78].CGColor);
        PPDrawVerticalGradient(ctx, r, radius, top, bottom);
        CGContextRestoreGState(ctx);

        PPDrawRoundedRect(ctx, CGRectInset(r, 2.2, 2.2), MAX(1.0, radius - 2.0), nil, PPColorHex(0xFFFFFF, 0.30), 1.2);

        // Inner lane bar gives paddles a sense of orientation.
        if (p.horizontal) {
            PPDrawRoundedRect(ctx, CGRectMake(CGRectGetMinX(r) + 16.0, CGRectGetMidY(r) - 2.0, p.w - 32.0, 4.0),
                              2.0, PPColorHex(0xFFFFFF, 0.30), nil, 0);
        } else {
            PPDrawRoundedRect(ctx, CGRectMake(CGRectGetMidX(r) - 2.0, CGRectGetMinY(r) + 18.0, 4.0, p.h - 36.0),
                              2.0, PPColorHex(0xFFFFFF, 0.30), nil, 0);
        }

        double flash = _paddleFlash[i];
        if (flash > 0.01) {
            PPDrawRoundedRect(ctx, r, radius, PPColorHex(0xFFFFFF, 0.72 * flash), nil, 0);
        }
        if (wide) {
            double pulse = self.reduceMotion ? 0.85 : (0.65 + 0.35 * sin(_time * 8.0));
            PPDrawRoundedRect(ctx, CGRectInset(r, -3.0, -3.0), radius + 3.0, nil,
                              PPColorHex(0xB8FF4A, 0.55 + 0.35 * pulse), 2.0);
        }
    }
}

- (void)pp_drawParticles:(CGContextRef)ctx {
    CGContextSaveGState(ctx);
    CGContextSetBlendMode(ctx, kCGBlendModePlusLighter);
    for (int i = 0; i < PP_FX_PARTICLES; i++) {
        PPParticle *p = &_particles[i];
        if (!p->active) continue;
        double f = PPFxClamp(p->life / (p->maxLife > 1e-6 ? p->maxLife : 1.0), 0.0, 1.0);
        double alpha = f * f * 0.95;
        double rad = p->size * (0.35 + 0.65 * f) * 0.5 + 0.6;
        CGContextSetRGBFillColor(ctx, p->r, p->g, p->b, (CGFloat)alpha);
        CGContextFillEllipseInRect(ctx, CGRectMake(p->x - rad, p->y - rad, rad * 2.0, rad * 2.0));
    }
    CGContextRestoreGState(ctx);
}

#pragma mark - Frame rendering

- (void)renderInContext:(CGContextRef)ctx
               viewSize:(CGSize)viewSize
               snapshot:(PPGameSnapshot)snapshot
                  alpha:(double)alpha {
    if (!ctx || viewSize.width < 4 || viewSize.height < 4) return;
    _lastSnapshot = snapshot;
    _hasLastSnapshot = YES;

    CGFloat scale = self.displayScale > 0.5 ? self.displayScale : 2.0;
    [self ensureBackdropForSize:viewSize scale:scale];

    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, [PPTheme ink].CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, viewSize.width, viewSize.height));
    if (_backdrop) {
        CGContextDrawImage(ctx, CGRectMake(0, 0, viewSize.width, viewSize.height), _backdrop);
    }

    PPViewport vp = PPViewportMake(viewSize.width, viewSize.height, PP_WORLD_W, PP_WORLD_H);
    CGRect worldViewRect = PPViewportWorldRectInView(vp);

    CGPoint shake = CGPointZero;
    if (_shakeAmp > 0.0 && !self.reduceMotion) {
        shake.x = sin(_time * 113.0 + 1.3) * _shakeAmp;
        shake.y = cos(_time * 97.0 + 0.4) * _shakeAmp;
    }

    double a = (snapshot.state == PPGameStatePaused || snapshot.state == PPGameStateGameOver)
        ? 1.0 : PPFxClamp(alpha, 0.0, 1.0);

    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, vp.offsetX + shake.x, vp.offsetY + shake.y);
    CGContextScaleCTM(ctx, vp.scale, vp.scale);
    CGContextClipToRect(ctx, CGRectMake(0, 0, PP_WORLD_W, PP_WORLD_H));

    if (snapshot.mode == PPGameModeBreakout) {
        PPDrawVerticalGradient(ctx, CGRectMake(PP_FIELD_LEFT + 6.0, PP_FIELD_BOTTOM + 6.0,
                                               PP_FIELD_RIGHT - PP_FIELD_LEFT - 12.0, 24.0), 0.0,
                               PPColorHex(0xFF5C7A, 0.0), PPColorHex(0xFF5C7A, 0.20));
    }
    if (snapshot.mode == PPGameModeBlitz) {
        [self pp_drawBlitzTargets:ctx snapshot:snapshot];
    }
    if (snapshot.mode == PPGameModeBreakout) {
        [self pp_drawBricks:ctx snapshot:snapshot];
        [self pp_drawPickups:ctx snapshot:snapshot];
    }
    [self pp_drawTrails:ctx snapshot:snapshot];
    [self pp_drawBalls:ctx snapshot:snapshot alpha:a];
    [self pp_drawPaddles:ctx snapshot:snapshot alpha:a];
    [self pp_drawParticles:ctx];

    if (snapshot.mode == PPGameModeBlitz && snapshot.state == PPGameStatePlaying && snapshot.timer <= 10.0) {
        double tint = 0.055 + (self.reduceMotion ? 0.0 : 0.03 * sin(_time * 8.0));
        CGContextSetRGBFillColor(ctx, 1.0, 0.25, 0.35, (CGFloat)MAX(0.02, tint));
        CGContextFillRect(ctx, CGRectMake(0, 0, PP_WORLD_W, PP_WORLD_H));
    }
    CGContextRestoreGState(ctx);

    if (_flashAlpha > 0.004 && !self.reduceMotion) {
        CGContextSaveGState(ctx);
        CGRect flashRect = CGRectInset(worldViewRect, -2.0, -2.0);
        CGContextAddRect(ctx, flashRect);
        CGContextClip(ctx);
        CGContextSetBlendMode(ctx, kCGBlendModePlusLighter);
        CGContextSetRGBFillColor(ctx, _flashR, _flashG, _flashB, (CGFloat)_flashAlpha);
        CGContextFillRect(ctx, flashRect);
        CGContextRestoreGState(ctx);
    }

    [self pp_drawViewOverlaysInContext:ctx viewSize:viewSize snapshot:snapshot viewport:vp];
    CGContextRestoreGState(ctx);
}

- (void)pp_drawViewOverlaysInContext:(CGContextRef)ctx
                            viewSize:(CGSize)viewSize
                            snapshot:(PPGameSnapshot)snap
                            viewport:(PPViewport)vp {
    CGFloat s = (CGFloat)MAX(0.5, vp.scale);
    CGFloat cx = viewSize.width * 0.5;

    if (snap.state == PPGameStateReady) {
        if (snap.mode == PPGameModeBreakout) {
            CGPoint c = PPViewportWorldToView(vp, PP_WORLD_W * 0.5, 212.0);
            double pulse = self.reduceMotion ? 1.0 : (0.76 + 0.24 * sin(_time * 5.0));
            NSString *prompt = @"SPACE / CLICK TO LAUNCH";
            CGContextSaveGState(ctx);
            CGContextSetShadowWithColor(ctx, CGSizeZero, 14.0, PPColorHex(0xFFC857, 0.55).CGColor);
            PPDrawCTLine(ctx, prompt, [PPTheme displayFontOfSize:25.0 * s weight:NSFontWeightHeavy],
                         PPColorHex(0xFFC857, pulse), c, YES, YES, 1.8 * s, 1.0);
            CGContextRestoreGState(ctx);
            double frac = 1.0 - PPFxClamp(snap.readyTimer / PP_BREAKOUT_AUTOLAUNCH_DELAY, 0.0, 1.0);
            CGFloat bw = 280.0 * s, bh = 5.0 * s;
            CGRect bar = CGRectMake(c.x - bw * 0.5, c.y - 34.0 * s, bw, bh);
            PPDrawRoundedRect(ctx, bar, bh * 0.5, PPColorHex(0xFFFFFF, 0.14), nil, 0);
            if (frac > 0.01) {
                PPDrawRoundedRect(ctx, CGRectMake(bar.origin.x, bar.origin.y, MAX(bh, bw * frac), bh),
                                  bh * 0.5, PPColorHex(0xFFC857, 0.92), nil, 0);
            }
            PPDrawCTLine(ctx, @"Auto-launch in 2 seconds", [PPTheme textFontOfSize:12.5 * s weight:NSFontWeightMedium],
                         [PPTheme textMuted], CGPointMake(c.x, c.y - 52.0 * s), YES, YES, 0.4 * s, 1.0);
        } else {
            int n = (int)ceil((snap.readyTimer - 1e-9) / (PP_READY_DURATION / 3.0));
            if (n < 1) n = 1;
            if (n > 3) n = 3;
            double seg = PP_READY_DURATION / 3.0;
            double frac = PPFxClamp((snap.readyTimer - (n - 1) * seg) / seg, 0.0, 1.0);
            double numberScale = self.reduceMotion ? 1.0 : (0.88 + 0.28 * frac);
            double numberAlpha = 0.30 + 0.70 * frac;
            NSColor *numColor = (snap.mode == PPGameModeBlitz) ? [PPTheme amber] : [PPTheme cyan];

            CGPoint center = PPViewportWorldToView(vp, PP_WORLD_W * 0.5, 384.0);
            CGPoint ringCenter = PPViewportWorldToView(vp, PP_WORLD_W * 0.5, 360.0);
            CGFloat ringR = 82.0 * s * (0.82 + 0.18 * (1.0 - frac));
            CGContextSaveGState(ctx);
            CGContextSetStrokeColorWithColor(ctx, [numColor colorWithAlphaComponent:0.22 + 0.30 * (1.0 - frac)].CGColor);
            CGContextSetLineWidth(ctx, 3.0 * s);
            CGContextStrokeEllipseInRect(ctx, CGRectMake(ringCenter.x - ringR, ringCenter.y - ringR, ringR * 2.0, ringR * 2.0));
            CGContextRestoreGState(ctx);

            PPDrawCTLine(ctx, @"GET READY", [PPTheme textFontOfSize:15.0 * s weight:NSFontWeightBold],
                         PPColorHex(0x9BA8C9, 0.95), CGPointMake(cx, center.y + 122.0 * s), YES, YES, 3.4 * s, 1.0);
            CGContextSaveGState(ctx);
            CGContextSetShadowWithColor(ctx, CGSizeZero, 22.0, [numColor colorWithAlphaComponent:0.65].CGColor);
            PPDrawCTLine(ctx, [NSString stringWithFormat:@"%d", n],
                         [PPTheme displayFontOfSize:132.0 * s weight:NSFontWeightHeavy],
                         [numColor colorWithAlphaComponent:(CGFloat)numberAlpha], center, YES, YES, 0.0, (CGFloat)numberScale);
            CGContextRestoreGState(ctx);
            PPDrawCTLine(ctx, @"SPACE / CLICK TO SERVE", [PPTheme textFontOfSize:13.0 * s weight:NSFontWeightSemibold],
                         PPColorHex(0xF4F7FF, 0.70 + 0.25 * frac), CGPointMake(cx, center.y - 114.0 * s),
                         YES, YES, 1.8 * s, 1.0);
        }
    }

    // Stacked event announcements below the top rail.
    CGFloat annY = PPViewportWorldToView(vp, PP_WORLD_W * 0.5, 592.0).y;
    for (NSUInteger i = 0; i < _announcements.count; i++) {
        PPAnnouncement *a = _announcements[i];
        double t = a.duration > 1e-6 ? (a.age / a.duration) : 1.0;
        double alpha = 1.0;
        if (t < 0.12) alpha = t / 0.12;
        else if (t > 0.74) alpha = MAX(0.0, (1.0 - t) / 0.26);
        double pop = 1.0;
        if (!self.reduceMotion) {
            if (t < 0.16) pop = 0.82 + 0.30 * (t / 0.16);
            else pop = 1.0 + 0.12 * MAX(0.0, 1.0 - (t - 0.16) / 0.14);
        }
        CGFloat y = annY - (CGFloat)i * a.fontSize * 1.12 * s;
        CGContextSaveGState(ctx);
        CGContextSetShadowWithColor(ctx, CGSizeZero, 10.0, PPColorHex(0x000000, 0.55).CGColor);
        PPDrawCTLine(ctx, a.text, [PPTheme displayFontOfSize:a.fontSize * s weight:NSFontWeightHeavy],
                     [a.color colorWithAlphaComponent:(CGFloat)alpha], CGPointMake(cx, y),
                     YES, YES, 1.4 * s, (CGFloat)pop);
        CGContextRestoreGState(ctx);
    }

    if (self.debugOverlayText.length > 0) {
        NSArray<NSString *> *lines = [self.debugOverlayText componentsSeparatedByString:@"\n"];
        CGFloat y = viewSize.height - 14.0;
        for (NSString *line in lines) {
            PPDrawCTLine(ctx, line, [PPTheme monoFontOfSize:11.0 weight:NSFontWeightMedium],
                         PPColorHex(0xB8FF4A, 0.92), CGPointMake(14.0, y), NO, NO, 0.0, 1.0);
            y -= 15.0;
        }
    }
}

@end
