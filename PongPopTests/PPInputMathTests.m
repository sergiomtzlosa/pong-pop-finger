#import <XCTest/XCTest.h>
#import "PPInputMath.h"
#import <math.h>

@interface PPInputMathTests : XCTestCase
@end

@implementation PPInputMathTests

#pragma mark - One Euro

- (void)testOneEuroFirstSamplePassesThroughAndDuplicateTimestampHolds {
    PPOneEuroFilter f;
    PPOneEuroFilterInit(&f, 1.5, 0.45, 1.0);
    double first = PPOneEuroFilterApply(&f, 0.37, 10.0);
    XCTAssertEqualWithAccuracy(first, 0.37, 1e-12);
    XCTAssertTrue(f.initialized);
    double duplicate = PPOneEuroFilterApply(&f, 0.99, 10.0);
    XCTAssertEqualWithAccuracy(duplicate, first, 1e-12);
    double outOfOrder = PPOneEuroFilterApply(&f, 0.99, 9.5);
    XCTAssertEqualWithAccuracy(outOfOrder, first, 1e-12);
}

- (void)testOneEuroReducesJitterOnNoisyConstantSignal {
    PPOneEuroFilter filtered;
    PPOneEuroFilterInit(&filtered, 1.2, 0.08, 1.0);
    const double dt = 1.0 / 30.0;
    const NSUInteger warmup = 45;
    const NSUInteger samples = 240;
    double rawSum = 0.0, rawSq = 0.0, filtSum = 0.0, filtSq = 0.0;
    uint64_t rng = 0x1234567ULL;
    for (NSUInteger i = 0; i < warmup + samples; i++) {
        rng = rng * 6364136223846793005ULL + 1442695040888963407ULL;
        double noise = ((double)((rng >> 33) & 0xFFFFFF) / (double)0xFFFFFF - 0.5) * 0.12;
        double raw = 0.5 + noise;
        double out = PPOneEuroFilterApply(&filtered, raw, (double)i * dt);
        XCTAssertTrue(isfinite(out));
        if (i >= warmup) {
            rawSum += raw; rawSq += raw * raw;
            filtSum += out; filtSq += out * out;
        }
    }
    double rawMean = rawSum / (double)samples;
    double filtMean = filtSum / (double)samples;
    double rawVar = rawSq / (double)samples - rawMean * rawMean;
    double filtVar = filtSq / (double)samples - filtMean * filtMean;
    XCTAssertGreaterThan(rawVar, 0.0004);
    XCTAssertLessThan(filtVar, rawVar * 0.5, @"One Euro should visibly smooth resting jitter");
    XCTAssertEqualWithAccuracy(filtMean, 0.5, 0.02);
}

- (void)testOneEuroTracksFastStepWithLowLagAtHighBeta {
    PPOneEuroFilter f;
    PPOneEuroFilterInit(&f, 1.5, 0.45, 1.0);
    const double dt = 1.0 / 30.0;
    double t = 0.0;
    for (int i = 0; i < 30; i++) {
        double out = PPOneEuroFilterApply(&f, 0.0, t);
        XCTAssertEqualWithAccuracy(out, 0.0, 1e-12);
        t += dt;
    }
    double out = 0.0;
    double previous = 0.0;
    for (int i = 0; i < 30; i++) {
        out = PPOneEuroFilterApply(&f, 1.0, t);
        XCTAssertGreaterThanOrEqual(out, previous - 1e-12);
        XCTAssertLessThanOrEqual(out, 1.0 + 1e-12);
        previous = out;
        t += dt;
    }
    XCTAssertGreaterThan(out, 0.95, @"Adaptive cutoff should keep up with a fast sweep");
    XCTAssertLessThan(out, 1.0);
}

- (void)testOneEuroHandlesLargeTimestampGapsAndInvalidParameters {
    PPOneEuroFilter f;
    PPOneEuroFilterInit(&f, -1.0, -3.0, -2.0);
    XCTAssertGreaterThan(f.minCutoff, 0.0);
    XCTAssertGreaterThanOrEqual(f.beta, 0.0);
    XCTAssertGreaterThan(f.dCutoff, 0.0);
    PPOneEuroFilterApply(&f, 0.2, 0.0);
    double jumped = PPOneEuroFilterApply(&f, 0.9, 5.0);
    XCTAssertTrue(isfinite(jumped));
    XCTAssertGreaterThan(jumped, 0.2);
    XCTAssertLessThanOrEqual(jumped, 0.9);
    XCTAssertNil((id)nil);
}

