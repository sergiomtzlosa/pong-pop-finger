#import "PPAudioEngine.h"
#import "PPTuning.h"
#import <AVFoundation/AVFoundation.h>

// Copies stereo output from the core into an AVAudioSourceNode output buffer
// list. Pure C so nothing on the render path touches Objective-C.
static void PPPullStereo(PPAudioCore *core, BOOL music, AudioBufferList *abl, AVAudioFrameCount frames) {
    if (!core || !abl || frames == 0) return;
    if (abl->mNumberBuffers >= 2) {
        float *l = (float *)abl->mBuffers[0].mData;
        float *r = (float *)abl->mBuffers[1].mData;
        if (l && r) {
            if (music) PPAudioCoreRenderMusic(core, l, r, frames);
            else PPAudioCoreRenderSfx(core, l, r, frames);
            return;
        }
    }
    if (abl->mNumberBuffers >= 1 && abl->mBuffers[0].mData) {
        float *out = (float *)abl->mBuffers[0].mData;
        NSUInteger channels = abl->mBuffers[0].mNumberChannels;
        if (channels < 1) channels = 1;
        float tmpL[512];
        float tmpR[512];
        AVAudioFrameCount done = 0;
        while (done < frames) {
            AVAudioFrameCount chunk = frames - done;
            if (chunk > 512) chunk = 512;
            if (music) PPAudioCoreRenderMusic(core, tmpL, tmpR, chunk);
            else PPAudioCoreRenderSfx(core, tmpL, tmpR, chunk);
            for (AVAudioFrameCount i = 0; i < chunk; i++) {
                if (channels == 1) {
                    out[done + i] = (tmpL[i] + tmpR[i]) * 0.5f;
                } else {
                    out[(done + i) * channels] = tmpL[i];
                    out[(done + i) * channels + 1] = tmpR[i];
                }
            }
            done += chunk;
        }
    }
}

@implementation PPAudioEngine {
    AVAudioEngine *_engine;
    AVAudioSourceNode *_musicNode;
    AVAudioSourceNode *_sfxNode;
    AVAudioMixerNode *_musicMixer;
    AVAudioMixerNode *_sfxMixer;
    PPAudioCore *_core;
    BOOL _observing;
    BOOL _running;
    double _sampleRate;
    NSString *_statusMessage;

    double _masterVolume;
    double _musicVolume;
    double _sfxVolume;
    BOOL _muted;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _masterVolume = 0.8;
        _musicVolume = 0.8;
        _sfxVolume = 0.85;
        _muted = NO;
        _scene = PPAudioSceneMenu;
        _intensity = PPAudioIntensityLow;
        _paused = NO;
        _engine = [[AVAudioEngine alloc] init];
        _engine.mainMixerNode.outputVolume = 1.0;
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleConfigurationChange:)
                                                     name:AVAudioEngineConfigurationChangeNotification
                                                   object:_engine];
        _observing = YES;
    }
    return self;
}

- (void)dealloc {
    if (_observing) {
        [[NSNotificationCenter defaultCenter] removeObserver:self
                                                        name:AVAudioEngineConfigurationChangeNotification
                                                      object:_engine];
    }
    [self teardownGraph];
}

- (BOOL)running { return _running; }
- (NSString *)statusMessage { return _statusMessage; }
- (double)sampleRate { return _sampleRate; }

#pragma mark - Public state

- (void)setScene:(PPAudioScene)scene {
    if (_scene == scene) return;
    _scene = scene;
    if (_core) PPAudioCoreSetScene(_core, (int)scene);
}

- (void)setIntensity:(PPAudioIntensity)intensity {
    if (_intensity == intensity) return;
    _intensity = intensity;
    if (_core) PPAudioCoreSetIntensity(_core, (int)intensity);
}

- (void)setPaused:(BOOL)paused {
    if (_paused == paused) return;
    _paused = paused;
    if (_core) PPAudioCoreSetPaused(_core, paused);
}

- (void)applyMasterVolume:(double)master music:(double)music sfx:(double)sfx muted:(BOOL)muted {
    _masterVolume = isfinite(master) ? PPClamp(master, 0.0, 1.0) : 0.8;
    _musicVolume = isfinite(music) ? PPClamp(music, 0.0, 1.0) : 0.8;
    _sfxVolume = isfinite(sfx) ? PPClamp(sfx, 0.0, 1.0) : 0.85;
    _muted = muted;
    [self applyVolumesToGraph];
}

- (void)applyVolumesToGraph {
    if (_core) {
        PPAudioCoreSetMasterGain(_core, _muted ? 0.0f : (float)_masterVolume);
    }
    _musicMixer.outputVolume = (float)(_musicVolume * 0.9);
    _sfxMixer.outputVolume = (float)(_sfxVolume * 0.95);
}

- (void)playSFX:(PPAudioSfxKind)kind param:(float)param {
    if (!_core || !_running || _muted || _masterVolume <= 0.0) return;
    PPAudioCorePushSfx(_core, (int)kind, param);
}

#pragma mark - Graph lifecycle

- (void)teardownGraph {
    // Stop first so no render callback can be using the core while it is freed.
    [_engine stop];
    if (_musicNode) [_engine detachNode:_musicNode];
    if (_sfxNode) [_engine detachNode:_sfxNode];
    if (_musicMixer) [_engine detachNode:_musicMixer];
    if (_sfxMixer) [_engine detachNode:_sfxMixer];
    _musicNode = nil;
    _sfxNode = nil;
    _musicMixer = nil;
    _sfxMixer = nil;
    PPAudioCoreDestroy(_core);
    _core = NULL;
    _running = NO;
    _sampleRate = 0.0;
}

