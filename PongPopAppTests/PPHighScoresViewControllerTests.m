#import "PPAppTestSupport.h"
#import "PPHighScoresViewController.h"
#import "PPControls.h"
#import "PPTheme.h"
#import "PPScrollPage.h"
#import "PPInputManager.h"

@interface PPHighScoresViewControllerTests : PPAppTestCase
@end

@implementation PPHighScoresViewControllerTests

#pragma mark - Helpers

- (PPHighScoresViewController *)makeHighScores {
    self.store.reduceMotionMode = 1;
    PPHighScoresViewController *vc = [[PPHighScoresViewController alloc] initWithStore:self.store];
    [self makeTestWindowWithController:vc size:NSMakeSize(1060.0, 760.0)];
    [vc.view layoutSubtreeIfNeeded];
    [vc.view layoutSubtreeIfNeeded];
    return vc;
}

- (void)layout:(PPHighScoresViewController *)vc {
    PPScrollPageView *page = PP_APP_OBJ(vc, PPScrollPageView *, _page);
    [page layoutSubtreeIfNeeded];
    [page layoutSubtreeIfNeeded];
    [vc.view layoutSubtreeIfNeeded];
}

- (NSString *)stringForTile:(id)tile key:(NSString *)key {
    return [tile valueForKey:key];
}

- (NSTextField *)labelForRow:(id)row key:(NSString *)key {
    return [row valueForKey:key];
}

#pragma mark - Empty state and chrome

