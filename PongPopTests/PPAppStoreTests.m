#import <XCTest/XCTest.h>
#import "PPAppStore.h"
#import "PPInputMath.h"
#import <math.h>

@interface PPAppStoreTests : XCTestCase
@property (nonatomic, copy) NSMutableArray<NSString *> *suites;
@end

@implementation PPAppStoreTests

- (void)setUp {
    [super setUp];
    _suites = [NSMutableArray array];
}

- (void)tearDown {
    for (NSString *suite in _suites) {
        [[NSUserDefaults standardUserDefaults] removePersistentDomainForName:suite];
    }
    _suites = nil;
    [super tearDown];
}

- (PPAppStore *)makeStore {
    return [self makeStoreWithDefaults:NULL];
}

- (PPAppStore *)makeStoreWithDefaults:(NSUserDefaults * __autoreleasing _Nullable * _Nullable)outDefaults {
    NSString *suite = [NSString stringWithFormat:@"com.pongpop.tests.%@", NSUUID.UUID.UUIDString];
    [self.suites addObject:suite];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    XCTAssertNotNil(defaults);
    [defaults removePersistentDomainForName:suite];
    if (outDefaults) *outDefaults = defaults;
    return [[PPAppStore alloc] initWithUserDefaults:defaults];
}

#pragma mark - Defaults and settings

- (void)testFreshStoreDefaults {
    PPAppStore *store = [self makeStore];
    XCTAssertEqual(store.controlSource, 0);
    XCTAssertEqual(store.difficulty, PPDifficultyNormal);
    XCTAssertEqualWithAccuracy(store.masterVolume, 0.8, 1e-12);
    XCTAssertEqualWithAccuracy(store.musicVolume, 0.8, 1e-12);
    XCTAssertEqualWithAccuracy(store.sfxVolume, 0.85, 1e-12);
    XCTAssertFalse(store.muted);
    XCTAssertFalse(store.showTrackingPreview);
    XCTAssertEqual(store.reduceMotionMode, 0);
    XCTAssertNil(store.cameraDeviceID);

    PPCalibration cal = [store calibrationForDeviceID:nil];
    XCTAssertFalse(cal.calibrated);
    XCTAssertEqualWithAccuracy(cal.lowX, PP_CALIBRATION_DEFAULT_LOW, 1e-12);
    XCTAssertEqualWithAccuracy(cal.highX, PP_CALIBRATION_DEFAULT_HIGH, 1e-12);
    XCTAssertEqualWithAccuracy(cal.lowY, PP_CALIBRATION_DEFAULT_LOW, 1e-12);
    XCTAssertEqualWithAccuracy(cal.highY, PP_CALIBRATION_DEFAULT_HIGH, 1e-12);

    for (NSInteger d = 0; d < 3; d++) {
        XCTAssertEqual([store classicWinsForDifficulty:(PPDifficulty)d], 0);
        XCTAssertEqual([store classicLossesForDifficulty:(PPDifficulty)d], 0);
        XCTAssertEqual([store classicBestRallyForDifficulty:(PPDifficulty)d], 0);
        XCTAssertEqual([store blitzBestScoreForDifficulty:(PPDifficulty)d], 0);
        XCTAssertEqual([store blitzBestComboForDifficulty:(PPDifficulty)d], 0);
    }
    XCTAssertEqual(store.breakoutBestScore, 0);
    XCTAssertEqual(store.breakoutBestLevel, 0);
}

