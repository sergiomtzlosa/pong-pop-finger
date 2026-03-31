#import <Foundation/Foundation.h>
#import "PPGameTypes.h"

NS_ASSUME_NONNULL_BEGIN

/// Deterministic, headless simulation of all three game modes. The session is
/// driven by fixed 120 Hz steps and never touches AppKit, audio hardware or
/// wall-clock time.
@interface PPGameSession : NSObject

- (instancetype)initWithConfig:(PPGameConfig)config NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

+ (PPGameConfig)configForMode:(PPGameMode)mode
                   difficulty:(PPDifficulty)difficulty
                     opponent:(PPOpponent)opponent
                         seed:(uint64_t)seed;

@property (nonatomic, readonly) PPGameConfig config;
@property (nonatomic, readonly) PPGameState state;

/// Pauses/resumes without losing countdown, transition, or timers.
- (void)pause;
- (void)resume;

/// Resets scores, timers and entities, then enters Ready with the new seed.
- (void)restartWithSeed:(uint64_t)seed;

/// Immediately launches/serves when in Ready (no effect in other states).
- (void)launchNow;

/// Adds frame time to the fixed-step accumulator, runs up to 8 simulation
/// steps, and drops excess time. Delta is clamped to [0, 0.1] seconds.
- (void)advanceWithInput:(PPInputState)input frameDelta:(double)frameDelta;

/// Copies out a snapshot of everything needed for rendering and HUD.
- (PPGameSnapshot)snapshot;

/// Fraction [0, 1) of a fixed step accumulated but not yet simulated, used by
/// the renderer to interpolate previous -> current positions.
- (double)interpolationAlpha;

/// Copies and removes up to maxCount queued events. Returns number copied.
- (NSUInteger)copyEvents:(PPGameEvent *)buffer maxCount:(NSUInteger)maxCount;
- (NSUInteger)pendingEventCount;

@end

NS_ASSUME_NONNULL_END
