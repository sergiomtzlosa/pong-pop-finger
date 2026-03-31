#import <XCTest/XCTest.h>
#import "PPRootViewController.h"
#import "PPCameraHandTracker.h"

@interface PPSmokeAppTests : XCTestCase
@end

@implementation PPSmokeAppTests

- (void)testAppClassesAreLinkedIntoHostApplication {
    XCTAssertNotNil([PPRootViewController class]);
    XCTAssertNotNil(NSApp);
}

/// The shared scheme's Test action passes -PPSimulateCamera YES so hosted
/// tests can exercise the camera pipeline without a TCC prompt.
- (void)testHostedTestSchemeEnablesSyntheticCamera {
    XCTAssertTrue([PPCameraHandTracker syntheticCameraEnabled]);
}

@end
