#import "PPAppStore.h"
#import <math.h>

static NSString *const kPPPrefix = @"com.pongpop.";
static NSString *const kPPCalibrationsKey = @"com.pongpop.cameraCalibrations";
NSNotificationName const PPAppStoreDidChangeNotification = @"PPAppStoreDidChangeNotification";

@implementation PPAppStore

- (void)notifyChanged {
    [[NSNotificationCenter defaultCenter] postNotificationName:PPAppStoreDidChangeNotification object:self];
}

+ (instancetype)standardStore {
    return [[PPAppStore alloc] initWithUserDefaults:[NSUserDefaults standardUserDefaults]];
}

- (instancetype)init {
    return [self initWithUserDefaults:[NSUserDefaults standardUserDefaults]];
}

- (instancetype)initWithUserDefaults:(NSUserDefaults *)defaults {
    self = [super init];
    if (self) {
        _defaults = defaults ?: [NSUserDefaults standardUserDefaults];
    }
    return self;
}

#pragma mark - Primitive readers

static double PPReadDouble(NSUserDefaults *d, NSString *key, double def, double lo, double hi) {
    id obj = [d objectForKey:key];
    if (![obj isKindOfClass:[NSNumber class]]) return def;
    double v = [obj doubleValue];
    if (!isfinite(v)) return def;
    return PPClamp(v, lo, hi);
}

static NSInteger PPReadInt(NSUserDefaults *d, NSString *key, NSInteger def, NSInteger lo, NSInteger hi) {
    id obj = [d objectForKey:key];
    if (![obj isKindOfClass:[NSNumber class]]) return def;
    double raw = [obj doubleValue];
    if (!isfinite(raw)) return def;
    long long v = (long long)llround(raw);
    if (v < lo) v = lo;
    if (v > hi) v = hi;
    return (NSInteger)v;
}

static BOOL PPReadBool(NSUserDefaults *d, NSString *key, BOOL def) {
    id obj = [d objectForKey:key];
    if (![obj isKindOfClass:[NSNumber class]]) return def;
    return [obj boolValue];
}

static NSString *PPKey(NSString *suffix) {
    return [kPPPrefix stringByAppendingString:suffix];
}

#pragma mark - Settings

- (NSInteger)controlSource {
    return PPReadInt(self.defaults, PPKey(@"setting.controlSource"), 0, 0, 2);
}
- (void)setControlSource:(NSInteger)v {
    v = MAX(0, MIN(2, v));
    [self.defaults setInteger:v forKey:PPKey(@"setting.controlSource")];
    [self notifyChanged];
}

- (PPDifficulty)difficulty {
    return (PPDifficulty)PPReadInt(self.defaults, PPKey(@"setting.difficulty"), PPDifficultyNormal, 0, 2);
}
- (void)setDifficulty:(PPDifficulty)v {
    NSInteger clamped = MAX(0, MIN(2, (NSInteger)v));
    [self.defaults setInteger:clamped forKey:PPKey(@"setting.difficulty")];
    [self notifyChanged];
}

- (double)masterVolume { return PPReadDouble(self.defaults, PPKey(@"setting.masterVolume"), 0.8, 0.0, 1.0); }
- (void)setMasterVolume:(double)v { [self.defaults setDouble:(isfinite(v) ? PPClamp(v, 0.0, 1.0) : 0.8) forKey:PPKey(@"setting.masterVolume")]; [self notifyChanged]; }

- (double)musicVolume { return PPReadDouble(self.defaults, PPKey(@"setting.musicVolume"), 0.8, 0.0, 1.0); }
- (void)setMusicVolume:(double)v { [self.defaults setDouble:(isfinite(v) ? PPClamp(v, 0.0, 1.0) : 0.8) forKey:PPKey(@"setting.musicVolume")]; [self notifyChanged]; }

- (double)sfxVolume { return PPReadDouble(self.defaults, PPKey(@"setting.sfxVolume"), 0.85, 0.0, 1.0); }
- (void)setSfxVolume:(double)v { [self.defaults setDouble:(isfinite(v) ? PPClamp(v, 0.0, 1.0) : 0.85) forKey:PPKey(@"setting.sfxVolume")]; [self notifyChanged]; }

