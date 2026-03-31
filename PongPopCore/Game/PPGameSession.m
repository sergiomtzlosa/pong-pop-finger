#import "PPGameSession.h"
#import <math.h>
#import <string.h>
#import <stdlib.h>

typedef NS_ENUM(int, PPPendingTransition) {
    PPPendingNone = 0,
    PPPendingNextPoint = 1,
    PPPendingNextLife = 2,
    PPPendingNextLevel = 3,
    PPPendingBlitzServe = 4,
};

typedef NS_ENUM(int, PPCollisionKind) {
    PPCollisionNone = 0,
    PPCollisionWall = 1,
    PPCollisionPaddle = 2,
    PPCollisionBrick = 3,
    PPCollisionBlitzRightWall = 4,
};

typedef struct {
    PPCollisionKind kind;
    double t;
    int index;
    double nx, ny;
} PPCollision;

#pragma mark - Deterministic RNG and geometry helpers

static inline uint64_t pprng_next(uint64_t *state) {
    uint64_t z = (*state += 0x9E3779B97F4A7C15ULL);
    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
    return z ^ (z >> 31);
}

static inline double pprng_unit(uint64_t *state) {
    return (double)(pprng_next(state) >> 11) * (1.0 / 9007199254740992.0);
}

static inline double pprng_range(uint64_t *state, double lo, double hi) {
    return lo + (hi - lo) * pprng_unit(state);
}

static inline double ppLen(double x, double y) {
    return sqrt(x * x + y * y);
}

/// Ray vs AABB expanded by radius along both axes. Returns earliest time and
/// the axis-aligned normal on the entered face. Returns NO when starting inside.
static BOOL ppRayExpandedAABB(double px, double py, double vx, double vy,
                              double rx, double ry, double rw, double rh,
                              double radius, double maxT,
                              double *outT, double *outNx, double *outNy) {
    double minx = rx - radius, maxx = rx + rw + radius;
    double miny = ry - radius, maxy = ry + rh + radius;
    double tmin = 0.0, tmax = maxT;
    int hitAxis = -1;

    if (fabs(vx) < 1e-12) {
        if (px < minx || px > maxx) return NO;
    } else {
        double t1 = (minx - px) / vx;
        double t2 = (maxx - px) / vx;
        double tn = fmin(t1, t2), tf = fmax(t1, t2);
        if (tn > tmin) { tmin = tn; hitAxis = 0; }
        if (tf < tmax) tmax = tf;
        if (tmin > tmax + 1e-12) return NO;
    }
    if (fabs(vy) < 1e-12) {
        if (py < miny || py > maxy) return NO;
    } else {
        double t1 = (miny - py) / vy;
        double t2 = (maxy - py) / vy;
        double tn = fmin(t1, t2), tf = fmax(t1, t2);
        if (tn > tmin) { tmin = tn; hitAxis = 1; }
        if (tf < tmax) tmax = tf;
        if (tmin > tmax + 1e-12) return NO;
    }
    if (hitAxis < 0) return NO; // started inside expanded box
    if (tmin < 0.0) tmin = 0.0;
    if (tmin > maxT + 1e-12) return NO;
    if (hitAxis == 0) {
        *outNx = vx > 0.0 ? -1.0 : 1.0;
        *outNy = 0.0;
    } else {
        *outNx = 0.0;
        *outNy = vy > 0.0 ? -1.0 : 1.0;
    }
    *outT = tmin;
    return YES;
}

static BOOL ppCircleOverlapsRect(double cx, double cy, double radius,
                                 double rx, double ry, double rw, double rh) {
    double closestX = PPClamp(cx, rx, rx + rw);
    double closestY = PPClamp(cy, ry, ry + rh);
    double dx = cx - closestX, dy = cy - closestY;
    return (dx * dx + dy * dy) < (radius * radius);
}

@interface PPGameSession ()
- (void)resetMatch;
- (void)buildBricksForLevel:(int)level;
- (void)resetBreakoutForServe;
- (void)setupTargets;
- (void)emitType:(PPGameEventType)type intValue:(int)intValue value:(double)value x:(double)x y:(double)y;

- (void)fixedStepWithInput:(PPInputState)input;
- (void)stepReadyWithInput:(PPInputState)input dt:(double)dt;
- (void)stepTransitionWithDelta:(double)dt;
- (void)stepPlayingWithInput:(PPInputState)input dt:(double)dt;
- (void)savePreviousPositions;

- (void)moveHumanPaddleWithInput:(PPInputState)input dt:(double)dt;
- (void)moveSecondPaddleWithInput:(PPInputState)input dt:(double)dt;
- (void)movePaddle:(PPPaddle *)p vertical:(BOOL)vertical min:(double)mn max:(double)mx
      pointerSpeed:(double)pointerSpeed keySpeed:(double)keySpeed
      targetDriven:(BOOL)targetDriven target01:(double)target01 axisDir:(double)axisDir dt:(double)dt;
- (double)aiReactionTime;
- (double)aiMaxSpeed;
- (double)aiErrorDistance;
- (double)aiPredictTarget;
- (void)updateAIWithDelta:(double)dt;

- (void)launchClassicBall;
- (void)launchBreakoutBall;
- (void)syncAttachedBall;

- (void)updatePickupsWithDelta:(double)dt;
- (void)updateBallsWithDelta:(double)dt;
- (void)simulateBallAtIndex:(int)index dt:(double)dt;
- (void)applyPongBounceToBall:(PPBall *)b paddleIndex:(int)index;
- (void)applyBreakoutBounceToBall:(PPBall *)b;
- (void)handleClassicConcedeSide:(int)side x:(double)x y:(double)y;
- (void)handleBlitzMissAtX:(double)x y:(double)y;
- (void)handleBreakoutBallsExhausted;
- (void)handleLevelClearedAtX:(double)x y:(double)y;

- (void)relocateTargetAtIndex:(int)index;
- (BOOL)targetSlot:(int)slot isFreeExceptIndex:(int)exceptIndex;
- (void)spawnPickupType:(int)type x:(double)x y:(double)y;
- (void)applyPickupType:(int)type;
- (void)spawnRotatedBallFromBall:(const PPBall *)source angle:(double)angle;
- (int)activeBallCount;
- (int)activePickupCount;
@end

@implementation PPGameSession {
    PPGameConfig _config;
    PPGameState _state;
    PPGameState _stateBeforePause;

    int _score[2];
    int _lives;
    int _level;
    int _combo;
    int _maxCombo;
    int _rally;
    int _bestRally;
    int _winScore;

    double _timer;
    double _readyTimer;
    double _transitionTimer;
    double _wideTimer;
    BOOL _attached;

    PPPaddle _paddles[2];
    int _paddleCount;
    PPBall _balls[PP_MAX_BALLS];
    int _ballCount;
    PPBrick _bricks[PP_MAX_BRICKS];
    int _brickCount;
    PPTarget _targets[PP_BLITZ_TARGET_COUNT];
    int _targetCount;
    PPPickup _pickups[PP_MAX_PICKUPS];
    int _pickupSlotCount;

    PPGameEvent _events[PP_MAX_EVENTS];
    NSUInteger _eventCount;

    uint64_t _rng;
    double _aiTimer;
    double _aiTarget;
    double _serveDirX;
    PPPendingTransition _pendingTransition;
    int _lastCountdown;
    int _lastWarningSecond;
    double _accumulator;
}

#pragma mark - Init and config