- (void)testEmptyStateChromeSummaryTilesRowsAndPlayButtons {
    PPHighScoresViewController *vc = [self makeHighScores];
    [self layout:vc];

    NSTextField *title = PPAppLabelWithString(vc.view, @"High Scores");
    XCTAssertNotNil(title);
    XCTAssertEqualObjects(title.accessibilityRole, PPHeadingAccessibilityRole());
    XCTAssertNotNil(PPAppLabelWithString(vc.view,
        @"Personal bests from every mode, saved locally on this Mac. A new record is written the moment a match ends."));
    XCTAssertNotNil(PPAppLabelWithString(vc.view, @"CLASSIC PONG"));
    XCTAssertNotNil(PPAppLabelWithString(vc.view, @"BRICK BREAKER"));
    XCTAssertNotNil(PPAppLabelWithString(vc.view, @"BLITZ"));
    XCTAssertNotNil(PPAppLabelWithString(vc.view,
        @"Tip: reset every record any time in Settings → Gameplay. Settings and camera calibration are kept."));

    PPScrollPageView *page = PP_APP_OBJ(vc, PPScrollPageView *, _page);
    XCTAssertNotNil(page);
    XCTAssertTrue(page.scrollView.hasVerticalScroller);
    XCTAssertFalse(page.scrollView.hasHorizontalScroller);
    XCTAssertEqual(page.contentStack.spacing, 14.0);
    XCTAssertGreaterThan(NSHeight(page.scrollView.documentView.frame), 760.0);

    NSView *rallyTile = PP_APP_OBJ(vc, NSView *, _rallyTile);
    NSView *breakoutTile = PP_APP_OBJ(vc, NSView *, _breakoutTile);
    NSView *blitzTile = PP_APP_OBJ(vc, NSView *, _blitzTile);
    XCTAssertNotNil(rallyTile);
    XCTAssertNotNil(breakoutTile);
    XCTAssertNotNil(blitzTile);

    XCTAssertEqualObjects([self stringForTile:rallyTile key:@"titleText"], @"Best rally");
    XCTAssertEqualObjects([self stringForTile:rallyTile key:@"valueText"], @"—");
    XCTAssertEqualObjects([self stringForTile:rallyTile key:@"captionText"], @"No record yet");
    XCTAssertTrue([(NSColor *)[rallyTile valueForKey:@"accent"] isEqual:[PPTheme cyan]]);
    XCTAssertEqual([[rallyTile valueForKey:@"icon"] integerValue], PPIconPong);
    XCTAssertEqualObjects([rallyTile accessibilityRole], NSAccessibilityStaticTextRole);
    XCTAssertEqualObjects([rallyTile accessibilityLabel], @"Best rally: —. No record yet");

    XCTAssertEqualObjects([self stringForTile:breakoutTile key:@"titleText"], @"Brick Breaker");
    XCTAssertEqualObjects([self stringForTile:breakoutTile key:@"valueText"], @"—");
    XCTAssertEqualObjects([self stringForTile:breakoutTile key:@"captionText"], @"No record yet");
    XCTAssertTrue([(NSColor *)[breakoutTile valueForKey:@"accent"] isEqual:[PPTheme magenta]]);
    XCTAssertEqual([[breakoutTile valueForKey:@"icon"] integerValue], PPIconBrick);
    XCTAssertEqualObjects([breakoutTile accessibilityLabel], @"Brick Breaker: —. No record yet");

    XCTAssertEqualObjects([self stringForTile:blitzTile key:@"titleText"], @"Blitz");
    XCTAssertEqualObjects([self stringForTile:blitzTile key:@"valueText"], @"—");
    XCTAssertEqualObjects([self stringForTile:blitzTile key:@"captionText"], @"No record yet");
    XCTAssertTrue([(NSColor *)[blitzTile valueForKey:@"accent"] isEqual:[PPTheme amber]]);
    XCTAssertEqual([[blitzTile valueForKey:@"icon"] integerValue], PPIconBolt);
    XCTAssertEqualObjects([blitzTile accessibilityLabel], @"Blitz: —. No record yet");

    // Empty card is visible with its title, body copy and compact Play button.
    NSView *emptyCard = PP_APP_OBJ(vc, NSView *, _emptyCard);
    XCTAssertNotNil(emptyCard);
    XCTAssertFalse(emptyCard.hidden);
    XCTAssertNotNil(PPAppLabelWithString(emptyCard, @"Your first record is waiting"));
    XCTAssertNotNil(PPAppLabelWithString(emptyCard,
        @"Play Classic Pong, Brick Breaker or Blitz to set a personal best. Wins, best rallies, high scores and best combos all appear here."));

    PPButton *emptyPlay = PP_APP_OBJ(vc, PPButton *, _emptyPlayButton);
    XCTAssertNotNil(emptyPlay);
    XCTAssertEqualObjects(emptyPlay.title, @"Play");
    XCTAssertEqual(emptyPlay.style, PPButtonStyleSecondary);
    XCTAssertTrue(emptyPlay.isCompact);
    XCTAssertTrue(emptyPlay.hasIcon);
    XCTAssertEqual(emptyPlay.icon, PPIconPlay);
    XCTAssertEqualWithAccuracy(NSWidth(emptyPlay.frame), 120.0, 0.6);
    XCTAssertEqualWithAccuracy(NSHeight(emptyPlay.frame), 36.0, 0.6);

    // Default rows in each section.
    NSArray *classicRows = PP_APP_OBJ(vc, NSMutableArray *, _classicRows);
    XCTAssertEqual(classicRows.count, (NSUInteger)3);
    NSArray<NSString *> *difficultyTitles = @[ @"Easy", @"Normal", @"Hard" ];
    for (NSUInteger i = 0; i < 3; i++) {
        id row = classicRows[i];
        XCTAssertEqualObjects([self labelForRow:row key:@"titleLabel"].stringValue, difficultyTitles[i]);
        XCTAssertEqualObjects([self labelForRow:row key:@"primaryLabel"].stringValue, @"0 W · 0 L");
        XCTAssertEqualObjects([self labelForRow:row key:@"secondaryLabel"].stringValue, @"Best rally 0");
    }

    id breakoutScoreRow = PP_APP_OBJ(vc, id, _breakoutScoreRow);
    id breakoutLevelRow = PP_APP_OBJ(vc, id, _breakoutLevelRow);
    XCTAssertEqualObjects([self labelForRow:breakoutScoreRow key:@"titleLabel"].stringValue, @"High score");
    XCTAssertEqualObjects([self labelForRow:breakoutScoreRow key:@"primaryLabel"].stringValue, @"0");
    XCTAssertEqualObjects([self labelForRow:breakoutScoreRow key:@"secondaryLabel"].stringValue, @"Three levels · one paddle");
    XCTAssertEqualObjects([self labelForRow:breakoutLevelRow key:@"titleLabel"].stringValue, @"Best level");
    XCTAssertEqualObjects([self labelForRow:breakoutLevelRow key:@"primaryLabel"].stringValue, @"—");
    XCTAssertEqualObjects([self labelForRow:breakoutLevelRow key:@"secondaryLabel"].stringValue, @"All Clear at level 3");

    NSArray *blitzRows = PP_APP_OBJ(vc, NSMutableArray *, _blitzRows);
    XCTAssertEqual(blitzRows.count, (NSUInteger)3);
    for (NSUInteger i = 0; i < 3; i++) {
        id row = blitzRows[i];
        XCTAssertEqualObjects([self labelForRow:row key:@"titleLabel"].stringValue, difficultyTitles[i]);
        XCTAssertEqualObjects([self labelForRow:row key:@"primaryLabel"].stringValue, @"0");
        XCTAssertEqualObjects([self labelForRow:row key:@"secondaryLabel"].stringValue, @"Best combo ×0");
    }

    // Primary action button styling and help text.
    PPButton *play = PP_APP_OBJ(vc, PPButton *, _playButton);
    XCTAssertNotNil(play);
    XCTAssertEqualObjects(play.title, @"Play a Match");
    XCTAssertEqual(play.style, PPButtonStylePrimary);
    XCTAssertTrue(play.hero);
    XCTAssertTrue(play.hasIcon);
    XCTAssertEqual(play.icon, PPIconPlay);
    XCTAssertEqualObjects([play accessibilityHelp],
                          @"Returns to the Play screen where you can pick a mode.");
    XCTAssertEqualWithAccuracy(NSWidth(play.frame), 220.0, 0.6);
    XCTAssertEqualWithAccuracy(NSHeight(play.frame), 50.0, 0.6);

    // Renders the full scroll page with distinct colors.
    NSBitmapImageRep *rep = [self renderViewToBitmap:vc.view];
    XCTAssertTrue([self bitmapHasDistinctContent:rep]);
}

