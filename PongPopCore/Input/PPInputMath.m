#import "PPInputMath.h"
#import "PPTuning.h"
#import <math.h>
#import <stdlib.h>
#import <string.h>

static double PPAlphaForCutoff(double cutoff, double dt) {
    double tau = 1.0 / (2.0 * M_PI * cutoff);
    return 1.0 / (1.0 + tau / dt);
}

void PPOneEuroFilterInit(PPOneEuroFilter *f, double minCutoff, double beta, double dCutoff) {
    if (!f) return;
    f->minCutoff = (isfinite(minCutoff) && minCutoff > 1e-4) ? minCutoff : 1.2;
    f->beta = (isfinite(beta) && beta >= 0.0) ? beta : 0.08;
    f->dCutoff = (isfinite(dCutoff) && dCutoff > 1e-4) ? dCutoff : 1.0;
    PPOneEuroFilterReset(f);
}

void PPOneEuroFilterReset(PPOneEuroFilter *f) {
    if (!f) return;
    f->initialized = NO;
    f->prevRaw = 0.0;
    f->prevFiltered = 0.0;
    f->prevDxFiltered = 0.0;
    f->lastTime = 0.0;
}

double PPOneEuroFilterApply(PPOneEuroFilter *f, double value, double timestamp) {
    if (!f) return isfinite(value) ? value : 0.5;
    if (f->initialized &&
        (!isfinite(f->prevRaw) || !isfinite(f->prevFiltered) ||
         !isfinite(f->prevDxFiltered) || !isfinite(f->lastTime))) {
        // Recover from any previously poisoned state instead of propagating NaN.
        PPOneEuroFilterReset(f);
    }
    if (!isfinite(value) || !isfinite(timestamp)) {
        return f->initialized ? f->prevFiltered : 0.5;
    }
    if (!f->initialized) {
        f->initialized = YES;
        f->prevRaw = value;
        f->prevFiltered = value;
        f->prevDxFiltered = 0.0;
        f->lastTime = timestamp;
        return value;
    }
    double dt = timestamp - f->lastTime;
    if (!isfinite(dt)) dt = 0.25;
    if (dt <= 1e-5) {
        // Duplicate or out-of-order timestamp: keep the previous filtered value.
        return f->prevFiltered;
    }
    if (dt > 0.25) dt = 0.25;
    double rawDx = (value - f->prevRaw) / dt;
    double aD = PPAlphaForCutoff(f->dCutoff, dt);
    double dxFiltered = aD * rawDx + (1.0 - aD) * f->prevDxFiltered;
    double cutoff = f->minCutoff + f->beta * fabs(dxFiltered);
    if (!isfinite(cutoff) || cutoff > 60.0) cutoff = 60.0;
    double a = PPAlphaForCutoff(cutoff, dt);
    double filtered = a * value + (1.0 - a) * f->prevFiltered;
    if (!isfinite(filtered)) filtered = f->prevFiltered;
    f->prevRaw = value;
    f->prevFiltered = filtered;
    f->prevDxFiltered = isfinite(dxFiltered) ? dxFiltered : 0.0;
    f->lastTime = timestamp;
    return filtered;
}

PPCalibration PPCalibrationDefault(void) {
    PPCalibration c;
    c.lowX = PP_CALIBRATION_DEFAULT_LOW;
    c.highX = PP_CALIBRATION_DEFAULT_HIGH;
    c.lowY = PP_CALIBRATION_DEFAULT_LOW;
    c.highY = PP_CALIBRATION_DEFAULT_HIGH;
    c.calibrated = NO;
    return c;
}

double PPAxisMap(double raw, double low, double high) {
    double span = high - low;
    if (!isfinite(raw) || !isfinite(low) || !isfinite(high) || span < 1e-4) return 0.5;
    double v = (raw - low) / span;
    if (!isfinite(v)) return 0.5;
    if (v < 0.0) v = 0.0;
    if (v > 1.0) v = 1.0;
    return v;
}

static int PPCompareDoubles(const void *a, const void *b) {
    double da = *(const double *)a;
    double db = *(const double *)b;
    return (da > db) - (da < db);
}

static double PPPercentileSorted(const double *sorted, size_t n, double p) {
    if (n == 0) return 0.0;
    double pos = p * (double)(n - 1);
    size_t lo = (size_t)floor(pos);
    size_t hi = (size_t)ceil(pos);
    if (hi >= n) hi = n - 1;
    double frac = pos - (double)lo;
    return sorted[lo] * (1.0 - frac) + sorted[hi] * frac;
}