- (BOOL)muted { return PPReadBool(self.defaults, PPKey(@"setting.muted"), NO); }
- (void)setMuted:(BOOL)v { [self.defaults setBool:v forKey:PPKey(@"setting.muted")]; [self notifyChanged]; }

- (BOOL)showTrackingPreview { return PPReadBool(self.defaults, PPKey(@"setting.showTrackingPreview"), NO); }
- (void)setShowTrackingPreview:(BOOL)v { [self.defaults setBool:v forKey:PPKey(@"setting.showTrackingPreview")]; [self notifyChanged]; }

- (NSInteger)reduceMotionMode {
    return PPReadInt(self.defaults, PPKey(@"setting.reduceMotionMode"), 0, 0, 2);
}
- (void)setReduceMotionMode:(NSInteger)v {
    [self.defaults setInteger:MAX(0, MIN(2, v)) forKey:PPKey(@"setting.reduceMotionMode")];
    [self notifyChanged];
}

- (NSString *)cameraDeviceID {
    id obj = [self.defaults objectForKey:PPKey(@"setting.cameraDeviceID")];
    if ([obj isKindOfClass:[NSString class]] && [(NSString *)obj length] > 0) return obj;
    return nil;
}
- (void)setCameraDeviceID:(NSString *)v {
    if (v.length > 0) {
        [self.defaults setObject:v forKey:PPKey(@"setting.cameraDeviceID")];
    } else {
        [self.defaults removeObjectForKey:PPKey(@"setting.cameraDeviceID")];
    }
    [self notifyChanged];
}

#pragma mark - Calibration

- (NSString *)calibrationKeyForDevice:(NSString *)deviceID {
    return (deviceID.length > 0) ? deviceID : @"default";
}

- (PPCalibration)calibrationForDeviceID:(NSString *)deviceID {
    NSDictionary *all = [self.defaults objectForKey:kPPCalibrationsKey];
    if (![all isKindOfClass:[NSDictionary class]]) return PPCalibrationDefault();
    NSDictionary *entry = all[[self calibrationKeyForDevice:deviceID]];
    if (![entry isKindOfClass:[NSDictionary class]]) return PPCalibrationDefault();
    id lx = entry[@"lowX"], hx = entry[@"highX"], ly = entry[@"lowY"], hy = entry[@"highY"];
    if (![lx isKindOfClass:[NSNumber class]] || ![hx isKindOfClass:[NSNumber class]] ||
        ![ly isKindOfClass:[NSNumber class]] || ![hy isKindOfClass:[NSNumber class]]) {
        return PPCalibrationDefault();
    }
    PPCalibration c;
    c.lowX = PPClamp([lx doubleValue], 0.0, 1.0);
    c.highX = PPClamp([hx doubleValue], 0.0, 1.0);
    c.lowY = PPClamp([ly doubleValue], 0.0, 1.0);
    c.highY = PPClamp([hy doubleValue], 0.0, 1.0);
    c.calibrated = YES;
    if (!isfinite(c.lowX) || !isfinite(c.highX) || !isfinite(c.lowY) || !isfinite(c.highY) ||
        (c.highX - c.lowX) < 0.05 || (c.highY - c.lowY) < 0.05) {
        return PPCalibrationDefault();
    }
    return c;
}

- (void)setCalibration:(PPCalibration)calibration forDeviceID:(NSString *)deviceID {
    NSMutableDictionary *all = [NSMutableDictionary dictionary];
    id existing = [self.defaults objectForKey:kPPCalibrationsKey];
    if ([existing isKindOfClass:[NSDictionary class]]) [all addEntriesFromDictionary:existing];
    if (!calibration.calibrated) {
        [all removeObjectForKey:[self calibrationKeyForDevice:deviceID]];
    } else {
        all[[self calibrationKeyForDevice:deviceID]] = @{
            @"lowX": @(PPClamp(calibration.lowX, 0.0, 1.0)),
            @"highX": @(PPClamp(calibration.highX, 0.0, 1.0)),
            @"lowY": @(PPClamp(calibration.lowY, 0.0, 1.0)),
            @"highY": @(PPClamp(calibration.highY, 0.0, 1.0)),
        };
    }
    [self.defaults setObject:all forKey:kPPCalibrationsKey];
    [self notifyChanged];
}

- (void)resetCalibrationForDeviceID:(NSString *)deviceID {
    [self setCalibration:PPCalibrationDefault() forDeviceID:deviceID];
}