+ (PPGameConfig)configForMode:(PPGameMode)mode
                   difficulty:(PPDifficulty)difficulty
                     opponent:(PPOpponent)opponent
                         seed:(uint64_t)seed {
    PPGameConfig c;
    memset(&c, 0, sizeof(c));
    c.mode = mode;
    c.difficulty = difficulty;
    c.opponent = (mode == PPGameModeClassic) ? opponent : PPOpponentAI;
    c.seed = seed;
    c.winScore = PP_CLASSIC_WIN_SCORE;
    c.blitzDuration = PP_BLITZ_DURATION;
    return c;
}

- (instancetype)initWithConfig:(PPGameConfig)config {
    self = [super init];
    if (self) {
        _config = config;
        if (_config.winScore <= 0) _config.winScore = PP_CLASSIC_WIN_SCORE;
        if (_config.blitzDuration <= 0.0) _config.blitzDuration = PP_BLITZ_DURATION;
        if (_config.mode != PPGameModeClassic) _config.opponent = PPOpponentAI;
        _winScore = _config.winScore;
        [self resetMatch];
    }
    return self;
}

- (PPGameConfig)config { return _config; }
- (PPGameState)state { return _state; }

- (void)resetMatch {
    memset(_paddles, 0, sizeof(_paddles));
    memset(_balls, 0, sizeof(_balls));
    memset(_bricks, 0, sizeof(_bricks));
    memset(_targets, 0, sizeof(_targets));
    memset(_pickups, 0, sizeof(_pickups));
    _paddleCount = 0;
    _ballCount = 0;
    _brickCount = 0;
    _targetCount = 0;
    _pickupSlotCount = 0;
    _eventCount = 0;

    _score[0] = _score[1] = 0;
    _lives = 0;
    _level = 1;
    _combo = 1;
    _maxCombo = 1;
    _rally = 0;
    _bestRally = 0;
    _winScore = _config.winScore;
    _timer = (_config.mode == PPGameModeBlitz) ? _config.blitzDuration : 0.0;
    _wideTimer = 0.0;
    _attached = NO;
    _pendingTransition = PPPendingNone;
    _lastCountdown = -1;
    _lastWarningSecond = -1;
    _accumulator = 0.0;
    _aiTimer = 0.0;
    _aiTarget = PP_WORLD_H * 0.5;
    _stateBeforePause = PPGameStateReady;

    _rng = _config.seed ? _config.seed : 0x9E3779B97F4A7C15ULL;

    if (_config.mode == PPGameModeClassic) {
        _paddleCount = 2;
        _paddles[0] = (PPPaddle){ PP_PONG_PADDLE_X_LEFT, PP_WORLD_H * 0.5, PP_PONG_PADDLE_W, PP_PONG_PADDLE_H, 0, 0, PP_PONG_PADDLE_X_LEFT, PP_WORLD_H * 0.5, NO };
        _paddles[1] = (PPPaddle){ PP_PONG_PADDLE_X_RIGHT, PP_WORLD_H * 0.5, PP_PONG_PADDLE_W, PP_PONG_PADDLE_H, 0, 0, PP_PONG_PADDLE_X_RIGHT, PP_WORLD_H * 0.5, NO };
        _ballCount = 1;
        _balls[0] = (PPBall){ PP_WORLD_W * 0.5, PP_WORLD_H * 0.5, 0, 0, PP_BALL_RADIUS, PP_WORLD_W * 0.5, PP_WORLD_H * 0.5, NO };
        _serveDirX = pprng_unit(&_rng) < 0.5 ? -1.0 : 1.0;
        _state = PPGameStateReady;
        _readyTimer = PP_READY_DURATION;
        _transitionTimer = 0.0;
        _aiTimer = [self aiReactionTime];
    } else if (_config.mode == PPGameModeBreakout) {
        _paddleCount = 1;
        _lives = PP_BREAKOUT_LIVES;
        _level = 1;
        [self buildBricksForLevel:_level];
        [self resetBreakoutForServe];
    } else { // Blitz
        _paddleCount = 2;
        _paddles[0] = (PPPaddle){ PP_PONG_PADDLE_X_LEFT, PP_WORLD_H * 0.5, PP_PONG_PADDLE_W, PP_PONG_PADDLE_H, 0, 0, PP_PONG_PADDLE_X_LEFT, PP_WORLD_H * 0.5, NO };
        _paddles[1] = (PPPaddle){ PP_PONG_PADDLE_X_RIGHT, PP_WORLD_H * 0.5, PP_PONG_PADDLE_W, PP_PONG_PADDLE_H, 0, 0, PP_PONG_PADDLE_X_RIGHT, PP_WORLD_H * 0.5, NO };
        _ballCount = 1;
        _balls[0] = (PPBall){ PP_WORLD_W * 0.5, PP_WORLD_H * 0.5, 0, 0, PP_BALL_RADIUS, PP_WORLD_W * 0.5, PP_WORLD_H * 0.5, NO };
        [self setupTargets];
        _serveDirX = -1.0;
        _state = PPGameStateReady;
        _readyTimer = PP_READY_DURATION;
        _transitionTimer = 0.0;
        _aiTimer = [self aiReactionTime];
    }
}

- (void)buildBricksForLevel:(int)level {
    static const char *layouts[PP_BREAKOUT_LEVELS][PP_BREAKOUT_ROWS] = {
        {
            "1111111111",
            "1111111111",
            "1111111111",
            "0111111110",
            "0011111100",
            "0001111000",
        },
        {
            "1111111111",
            "1221111221",
            "1211111121",
            "1112222111",
            "0111221110",
            "0011111100",
        },
        {
            "1111111111",
            "2121212121",
            "1212121212",
            "2121212121",
            "1122112211",
            "0110110110",
        },
    };
    memset(_bricks, 0, sizeof(_bricks));
    _brickCount = 0;
    if (level < 1) level = 1;
    if (level > PP_BREAKOUT_LEVELS) level = PP_BREAKOUT_LEVELS;
    const char **rows = layouts[level - 1];
    for (int row = 0; row < PP_BREAKOUT_ROWS; row++) {
        const char *line = rows[row];
        for (int col = 0; col < PP_BREAKOUT_COLS; col++) {
            char ch = line[col];
            if (ch != '1' && ch != '2') continue;
            int hp = ch - '0';
            double x = PP_BREAKOUT_BRICK_LEFT + col * (PP_BREAKOUT_BRICK_W + PP_BREAKOUT_BRICK_GAP_X);
            double y = PP_BREAKOUT_BRICK_TOP - row * (PP_BREAKOUT_BRICK_H + PP_BREAKOUT_BRICK_GAP_Y) - PP_BREAKOUT_BRICK_H;
            PPBrick b;
            b.x = x; b.y = y;
            b.w = PP_BREAKOUT_BRICK_W; b.h = PP_BREAKOUT_BRICK_H;
            b.hp = hp; b.maxHp = hp; b.row = row; b.col = col; b.alive = YES;
            if (_brickCount < PP_MAX_BRICKS) _bricks[_brickCount++] = b;
        }
    }
}

- (void)setupTargets {
    static const int slots[PP_BLITZ_TARGET_COUNT] = { 0, 2, 4 };
    _targetCount = PP_BLITZ_TARGET_COUNT;
    for (int i = 0; i < PP_BLITZ_TARGET_COUNT; i++) {
        PPTarget t;
        t.slot = slots[i];
        t.y = PP_BLITZ_TARGET_MIN_CENTER + slots[i] * PP_BLITZ_TARGET_SPACING;
        t.halfHeight = PP_BLITZ_TARGET_HALF_HEIGHT;
        t.active = YES;
        _targets[i] = t;
    }
}

