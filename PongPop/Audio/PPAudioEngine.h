#import <Foundation/Foundation.h>
#import "PPAudioCore.h"

NS_ASSUME_NONNULL_BEGIN

/// Hosts the pure-C procedural synthesizer behind an AVAudioEngine graph:
/// two AVAudioSourceNodes (music + SFX) -> per-bus mixers -> main mixer -> output.
/// All Objective-C methods are main-thread only; the render blocks capture only
/// the raw C core pointer so no messaging, locks or allocation happen on the
/// audio render thread.
@interface PPAudioEngine : NSObject

/// YES when the AVAudioEngine is running and producing audio.
@property (nonatomic, readonly) BOOL running;
/// Human-readable audio status for Settings; nil while healthy.
@property (nonatomic, readonly, copy, nullable) NSString *statusMessage;
/// Hardware sample rate of the running graph (0 when stopped).
@property (nonatomic, readonly) double sampleRate;

/// Desired state (safe to set at any time; applied live or on next restart).
@property (nonatomic, assign) PPAudioScene scene;
@property (nonatomic, assign) PPAudioIntensity intensity;
@property (nonatomic, assign) BOOL paused;

- (instancetype)init NS_DESIGNATED_INITIALIZER;

/// Builds the graph and starts rendering. Safe to call repeatedly.
- (BOOL)start;
- (void)stop;

/// Applies persisted volume settings (0...1 each, plus mute).
- (void)applyMasterVolume:(double)master music:(double)music sfx:(double)sfx muted:(BOOL)muted;

/// Enqueues a synthesized sound effect (lock-free SPSC queue in the core).
- (void)playSFX:(PPAudioSfxKind)kind param:(float)param;

@end

NS_ASSUME_NONNULL_END
