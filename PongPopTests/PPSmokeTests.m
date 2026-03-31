#import <XCTest/XCTest.h>
#import "PPViewport.h"

@interface PPSmokeTests : XCTestCase
@end

@implementation PPSmokeTests

- (void)testCoreLinksAndViewportIs16By9 {
    PPViewport vp = PPViewportMake(1600.0, 900.0, 1280.0, 720.0);
    XCTAssertEqualWithAccuracy(vp.scale, 1.25, 1e-9);
    XCTAssertEqualWithAccuracy(vp.offsetX, 0.0, 1e-9);
    XCTAssertEqualWithAccuracy(vp.offsetY, 0.0, 1e-9);
}

@end