- (BOOL)buildGraph {
    [self teardownGraph];

    AVAudioFormat *hardwareFormat = [_engine.outputNode outputFormatForBus:0];
    double sr = hardwareFormat ? hardwareFormat.sampleRate : 48000.0;
    if (!isfinite(sr) || sr < 8000.0 || sr > 192000.0) sr = 48000.0;

    PPAudioCore *core = PPAudioCoreCreate(sr);
    if (!core) {
        _statusMessage = @"Audio unavailable: could not allocate the synthesizer.";
        return NO;
    }
    _core = core;
    _sampleRate = sr;

    // Sync desired state before the first render callback runs.
    PPAudioCoreSetScene(core, (int)_scene);
    PPAudioCoreSetIntensity(core, (int)_intensity);
    PPAudioCoreSetPaused(core, _paused);
    PPAudioCoreSetMasterGain(core, _muted ? 0.0f : (float)_masterVolume);

    AVAudioFormat *format = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32
                                                               sampleRate:sr
                                                                 channels:2
                                                              interleaved:NO];
    if (!format) {
        [self teardownGraph];
        _statusMessage = @"Audio unavailable: unsupported output format.";
        return NO;
    }

    PPAudioCore *musicCore = core;
    PPAudioCore *sfxCore = core;
    AVAudioSourceNode *musicNode = [[AVAudioSourceNode alloc] initWithFormat:format
                                                                renderBlock:^OSStatus(BOOL *isSilence,
                                                                                      const AudioTimeStamp *timestamp,
                                                                                      AVAudioFrameCount frameCount,
                                                                                      AudioBufferList *outputData) {
        (void)timestamp;
        if (isSilence) *isSilence = NO;
        PPPullStereo(musicCore, YES, outputData, frameCount);
        return noErr;
    }];
    AVAudioSourceNode *sfxNode = [[AVAudioSourceNode alloc] initWithFormat:format
                                                              renderBlock:^OSStatus(BOOL *isSilence,
                                                                                    const AudioTimeStamp *timestamp,
                                                                                    AVAudioFrameCount frameCount,
                                                                                    AudioBufferList *outputData) {
        (void)timestamp;
        if (isSilence) *isSilence = NO;
        PPPullStereo(sfxCore, NO, outputData, frameCount);
        return noErr;
    }];
    AVAudioMixerNode *musicMixer = [[AVAudioMixerNode alloc] init];
    AVAudioMixerNode *sfxMixer = [[AVAudioMixerNode alloc] init];

    [_engine attachNode:musicNode];
    [_engine attachNode:sfxNode];
    [_engine attachNode:musicMixer];
    [_engine attachNode:sfxMixer];
    BOOL connected = [self connectNode:musicNode to:musicMixer format:format] &&
                     [self connectNode:sfxNode to:sfxMixer format:format] &&
                     [self connectNode:musicMixer to:_engine.mainMixerNode format:format] &&
                     [self connectNode:sfxMixer to:_engine.mainMixerNode format:format];
    if (!connected) {
        [self teardownGraph];
        _statusMessage = @"Audio unavailable: could not connect the audio graph.";
        return NO;
    }

    _musicNode = musicNode;
    _sfxNode = sfxNode;
    _musicMixer = musicMixer;
    _sfxMixer = sfxMixer;
    [self applyVolumesToGraph];
    return YES;
}

- (BOOL)connectNode:(AVAudioNode *)source to:(AVAudioNode *)destination format:(AVAudioFormat *)format {
    // macOS 27 added an error-returning variant; keep the deployment target at
    // macOS 14 by using the classic call on older systems.
    if (@available(macOS 27.0, *)) {
        NSError *error = nil;
        return [_engine connect:source to:destination format:format error:&error];
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    [_engine connect:source to:destination format:format];
#pragma clang diagnostic pop
    return YES;
}

- (void)startEngineIfNeeded {
    if (_running) return;
    if (!_musicNode) {
        if (![self buildGraph]) return;
    }
    [_engine prepare];
    NSError *error = nil;
    if (![_engine startAndReturnError:&error]) {
        _running = NO;
        NSString *reason = error.localizedDescription ?: @"unknown error";
        _statusMessage = [NSString stringWithFormat:@"Audio engine could not start (%@). The game will run silently.", reason];
        return;
    }
    _running = YES;
    _statusMessage = nil;
}

- (BOOL)start {
    [self startEngineIfNeeded];
    return _running;
}

- (void)stop {
    [_engine stop];
    _running = NO;
}

- (void)handleConfigurationChange:(NSNotification *)note {
    // Posted on an arbitrary thread when the output device or its format changes.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self->_observing) return;
        BOOL wasRunning = self->_running;
        [self teardownGraph];
        if (wasRunning) {
            // Give CoreAudio a beat to settle before rebuilding the graph.
            __weak PPAudioEngine *weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                PPAudioEngine *strongSelf = weakSelf;
                if (!strongSelf || !strongSelf->_observing || strongSelf->_running) return;
                [strongSelf startEngineIfNeeded];
            });
        }
    });
}

@end
