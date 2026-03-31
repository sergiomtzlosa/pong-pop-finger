#import <XCTest/XCTest.h>
#import "PPViewport.h"
#import <math.h>

@interface PPViewportTests : XCTestCase
@end

@implementation PPViewportTests

- (void)testExact16By9FillsViewWithoutLetterboxing {
    PPViewport vp = PPViewportMake(1600.0, 900.0, 1280.0, 720.0);
    XCTAssertEqualWithAccuracy(vp.scale, 1.25, 1e-12);
    XCTAssertEqualWithAccuracy(vp.offsetX, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(vp.offsetY, 0.0, 1e-12);
    CGRect world = PPViewportWorldRectInView(vp);
    XCTAssertEqualWithAccuracy(world.origin.x, 0.0, 1e-9);
    XCTAssertEqualWithAccuracy(world.origin.y, 0.0, 1e-9);
    XCTAssertEqualWithAccuracy(world.size.width, 1600.0, 1e-9);
    XCTAssertEqualWithAccuracy(world.size.height, 900.0, 1e-9);
}

- (void)testFourByThreeLetterboxesVertically {
    PPViewport vp = PPViewportMake(1024.0, 768.0, 1280.0, 720.0);
    XCTAssertEqualWithAccuracy(vp.scale, 0.8, 1e-12);
    XCTAssertEqualWithAccuracy(vp.offsetX, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(vp.offsetY, 96.0, 1e-12);
    CGRect world = PPViewportWorldRectInView(vp);
    XCTAssertEqualWithAccuracy(CGRectGetMinY(world), 96.0, 1e-9);
    XCTAssertEqualWithAccuracy(CGRectGetMaxY(world), 672.0, 1e-9);
    XCTAssertEqualWithAccuracy(CGRectGetMaxY(world), 768.0 - 96.0, 1e-9);
}

- (void)testTallNarrowViewLetterboxesVertically {
    PPViewport vp = PPViewportMake(720.0, 1280.0, 1280.0, 720.0);
    XCTAssertEqualWithAccuracy(vp.scale, 0.5625, 1e-12);
    XCTAssertEqualWithAccuracy(vp.offsetX, 0.0, 1e-12);
    XCTAssertEqualWithAccuracy(vp.offsetY, 437.5, 1e-12);
    CGRect world = PPViewportWorldRectInView(vp);
    XCTAssertEqualWithAccuracy(world.size.width, 720.0, 1e-9);
    XCTAssertEqualWithAccuracy(world.size.height, 405.0, 1e-9);
    XCTAssertEqualWithAccuracy(CGRectGetMidY(world), 640.0, 1e-9);
}

- (void)testUltraWideViewPillarboxesHorizontally {
    PPViewport vp = PPViewportMake(2560.0, 1080.0, 1280.0, 720.0);
    XCTAssertEqualWithAccuracy(vp.scale, 1.5, 1e-12);
    XCTAssertEqualWithAccuracy(vp.offsetX, 320.0, 1e-12);
    XCTAssertEqualWithAccuracy(vp.offsetY, 0.0, 1e-12);
    CGRect world = PPViewportWorldRectInView(vp);
    XCTAssertEqualWithAccuracy(CGRectGetMinX(world), 320.0, 1e-9);
    XCTAssertEqualWithAccuracy(CGRectGetMaxX(world), 2240.0, 1e-9);
    XCTAssertEqualWithAccuracy(world.size.height, 1080.0, 1e-9);
}

- (void)testWorldRectIsCenteredAndFitsInsideView {
    const CGSize views[] = {
        { 1024.0, 680.0 }, { 1280.0, 820.0 }, { 1440.0, 900.0 },
        { 800.0, 1200.0 }, { 3000.0, 900.0 }, { 1280.0, 720.0 },
    };
    for (size_t i = 0; i < sizeof(views) / sizeof(views[0]); i++) {
        PPViewport vp = PPViewportMake(views[i].width, views[i].height, 1280.0, 720.0);
        CGRect r = PPViewportWorldRectInView(vp);
        XCTAssertGreaterThan(vp.scale, 0.0);
        XCTAssertGreaterThanOrEqual(CGRectGetMinX(r), -1e-9);
        XCTAssertGreaterThanOrEqual(CGRectGetMinY(r), -1e-9);
        XCTAssertLessThanOrEqual(CGRectGetMaxX(r), views[i].width + 1e-9);
        XCTAssertLessThanOrEqual(CGRectGetMaxY(r), views[i].height + 1e-9);
        XCTAssertEqualWithAccuracy(CGRectGetMidX(r), views[i].width * 0.5, 1e-9);
        XCTAssertEqualWithAccuracy(CGRectGetMidY(r), views[i].height * 0.5, 1e-9);
        XCTAssertEqualWithAccuracy(r.size.width / r.size.height, 1280.0 / 720.0, 1e-9);
    }
}

- (void)testDevicePixelRatioDoesNotAffectLogicalMapping {
    PPViewport one = PPViewportMake(1280.0, 720.0, 1280.0, 720.0);
    PPViewport two = PPViewportMake(2560.0, 1440.0, 1280.0, 720.0);
    XCTAssertEqualWithAccuracy(two.scale, one.scale * 2.0, 1e-12);
    CGPoint a = PPViewportWorldToView(one, 640.0, 360.0);
    CGPoint b = PPViewportWorldToView(two, 640.0, 360.0);
    XCTAssertEqualWithAccuracy(b.x, a.x * 2.0, 1e-9);
    XCTAssertEqualWithAccuracy(b.y, a.y * 2.0, 1e-9);
}

- (void)testWorldToViewAndBackRoundTrips {
    PPViewport vp = PPViewportMake(1024.0, 768.0, 1280.0, 720.0);
    const CGPoint points[] = {
        { 0.0, 0.0 }, { 1280.0, 0.0 }, { 0.0, 720.0 }, { 1280.0, 720.0 },
        { 640.0, 360.0 }, { 48.0, 36.0 }, { 1232.0, 684.0 }, { -25.0, 800.0 },
    };
    for (size_t i = 0; i < sizeof(points) / sizeof(points[0]); i++) {
        CGPoint view = PPViewportWorldToView(vp, points[i].x, points[i].y);
        CGPoint world = PPViewportViewToWorld(vp, view.x, view.y);
        XCTAssertEqualWithAccuracy(world.x, points[i].x, 1e-9);
        XCTAssertEqualWithAccuracy(world.y, points[i].y, 1e-9);
    }
    CGPoint topLeft = PPViewportWorldToView(vp, 0.0, 720.0);
    XCTAssertEqualWithAccuracy(topLeft.x, 0.0, 1e-9);
    XCTAssertEqualWithAccuracy(topLeft.y, 672.0, 1e-9);
}

- (void)testDegenerateSizesAreClampedSafely {
    PPViewport vp = PPViewportMake(0.0, -40.0, 0.0, 0.0);
    XCTAssertEqualWithAccuracy(vp.viewW, 1.0, 1e-12);
    XCTAssertEqualWithAccuracy(vp.viewH, 1.0, 1e-12);
    XCTAssertEqualWithAccuracy(vp.worldW, 1280.0, 1e-12);
    XCTAssertEqualWithAccuracy(vp.worldH, 720.0, 1e-12);
    XCTAssertGreaterThan(vp.scale, 0.0);
    XCTAssertTrue(isfinite(vp.offsetX) && isfinite(vp.offsetY));
}

@end