#pragma mark - Play callbacks and focus

- (void)testPlayButtonsInvokeCallbackNilSafelyAndFocusPrimaryButton {
    PPHighScoresViewController *vc = [self makeHighScores];
    [self layout:vc];

    PPButton *emptyPlay = PP_APP_OBJ(vc, PPButton *, _emptyPlayButton);
    PPButton *play = PP_APP_OBJ(vc, PPButton *, _playButton);

    // Without a callback, pressing either button is a harmless no-op.
    XCTAssertNil(vc.onPlay);
    XCTAssertTrue([emptyPlay activateControl]);
    XCTAssertTrue([play activateControl]);

    __block NSInteger calls = 0;
    vc.onPlay = ^{ calls++; };
    XCTAssertTrue([emptyPlay accessibilityPerformPress]);
    XCTAssertEqual(calls, 1);
    [play performPress];
    XCTAssertEqual(calls, 2);

    vc.onPlay = nil;
    [play performPress];
    [emptyPlay performPress];
    XCTAssertEqual(calls, 2);

    // Focus moves to the primary Play button.
    NSWindow *window = vc.view.window;
    XCTAssertNotNil(window);
    [vc focusPrimaryButton];
    XCTAssertTrue(window.firstResponder == play);
}

#pragma mark - Classic records

