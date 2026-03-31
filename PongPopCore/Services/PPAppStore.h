#import <Foundation/Foundation.h>
#import "PPGameTypes.h"
#import "PPInputMath.h"

NS_ASSUME_NONNULL_BEGIN

/// Posted on the main thread whenever a setting, calibration or record changes.
extern NSNotificationName const PPAppStoreDidChangeNotification;

/// Versioned local persistence for settings, per-device camera calibration and
/// high-score records. Uses an injectable NSUserDefaults suite for tests.
@interface PPAppStore : NSObject

- (instancetype)initWithUserDefaults:(NSUserDefaults *)defaults NS_DESIGNATED_INITIALIZER;
+ (instancetype)standardStore;

@property (nonatomic, strong, readonly) NSUserDefaults *defaults;

#pragma mark Settings

/// 0 = Keyboard, 1 = Mouse, 2 = Camera.
@property (nonatomic) NSInteger controlSource;
@property (nonatomic) PPDifficulty difficulty;
@property (nonatomic) double masterVolume; // 0...1, default 0.8
@property (nonatomic) double musicVolume;  // 0...1, default 0.8
@property (nonatomic) double sfxVolume;    // 0...1, default 0.85
@property (nonatomic) BOOL muted;
@property (nonatomic) BOOL showTrackingPreview;
/// 0 = Follow System, 1 = Always On, 2 = Off.
@property (nonatomic) NSInteger reduceMotionMode;
@property (nonatomic, copy, nullable) NSString *cameraDeviceID;

- (PPCalibration)calibrationForDeviceID:(nullable NSString *)deviceID;
- (void)setCalibration:(PPCalibration)calibration forDeviceID:(nullable NSString *)deviceID;
- (void)resetCalibrationForDeviceID:(nullable NSString *)deviceID;

#pragma mark Classic records

- (NSInteger)classicWinsForDifficulty:(PPDifficulty)difficulty;
- (NSInteger)classicLossesForDifficulty:(PPDifficulty)difficulty;
- (NSInteger)classicBestRallyForDifficulty:(PPDifficulty)difficulty;
- (void)recordClassicWin:(BOOL)win rally:(NSInteger)rally difficulty:(PPDifficulty)difficulty;

#pragma mark Breakout records

- (NSInteger)breakoutBestScore;
- (NSInteger)breakoutBestLevel;
/// Returns YES when the score is a new high score.
- (BOOL)recordBreakoutScore:(NSInteger)score level:(NSInteger)level;

#pragma mark Blitz records

- (NSInteger)blitzBestScoreForDifficulty:(PPDifficulty)difficulty;
- (NSInteger)blitzBestComboForDifficulty:(PPDifficulty)difficulty;
/// Returns YES when the score is a new high score.
- (BOOL)recordBlitzScore:(NSInteger)score combo:(NSInteger)combo difficulty:(PPDifficulty)difficulty;

/// Removes only records; all settings and calibration survive.
- (void)resetRecords;

@end

NS_ASSUME_NONNULL_END