BOOL PPCalibrationFromSamples(const double *xs, const double *ys, size_t count, PPCalibration *out) {
    PPCalibration def = PPCalibrationDefault();
    if (!out) return NO;
    if (!xs || !ys || count < 8) {
        *out = def;
        return NO;
    }
    size_t validCount = 0;
    for (size_t i = 0; i < count; i++) {
        if (isfinite(xs[i]) && isfinite(ys[i])) validCount++;
    }
    if (validCount < 8) {
        *out = def;
        return NO;
    }
    double *cx = (double *)malloc(sizeof(double) * validCount);
    double *cy = (double *)malloc(sizeof(double) * validCount);
    if (!cx || !cy) {
        free(cx);
        free(cy);
        *out = def;
        return NO;
    }
    size_t n = 0;
    for (size_t i = 0; i < count; i++) {
        if (!isfinite(xs[i]) || !isfinite(ys[i])) continue;
        cx[n] = xs[i];
        cy[n] = ys[i];
        n++;
    }
    qsort(cx, n, sizeof(double), PPCompareDoubles);
    qsort(cy, n, sizeof(double), PPCompareDoubles);
    double lx = PPClamp(PPPercentileSorted(cx, n, 0.05), 0.0, 1.0);
    double hx = PPClamp(PPPercentileSorted(cx, n, 0.95), 0.0, 1.0);
    double ly = PPClamp(PPPercentileSorted(cy, n, 0.05), 0.0, 1.0);
    double hy = PPClamp(PPPercentileSorted(cy, n, 0.95), 0.0, 1.0);
    free(cx);
    free(cy);
    if (!isfinite(lx) || !isfinite(hx) || !isfinite(ly) || !isfinite(hy) ||
        (hx - lx) < PP_CALIBRATION_MIN_SPAN || (hy - ly) < PP_CALIBRATION_MIN_SPAN) {
        *out = def;
        return NO;
    }
    out->lowX = lx;
    out->highX = hx;
    out->lowY = ly;
    out->highY = hy;
    out->calibrated = YES;
    return YES;
}

PPHandAnchor PPHandAnchorFromPoints(const PPHandPoint *points, size_t count, double minConfidence) {
    PPHandAnchor invalid;
    invalid.x = 0.5;
    invalid.y = 0.5;
    invalid.confidence = 0.0;
    invalid.valid = NO;
    if (!points || count < PP_HAND_ANCHOR_MIN_POINTS) return invalid;

    if (!isfinite(minConfidence)) minConfidence = PP_HAND_MIN_CONFIDENCE;
    if (minConfidence < 0.0) minConfidence = 0.0;
    if (minConfidence > 1.0) minConfidence = 1.0;

    double weightSum = 0.0;
    double xSum = 0.0;
    double ySum = 0.0;
    double confidenceSum = 0.0;
    size_t used = 0;
    for (size_t i = 0; i < count; i++) {
        double x = points[i].x;
        double y = points[i].y;
        double confidence = points[i].confidence;
        if (!isfinite(x) || !isfinite(y) || !isfinite(confidence)) continue;
        if (confidence <= 0.0 || confidence < minConfidence) continue;
        xSum += x * confidence;
        ySum += y * confidence;
        weightSum += confidence;
        confidenceSum += confidence;
        used++;
    }
    if (used < PP_HAND_ANCHOR_MIN_POINTS || !(weightSum > 0.0) ||
        !isfinite(weightSum) || !isfinite(xSum) || !isfinite(ySum) || !isfinite(confidenceSum)) {
        return invalid;
    }

    double x = xSum / weightSum;
    double y = ySum / weightSum;
    double confidence = confidenceSum / (double)used;
    if (!isfinite(x) || !isfinite(y) || !isfinite(confidence)) return invalid;

    PPHandAnchor anchor;
    anchor.x = x;
    anchor.y = y;
    anchor.confidence = confidence;
    anchor.valid = YES;
    return anchor;
}

void PPHandLossReset(PPHandLossState *s) {
    if (!s) return;
    s->sinceTracked = 0.0;
    s->everTracked = NO;
}

PPHandLossStatus PPHandLossStep(PPHandLossState *s, BOOL tracked, double dt) {
    if (!s) return tracked ? PPHandLossStatusActive : PPHandLossStatusLost;
    if (!isfinite(dt) || dt < 0.0) dt = 0.0;
    if (tracked) {
        s->sinceTracked = 0.0;
        s->everTracked = YES;
        return PPHandLossStatusActive;
    }
    s->sinceTracked += dt;
    if (s->sinceTracked <= PP_HAND_WARNING_SECONDS) return PPHandLossStatusActive;
    if (s->sinceTracked <= PP_HAND_LOST_SECONDS) return PPHandLossStatusWarning;
    return PPHandLossStatusLost;
}