- (void)testSettersPersistAcrossInstancesAndNotify {
    NSUserDefaults *defaults = nil;
    PPAppStore *store = [self makeStoreWithDefaults:&defaults];

    __block NSInteger notes = 0;
    __block id lastObject = nil;
    id token = [[NSNotificationCenter defaultCenter] addObserverForName:PPAppStoreDidChangeNotification
                                                                 object:nil
                                                                  queue:nil
                                                             usingBlock:^(NSNotification *n) {
        if (n.object == store) {
            notes++;
            lastObject = n.object;
        }
    }];

    store.controlSource = 2;
    store.difficulty = PPDifficultyHard;
    store.masterVolume = 0.42;
    store.musicVolume = 0.25;
    store.sfxVolume = 0.6;
    store.muted = YES;
    store.showTrackingPreview = YES;
    store.reduceMotionMode = 2;
    store.cameraDeviceID = @"dev-camera-A";

    XCTAssertEqual(notes, 9);
    XCTAssertTrue(lastObject == store);

    PPAppStore *reloaded = [[PPAppStore alloc] initWithUserDefaults:defaults];
    XCTAssertEqual(reloaded.controlSource, 2);
    XCTAssertEqual(reloaded.difficulty, PPDifficultyHard);
    XCTAssertEqualWithAccuracy(reloaded.masterVolume, 0.42, 1e-12);
    XCTAssertEqualWithAccuracy(reloaded.musicVolume, 0.25, 1e-12);
    XCTAssertEqualWithAccuracy(reloaded.sfxVolume, 0.6, 1e-12);
    XCTAssertTrue(reloaded.muted);
    XCTAssertTrue(reloaded.showTrackingPreview);
    XCTAssertEqual(reloaded.reduceMotionMode, 2);
    XCTAssertEqualObjects(reloaded.cameraDeviceID, @"dev-camera-A");

    // Clearing the camera choice removes it rather than storing an empty string.
    reloaded.cameraDeviceID = @"";
    XCTAssertNil(reloaded.cameraDeviceID);
    XCTAssertNil(store.cameraDeviceID);
    [defaults removeObjectForKey:@"com.pongpop.setting.cameraDeviceID"];
    XCTAssertNil([store cameraDeviceID]);

    [[NSNotificationCenter defaultCenter] removeObserver:token];
}

- (void)testSettersClampOutOfRangeAndNonFiniteValues {
    PPAppStore *store = [self makeStore];
    store.controlSource = 99;
    XCTAssertEqual(store.controlSource, 2);
    store.controlSource = -4;
    XCTAssertEqual(store.controlSource, 0);
    store.difficulty = (PPDifficulty)7;
    XCTAssertEqual(store.difficulty, PPDifficultyHard);
    store.difficulty = (PPDifficulty)-1;
    XCTAssertEqual(store.difficulty, PPDifficultyEasy);

    store.masterVolume = 1.5;
    XCTAssertEqualWithAccuracy(store.masterVolume, 1.0, 1e-12);
    store.masterVolume = -0.2;
    XCTAssertEqualWithAccuracy(store.masterVolume, 0.0, 1e-12);
    store.masterVolume = NAN;
    XCTAssertEqualWithAccuracy(store.masterVolume, 0.8, 1e-12);

    store.musicVolume = 2.0;
    XCTAssertEqualWithAccuracy(store.musicVolume, 1.0, 1e-12);
    store.musicVolume = -1.0;
    XCTAssertEqualWithAccuracy(store.musicVolume, 0.0, 1e-12);
    store.musicVolume = INFINITY;
    XCTAssertEqualWithAccuracy(store.musicVolume, 0.8, 1e-12);

    store.sfxVolume = 0.123;
    XCTAssertEqualWithAccuracy(store.sfxVolume, 0.123, 1e-12);
    store.sfxVolume = 7.0;
    XCTAssertEqualWithAccuracy(store.sfxVolume, 1.0, 1e-12);
    store.sfxVolume = NAN;
    XCTAssertEqualWithAccuracy(store.sfxVolume, 0.85, 1e-12);

    store.reduceMotionMode = 99;
    XCTAssertEqual(store.reduceMotionMode, 2);
    store.reduceMotionMode = -5;
    XCTAssertEqual(store.reduceMotionMode, 0);
}