#pragma mark - Classic records

- (NSString *)classicKey:(NSString *)metric difficulty:(PPDifficulty)d {
    return PPKey([NSString stringWithFormat:@"record.classic.%ld.%@", (long)d, metric]);
}

- (NSInteger)classicWinsForDifficulty:(PPDifficulty)difficulty {
    return PPReadInt(self.defaults, [self classicKey:@"wins" difficulty:difficulty], 0, 0, 1000000);
}
- (NSInteger)classicLossesForDifficulty:(PPDifficulty)difficulty {
    return PPReadInt(self.defaults, [self classicKey:@"losses" difficulty:difficulty], 0, 0, 1000000);
}
- (NSInteger)classicBestRallyForDifficulty:(PPDifficulty)difficulty {
    return PPReadInt(self.defaults, [self classicKey:@"bestRally" difficulty:difficulty], 0, 0, 1000000);
}
- (void)recordClassicWin:(BOOL)win rally:(NSInteger)rally difficulty:(PPDifficulty)difficulty {
    NSInteger wins = [self classicWinsForDifficulty:difficulty];
    NSInteger losses = [self classicLossesForDifficulty:difficulty];
    NSInteger best = [self classicBestRallyForDifficulty:difficulty];
    if (win) wins++; else losses++;
    if (rally > best) best = rally;
    [self.defaults setInteger:wins forKey:[self classicKey:@"wins" difficulty:difficulty]];
    [self.defaults setInteger:losses forKey:[self classicKey:@"losses" difficulty:difficulty]];
    [self.defaults setInteger:best forKey:[self classicKey:@"bestRally" difficulty:difficulty]];
    [self notifyChanged];
}

#pragma mark - Breakout records

- (NSInteger)breakoutBestScore {
    return PPReadInt(self.defaults, PPKey(@"record.breakout.bestScore"), 0, 0, 100000000);
}
- (NSInteger)breakoutBestLevel {
    return PPReadInt(self.defaults, PPKey(@"record.breakout.bestLevel"), 0, 0, 1000);
}
- (BOOL)recordBreakoutScore:(NSInteger)score level:(NSInteger)level {
    NSInteger previous = [self breakoutBestScore];
    NSInteger previousLevel = [self breakoutBestLevel];
    BOOL isNew = score > previous;
    if (score > previous) [self.defaults setInteger:score forKey:PPKey(@"record.breakout.bestScore")];
    if (level > previousLevel) [self.defaults setInteger:level forKey:PPKey(@"record.breakout.bestLevel")];
    [self notifyChanged];
    return isNew;
}

#pragma mark - Blitz records

- (NSString *)blitzKey:(NSString *)metric difficulty:(PPDifficulty)d {
    return PPKey([NSString stringWithFormat:@"record.blitz.%ld.%@", (long)d, metric]);
}
- (NSInteger)blitzBestScoreForDifficulty:(PPDifficulty)difficulty {
    return PPReadInt(self.defaults, [self blitzKey:@"bestScore" difficulty:difficulty], 0, 0, 100000000);
}
- (NSInteger)blitzBestComboForDifficulty:(PPDifficulty)difficulty {
    return PPReadInt(self.defaults, [self blitzKey:@"bestCombo" difficulty:difficulty], 0, 0, 1000000);
}
- (BOOL)recordBlitzScore:(NSInteger)score combo:(NSInteger)combo difficulty:(PPDifficulty)difficulty {
    NSInteger previousScore = [self blitzBestScoreForDifficulty:difficulty];
    NSInteger previousCombo = [self blitzBestComboForDifficulty:difficulty];
    BOOL isNew = score > previousScore;
    if (score > previousScore) [self.defaults setInteger:score forKey:[self blitzKey:@"bestScore" difficulty:difficulty]];
    if (combo > previousCombo) [self.defaults setInteger:combo forKey:[self blitzKey:@"bestCombo" difficulty:difficulty]];
    [self notifyChanged];
    return isNew;
}

#pragma mark - Reset

- (void)resetRecords {
    for (NSString *key in [self.defaults dictionaryRepresentation].allKeys) {
        if ([key hasPrefix:PPKey(@"record.")]) [self.defaults removeObjectForKey:key];
    }
    [self notifyChanged];
}

@end