- (void)testClassicRecordsAggregateWinsLossesAndBestRally {
    [self.store recordClassicWin:YES rally:5 difficulty:PPDifficultyEasy];
    [self.store recordClassicWin:YES rally:9 difficulty:PPDifficultyEasy];
    [self.store recordClassicWin:NO rally:4 difficulty:PPDifficultyEasy];
    [self.store recordClassicWin:YES rally:12 difficulty:PPDifficultyNormal];
    [self.store recordClassicWin:NO rally:7 difficulty:PPDifficultyNormal];
    [self.store recordClassicWin:NO rally:15 difficulty:PPDifficultyHard];

    PPHighScoresViewController *vc = [self makeHighScores];
    [self layout:vc];

    NSArray *rows = PP_APP_OBJ(vc, NSMutableArray *, _classicRows);
    XCTAssertEqualObjects([self labelForRow:rows[0] key:@"primaryLabel"].stringValue, @"2 W · 1 L");
    XCTAssertEqualObjects([self labelForRow:rows[0] key:@"secondaryLabel"].stringValue, @"Best rally 9");
    XCTAssertEqualObjects([self labelForRow:rows[1] key:@"primaryLabel"].stringValue, @"1 W · 1 L");
    XCTAssertEqualObjects([self labelForRow:rows[1] key:@"secondaryLabel"].stringValue, @"Best rally 12");
    XCTAssertEqualObjects([self labelForRow:rows[2] key:@"primaryLabel"].stringValue, @"0 W · 1 L");
    XCTAssertEqualObjects([self labelForRow:rows[2] key:@"secondaryLabel"].stringValue, @"Best rally 15");

    NSView *rallyTile = PP_APP_OBJ(vc, NSView *, _rallyTile);
    XCTAssertEqualObjects([self stringForTile:rallyTile key:@"valueText"], @"15");
    XCTAssertEqualObjects([self stringForTile:rallyTile key:@"captionText"], @"Classic Pong · any difficulty");
    XCTAssertEqualObjects([rallyTile accessibilityLabel], @"Best rally: 15. Classic Pong · any difficulty");
    XCTAssertTrue(PP_APP_OBJ(vc, NSView *, _emptyCard).hidden);

    // Unrelated breakout/blitz rows stay at their defaults.
    id breakoutScoreRow = PP_APP_OBJ(vc, id, _breakoutScoreRow);
    XCTAssertEqualObjects([self labelForRow:breakoutScoreRow key:@"primaryLabel"].stringValue, @"0");
    NSView *breakoutTile = PP_APP_OBJ(vc, NSView *, _breakoutTile);
    XCTAssertEqualObjects([self stringForTile:breakoutTile key:@"valueText"], @"—");
}

- (void)testLossesOnlyRecordHidesEmptyCardWhileRallyTileShowsNoRecord {
    [self.store recordClassicWin:NO rally:0 difficulty:PPDifficultyEasy];

    PPHighScoresViewController *vc = [self makeHighScores];
    [self layout:vc];

    NSArray *rows = PP_APP_OBJ(vc, NSMutableArray *, _classicRows);
    XCTAssertEqualObjects([self labelForRow:rows[0] key:@"primaryLabel"].stringValue, @"0 W · 1 L");
    XCTAssertEqualObjects([self labelForRow:rows[0] key:@"secondaryLabel"].stringValue, @"Best rally 0");

    NSView *rallyTile = PP_APP_OBJ(vc, NSView *, _rallyTile);
    XCTAssertEqualObjects([self stringForTile:rallyTile key:@"valueText"], @"—");
    XCTAssertEqualObjects([self stringForTile:rallyTile key:@"captionText"], @"No record yet");
    XCTAssertTrue(PP_APP_OBJ(vc, NSView *, _emptyCard).hidden);
}

#pragma mark - Breakout and Blitz records