- (void)resetBreakoutForServe {
    memset(_pickups, 0, sizeof(_pickups));
    _pickupSlotCount = 0;
    _wideTimer = 0.0;
    _attached = YES;
    _combo = 1;
    _paddleCount = 1;
    double w = PP_BREAKOUT_PADDLE_W;
    double x = PPClamp(PP_WORLD_W * 0.5, PP_FIELD_LEFT + w * 0.5, PP_FIELD_RIGHT - w * 0.5);
    _paddles[0] = (PPPaddle){ x, PP_BREAKOUT_PADDLE_Y, w, PP_BREAKOUT_PADDLE_H, 0, 0, x, PP_BREAKOUT_PADDLE_Y, YES };
    _ballCount = 1;
    memset(_balls, 0, sizeof(_balls));
    _balls[0].radius = PP_BALL_RADIUS;
    _balls[0].active = YES;
    [self syncAttachedBall];
    _balls[0].prevX = _balls[0].x;
    _balls[0].prevY = _balls[0].y;
    _serveDirX = pprng_unit(&_rng) < 0.5 ? -1.0 : 1.0;
    _state = PPGameStateReady;
    _readyTimer = PP_BREAKOUT_AUTOLAUNCH_DELAY;
    _transitionTimer = 0.0;
    _pendingTransition = PPPendingNone;
    _lastCountdown = -1;
}

- (void)syncAttachedBall {
    if (_ballCount < 1) return;
    PPPaddle *p = &_paddles[0];
    _balls[0].x = p->x;
    _balls[0].y = p->y + p->h * 0.5 + _balls[0].radius;
    if (!_balls[0].active) {
        _balls[0].prevX = _balls[0].x;
        _balls[0].prevY = _balls[0].y;
    }
}

#pragma mark - Public controls

- (void)pause {
    if (_state == PPGameStatePaused || _state == PPGameStateGameOver) return;
    _stateBeforePause = _state;
    _state = PPGameStatePaused;
    _accumulator = 0.0;
}

- (void)resume {
    if (_state != PPGameStatePaused) return;
    _state = _stateBeforePause;
    _accumulator = 0.0;
}

- (void)restartWithSeed:(uint64_t)seed {
    _config.seed = seed;
    [self resetMatch];
}

- (void)launchNow {
    if (_state != PPGameStateReady) return;
    if (_config.mode == PPGameModeBreakout) {
        [self launchBreakoutBall];
    } else {
        [self launchClassicBall];
    }
}

- (void)advanceWithInput:(PPInputState)input frameDelta:(double)frameDelta {
    if (_state == PPGameStatePaused || _state == PPGameStateGameOver) {
        _accumulator = 0.0;
        return;
    }
    double dt = frameDelta;
    if (!isfinite(dt) || dt < 0.0) dt = 0.0;
    if (dt > 0.1) dt = 0.1;
    _accumulator += dt;
    int steps = 0;
    while (_accumulator + 1e-12 >= PP_FIXED_DT && steps < 8) {
        if (_state == PPGameStatePaused || _state == PPGameStateGameOver) {
            _accumulator = 0.0;
            break;
        }
        [self fixedStepWithInput:input];
        _accumulator -= PP_FIXED_DT;
        steps++;
    }
    if (steps >= 8 && _accumulator >= PP_FIXED_DT) _accumulator = 0.0;
    if (_state == PPGameStateGameOver) _accumulator = 0.0;
    if (_accumulator < 0.0) _accumulator = 0.0;
}

- (double)interpolationAlpha {
    if (_state == PPGameStatePaused || _state == PPGameStateGameOver) return 0.0;
    return PPClamp(_accumulator / PP_FIXED_DT, 0.0, 1.0);
}

- (NSUInteger)pendingEventCount { return _eventCount; }

- (NSUInteger)copyEvents:(PPGameEvent *)buffer maxCount:(NSUInteger)maxCount {
    if (!buffer || maxCount == 0 || _eventCount == 0) return 0;
    NSUInteger n = _eventCount < maxCount ? _eventCount : maxCount;
    memcpy(buffer, _events, n * sizeof(PPGameEvent));
    if (n < _eventCount) {
        memmove(_events, _events + n, (_eventCount - n) * sizeof(PPGameEvent));
        _eventCount -= n;
    } else {
        _eventCount = 0;
    }
    return n;
}

#pragma mark - Events

- (void)emitType:(PPGameEventType)type intValue:(int)intValue value:(double)value x:(double)x y:(double)y {
    if (_eventCount >= PP_MAX_EVENTS) return;
    PPGameEvent e;
    e.type = type;
    e.intValue = intValue;
    e.value = value;
    e.x = x;
    e.y = y;
    _events[_eventCount++] = e;
}

#pragma mark - Paddle input and AI

- (void)movePaddle:(PPPaddle *)p vertical:(BOOL)vertical min:(double)mn max:(double)mx
      pointerSpeed:(double)pointerSpeed keySpeed:(double)keySpeed
      targetDriven:(BOOL)targetDriven target01:(double)target01 axisDir:(double)axisDir dt:(double)dt {
    double *coord = vertical ? &p->y : &p->x;
    if (targetDriven) {
        double t = PPClamp(isfinite(target01) ? target01 : 0.5, 0.0, 1.0);
        double target = mn + t * (mx - mn);
        double step = pointerSpeed * dt;
        double diff = target - *coord;
        if (fabs(diff) <= step) *coord = target;
        else *coord += (diff > 0.0 ? step : -step);
    } else {
        double dir = PPClamp(isfinite(axisDir) ? axisDir : 0.0, -1.0, 1.0);
        *coord += dir * keySpeed * dt;
    }
    *coord = PPClamp(*coord, mn, mx);
}

- (void)moveHumanPaddleWithInput:(PPInputState)input dt:(double)dt {
    PPPaddle *p = &_paddles[0];
    if (_config.mode == PPGameModeBreakout) {
        double halfW = p->w * 0.5;
        [self movePaddle:p vertical:NO min:PP_FIELD_LEFT + halfW max:PP_FIELD_RIGHT - halfW
            pointerSpeed:PP_BREAKOUT_POINTER_SPEED keySpeed:PP_BREAKOUT_KEYBOARD_SPEED
            targetDriven:input.targetDriven target01:input.target01 axisDir:input.axisDirection dt:dt];
    } else {
        [self movePaddle:p vertical:YES min:PP_PONG_PADDLE_MIN_Y max:PP_PONG_PADDLE_MAX_Y
            pointerSpeed:PP_PADDLE_POINTER_SPEED keySpeed:PP_PADDLE_KEYBOARD_SPEED
            targetDriven:input.targetDriven target01:input.target01 axisDir:input.axisDirection dt:dt];
    }
    p->vx = (p->x - p->prevX) / dt;
    p->vy = (p->y - p->prevY) / dt;
}

- (void)moveSecondPaddleWithInput:(PPInputState)input dt:(double)dt {
    PPPaddle *p = &_paddles[1];
    [self movePaddle:p vertical:YES min:PP_PONG_PADDLE_MIN_Y max:PP_PONG_PADDLE_MAX_Y
        pointerSpeed:PP_PADDLE_POINTER_SPEED keySpeed:PP_PADDLE_KEYBOARD_SPEED
        targetDriven:input.target2Driven target01:input.target2_01 axisDir:input.axisDirection2 dt:dt];
    p->vx = (p->x - p->prevX) / dt;
    p->vy = (p->y - p->prevY) / dt;
}