- (void)testOneEuroRejectsNonFiniteParametersValuesAndTimestamps {
    PPOneEuroFilter f;
    PPOneEuroFilterInit(&f, NAN, INFINITY, -INFINITY);
    XCTAssertTrue(isfinite(f.minCutoff) && f.minCutoff > 0.0);
    XCTAssertTrue(isfinite(f.beta) && f.beta >= 0.0);
    XCTAssertTrue(isfinite(f.dCutoff) && f.dCutoff > 0.0);

    double first = PPOneEuroFilterApply(&f, 0.42, 1.0);
    XCTAssertEqualWithAccuracy(first, 0.42, 1e-12);
    // Non-finite values/timestamps hold the last valid output and never poison state.
    XCTAssertEqualWithAccuracy(PPOneEuroFilterApply(&f, NAN, 1.1), 0.42, 1e-12);
    XCTAssertEqualWithAccuracy(PPOneEuroFilterApply(&f, INFINITY, 1.2), 0.42, 1e-12);
    XCTAssertEqualWithAccuracy(PPOneEuroFilterApply(&f, -INFINITY, 1.3), 0.42, 1e-12);
    XCTAssertEqualWithAccuracy(PPOneEuroFilterApply(&f, 0.99, NAN), 0.42, 1e-12);
    XCTAssertEqualWithAccuracy(PPOneEuroFilterApply(&f, 0.99, INFINITY), 0.42, 1e-12);
    XCTAssertTrue(f.initialized);
    XCTAssertTrue(isfinite(f.prevRaw) && isfinite(f.prevFiltered) &&
                  isfinite(f.prevDxFiltered) && isfinite(f.lastTime));

    double next = PPOneEuroFilterApply(&f, 0.62, 1.3);
    XCTAssertTrue(isfinite(next));
    XCTAssertGreaterThan(next, 0.42);
    XCTAssertLessThanOrEqual(next, 0.62);

    // Null filter returns the finite input (or neutral 0.5 for non-finite).
    XCTAssertEqualWithAccuracy(PPOneEuroFilterApply(NULL, 0.37, 0.0), 0.37, 1e-12);
    XCTAssertEqualWithAccuracy(PPOneEuroFilterApply(NULL, NAN, 0.0), 0.5, 1e-12);
}

- (void)testOneEuroRecoversFromPoisonedFilterState {
    PPOneEuroFilter f;
    PPOneEuroFilterInit(&f, 1.5, 0.45, 1.0);
    XCTAssertEqualWithAccuracy(PPOneEuroFilterApply(&f, 0.5, 1.0), 0.5, 1e-12);

    f.prevFiltered = NAN;
    f.prevRaw = INFINITY;
    f.prevDxFiltered = NAN;
    f.lastTime = NAN;
    double recovered = PPOneEuroFilterApply(&f, 0.8, 2.0);
    XCTAssertTrue(isfinite(recovered));
    XCTAssertEqualWithAccuracy(recovered, 0.8, 1e-12, @"Poisoned state should reset to a fresh first sample");
    XCTAssertTrue(f.initialized);
    XCTAssertTrue(isfinite(f.prevRaw) && isfinite(f.prevFiltered) &&
                  isfinite(f.prevDxFiltered) && isfinite(f.lastTime));

    double after = PPOneEuroFilterApply(&f, 0.2, 2.1);
    XCTAssertTrue(isfinite(after));
    XCTAssertLessThan(after, 0.8);
    XCTAssertGreaterThanOrEqual(after, 0.2);
}

#pragma mark - Axis mapping

