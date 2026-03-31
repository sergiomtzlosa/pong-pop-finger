#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "PPTuning.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, PPGameMode) {
    PPGameModeClassic = 0,
    PPGameModeBreakout = 1,
    PPGameModeBlitz = 2,
};

typedef NS_ENUM(NSInteger, PPDifficulty) {
    PPDifficultyEasy = 0,
    PPDifficultyNormal = 1,
    PPDifficultyHard = 2,
};

typedef NS_ENUM(NSInteger, PPOpponent) {
    PPOpponentAI = 0,
    PPOpponentLocal2P = 1,
};

typedef NS_ENUM(NSInteger, PPGameState) {
    PPGameStateReady = 0,
    PPGameStatePlaying = 1,
    PPGameStatePaused = 2,
    PPGameStateTransition = 3,
    PPGameStateGameOver = 4,
};

typedef NS_ENUM(NSInteger, PPPickupType) {
    PPPickupWide = 0,
    PPPickupMultiBall = 1,
};

typedef NS_ENUM(NSInteger, PPGameEventType) {
    PPGameEventPaddleHit = 0,
    PPGameEventWallHit,
    PPGameEventBrickHit,
    PPGameEventBrickDestroyed,
    PPGameEventBrickCracked,
    PPGameEventPickupSpawned,
    PPGameEventPickupCollected,
    PPGameEventTargetHit,
    PPGameEventScore,
    PPGameEventLifeLost,
    PPGameEventLevelCleared,
    PPGameEventCountdownTick,
    PPGameEventTimeWarning,
    PPGameEventMatchWon,
    PPGameEventMatchLost,
    PPGameEventTimeUp,
    PPGameEventPlayerMiss,
    PPGameEventBallLaunched,
};

typedef struct {
    PPGameMode mode;
    PPOpponent opponent;
    PPDifficulty difficulty;
    uint64_t seed;
    int winScore;
    double blitzDuration;
} PPGameConfig;

/// Per-frame input passed into the session. `target01` is used for pointer or
/// camera sources (0 = min axis end, 1 = max axis end). Keyboard input sets
/// `axisDirection` to -1/0/+1. The second pair is used only by local 2P.
typedef struct {
    double target01;
    double axisDirection;
    BOOL targetDriven;
    double target2_01;
    double axisDirection2;
    BOOL target2Driven;
} PPInputState;

typedef struct {
    PPGameEventType type;
    int intValue;
    double value;
    double x;
    double y;
} PPGameEvent;

typedef struct {
    double x, y;
    double vx, vy;
    double radius;
    double prevX, prevY;
    BOOL active;
} PPBall;

typedef struct {
    double x, y;
    double w, h;
    double vx, vy;
    double prevX, prevY;
    BOOL horizontal;
} PPPaddle;

typedef struct {
    double x, y;
    double w, h;
    int hp;
    int maxHp;
    int row;
    int col;
    BOOL alive;
} PPBrick;

typedef struct {
    double y;
    double halfHeight;
    int slot;
    BOOL active;
} PPTarget;

typedef struct {
    double x, y;
    double vy;
    double prevX, prevY;
    int type;
    BOOL active;
} PPPickup;

/// Immutable-ish snapshot copied out for renderers and HUD code. Contains no
/// pointers and never allocates.
typedef struct {
    PPGameMode mode;
    PPOpponent opponent;
    PPDifficulty difficulty;
    PPGameState state;

    int score[2];
    int lives;
    int level;
    int combo;
    int maxCombo;
    int rally;
    int bestRally;
    int winScore;

    double timer;
    double readyTimer;
    double transitionTimer;
    BOOL attached;
    BOOL wideActive;
    double wideTimer;
    int activeBallCount;
    double ballSpeed;
    double aiTargetY;

    PPPaddle paddles[2];
    int paddleCount;

    PPBall balls[PP_MAX_BALLS];
    int ballCount;

    PPBrick bricks[PP_MAX_BRICKS];
    int brickCount;

    PPTarget targets[PP_BLITZ_TARGET_COUNT];
    int targetCount;

    PPPickup pickups[PP_MAX_PICKUPS];
    int pickupCount;
} PPGameSnapshot;

static inline PPInputState PPInputStateZero(void) {
    PPInputState s;
    memset(&s, 0, sizeof(s));
    s.target01 = 0.5;
    s.target2_01 = 0.5;
    return s;
}

NS_ASSUME_NONNULL_END