- (double)aiReactionTime {
    switch (_config.difficulty) {
        case PPDifficultyEasy: return 0.30;
        case PPDifficultyHard: return 0.12;
        default: return 0.20;
    }
}

- (double)aiMaxSpeed {
    double base;
    switch (_config.difficulty) {
        case PPDifficultyEasy: base = 540.0; break;
        case PPDifficultyHard: base = 980.0; break;
        default: base = 760.0; break;
    }
    if (_config.mode == PPGameModeBlitz) base *= 0.92;
    return base;
}

- (double)aiErrorDistance {
    double err;
    switch (_config.difficulty) {
        case PPDifficultyEasy: err = 72.0; break;
        case PPDifficultyHard: err = 18.0; break;
        default: err = 40.0; break;
    }
    if (_config.mode == PPGameModeBlitz) err += 12.0;
    return err;
}

- (double)aiPredictTarget {
    double center = (PP_PONG_PADDLE_MIN_Y + PP_PONG_PADDLE_MAX_Y) * 0.5;
    if (_ballCount < 1) return center;
    const PPBall *b = &_balls[0];
    if (!b->active || b->vx <= 0.0 || b->x < 300.0) return center;
    const PPPaddle *p = &_paddles[1];
    double faceX = p->x - p->w * 0.5 - b->radius;
    double t = (faceX - b->x) / b->vx;
    if (t <= 0.0) return center;
    double lo = PP_FIELD_BOTTOM + b->radius;
    double hi = PP_FIELD_TOP - b->radius;
    double H = hi - lo;
    double y = b->y + b->vy * t;
    double rel = fmod(y - lo, 2.0 * H);
    if (rel < 0.0) rel += 2.0 * H;
    if (rel > H) rel = 2.0 * H - rel;
    y = lo + rel;
    double err = [self aiErrorDistance];
    y += pprng_range(&_rng, -err, err);
    return PPClamp(y, PP_PONG_PADDLE_MIN_Y, PP_PONG_PADDLE_MAX_Y);
}

- (void)updateAIWithDelta:(double)dt {
    PPPaddle *p = &_paddles[1];
    _aiTimer -= dt;
    if (_aiTimer <= 0.0) {
        _aiTarget = [self aiPredictTarget];
        _aiTimer = [self aiReactionTime] + pprng_range(&_rng, 0.0, 0.03);
    }
    double maxStep = [self aiMaxSpeed] * dt;
    double diff = _aiTarget - p->y;
    if (fabs(diff) <= maxStep) p->y = _aiTarget;
    else p->y += (diff > 0.0 ? maxStep : -maxStep);
    p->y = PPClamp(p->y, PP_PONG_PADDLE_MIN_Y, PP_PONG_PADDLE_MAX_Y);
    p->vx = 0.0;
    p->vy = (p->y - p->prevY) / dt;
}

#pragma mark - Snapshot

- (PPGameSnapshot)snapshot {
    PPGameSnapshot s;
    memset(&s, 0, sizeof(s));
    s.mode = _config.mode;
    s.opponent = _config.opponent;
    s.difficulty = _config.difficulty;
    s.state = _state;
    s.score[0] = _score[0];
    s.score[1] = _score[1];
    s.lives = _lives;
    s.level = _level;
    s.combo = _combo;
    s.maxCombo = _maxCombo;
    s.rally = _rally;
    s.bestRally = _bestRally;
    s.winScore = _winScore;
    s.timer = _timer;
    s.readyTimer = _readyTimer;
    s.transitionTimer = _transitionTimer;
    s.attached = _attached;
    s.wideActive = _wideTimer > 0.0;
    s.wideTimer = _wideTimer;
    s.activeBallCount = [self activeBallCount];
    s.ballSpeed = 0.0;
    for (int i = 0; i < _ballCount; i++) {
        if (_balls[i].active) {
            s.ballSpeed = ppLen(_balls[i].vx, _balls[i].vy);
            break;
        }
    }
    s.aiTargetY = _aiTarget;
    s.paddleCount = _paddleCount;
    memcpy(s.paddles, _paddles, sizeof(_paddles));
    s.ballCount = _ballCount;
    memcpy(s.balls, _balls, sizeof(_balls));
    s.brickCount = _brickCount;
    memcpy(s.bricks, _bricks, sizeof(_bricks));
    s.targetCount = _targetCount;
    memcpy(s.targets, _targets, sizeof(_targets));
    s.pickupCount = _pickupSlotCount;
    memcpy(s.pickups, _pickups, sizeof(_pickups));
    return s;
}

#pragma mark - Fixed-step loop

- (void)savePreviousPositions {
    double dt = PP_FIXED_DT;
    (void)dt;
    for (int i = 0; i < _paddleCount; i++) {
        _paddles[i].prevX = _paddles[i].x;
        _paddles[i].prevY = _paddles[i].y;
    }
    for (int i = 0; i < _ballCount; i++) {
        if (_balls[i].active) {
            _balls[i].prevX = _balls[i].x;
            _balls[i].prevY = _balls[i].y;
        }
    }
    for (int i = 0; i < _pickupSlotCount; i++) {
        if (_pickups[i].active) {
            _pickups[i].prevX = _pickups[i].x;
            _pickups[i].prevY = _pickups[i].y;
        }
    }
}

- (void)fixedStepWithInput:(PPInputState)input {
    if (_state == PPGameStatePaused || _state == PPGameStateGameOver) return;
    [self savePreviousPositions];
    switch (_state) {
        case PPGameStateReady:
            [self stepReadyWithInput:input dt:PP_FIXED_DT];
            break;
        case PPGameStateTransition:
            [self stepTransitionWithDelta:PP_FIXED_DT];
            break;
        case PPGameStatePlaying:
            [self stepPlayingWithInput:input dt:PP_FIXED_DT];
            break;
        default:
            break;
    }
}

- (void)stepReadyWithInput:(PPInputState)input dt:(double)dt {
    if (_config.mode == PPGameModeBreakout) {
        [self moveHumanPaddleWithInput:input dt:dt];
        [self syncAttachedBall];
        _readyTimer -= dt;
        if (_readyTimer <= 0.0) [self launchBreakoutBall];
        return;
    }

    [self moveHumanPaddleWithInput:input dt:dt];
    if (_config.mode == PPGameModeClassic && _config.opponent == PPOpponentLocal2P) {
        [self moveSecondPaddleWithInput:input dt:dt];
    }

    int n = (int)ceil((_readyTimer - 1e-9) / (PP_READY_DURATION / 3.0));
    if (n < 1) n = 1;
    if (n > 3) n = 3;
    if (n != _lastCountdown) {
        _lastCountdown = n;
        [self emitType:PPGameEventCountdownTick intValue:n value:0.0 x:PP_WORLD_W * 0.5 y:PP_WORLD_H * 0.5];
    }
    _readyTimer -= dt;
    if (_readyTimer <= 0.0) [self launchClassicBall];
}