- (void)testBreakoutRecordsFormatScoreAndLevelIndependently {
    [self.store recordBreakoutScore:1234 level:2];

    PPHighScoresViewController *vc = [self makeHighScores];
    [self layout:vc];

    id scoreRow = PP_APP_OBJ(vc, id, _breakoutScoreRow);
    id levelRow = PP_APP_OBJ(vc, id, _breakoutLevelRow);
    NSView *tile = PP_APP_OBJ(vc, NSView *, _breakoutTile);
    XCTAssertEqualObjects([self labelForRow:scoreRow key:@"primaryLabel"].stringValue, @"1,234");
    XCTAssertEqualObjects([self labelForRow:levelRow key:@"primaryLabel"].stringValue, @"Level 2");
    XCTAssertEqualObjects([self stringForTile:tile key:@"valueText"], @"1,234");
    XCTAssertEqualObjects([self stringForTile:tile key:@"captionText"], @"Best level 2 of 3");
    XCTAssertEqualObjects([tile accessibilityLabel], @"Brick Breaker: 1,234. Best level 2 of 3");
    XCTAssertTrue(PP_APP_OBJ(vc, NSView *, _emptyCard).hidden);

    // A lower level never replaces the best level; a higher score replaces score only.
    [self.store recordBreakoutScore:20000 level:1];
    XCTAssertEqualObjects([self labelForRow:scoreRow key:@"primaryLabel"].stringValue, @"20,000");
    XCTAssertEqualObjects([self labelForRow:levelRow key:@"primaryLabel"].stringValue, @"Level 2");
    XCTAssertEqualObjects([self stringForTile:tile key:@"valueText"], @"20,000");
    XCTAssertEqualObjects([self stringForTile:tile key:@"captionText"], @"Best level 2 of 3");

    // A lower score never replaces the best score; a higher level replaces level only.
    [self.store recordBreakoutScore:5 level:3];
    XCTAssertEqualObjects([self labelForRow:scoreRow key:@"primaryLabel"].stringValue, @"20,000");
    XCTAssertEqualObjects([self labelForRow:levelRow key:@"primaryLabel"].stringValue, @"Level 3");
    XCTAssertEqualObjects([self stringForTile:tile key:@"valueText"], @"20,000");
    XCTAssertEqualObjects([self stringForTile:tile key:@"captionText"], @"Best level 3 of 3");
    XCTAssertEqualObjects([tile accessibilityLabel], @"Brick Breaker: 20,000. Best level 3 of 3");
}

- (void)testBlitzRecordsFormatEachDifficultyAndAggregateIndependentMaxima {
    [self.store recordBlitzScore:1234 combo:9 difficulty:PPDifficultyEasy];
    [self.store recordBlitzScore:1234567 combo:2 difficulty:PPDifficultyNormal];
    [self.store recordBlitzScore:500 combo:12 difficulty:PPDifficultyHard];

    PPHighScoresViewController *vc = [self makeHighScores];
    [self layout:vc];

    NSArray *rows = PP_APP_OBJ(vc, NSMutableArray *, _blitzRows);
    XCTAssertEqual(rows.count, (NSUInteger)3);
    XCTAssertEqualObjects([self labelForRow:rows[0] key:@"primaryLabel"].stringValue, @"1,234");
    XCTAssertEqualObjects([self labelForRow:rows[0] key:@"secondaryLabel"].stringValue, @"Best combo ×9");
    XCTAssertEqualObjects([self labelForRow:rows[1] key:@"primaryLabel"].stringValue, @"1,234,567");
    XCTAssertEqualObjects([self labelForRow:rows[1] key:@"secondaryLabel"].stringValue, @"Best combo ×2");
    XCTAssertEqualObjects([self labelForRow:rows[2] key:@"primaryLabel"].stringValue, @"500");
    XCTAssertEqualObjects([self labelForRow:rows[2] key:@"secondaryLabel"].stringValue, @"Best combo ×12");

    NSView *tile = PP_APP_OBJ(vc, NSView *, _blitzTile);
    XCTAssertEqualObjects([self stringForTile:tile key:@"valueText"], @"1,234,567");
    XCTAssertEqualObjects([self stringForTile:tile key:@"captionText"], @"Best combo ×12");
    XCTAssertEqualObjects([tile accessibilityLabel], @"Blitz: 1,234,567. Best combo ×12");
    XCTAssertTrue(PP_APP_OBJ(vc, NSView *, _emptyCard).hidden);

    // Lower score with a higher combo updates only the combo column and tile caption.
    [self.store recordBlitzScore:10 combo:15 difficulty:PPDifficultyNormal];
    XCTAssertEqualObjects([self labelForRow:rows[1] key:@"primaryLabel"].stringValue, @"1,234,567");
    XCTAssertEqualObjects([self labelForRow:rows[1] key:@"secondaryLabel"].stringValue, @"Best combo ×15");
    XCTAssertEqualObjects([self stringForTile:tile key:@"valueText"], @"1,234,567");
    XCTAssertEqualObjects([self stringForTile:tile key:@"captionText"], @"Best combo ×15");
}