- (void)testAxisMapEndpointsMidpointAndClamping {
    XCTAssertEqualWithAccuracy(PPAxisMap(0.15, 0.15, 0.85), 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(PPAxisMap(0.50, 0.15, 0.85), 0.5, 1e-12);
    XCTAssertEqualWithAccuracy(PPAxisMap(0.85, 0.15, 0.85), 1.0, 1e-12);
    XCTAssertEqualWithAccuracy(PPAxisMap(0.02, 0.15, 0.85), 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(PPAxisMap(0.99, 0.15, 0.85), 1.0, 1e-12);
    XCTAssertEqualWithAccuracy(PPAxisMap(0.325, 0.15, 0.85), 0.25, 1e-12);
    XCTAssertEqualWithAccuracy(PPAxisMap(0.675, 0.15, 0.85), 0.75, 1e-12);
}

- (void)testAxisMapEdgeAndInvalidRanges {
    XCTAssertEqualWithAccuracy(PPAxisMap(0.5, 0.5, 0.5), 0.5, 1e-12);
    XCTAssertEqualWithAccuracy(PPAxisMap(0.8, 0.9, 0.1), 0.5, 1e-12);
    XCTAssertEqualWithAccuracy(PPAxisMap(NAN, 0.15, 0.85), 0.5, 1e-12);
    XCTAssertEqualWithAccuracy(PPAxisMap(0.5, NAN, 0.85), 0.5, 1e-12);
    XCTAssertEqualWithAccuracy(PPAxisMap(0.5, 0.15, INFINITY), 0.5, 1e-12);
    // Narrow but valid ranges still map linearly and clamp outliers.
    XCTAssertEqualWithAccuracy(PPAxisMap(0.55, 0.5, 0.6), 0.5, 1e-12);
    XCTAssertEqualWithAccuracy(PPAxisMap(2.0, 0.5, 0.6), 1.0, 1e-12);
    XCTAssertEqualWithAccuracy(PPAxisMap(-2.0, 0.5, 0.6), 0.0, 1e-12);
}

#pragma mark - Calibration

- (void)testDefaultCalibrationIsUncalibratedFifteenToEightyFive {
    PPCalibration c = PPCalibrationDefault();
    XCTAssertEqualWithAccuracy(c.lowX, 0.15, 1e-12);
    XCTAssertEqualWithAccuracy(c.highX, 0.85, 1e-12);
    XCTAssertEqualWithAccuracy(c.lowY, 0.15, 1e-12);
    XCTAssertEqualWithAccuracy(c.highY, 0.85, 1e-12);
    XCTAssertFalse(c.calibrated);
}

- (void)testCalibrationFromUniformSweepUsesFifthAndNinetyFifthPercentiles {
    enum { N = 101 };
    double xs[N], ys[N];
    for (int i = 0; i < N; i++) {
        xs[i] = (double)i / 100.0;
        ys[i] = 1.0 - (double)i / 100.0;
    }
    PPCalibration out = PPCalibrationDefault();
    XCTAssertTrue(PPCalibrationFromSamples(xs, ys, N, &out));
    XCTAssertTrue(out.calibrated);
    XCTAssertEqualWithAccuracy(out.lowX, 0.05, 1e-9);
    XCTAssertEqualWithAccuracy(out.highX, 0.95, 1e-9);
    XCTAssertEqualWithAccuracy(out.lowY, 0.05, 1e-9);
    XCTAssertEqualWithAccuracy(out.highY, 0.95, 1e-9);
}

- (void)testCalibrationRejectsNarrowSpanAndSmallSamples {
    enum { N = 101 };
    double xs[N], ys[N];
    for (int i = 0; i < N; i++) {
        xs[i] = 0.45 + 0.05 * (double)i / 100.0; // span 0.05, below minimum
        ys[i] = 0.2 + 0.7 * (double)i / 100.0;
    }
    PPCalibration out;
    out.lowX = 9; out.highX = 9; out.calibrated = YES;
    XCTAssertFalse(PPCalibrationFromSamples(xs, ys, N, &out));
    XCTAssertFalse(out.calibrated);
    XCTAssertEqualWithAccuracy(out.lowX, 0.15, 1e-12);
    XCTAssertEqualWithAccuracy(out.highX, 0.85, 1e-12);
    XCTAssertEqualWithAccuracy(out.lowY, 0.15, 1e-12);
    XCTAssertEqualWithAccuracy(out.highY, 0.85, 1e-12);

    // Just enough span on X but not Y.
    for (int i = 0; i < N; i++) {
        xs[i] = 0.1 + 0.8 * (double)i / 100.0;
        ys[i] = 0.50 + 0.10 * (double)i / 100.0; // 5..95 span ~0.09
    }
    XCTAssertFalse(PPCalibrationFromSamples(xs, ys, N, &out));
    XCTAssertFalse(out.calibrated);

    // Too few samples / null buffers.
    XCTAssertFalse(PPCalibrationFromSamples(xs, ys, 7, &out));
    XCTAssertFalse(PPCalibrationFromSamples(NULL, ys, N, &out));
    XCTAssertFalse(PPCalibrationFromSamples(xs, ys, N, NULL));
    XCTAssertFalse(out.calibrated);
}

- (void)testCalibrationClampsOutliersToUnitInterval {
    enum { N = 21 };
    double xs[N], ys[N];
    for (int i = 0; i < N; i++) {
        xs[i] = -0.5 + 2.0 * (double)i / 20.0;
        ys[i] = 1.5 - 2.0 * (double)i / 20.0;
    }
    PPCalibration out;
    XCTAssertTrue(PPCalibrationFromSamples(xs, ys, N, &out));
    XCTAssertTrue(out.calibrated);
    XCTAssertGreaterThanOrEqual(out.lowX, 0.0);
    XCTAssertLessThanOrEqual(out.highX, 1.0);
    XCTAssertGreaterThanOrEqual(out.lowY, 0.0);
    XCTAssertLessThanOrEqual(out.highY, 1.0);
    XCTAssertGreaterThanOrEqual(out.highX - out.lowX, PP_CALIBRATION_MIN_SPAN);
    XCTAssertGreaterThanOrEqual(out.highY - out.lowY, PP_CALIBRATION_MIN_SPAN);
}

- (void)testCalibrationFiltersNonFinitePairsBeforePercentiles {
    enum { VALID = 9, EXTRA = 6, N = VALID + EXTRA };
    double xs[N], ys[N];
    for (int i = 0; i < VALID; i++) {
        xs[i] = 0.10 + 0.80 * (double)i / (double)(VALID - 1);
        ys[i] = 0.90 - 0.80 * (double)i / (double)(VALID - 1);
    }
    xs[9] = NAN; ys[9] = 0.5;
    xs[10] = 0.5; ys[10] = INFINITY;
    xs[11] = -INFINITY; ys[11] = -INFINITY;
    xs[12] = NAN; ys[12] = NAN;
    xs[13] = 0.5; ys[13] = NAN;
    xs[14] = INFINITY; ys[14] = 0.5;

    PPCalibration out;
    XCTAssertTrue(PPCalibrationFromSamples(xs, ys, N, &out));
    XCTAssertTrue(out.calibrated);
    // Only the 9 finite pairs feed the 5th/95th percentiles: 0.14..0.86.
    XCTAssertEqualWithAccuracy(out.lowX, 0.14, 1e-9);
    XCTAssertEqualWithAccuracy(out.highX, 0.86, 1e-9);
    XCTAssertEqualWithAccuracy(out.lowY, 0.14, 1e-9);
    XCTAssertEqualWithAccuracy(out.highY, 0.86, 1e-9);
}

- (void)testCalibrationRequiresEightValidPairsAndRejectsInvalidOnly {
    // Exactly 8 finite sweep pairs suffice.
    enum { N = 8 };
    double xs[N], ys[N];
    for (int i = 0; i < N; i++) {
        xs[i] = 0.10 + 0.80 * (double)i / (double)(N - 1);
        ys[i] = 0.90 - 0.80 * (double)i / (double)(N - 1);
    }
    PPCalibration out;
    XCTAssertTrue(PPCalibrationFromSamples(xs, ys, N, &out));
    XCTAssertTrue(out.calibrated);
    XCTAssertEqualWithAccuracy(out.lowX, 0.14, 1e-9);
    XCTAssertEqualWithAccuracy(out.highX, 0.86, 1e-9);

    // Seven valid pairs plus one non-finite entry still counts only 7 valid.
    enum { M = 8 };
    double xs2[M], ys2[M];
    for (int i = 0; i < 7; i++) {
        xs2[i] = 0.10 + 0.80 * (double)i / 6.0;
        ys2[i] = 0.90 - 0.80 * (double)i / 6.0;
    }
    xs2[7] = NAN;
    ys2[7] = 0.5;
    XCTAssertFalse(PPCalibrationFromSamples(xs2, ys2, M, &out));
    XCTAssertFalse(out.calibrated);
    XCTAssertEqualWithAccuracy(out.lowX, 0.15, 1e-12);
    XCTAssertEqualWithAccuracy(out.highX, 0.85, 1e-12);
    XCTAssertEqualWithAccuracy(out.lowY, 0.15, 1e-12);
    XCTAssertEqualWithAccuracy(out.highY, 0.85, 1e-12);

    // All-invalid buffers are rejected and leave defaults.
    double badX[10], badY[10];
    for (int i = 0; i < 10; i++) {
        badX[i] = (i % 2 == 0) ? NAN : INFINITY;
        badY[i] = (i % 2 == 0) ? 0.5 : NAN;
    }
    XCTAssertFalse(PPCalibrationFromSamples(badX, badY, 10, &out));
    XCTAssertFalse(out.calibrated);
    XCTAssertEqualWithAccuracy(out.lowY, 0.15, 1e-12);
}

#pragma mark - Full-hand anchor

- (void)testHandAnchorComputesConfidenceWeightedCentroid {
    PPHandPoint points[] = {
        { 0.1, 0.2, 0.4 },
        { 0.5, 0.7, 0.8 },
        { 0.9, 0.4, 0.3 },
        { 0.3, 0.6, 0.5 },
    };
    PPHandAnchor anchor = PPHandAnchorFromPoints(points, 4, PP_HAND_MIN_CONFIDENCE);
    XCTAssertTrue(anchor.valid);
    XCTAssertEqualWithAccuracy(anchor.x, 0.43, 1e-12);
    XCTAssertEqualWithAccuracy(anchor.y, 0.53, 1e-12);
    XCTAssertEqualWithAccuracy(anchor.confidence, 0.50, 1e-12);
}

- (void)testHandAnchorFiltersLowConfidenceAndNonFiniteLandmarks {
    PPHandPoint points[] = {
        { 0.2, 0.2, 0.4 },
        { 0.4, 0.6, 0.8 },
        { 0.6, 0.4, 0.6 },
        { 0.8, 0.8, 0.2 },       // below minimum confidence
        { NAN, 0.5, 0.9 },       // non-finite coordinate
        { 0.5, INFINITY, 0.9 },  // non-finite coordinate
        { 0.5, 0.5, NAN },       // non-finite confidence
        { -INFINITY, 0.5, 0.1 }, // non-finite and low confidence
        { 0.7, 0.3, 0.6 },
    };
    PPHandAnchor anchor = PPHandAnchorFromPoints(points, sizeof(points) / sizeof(points[0]), PP_HAND_MIN_CONFIDENCE);
    XCTAssertTrue(anchor.valid);
    // Only the four qualifying landmarks contribute: weights sum to 2.4.
    XCTAssertEqualWithAccuracy(anchor.x, 1.18 / 2.4, 1e-12);
    XCTAssertEqualWithAccuracy(anchor.y, 0.98 / 2.4, 1e-12);
    XCTAssertEqualWithAccuracy(anchor.confidence, 0.6, 1e-12);
}

- (void)testHandAnchorRejectsNullInsufficientAndNonQualifyingPoints {
    PPHandPoint good[] = {
        { 0.2, 0.3, 0.7 },
        { 0.4, 0.5, 0.7 },
        { 0.6, 0.7, 0.7 },
        { 0.8, 0.9, 0.7 },
    };
    PPHandAnchor anchor = PPHandAnchorFromPoints(NULL, 4, PP_HAND_MIN_CONFIDENCE);
    XCTAssertFalse(anchor.valid);
    XCTAssertEqualWithAccuracy(anchor.x, 0.5, 1e-12);
    XCTAssertEqualWithAccuracy(anchor.y, 0.5, 1e-12);
    XCTAssertEqualWithAccuracy(anchor.confidence, 0.0, 1e-12);

    anchor = PPHandAnchorFromPoints(good, 0, PP_HAND_MIN_CONFIDENCE);
    XCTAssertFalse(anchor.valid);
    anchor = PPHandAnchorFromPoints(good, 3, PP_HAND_MIN_CONFIDENCE);
    XCTAssertFalse(anchor.valid);

    PPHandPoint mostlyLow[] = {
        { 0.2, 0.3, 0.7 },
        { 0.4, 0.5, 0.7 },
        { 0.6, 0.7, 0.7 },
        { 0.8, 0.9, 0.29 },
    };
    anchor = PPHandAnchorFromPoints(mostlyLow, 4, PP_HAND_MIN_CONFIDENCE);
    XCTAssertFalse(anchor.valid);
    XCTAssertEqualWithAccuracy(anchor.x, 0.5, 1e-12);
    XCTAssertEqualWithAccuracy(anchor.y, 0.5, 1e-12);
    XCTAssertEqualWithAccuracy(anchor.confidence, 0.0, 1e-12);

    PPHandPoint nonFinite[] = {
        { NAN, 0.3, 0.7 },
        { 0.4, NAN, 0.7 },
        { 0.6, 0.7, INFINITY },
        { INFINITY, 0.9, 0.7 },
    };
    anchor = PPHandAnchorFromPoints(nonFinite, 4, PP_HAND_MIN_CONFIDENCE);
    XCTAssertFalse(anchor.valid);
    XCTAssertEqualWithAccuracy(anchor.x, 0.5, 1e-12);
    XCTAssertEqualWithAccuracy(anchor.y, 0.5, 1e-12);
}

- (void)testHandAnchorAcceptsExactlyFourQualifyingAndAveragesConfidence {
    PPHandPoint points[] = {
        { 0.25, 0.75, 0.3 },
        { 0.35, 0.65, 0.4 },
        { 0.45, 0.55, 0.5 },
        { 0.55, 0.45, 0.6 },
    };
    PPHandAnchor anchor = PPHandAnchorFromPoints(points, 4, PP_HAND_MIN_CONFIDENCE);
    XCTAssertTrue(anchor.valid);
    XCTAssertEqualWithAccuracy(anchor.x, 0.77 / 1.8, 1e-12);
    XCTAssertEqualWithAccuracy(anchor.y, 1.03 / 1.8, 1e-12);
    XCTAssertEqualWithAccuracy(anchor.confidence, 0.45, 1e-12);
}

- (void)testHandAnchorInvalidThresholdDefaultsAndClamps {
    PPHandPoint nearThreshold[] = {
        { 0.2, 0.2, 0.29 },
        { 0.4, 0.4, 0.29 },
        { 0.6, 0.6, 0.29 },
        { 0.8, 0.8, 0.29 },
    };
    PPHandPoint aboveThreshold[] = {
        { 0.2, 0.2, 0.31 },
        { 0.4, 0.4, 0.31 },
        { 0.6, 0.6, 0.31 },
        { 0.8, 0.8, 0.31 },
    };
    // Non-finite thresholds fall back to PP_HAND_MIN_CONFIDENCE (0.3).
    XCTAssertFalse(PPHandAnchorFromPoints(nearThreshold, 4, NAN).valid);
    XCTAssertFalse(PPHandAnchorFromPoints(nearThreshold, 4, INFINITY).valid);
    XCTAssertFalse(PPHandAnchorFromPoints(nearThreshold, 4, -INFINITY).valid);
    XCTAssertTrue(PPHandAnchorFromPoints(aboveThreshold, 4, NAN).valid);
    XCTAssertTrue(PPHandAnchorFromPoints(aboveThreshold, 4, INFINITY).valid);
    XCTAssertTrue(PPHandAnchorFromPoints(aboveThreshold, 4, -INFINITY).valid);

    // Finite thresholds are clamped to [0, 1]; zero-confidence points never qualify.
    PPHandPoint lowConfidence[] = {
        { 0.2, 0.2, 0.01 },
        { 0.4, 0.4, 0.01 },
        { 0.6, 0.6, 0.01 },
        { 0.8, 0.8, 0.01 },
    };
    XCTAssertTrue(PPHandAnchorFromPoints(lowConfidence, 4, -1.0).valid);
    PPHandPoint withZero[] = {
        { 0.2, 0.2, 0.5 },
        { 0.4, 0.4, 0.5 },
        { 0.6, 0.6, 0.5 },
        { 0.8, 0.8, 0.0 },
    };
    XCTAssertFalse(PPHandAnchorFromPoints(withZero, 4, -1.0).valid);

    PPHandPoint highConfidence[] = {
        { 0.2, 0.2, 1.0 },
        { 0.4, 0.4, 1.0 },
        { 0.6, 0.6, 1.0 },
        { 0.8, 0.8, 1.0 },
    };
    PPHandPoint justBelowOne[] = {
        { 0.2, 0.2, 0.99 },
        { 0.4, 0.4, 0.99 },
        { 0.6, 0.6, 0.99 },
        { 0.8, 0.8, 0.99 },
    };
    XCTAssertTrue(PPHandAnchorFromPoints(highConfidence, 4, 2.0).valid);
    XCTAssertFalse(PPHandAnchorFromPoints(justBelowOne, 4, 2.0).valid);
}

#pragma mark - Hand-loss state machine

- (void)testHandLossGraceWarningLostAndReacquire {
    PPHandLossState s;
    PPHandLossReset(&s);
    XCTAssertFalse(s.everTracked);
    XCTAssertEqual(PPHandLossStep(&s, NO, 0.10), PPHandLossStatusActive);
    XCTAssertEqual(PPHandLossStep(&s, NO, 0.15), PPHandLossStatusActive);
    XCTAssertEqualWithAccuracy(s.sinceTracked, 0.25, 1e-12);
    XCTAssertEqual(PPHandLossStep(&s, NO, 0.01), PPHandLossStatusWarning);
    XCTAssertEqual(PPHandLossStep(&s, NO, 1.0), PPHandLossStatusWarning);
    XCTAssertEqual(PPHandLossStep(&s, NO, 0.74), PPHandLossStatusWarning);
    XCTAssertEqual(PPHandLossStep(&s, NO, 0.50), PPHandLossStatusLost);
    XCTAssertFalse(s.everTracked);

    // A tracked sample immediately clears the loss and resets the timer.
    XCTAssertEqual(PPHandLossStep(&s, YES, 0.50), PPHandLossStatusActive);
    XCTAssertEqualWithAccuracy(s.sinceTracked, 0.0, 1e-12);
    XCTAssertTrue(s.everTracked);
    XCTAssertEqual(PPHandLossStep(&s, NO, 0.2), PPHandLossStatusActive);
}

- (void)testHandLossNullStateAndNegativeDeltaAreSafe {
    XCTAssertEqual(PPHandLossStep(NULL, YES, 1.0), PPHandLossStatusActive);
    XCTAssertEqual(PPHandLossStep(NULL, NO, 1.0), PPHandLossStatusLost);
    PPHandLossState s;
    PPHandLossReset(&s);
    XCTAssertEqual(PPHandLossStep(&s, NO, -5.0), PPHandLossStatusActive);
    XCTAssertEqual(PPHandLossStep(&s, NO, 0.26), PPHandLossStatusWarning);
    PPHandLossReset(&s);
    XCTAssertEqualWithAccuracy(s.sinceTracked, 0.0, 1e-12);
    XCTAssertFalse(s.everTracked);
}

- (void)testHandLossNonFiniteDeltaDoesNotPoisonTimer {
    PPHandLossState s;
    PPHandLossReset(&s);
    XCTAssertEqual(PPHandLossStep(&s, NO, NAN), PPHandLossStatusActive);
    XCTAssertEqualWithAccuracy(s.sinceTracked, 0.0, 1e-12);
    XCTAssertEqual(PPHandLossStep(&s, NO, INFINITY), PPHandLossStatusActive);
    XCTAssertEqualWithAccuracy(s.sinceTracked, 0.0, 1e-12);
    XCTAssertEqual(PPHandLossStep(&s, NO, -INFINITY), PPHandLossStatusActive);
    XCTAssertEqualWithAccuracy(s.sinceTracked, 0.0, 1e-12);

    XCTAssertEqual(PPHandLossStep(&s, NO, 0.26), PPHandLossStatusWarning);
    XCTAssertEqualWithAccuracy(s.sinceTracked, 0.26, 1e-12);
    XCTAssertEqual(PPHandLossStep(&s, NO, NAN), PPHandLossStatusWarning);
    XCTAssertEqualWithAccuracy(s.sinceTracked, 0.26, 1e-12);
    XCTAssertEqual(PPHandLossStep(&s, NO, 1.75), PPHandLossStatusLost);
    XCTAssertEqualWithAccuracy(s.sinceTracked, 2.01, 1e-12);
}

@end