- (void)stepTransitionWithDelta:(double)dt {
    _transitionTimer -= dt;
    if (_transitionTimer > 0.0) return;

    PPPendingTransition pending = _pendingTransition;
    _pendingTransition = PPPendingNone;
    _transitionTimer = 0.0;

    switch (pending) {
        case PPPendingNextPoint: {
            _ballCount = 1;
            memset(_balls, 0, sizeof(_balls));
            _balls[0] = (PPBall){ PP_WORLD_W * 0.5, PP_WORLD_H * 0.5, 0, 0, PP_BALL_RADIUS, PP_WORLD_W * 0.5, PP_WORLD_H * 0.5, NO };
            _state = PPGameStateReady;
            _readyTimer = PP_READY_DURATION;
            _lastCountdown = -1;
            _aiTimer = [self aiReactionTime];
            _aiTarget = PP_WORLD_H * 0.5;
            break;
        }
        case PPPendingNextLife: {
            [self resetBreakoutForServe];
            break;
        }
        case PPPendingNextLevel: {
            _level += 1;
            [self buildBricksForLevel:_level];
            [self resetBreakoutForServe];
            break;
        }
        case PPPendingBlitzServe: {
            _ballCount = 1;
            memset(_balls, 0, sizeof(_balls));
            _balls[0] = (PPBall){ PP_WORLD_W * 0.5, PP_WORLD_H * 0.5, 0, 0, PP_BALL_RADIUS, PP_WORLD_W * 0.5, PP_WORLD_H * 0.5, NO };
            _serveDirX = -1.0;
            _state = PPGameStateReady;
            _readyTimer = PP_READY_DURATION;
            _lastCountdown = -1;
            _aiTimer = [self aiReactionTime];
            _aiTarget = PP_WORLD_H * 0.5;
            break;
        }
        case PPPendingNone:
        default:
            break;
    }
}

- (void)stepPlayingWithInput:(PPInputState)input dt:(double)dt {
    if (_config.mode == PPGameModeBlitz) {
        _timer -= dt;
        if (_timer <= 0.0) {
            _timer = 0.0;
            [self emitType:PPGameEventTimeUp intValue:0 value:(double)_score[0] x:PP_WORLD_W * 0.5 y:PP_WORLD_H * 0.5];
            _state = PPGameStateGameOver;
            _accumulator = 0.0;
            return;
        }
        int sec = (int)ceil(_timer - 1e-9);
        if (sec <= 10 && sec != _lastWarningSecond) {
            _lastWarningSecond = sec;
            if (sec == 10 || sec <= 5) {
                [self emitType:PPGameEventTimeWarning intValue:sec value:_timer x:PP_WORLD_W * 0.5 y:PP_WORLD_H * 0.5];
            }
        }
    }

    [self moveHumanPaddleWithInput:input dt:dt];
    if (_config.mode == PPGameModeClassic && _config.opponent == PPOpponentLocal2P) {
        [self moveSecondPaddleWithInput:input dt:dt];
    } else if (_config.mode != PPGameModeBreakout) {
        [self updateAIWithDelta:dt];
    }

    if (_config.mode == PPGameModeBreakout) {
        if (_wideTimer > 0.0) {
            _wideTimer -= dt;
            if (_wideTimer <= 0.0) {
                _wideTimer = 0.0;
                double baseW = PP_BREAKOUT_PADDLE_W;
                _paddles[0].w = baseW;
                _paddles[0].x = PPClamp(_paddles[0].x, PP_FIELD_LEFT + baseW * 0.5, PP_FIELD_RIGHT - baseW * 0.5);
            }
        }
        [self updatePickupsWithDelta:dt];
    }

    [self updateBallsWithDelta:dt];
}

#pragma mark - Launching the ball

- (void)launchClassicBall {
    double angle = pprng_range(&_rng, -0.42, 0.42);
    if (fabs(angle) < 0.12) angle = angle < 0.0 ? -0.12 : 0.12;
    double speed = PP_CLASSIC_BALL_SPEED;
    PPBall b;
    b.x = PP_WORLD_W * 0.5;
    b.y = PP_WORLD_H * 0.5;
    b.vx = cos(angle) * speed * _serveDirX;
    b.vy = sin(angle) * speed;
    b.radius = PP_BALL_RADIUS;
    b.prevX = b.x;
    b.prevY = b.y;
    b.active = YES;
    if (_ballCount < 1) _ballCount = 1;
    _balls[0] = b;
    _attached = NO;
    _state = PPGameStatePlaying;
    _readyTimer = 0.0;
    _lastCountdown = -1;
    _aiTimer = [self aiReactionTime] + pprng_range(&_rng, 0.0, 0.03);
    _aiTarget = PP_WORLD_H * 0.5;
    [self emitType:PPGameEventBallLaunched intValue:0 value:speed x:b.x y:b.y];
}

- (void)launchBreakoutBall {
    PPPaddle *p = &_paddles[0];
    if (_ballCount < 1) {
        _ballCount = 1;
        memset(_balls, 0, sizeof(_balls));
        _balls[0].radius = PP_BALL_RADIUS;
        _balls[0].active = YES;
    }
    PPBall *b = &_balls[0];
    b->x = p->x;
    b->y = p->y + p->h * 0.5 + b->radius;
    b->prevX = b->x;
    b->prevY = b->y;
    double angle = 0.55;
    double speed = PP_BREAKOUT_BALL_SPEED;
    b->vx = sin(angle) * speed * _serveDirX;
    b->vy = cos(angle) * speed;
    b->active = YES;
    _attached = NO;
    _state = PPGameStatePlaying;
    _readyTimer = 0.0;
    [self emitType:PPGameEventBallLaunched intValue:0 value:speed x:b->x y:b->y];
}

#pragma mark - Pickups

- (int)activeBallCount {
    int n = 0;
    for (int i = 0; i < _ballCount; i++) if (_balls[i].active) n++;
    return n;
}

- (int)activePickupCount {
    int n = 0;
    for (int i = 0; i < _pickupSlotCount; i++) if (_pickups[i].active) n++;
    return n;
}

- (void)spawnPickupType:(int)type x:(double)x y:(double)y {
    int slot = -1;
    for (int i = 0; i < _pickupSlotCount; i++) {
        if (!_pickups[i].active) { slot = i; break; }
    }
    if (slot < 0) {
        if (_pickupSlotCount >= PP_MAX_PICKUPS) return;
        slot = _pickupSlotCount++;
    }
    PPPickup pk;
    pk.x = x; pk.y = y;
    pk.vy = -PP_PICKUP_FALL_SPEED;
    pk.prevX = x; pk.prevY = y;
    pk.type = type;
    pk.active = YES;
    _pickups[slot] = pk;
    [self emitType:PPGameEventPickupSpawned intValue:type value:0.0 x:x y:y];
}

- (void)spawnRotatedBallFromBall:(const PPBall *)source angle:(double)angle {
    PPBall nb = *source;
    double c = cos(angle), s = sin(angle);
    nb.vx = source->vx * c - source->vy * s;
    nb.vy = source->vx * s + source->vy * c;
    nb.prevX = nb.x;
    nb.prevY = nb.y;
    nb.active = YES;
    int slot = -1;
    for (int i = 0; i < _ballCount; i++) {
        if (!_balls[i].active) { slot = i; break; }
    }
    if (slot < 0) {
        if (_ballCount >= PP_MAX_BALLS) return;
        slot = _ballCount++;
    }
    _balls[slot] = nb;
}

- (void)applyPickupType:(int)type {
    if (type == PPPickupWide) {
        _wideTimer = PP_WIDE_SECONDS;
        PPPaddle *p = &_paddles[0];
        p->w = PP_BREAKOUT_PADDLE_W * PP_WIDE_SCALE;
        double halfW = p->w * 0.5;
        p->x = PPClamp(p->x, PP_FIELD_LEFT + halfW, PP_FIELD_RIGHT - halfW);
    } else if (type == PPPickupMultiBall) {
        PPBall source;
        BOOL found = NO;
        for (int i = 0; i < _ballCount; i++) {
            if (_balls[i].active) { source = _balls[i]; found = YES; break; }
        }
        if (!found) return;
        int added = 0;
        while ([self activeBallCount] < 3) {
            double angle = (added % 2 == 0) ? 0.45 : -0.45;
            [self spawnRotatedBallFromBall:&source angle:angle];
            added++;
            if (added > 4) break;
        }
    }
}