- (void)testCorruptPreferencesFallBackSafely {
    NSUserDefaults *defaults = nil;
    PPAppStore *store = [self makeStoreWithDefaults:&defaults];
    (void)store;

    [defaults setObject:@"loud" forKey:@"com.pongpop.setting.masterVolume"];
    [defaults setObject:@(NAN) forKey:@"com.pongpop.setting.musicVolume"];
    [defaults setObject:@"not-a-number" forKey:@"com.pongpop.setting.sfxVolume"];
    [defaults setObject:@(-40) forKey:@"com.pongpop.setting.controlSource"];
    [defaults setObject:@(50) forKey:@"com.pongpop.setting.difficulty"];
    [defaults setObject:@(9) forKey:@"com.pongpop.setting.reduceMotionMode"];
    [defaults setObject:@(123) forKey:@"com.pongpop.setting.cameraDeviceID"];
    [defaults setObject:@(17) forKey:@"com.pongpop.setting.muted"];
    [defaults setObject:@"garbage" forKey:@"com.pongpop.cameraCalibrations"];
    [defaults setObject:@"not-an-int" forKey:@"com.pongpop.record.classic.1.wins"];
    [defaults setObject:@(-25) forKey:@"com.pongpop.record.classic.1.losses"];
    [defaults setObject:@(1e12) forKey:@"com.pongpop.record.breakout.bestLevel"];
    [defaults setObject:@(NAN) forKey:@"com.pongpop.record.blitz.2.bestScore"];

    PPAppStore *r = [[PPAppStore alloc] initWithUserDefaults:defaults];
    XCTAssertEqualWithAccuracy(r.masterVolume, 0.8, 1e-12);
    XCTAssertEqualWithAccuracy(r.musicVolume, 0.8, 1e-12);
    XCTAssertEqualWithAccuracy(r.sfxVolume, 0.85, 1e-12);
    XCTAssertEqual(r.controlSource, 0);
    XCTAssertEqual(r.difficulty, PPDifficultyHard);
    XCTAssertEqual(r.reduceMotionMode, 2);
    XCTAssertNil(r.cameraDeviceID);
    XCTAssertTrue(r.muted);
    XCTAssertFalse(r.showTrackingPreview);

    PPCalibration cal = [r calibrationForDeviceID:@"dev"];
    XCTAssertFalse(cal.calibrated);
    XCTAssertEqualWithAccuracy(cal.lowX, 0.15, 1e-12);
    XCTAssertEqualWithAccuracy(cal.highX, 0.85, 1e-12);

    XCTAssertEqual([r classicWinsForDifficulty:PPDifficultyNormal], 0);
    XCTAssertEqual([r classicLossesForDifficulty:PPDifficultyNormal], 0);
    XCTAssertEqual(r.breakoutBestLevel, 1000);
    XCTAssertEqual([r blitzBestScoreForDifficulty:PPDifficultyHard], 0);
}

#pragma mark - Calibration

- (void)testCalibrationPersistsPerDeviceAndResetsIndependently {
    NSUserDefaults *defaults = nil;
    PPAppStore *store = [self makeStoreWithDefaults:&defaults];
    PPCalibration custom;
    custom.lowX = 0.12; custom.highX = 0.91;
    custom.lowY = 0.22; custom.highY = 0.79;
    custom.calibrated = YES;

    __block NSInteger notes = 0;
    id token = [[NSNotificationCenter defaultCenter] addObserverForName:PPAppStoreDidChangeNotification
                                                                 object:store
                                                                  queue:nil
                                                             usingBlock:^(NSNotification *n) {
        (void)n;
        notes++;
    }];
    [store setCalibration:custom forDeviceID:@"dev-A"];
    [store setCalibration:custom forDeviceID:nil];
    XCTAssertEqual(notes, 2);
    [[NSNotificationCenter defaultCenter] removeObserver:token];

    PPAppStore *reloaded = [[PPAppStore alloc] initWithUserDefaults:defaults];
    PPCalibration a = [reloaded calibrationForDeviceID:@"dev-A"];
    XCTAssertTrue(a.calibrated);
    XCTAssertEqualWithAccuracy(a.lowX, 0.12, 1e-12);
    XCTAssertEqualWithAccuracy(a.highX, 0.91, 1e-12);
    XCTAssertEqualWithAccuracy(a.lowY, 0.22, 1e-12);
    XCTAssertEqualWithAccuracy(a.highY, 0.79, 1e-12);

    PPCalibration fallback = [reloaded calibrationForDeviceID:nil];
    XCTAssertTrue(fallback.calibrated);
    XCTAssertEqualWithAccuracy(fallback.lowX, 0.12, 1e-12);

    // Unrelated devices keep the default.
    PPCalibration b = [reloaded calibrationForDeviceID:@"dev-B"];
    XCTAssertFalse(b.calibrated);
    XCTAssertEqualWithAccuracy(b.lowX, 0.15, 1e-12);

    // A device with an invalid span reads back as uncalibrated defaults.
    PPCalibration thin;
    thin.lowX = 0.4; thin.highX = 0.44; thin.lowY = 0.2; thin.highY = 0.8;
    thin.calibrated = YES;
    [store setCalibration:thin forDeviceID:@"dev-thin"];
    PPCalibration thinRead = [store calibrationForDeviceID:@"dev-thin"];
    XCTAssertFalse(thinRead.calibrated);
    XCTAssertEqualWithAccuracy(thinRead.lowX, 0.15, 1e-12);
    XCTAssertEqualWithAccuracy(thinRead.highX, 0.85, 1e-12);

    // Non-finite values are rejected on read.
    PPCalibration nanCal;
    nanCal.lowX = NAN; nanCal.highX = 0.9; nanCal.lowY = 0.2; nanCal.highY = 0.8;
    nanCal.calibrated = YES;
    [store setCalibration:nanCal forDeviceID:@"dev-nan"];
    XCTAssertFalse([store calibrationForDeviceID:@"dev-nan"].calibrated);

    [store resetCalibrationForDeviceID:@"dev-A"];
    XCTAssertFalse([store calibrationForDeviceID:@"dev-A"].calibrated);
    // Resetting one device leaves the default entry and other devices intact.
    XCTAssertTrue([store calibrationForDeviceID:nil].calibrated);
    XCTAssertTrue([store calibrationForDeviceID:@"dev-B"].calibrated == NO);
}