- (void)testZeroScoreRecordsRevealLevelAndComboWithoutInventingScores {
    [self.store recordBreakoutScore:0 level:2];
    [self.store recordBlitzScore:0 combo:4 difficulty:PPDifficultyEasy];

    PPHighScoresViewController *vc = [self makeHighScores];
    [self layout:vc];

    id scoreRow = PP_APP_OBJ(vc, id, _breakoutScoreRow);
    id levelRow = PP_APP_OBJ(vc, id, _breakoutLevelRow);
    NSView *breakoutTile = PP_APP_OBJ(vc, NSView *, _breakoutTile);
    XCTAssertEqualObjects([self labelForRow:scoreRow key:@"primaryLabel"].stringValue, @"0");
    XCTAssertEqualObjects([self labelForRow:levelRow key:@"primaryLabel"].stringValue, @"Level 2");
    XCTAssertEqualObjects([self stringForTile:breakoutTile key:@"valueText"], @"—");
    XCTAssertEqualObjects([self stringForTile:breakoutTile key:@"captionText"], @"Best level 2 of 3");

    NSArray *blitzRows = PP_APP_OBJ(vc, NSMutableArray *, _blitzRows);
    XCTAssertEqualObjects([self labelForRow:blitzRows[0] key:@"primaryLabel"].stringValue, @"0");
    XCTAssertEqualObjects([self labelForRow:blitzRows[0] key:@"secondaryLabel"].stringValue, @"Best combo ×4");
    NSView *blitzTile = PP_APP_OBJ(vc, NSView *, _blitzTile);
    XCTAssertEqualObjects([self stringForTile:blitzTile key:@"valueText"], @"—");
    XCTAssertEqualObjects([self stringForTile:blitzTile key:@"captionText"], @"Best combo ×4");

    // Non-zero records exist, so the empty card is hidden even though two
    // summary tile values remain an em dash.
    XCTAssertTrue(PP_APP_OBJ(vc, NSView *, _emptyCard).hidden);
}

#pragma mark - Reset