- (void)updatePickupsWithDelta:(double)dt {
    PPPaddle *p = &_paddles[0];
    for (int i = 0; i < _pickupSlotCount; i++) {
        PPPickup *pk = &_pickups[i];
        if (!pk->active) continue;
        pk->y += pk->vy * dt;
        double hw = PP_PICKUP_W * 0.5, hh = PP_PICKUP_H * 0.5;
        BOOL hit = (fabs(pk->x - p->x) <= p->w * 0.5 + hw) && (fabs(pk->y - p->y) <= p->h * 0.5 + hh);
        if (hit) {
            pk->active = NO;
            [self applyPickupType:pk->type];
            [self emitType:PPGameEventPickupCollected intValue:pk->type value:0.0 x:pk->x y:pk->y];
        } else if (pk->y < 26.0) {
            pk->active = NO;
        }
    }
}

#pragma mark - Ball simulation

- (void)updateBallsWithDelta:(double)dt {
    for (int i = 0; i < _ballCount && _state == PPGameStatePlaying; i++) {
        if (!_balls[i].active) continue;
        [self simulateBallAtIndex:i dt:dt];
    }
    if (_config.mode == PPGameModeBreakout && _state == PPGameStatePlaying && [self activeBallCount] == 0) {
        [self handleBreakoutBallsExhausted];
    }
}

- (void)applyPongBounceToBall:(PPBall *)b paddleIndex:(int)index {
    const PPPaddle *p = &_paddles[index];
    double offset = PPClamp((b->y - p->y) / (p->h * 0.5), -1.0, 1.0);
    double speed = ppLen(b->vx, b->vy);
    if (speed < 1.0) speed = PP_CLASSIC_BALL_SPEED;
    speed = fmin(PP_CLASSIC_BALL_SPEED_MAX, speed * PP_CLASSIC_SPEEDUP);
    double dir = (index == 0) ? 1.0 : -1.0;
    double angle = offset * PP_MAX_BOUNCE_ANGLE;
    double vx = dir * cos(angle) * speed;
    double vy = sin(angle) * speed + p->vy * 0.28;
    double ang = atan2(vy, fabs(vx));
    ang = PPClamp(ang, -PP_MAX_BOUNCE_ANGLE, PP_MAX_BOUNCE_ANGLE);
    b->vx = dir * cos(ang) * speed;
    b->vy = sin(ang) * speed;
}

- (void)applyBreakoutBounceToBall:(PPBall *)b {
    const PPPaddle *p = &_paddles[0];
    double offset = PPClamp((b->x - p->x) / (p->w * 0.5), -1.0, 1.0);
    double speed = ppLen(b->vx, b->vy);
    if (speed < 1.0) speed = PP_BREAKOUT_BALL_SPEED;
    speed = fmin(PP_BREAKOUT_BALL_SPEED_MAX, speed * PP_BREAKOUT_SPEEDUP);
    double angle = offset * 1.05;
    double vx = sin(angle) * speed;
    double vy = cos(angle) * speed;
    vx += p->vx * 0.22;
    double ang = atan2(vx, vy);
    ang = PPClamp(ang, -1.15, 1.15);
    b->vx = sin(ang) * speed;
    b->vy = cos(ang) * speed;
}