- (void)testSettingUncalibratedRemovesEntryAndCorruptDictionaryIsIgnored {
    NSUserDefaults *defaults = nil;
    PPAppStore *store = [self makeStoreWithDefaults:&defaults];

    PPCalibration custom;
    custom.lowX = 0.1; custom.highX = 0.9; custom.lowY = 0.1; custom.highY = 0.9;
    custom.calibrated = YES;
    [store setCalibration:custom forDeviceID:@"cam1"];
    XCTAssertTrue([store calibrationForDeviceID:@"cam1"].calibrated);
    [store setCalibration:PPCalibrationDefault() forDeviceID:@"cam1"];
    XCTAssertFalse([store calibrationForDeviceID:@"cam1"].calibrated);

    // Stored values are clamped when written.
    PPCalibration wild;
    wild.lowX = -2.0; wild.highX = 5.0; wild.lowY = 0.0; wild.highY = 0.8;
    wild.calibrated = YES;
    [store setCalibration:wild forDeviceID:@"cam2"];
    PPCalibration read = [store calibrationForDeviceID:@"cam2"];
    XCTAssertTrue(read.calibrated);
    XCTAssertEqualWithAccuracy(read.lowX, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(read.highX, 1.0, 1e-12);

    // Hand-edited dictionary entries with missing/wrong fields fall back.
    [defaults setObject:@{ @"cam3": @{ @"lowX": @0.1, @"highX": @0.9 } }
                 forKey:@"com.pongpop.cameraCalibrations"];
    XCTAssertFalse([store calibrationForDeviceID:@"cam3"].calibrated);
    XCTAssertFalse([store calibrationForDeviceID:nil].calibrated);

    [defaults setObject:@{ @"cam4": @"oops" }
                 forKey:@"com.pongpop.cameraCalibrations"];
    XCTAssertFalse([store calibrationForDeviceID:@"cam4"].calibrated);
}

#pragma mark - Records

- (void)testClassicRecordsPerDifficultyAndPersistence {
    NSUserDefaults *defaults = nil;
    PPAppStore *store = [self makeStoreWithDefaults:&defaults];

    __block NSInteger notes = 0;
    id token = [[NSNotificationCenter defaultCenter] addObserverForName:PPAppStoreDidChangeNotification
                                                                 object:store
                                                                  queue:nil
                                                             usingBlock:^(NSNotification *n) {
        (void)n;
        notes++;
    }];
    [store recordClassicWin:YES rally:5 difficulty:PPDifficultyNormal];
    XCTAssertEqual(notes, 1);
    [store recordClassicWin:NO rally:2 difficulty:PPDifficultyEasy];
    [store recordClassicWin:NO rally:12 difficulty:PPDifficultyEasy];
    [store recordClassicWin:YES rally:3 difficulty:PPDifficultyEasy];
    [store recordClassicWin:YES rally:1 difficulty:PPDifficultyHard];
    XCTAssertEqual(notes, 5);
    [[NSNotificationCenter defaultCenter] removeObserver:token];

    PPAppStore *r = [[PPAppStore alloc] initWithUserDefaults:defaults];
    XCTAssertEqual([r classicWinsForDifficulty:PPDifficultyNormal], 1);
    XCTAssertEqual([r classicLossesForDifficulty:PPDifficultyNormal], 0);
    XCTAssertEqual([r classicBestRallyForDifficulty:PPDifficultyNormal], 5);

    XCTAssertEqual([r classicWinsForDifficulty:PPDifficultyEasy], 1);
    XCTAssertEqual([r classicLossesForDifficulty:PPDifficultyEasy], 2);
    XCTAssertEqual([r classicBestRallyForDifficulty:PPDifficultyEasy], 12);

    XCTAssertEqual([r classicWinsForDifficulty:PPDifficultyHard], 1);
    XCTAssertEqual([r classicLossesForDifficulty:PPDifficultyHard], 0);
    XCTAssertEqual([r classicBestRallyForDifficulty:PPDifficultyHard], 1);

    // A better rally on a loss still updates the best rally.
    [store recordClassicWin:NO rally:20 difficulty:PPDifficultyNormal];
    XCTAssertEqual([store classicBestRallyForDifficulty:PPDifficultyNormal], 20);
    XCTAssertEqual([store classicLossesForDifficulty:PPDifficultyNormal], 1);
    XCTAssertEqual([store classicWinsForDifficulty:PPDifficultyNormal], 1);
}

- (void)testBreakoutRecordsReturnWhetherScoreIsNewHigh {
    NSUserDefaults *defaults = nil;
    PPAppStore *store = [self makeStoreWithDefaults:&defaults];

    XCTAssertTrue([store recordBreakoutScore:100 level:1]);
    XCTAssertEqual(store.breakoutBestScore, 100);
    XCTAssertEqual(store.breakoutBestLevel, 1);

    // Lower score, higher level: not a new high score, but the level is kept.
    XCTAssertFalse([store recordBreakoutScore:80 level:2]);
    XCTAssertEqual(store.breakoutBestScore, 100);
    XCTAssertEqual(store.breakoutBestLevel, 2);

    // Ties are not new high scores.
    XCTAssertFalse([store recordBreakoutScore:100 level:1]);
    XCTAssertEqual(store.breakoutBestScore, 100);
    XCTAssertEqual(store.breakoutBestLevel, 2);

    XCTAssertTrue([store recordBreakoutScore:250 level:1]);
    XCTAssertEqual(store.breakoutBestScore, 250);
    XCTAssertEqual(store.breakoutBestLevel, 2);

    XCTAssertFalse([store recordBreakoutScore:-10 level:-3]);
    XCTAssertEqual(store.breakoutBestScore, 250);
    XCTAssertEqual(store.breakoutBestLevel, 2);

    XCTAssertTrue([store recordBreakoutScore:251 level:3]);
    XCTAssertEqual(store.breakoutBestLevel, 3);

    PPAppStore *reloaded = [[PPAppStore alloc] initWithUserDefaults:defaults];
    XCTAssertEqual(reloaded.breakoutBestScore, 251);
    XCTAssertEqual(reloaded.breakoutBestLevel, 3);
}

- (void)testBlitzRecordsPerDifficultyAndComboTracking {
    NSUserDefaults *defaults = nil;
    PPAppStore *store = [self makeStoreWithDefaults:&defaults];

    XCTAssertTrue([store recordBlitzScore:500 combo:4 difficulty:PPDifficultyNormal]);
    XCTAssertEqual([store blitzBestScoreForDifficulty:PPDifficultyNormal], 500);
    XCTAssertEqual([store blitzBestComboForDifficulty:PPDifficultyNormal], 4);

    XCTAssertTrue([store recordBlitzScore:300 combo:9 difficulty:PPDifficultyHard]);
    XCTAssertEqual([store blitzBestScoreForDifficulty:PPDifficultyHard], 300);
    XCTAssertEqual([store blitzBestComboForDifficulty:PPDifficultyHard], 9);
    XCTAssertEqual([store blitzBestScoreForDifficulty:PPDifficultyNormal], 500);

    // Equal score, larger combo: score is not new, combo still improves.
    XCTAssertFalse([store recordBlitzScore:500 combo:6 difficulty:PPDifficultyNormal]);
    XCTAssertEqual([store blitzBestScoreForDifficulty:PPDifficultyNormal], 500);
    XCTAssertEqual([store blitzBestComboForDifficulty:PPDifficultyNormal], 6);

    // New score with lower combo keeps the best combo.
    XCTAssertTrue([store recordBlitzScore:700 combo:2 difficulty:PPDifficultyNormal]);
    XCTAssertEqual([store blitzBestScoreForDifficulty:PPDifficultyNormal], 700);
    XCTAssertEqual([store blitzBestComboForDifficulty:PPDifficultyNormal], 6);

    // Lower score, higher combo: not a new score, combo updates.
    XCTAssertFalse([store recordBlitzScore:650 combo:11 difficulty:PPDifficultyNormal]);
    XCTAssertEqual([store blitzBestScoreForDifficulty:PPDifficultyNormal], 700);
    XCTAssertEqual([store blitzBestComboForDifficulty:PPDifficultyNormal], 11);

    XCTAssertEqual([store blitzBestScoreForDifficulty:PPDifficultyEasy], 0);
    XCTAssertEqual([store blitzBestComboForDifficulty:PPDifficultyEasy], 0);

    PPAppStore *reloaded = [[PPAppStore alloc] initWithUserDefaults:defaults];
    XCTAssertEqual([reloaded blitzBestScoreForDifficulty:PPDifficultyNormal], 700);
    XCTAssertEqual([reloaded blitzBestComboForDifficulty:PPDifficultyNormal], 11);
    XCTAssertEqual([reloaded blitzBestScoreForDifficulty:PPDifficultyHard], 300);
    XCTAssertEqual([reloaded blitzBestComboForDifficulty:PPDifficultyHard], 9);
}

- (void)testResetRecordsKeepsSettingsAndCalibration {
    NSUserDefaults *defaults = nil;
    PPAppStore *store = [self makeStoreWithDefaults:&defaults];

    store.controlSource = 1;
    store.difficulty = PPDifficultyHard;
    store.masterVolume = 0.33;
    store.musicVolume = 0.44;
    store.sfxVolume = 0.55;
    store.muted = YES;
    store.showTrackingPreview = YES;
    store.reduceMotionMode = 1;
    store.cameraDeviceID = @"dev-X";
    PPCalibration cal;
    cal.lowX = 0.11; cal.highX = 0.92; cal.lowY = 0.21; cal.highY = 0.83;
    cal.calibrated = YES;
    [store setCalibration:cal forDeviceID:@"dev-X"];

    for (NSInteger d = 0; d < 3; d++) {
        [store recordClassicWin:YES rally:4 + d difficulty:(PPDifficulty)d];
        [store recordBlitzScore:100 * (d + 1) combo:2 + d difficulty:(PPDifficulty)d];
    }
    [store recordBreakoutScore:1234 level:3];

    __block NSInteger notes = 0;
    id token = [[NSNotificationCenter defaultCenter] addObserverForName:PPAppStoreDidChangeNotification
                                                                 object:store
                                                                  queue:nil
                                                             usingBlock:^(NSNotification *n) {
        (void)n;
        notes++;
    }];
    [store resetRecords];
    XCTAssertEqual(notes, 1);
    [[NSNotificationCenter defaultCenter] removeObserver:token];

    for (NSInteger d = 0; d < 3; d++) {
        XCTAssertEqual([store classicWinsForDifficulty:(PPDifficulty)d], 0);
        XCTAssertEqual([store classicLossesForDifficulty:(PPDifficulty)d], 0);
        XCTAssertEqual([store classicBestRallyForDifficulty:(PPDifficulty)d], 0);
        XCTAssertEqual([store blitzBestScoreForDifficulty:(PPDifficulty)d], 0);
        XCTAssertEqual([store blitzBestComboForDifficulty:(PPDifficulty)d], 0);
    }
    XCTAssertEqual(store.breakoutBestScore, 0);
    XCTAssertEqual(store.breakoutBestLevel, 0);

    XCTAssertEqual(store.controlSource, 1);
    XCTAssertEqual(store.difficulty, PPDifficultyHard);
    XCTAssertEqualWithAccuracy(store.masterVolume, 0.33, 1e-12);
    XCTAssertEqualWithAccuracy(store.musicVolume, 0.44, 1e-12);
    XCTAssertEqualWithAccuracy(store.sfxVolume, 0.55, 1e-12);
    XCTAssertTrue(store.muted);
    XCTAssertTrue(store.showTrackingPreview);
    XCTAssertEqual(store.reduceMotionMode, 1);
    XCTAssertEqualObjects(store.cameraDeviceID, @"dev-X");
    PPCalibration calAfter = [store calibrationForDeviceID:@"dev-X"];
    XCTAssertTrue(calAfter.calibrated);
    XCTAssertEqualWithAccuracy(calAfter.lowX, 0.11, 1e-12);

    // No record.* keys remain in the persisted domain.
    for (NSString *key in [defaults dictionaryRepresentation].allKeys) {
        XCTAssertFalse([key hasPrefix:@"com.pongpop.record."], @"Unexpected record key %@", key);
    }
}

- (void)testStandardStoreAndNotificationName {
    XCTAssertEqualObjects(PPAppStoreDidChangeNotification, @"PPAppStoreDidChangeNotification");
    PPAppStore *standard = [PPAppStore standardStore];
    XCTAssertTrue(standard.defaults == [NSUserDefaults standardUserDefaults]);
}

@end