- (void)testResetRecordsRestoresEmptyStateAndKeepsSettingsAndCalibration {
    self.store.controlSource = PPControlSourceMouse;
    self.store.difficulty = PPDifficultyHard;
    self.store.masterVolume = 0.42;
    self.store.musicVolume = 0.33;
    self.store.sfxVolume = 0.57;
    self.store.muted = YES;
    self.store.showTrackingPreview = YES;
    self.store.reduceMotionMode = 2;
    self.store.cameraDeviceID = @"camera-test-id";
    PPCalibration calibration = { 0.12, 0.91, 0.23, 0.84, YES };
    [self.store setCalibration:calibration forDeviceID:@"camera-test-id"];

    [self.store recordClassicWin:YES rally:10 difficulty:PPDifficultyNormal];
    [self.store recordBreakoutScore:4321 level:2];
    [self.store recordBlitzScore:9000 combo:7 difficulty:PPDifficultyHard];

    PPHighScoresViewController *vc = [self makeHighScores];
    [self layout:vc];
    XCTAssertTrue(PP_APP_OBJ(vc, NSView *, _emptyCard).hidden);

    // makeHighScores forces "Always On" while laying out; restore "Off" here so
    // the reset test still verifies that resetRecords keeps the motion setting.
    self.store.reduceMotionMode = 2;

    // Store notification reloads every section and reveals the empty card.
    [self.store resetRecords];

    XCTAssertFalse(PP_APP_OBJ(vc, NSView *, _emptyCard).hidden);

    NSArray *classicRows = PP_APP_OBJ(vc, NSMutableArray *, _classicRows);
    XCTAssertEqualObjects([self labelForRow:classicRows[1] key:@"primaryLabel"].stringValue, @"0 W · 0 L");
    XCTAssertEqualObjects([self labelForRow:classicRows[1] key:@"secondaryLabel"].stringValue, @"Best rally 0");
    id breakoutScoreRow = PP_APP_OBJ(vc, id, _breakoutScoreRow);
    id breakoutLevelRow = PP_APP_OBJ(vc, id, _breakoutLevelRow);
    XCTAssertEqualObjects([self labelForRow:breakoutScoreRow key:@"primaryLabel"].stringValue, @"0");
    XCTAssertEqualObjects([self labelForRow:breakoutLevelRow key:@"primaryLabel"].stringValue, @"—");
    NSArray *blitzRows = PP_APP_OBJ(vc, NSMutableArray *, _blitzRows);
    XCTAssertEqualObjects([self labelForRow:blitzRows[2] key:@"primaryLabel"].stringValue, @"0");
    XCTAssertEqualObjects([self labelForRow:blitzRows[2] key:@"secondaryLabel"].stringValue, @"Best combo ×0");

    NSView *rallyTile = PP_APP_OBJ(vc, NSView *, _rallyTile);
    NSView *breakoutTile = PP_APP_OBJ(vc, NSView *, _breakoutTile);
    NSView *blitzTile = PP_APP_OBJ(vc, NSView *, _blitzTile);
    for (NSView *tile in @[ rallyTile, breakoutTile, blitzTile ]) {
        XCTAssertEqualObjects([self stringForTile:tile key:@"valueText"], @"—");
        XCTAssertEqualObjects([self stringForTile:tile key:@"captionText"], @"No record yet");
    }

    XCTAssertEqual(self.store.controlSource, PPControlSourceMouse);
    XCTAssertEqual(self.store.difficulty, PPDifficultyHard);
    XCTAssertEqualWithAccuracy(self.store.masterVolume, 0.42, 1e-9);
    XCTAssertEqualWithAccuracy(self.store.musicVolume, 0.33, 1e-9);
    XCTAssertEqualWithAccuracy(self.store.sfxVolume, 0.57, 1e-9);
    XCTAssertTrue(self.store.muted);
    XCTAssertTrue(self.store.showTrackingPreview);
    XCTAssertEqual(self.store.reduceMotionMode, 2);
    XCTAssertEqualObjects(self.store.cameraDeviceID, @"camera-test-id");

    PPCalibration kept = [self.store calibrationForDeviceID:@"camera-test-id"];
    XCTAssertTrue(kept.calibrated);
    XCTAssertEqualWithAccuracy(kept.lowX, 0.12, 1e-9);
    XCTAssertEqualWithAccuracy(kept.highX, 0.91, 1e-9);
    XCTAssertEqualWithAccuracy(kept.lowY, 0.23, 1e-9);
    XCTAssertEqualWithAccuracy(kept.highY, 0.84, 1e-9);
}

@end