- (void)simulateBallAtIndex:(int)index dt:(double)dt {
    if (index < 0 || index >= _ballCount) return;
    PPBall *b = &_balls[index];
    if (!b->active) return;

    const BOOL isBreakout = (_config.mode == PPGameModeBreakout);
    const BOOL isBlitz = (_config.mode == PPGameModeBlitz);
    const double r = b->radius;

    // Resolve pre-existing overlaps caused by a paddle moving into the ball.
    if (isBreakout) {
        PPPaddle *p = &_paddles[0];
        double rx = p->x - p->w * 0.5, ry = p->y - p->h * 0.5;
        if (b->vy < 0.0 && ppCircleOverlapsRect(b->x, b->y, r, rx, ry, p->w, p->h)) {
            b->y = ry + p->h + r + 0.05;
            [self applyBreakoutBounceToBall:b];
            _combo = 1;
            double offset = PPClamp((b->x - p->x) / (p->w * 0.5), -1.0, 1.0);
            [self emitType:PPGameEventPaddleHit intValue:0 value:offset x:b->x y:b->y];
        }
    } else {
        for (int pi = 0; pi < _paddleCount; pi++) {
            PPPaddle *p = &_paddles[pi];
            BOOL toward = (pi == 0) ? (b->vx < 0.0) : (b->vx > 0.0);
            if (!toward) continue;
            double rx = p->x - p->w * 0.5, ry = p->y - p->h * 0.5;
            if (ppCircleOverlapsRect(b->x, b->y, r, rx, ry, p->w, p->h)) {
                if (pi == 0) b->x = rx + p->w + r + 0.05;
                else b->x = rx - r - 0.05;
                [self applyPongBounceToBall:b paddleIndex:pi];
                _rally += 1;
                if (_rally > _bestRally) _bestRally = _rally;
                double offset = PPClamp((b->y - p->y) / (p->h * 0.5), -1.0, 1.0);
                [self emitType:PPGameEventPaddleHit intValue:pi value:offset x:b->x y:b->y];
            }
        }
    }

    double remaining = dt;
    int iterations = 0;
    while (remaining > 1e-9 && iterations < 10 && _state == PPGameStatePlaying && b->active) {
        iterations++;
        PPCollision best;
        best.kind = PPCollisionNone;
        best.t = remaining + 1e-9;
        best.index = -1;
        best.nx = 0.0; best.ny = 0.0;

        double topLimit = PP_FIELD_TOP - r;
        double bottomLimit = PP_FIELD_BOTTOM + r;
        double leftLimit = PP_FIELD_LEFT + r;
        double rightLimit = PP_FIELD_RIGHT - r;

        // Top and bottom walls (all modes).
        if (b->vy > 1e-12) {
            double t = (topLimit - b->y) / b->vy;
            if (t >= -1e-9 && t <= remaining + 1e-9 && (best.kind == PPCollisionNone || t < best.t - 1e-10)) {
                best.kind = PPCollisionWall; best.t = fmax(0.0, t); best.nx = 0.0; best.ny = -1.0;
            }
        } else if (b->vy < -1e-12) {
            double t = (bottomLimit - b->y) / b->vy;
            if (t >= -1e-9 && t <= remaining + 1e-9 && (best.kind == PPCollisionNone || t < best.t - 1e-10)) {
                best.kind = PPCollisionWall; best.t = fmax(0.0, t); best.nx = 0.0; best.ny = 1.0;
            }
        }

        if (isBreakout) {
            if (b->vx < -1e-12) {
                double t = (leftLimit - b->x) / b->vx;
                if (t >= -1e-9 && t <= remaining + 1e-9 && (best.kind == PPCollisionNone || t < best.t - 1e-10)) {
                    best.kind = PPCollisionWall; best.t = fmax(0.0, t); best.nx = 1.0; best.ny = 0.0;
                }
            } else if (b->vx > 1e-12) {
                double t = (rightLimit - b->x) / b->vx;
                if (t >= -1e-9 && t <= remaining + 1e-9 && (best.kind == PPCollisionNone || t < best.t - 1e-10)) {
                    best.kind = PPCollisionWall; best.t = fmax(0.0, t); best.nx = -1.0; best.ny = 0.0;
                }
            }
        } else if (isBlitz) {
            if (b->vx > 1e-12) {
                double t = (rightLimit - b->x) / b->vx;
                if (t >= -1e-9 && t <= remaining + 1e-9 && (best.kind == PPCollisionNone || t < best.t - 1e-10)) {
                    best.kind = PPCollisionBlitzRightWall; best.t = fmax(0.0, t); best.nx = -1.0; best.ny = 0.0;
                }
            }
        }

        // Paddles.
        if (isBreakout) {
            if (b->vy < -1e-12) {
                PPPaddle *p = &_paddles[0];
                double rx = p->x - p->w * 0.5, ry = p->y - p->h * 0.5;
                double t, nx, ny;
                if (ppRayExpandedAABB(b->x, b->y, b->vx, b->vy, rx, ry, p->w, p->h, r, remaining, &t, &nx, &ny)) {
                    if (t <= remaining + 1e-9 && (best.kind == PPCollisionNone || t < best.t - 1e-10)) {
                        best.kind = PPCollisionPaddle; best.t = t; best.index = 0; best.nx = nx; best.ny = ny;
                    }
                }
            }
        } else {
            for (int pi = 0; pi < _paddleCount; pi++) {
                if (pi == 0 && b->vx >= -1e-12) continue;
                if (pi == 1 && b->vx <= 1e-12) continue;
                PPPaddle *p = &_paddles[pi];
                double rx = p->x - p->w * 0.5, ry = p->y - p->h * 0.5;
                double t, nx, ny;
                if (ppRayExpandedAABB(b->x, b->y, b->vx, b->vy, rx, ry, p->w, p->h, r, remaining, &t, &nx, &ny)) {
                    if (t <= remaining + 1e-9 && (best.kind == PPCollisionNone || t < best.t - 1e-10)) {
                        best.kind = PPCollisionPaddle; best.t = t; best.index = pi; best.nx = nx; best.ny = ny;
                    }
                }
            }
        }

        // Bricks.
        if (isBreakout) {
            for (int j = 0; j < _brickCount; j++) {
                if (!_bricks[j].alive) continue;
                const PPBrick *br = &_bricks[j];
                double t, nx, ny;
                if (ppRayExpandedAABB(b->x, b->y, b->vx, b->vy, br->x, br->y, br->w, br->h, r, remaining, &t, &nx, &ny)) {
                    if (t <= remaining + 1e-9 && (best.kind == PPCollisionNone || t < best.t - 1e-10)) {
                        best.kind = PPCollisionBrick; best.t = t; best.index = j; best.nx = nx; best.ny = ny;
                    }
                }
            }
        }

        if (best.kind == PPCollisionNone) {
            b->x += b->vx * remaining;
            b->y += b->vy * remaining;
            remaining = 0.0;
            break;
        }

        double t = PPClamp(best.t, 0.0, remaining);
        b->x += b->vx * t;
        b->y += b->vy * t;
        remaining -= t;

        switch (best.kind) {
            case PPCollisionWall: {
                if (fabs(best.nx) > 0.5) {
                    b->vx = (best.nx > 0.0 ? 1.0 : -1.0) * fabs(b->vx);
                    b->x = best.nx > 0.0 ? leftLimit + 0.01 : rightLimit - 0.01;
                } else {
                    if (best.ny > 0.0) {
                        b->vy = fabs(b->vy);
                        b->y = bottomLimit + 0.01;
                    } else {
                        b->vy = -fabs(b->vy);
                        b->y = topLimit - 0.01;
                    }
                }
                [self emitType:PPGameEventWallHit intValue:0 value:0.0 x:b->x y:b->y];
                break;
            }
            case PPCollisionBlitzRightWall: {
                int hitTarget = -1;
                for (int k = 0; k < _targetCount; k++) {
                    if (!_targets[k].active) continue;
                    if (fabs(b->y - _targets[k].y) <= _targets[k].halfHeight) { hitTarget = k; break; }
                }
                if (hitTarget >= 0) {
                    int points = 100 * _combo;
                    _score[0] += points;
                    _combo += 1;
                    if (_combo > _maxCombo) _maxCombo = _combo;
                    [self emitType:PPGameEventTargetHit intValue:_combo value:(double)points x:b->x y:b->y];
                    [self relocateTargetAtIndex:hitTarget];
                } else {
                    [self emitType:PPGameEventWallHit intValue:0 value:0.0 x:b->x y:b->y];
                }
                b->vx = -fabs(b->vx);
                b->x = rightLimit - 0.01;
                break;
            }
            case PPCollisionPaddle: {
                int pi = best.index;
                PPPaddle *p = &_paddles[pi];
                if (isBreakout) {
                    b->y = (p->y + p->h * 0.5) + r + 0.02;
                    [self applyBreakoutBounceToBall:b];
                    _combo = 1;
                    double offset = PPClamp((b->x - p->x) / (p->w * 0.5), -1.0, 1.0);
                    [self emitType:PPGameEventPaddleHit intValue:0 value:offset x:b->x y:b->y];
                } else {
                    if (pi == 0) b->x = (p->x + p->w * 0.5) + r + 0.02;
                    else b->x = (p->x - p->w * 0.5) - r - 0.02;
                    [self applyPongBounceToBall:b paddleIndex:pi];
                    _rally += 1;
                    if (_rally > _bestRally) _bestRally = _rally;
                    double offset = PPClamp((b->y - p->y) / (p->h * 0.5), -1.0, 1.0);
                    [self emitType:PPGameEventPaddleHit intValue:pi value:offset x:b->x y:b->y];
                }
                break;
            }
            case PPCollisionBrick: {
                PPBrick *br = &_bricks[best.index];
                double rx = br->x, ry = br->y, rw = br->w, rh = br->h;
                if (fabs(best.nx) > 0.5) {
                    if (best.nx > 0.0) { b->x = rx + rw + r + 0.02; b->vx = fabs(b->vx); }
                    else { b->x = rx - r - 0.02; b->vx = -fabs(b->vx); }
                } else {
                    if (best.ny > 0.0) { b->y = ry + rh + r + 0.02; b->vy = fabs(b->vy); }
                    else { b->y = ry - r - 0.02; b->vy = -fabs(b->vy); }
                }
                double centerX = rx + rw * 0.5, centerY = ry + rh * 0.5;
                br->hp -= 1;
                if (br->hp > 0) {
                    [self emitType:PPGameEventBrickCracked intValue:br->row value:(double)br->hp x:centerX y:centerY];
                } else {
                    br->alive = NO;
                    int basePoints = 10 * br->maxHp;
                    int points = basePoints * _combo;
                    _score[0] += points;
                    _combo += 1;
                    if (_combo > 99) _combo = 99;
                    if (_combo > _maxCombo) _maxCombo = _combo;
                    [self emitType:PPGameEventBrickDestroyed intValue:br->row value:(double)points x:centerX y:centerY];
                    if ([self activePickupCount] < 2) {
                        double roll = pprng_unit(&_rng);
                        if (roll < PP_WIDE_DROP_CHANCE && _wideTimer <= 0.0) {
                            [self spawnPickupType:PPPickupWide x:centerX y:centerY];
                        } else if (roll >= PP_WIDE_DROP_CHANCE && roll < (PP_WIDE_DROP_CHANCE + PP_MULTI_DROP_CHANCE) && [self activeBallCount] < 3) {
                            [self spawnPickupType:PPPickupMultiBall x:centerX y:centerY];
                        }
                    }
                    BOOL anyAlive = NO;
                    for (int k = 0; k < _brickCount; k++) {
                        if (_bricks[k].alive) { anyAlive = YES; break; }
                    }
                    if (!anyAlive) {
                        [self handleLevelClearedAtX:b->x y:b->y];
                        return;
                    }
                }
                break;
            }
            case PPCollisionNone:
            default:
                break;
        }
    }

    if (!b->active || _state != PPGameStatePlaying) return;

    if (isBreakout) {
        if (b->y + r < PP_BREAKOUT_MISS_Y) {
            b->active = NO;
        }
    } else if (isBlitz) {
        if (b->x < PP_SIDE_MISS_LEFT) {
            [self handleBlitzMissAtX:b->x y:b->y];
        }
    } else {
        if (b->x < PP_SIDE_MISS_LEFT) {
            [self handleClassicConcedeSide:0 x:b->x y:b->y];
        } else if (b->x > PP_SIDE_MISS_RIGHT) {
            [self handleClassicConcedeSide:1 x:b->x y:b->y];
        }
    }
}

