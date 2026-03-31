#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#pragma mark - One Euro filter

typedef struct {
    double minCutoff;
    double beta;
    double dCutoff;
    BOOL initialized;
    double prevRaw;
    double prevFiltered;
    double prevDxFiltered;
    double lastTime;
} PPOneEuroFilter;

void PPOneEuroFilterInit(PPOneEuroFilter *f, double minCutoff, double beta, double dCutoff);
void PPOneEuroFilterReset(PPOneEuroFilter *f);
/// Timestamp is in seconds and must be monotonic for the stream.
double PPOneEuroFilterApply(PPOneEuroFilter *f, double value, double timestamp);

#pragma mark - Axis mapping and calibration

#define PP_CALIBRATION_DEFAULT_LOW 0.15
#define PP_CALIBRATION_DEFAULT_HIGH 0.85
#define PP_CALIBRATION_MIN_SPAN 0.15

typedef struct {
    double lowX;
    double highX;
    double lowY;
    double highY;
    BOOL calibrated;
} PPCalibration;

PPCalibration PPCalibrationDefault(void);
/// Maps raw in [low, high] into [0, 1], clamped. Returns 0.5 if range is invalid.
double PPAxisMap(double raw, double low, double high);
/// Computes 5th/95th percentile bounds for both axes. Returns YES and fills out
/// when both spans are usable; otherwise writes defaults and returns NO.
BOOL PPCalibrationFromSamples(const double *xs, const double *ys, size_t count, PPCalibration *out);

#pragma mark - Full-hand anchor

#define PP_HAND_MIN_CONFIDENCE 0.3
#define PP_HAND_ANCHOR_MIN_POINTS 4

/// A single detected hand landmark in normalized camera coordinates.
typedef struct {
    double x;
    double y;
    double confidence;
} PPHandPoint;

typedef struct {
    double x;
    double y;
    double confidence;
    BOOL valid;
} PPHandAnchor;

/// Computes a confidence-weighted centroid across a whole hand's landmarks.
/// Points with non-finite coordinates/confidence, non-positive confidence, or
/// confidence below `minConfidence` are ignored; a non-finite threshold falls
/// back to PP_HAND_MIN_CONFIDENCE and a finite threshold is clamped to [0, 1].
/// Returns a valid anchor with the mean confidence of the included landmarks
/// when at least PP_HAND_ANCHOR_MIN_POINTS qualify; otherwise returns the
/// neutral invalid anchor (0.5, 0.5, confidence 0, valid NO).
PPHandAnchor PPHandAnchorFromPoints(const PPHandPoint *points, size_t count, double minConfidence);

#pragma mark - Camera hand-loss state machine

#define PP_HAND_WARNING_SECONDS 0.25
#define PP_HAND_LOST_SECONDS 2.0

typedef NS_ENUM(NSInteger, PPHandLossStatus) {
    PPHandLossStatusActive = 0,
    PPHandLossStatusWarning = 1,
    PPHandLossStatusLost = 2,
};

typedef struct {
    double sinceTracked;
    BOOL everTracked;
} PPHandLossState;

void PPHandLossReset(PPHandLossState *s);
PPHandLossStatus PPHandLossStep(PPHandLossState *s, BOOL tracked, double dt);

NS_ASSUME_NONNULL_END