#pragma mark - Scoring and transitions

- (void)handleClassicConcedeSide:(int)side x:(double)x y:(double)y {
    if (_ballCount > 0) _balls[0].active = NO;
    int scorer = (side == 0) ? 1 : 0;
    _score[scorer] += 1;
    _serveDirX = (side == 0) ? -1.0 : 1.0;
    _rally = 0;
    _attached = NO;
    [self emitType:PPGameEventScore intValue:scorer value:(double)_score[scorer] x:x y:y];
    if (_score[scorer] >= _winScore) {
        _state = PPGameStateGameOver;
        _accumulator = 0.0;
        PPGameEventType endType = (scorer == 0) ? PPGameEventMatchWon : PPGameEventMatchLost;
        [self emitType:endType intValue:scorer value:(double)_score[scorer] x:PP_WORLD_W * 0.5 y:PP_WORLD_H * 0.5];
    } else {
        _state = PPGameStateTransition;
        _pendingTransition = PPPendingNextPoint;
        _transitionTimer = PP_TRANSITION_DURATION;
    }
}

- (void)handleBlitzMissAtX:(double)x y:(double)y {
    if (_ballCount > 0) _balls[0].active = NO;
    _rally = 0;
    _combo = 1;
    _timer = fmax(0.0, _timer - PP_BLITZ_MISS_PENALTY);
    [self emitType:PPGameEventPlayerMiss intValue:0 value:PP_BLITZ_MISS_PENALTY x:x y:y];
    if (_timer <= 0.0) {
        _timer = 0.0;
        _state = PPGameStateGameOver;
        _accumulator = 0.0;
        [self emitType:PPGameEventTimeUp intValue:1 value:(double)_score[0] x:PP_WORLD_W * 0.5 y:PP_WORLD_H * 0.5];
    } else {
        _state = PPGameStateTransition;
        _pendingTransition = PPPendingBlitzServe;
        _transitionTimer = 0.45;
        _serveDirX = -1.0;
    }
}

- (void)handleBreakoutBallsExhausted {
    _lives -= 1;
    _combo = 1;
    _rally = 0;
    _wideTimer = 0.0;
    double baseW = PP_BREAKOUT_PADDLE_W;
    _paddles[0].w = baseW;
    _paddles[0].x = PPClamp(_paddles[0].x, PP_FIELD_LEFT + baseW * 0.5, PP_FIELD_RIGHT - baseW * 0.5);
    for (int i = 0; i < _pickupSlotCount; i++) _pickups[i].active = NO;
    _attached = NO;
    _lastCountdown = -1;
    [self emitType:PPGameEventLifeLost intValue:_lives value:0.0 x:PP_WORLD_W * 0.5 y:PP_BREAKOUT_PADDLE_Y];
    if (_lives <= 0) {
        _lives = 0;
        _state = PPGameStateGameOver;
        _accumulator = 0.0;
        [self emitType:PPGameEventMatchLost intValue:0 value:(double)_score[0] x:PP_WORLD_W * 0.5 y:PP_WORLD_H * 0.5];
    } else {
        _state = PPGameStateTransition;
        _pendingTransition = PPPendingNextLife;
        _transitionTimer = PP_BREAKOUT_LIFE_LOST_TRANSITION;
    }
}

- (void)handleLevelClearedAtX:(double)x y:(double)y {
    for (int i = 0; i < _ballCount; i++) _balls[i].active = NO;
    for (int i = 0; i < _pickupSlotCount; i++) _pickups[i].active = NO;
    _wideTimer = 0.0;
    double baseW = PP_BREAKOUT_PADDLE_W;
    _paddles[0].w = baseW;
    _paddles[0].x = PPClamp(_paddles[0].x, PP_FIELD_LEFT + baseW * 0.5, PP_FIELD_RIGHT - baseW * 0.5);
    _attached = NO;
    int bonus = 250 * _level;
    _score[0] += bonus;
    [self emitType:PPGameEventLevelCleared intValue:_level value:(double)bonus x:x y:y];
    if (_level >= PP_BREAKOUT_LEVELS) {
        _state = PPGameStateGameOver;
        _accumulator = 0.0;
        [self emitType:PPGameEventMatchWon intValue:1 value:(double)_score[0] x:PP_WORLD_W * 0.5 y:PP_WORLD_H * 0.5];
    } else {
        _state = PPGameStateTransition;
        _pendingTransition = PPPendingNextLevel;
        _transitionTimer = PP_BREAKOUT_LEVEL_CLEAR_TRANSITION;
    }
}

#pragma mark - Blitz targets

- (BOOL)targetSlot:(int)slot isFreeExceptIndex:(int)exceptIndex {
    for (int i = 0; i < _targetCount; i++) {
        if (i == exceptIndex || !_targets[i].active) continue;
        if (_targets[i].slot == slot) return NO;
    }
    return YES;
}

- (void)relocateTargetAtIndex:(int)index {
    if (index < 0 || index >= _targetCount) return;
    double ballY = (_ballCount > 0) ? _balls[0].y : PP_WORLD_H * 0.5;
    double aiY = _paddles[1].y;
    int candidates[PP_BLITZ_TARGET_SLOTS];
    int count = 0;
    for (int pass = 0; pass < 3 && count == 0; pass++) {
        for (int slot = 0; slot < PP_BLITZ_TARGET_SLOTS; slot++) {
            if (![self targetSlot:slot isFreeExceptIndex:index]) continue;
            if (pass < 2 && slot == _targets[index].slot) continue;
            double y = PP_BLITZ_TARGET_MIN_CENTER + slot * PP_BLITZ_TARGET_SPACING;
            if (pass == 0 && (fabs(y - ballY) < 70.0 || fabs(y - aiY) < 80.0)) continue;
            if (pass == 1 && fabs(y - ballY) < 45.0) continue;
            candidates[count++] = slot;
        }
    }
    if (count == 0) return;
    int pick = (int)(pprng_unit(&_rng) * (double)count);
    if (pick < 0) pick = 0;
    if (pick >= count) pick = count - 1;
    int slot = candidates[pick];
    _targets[index].slot = slot;
    _targets[index].y = PP_BLITZ_TARGET_MIN_CENTER + slot * PP_BLITZ_TARGET_SPACING;
    _targets[index].halfHeight = PP_BLITZ_TARGET_HALF_HEIGHT;
    _targets[index].active = YES;
}

@end
