#import "PPAppTestSupport.h"
#import "PPHomeViewController.h"
#import "PPControls.h"
#import "PPTheme.h"
#import "PPInputManager.h"

@interface PPHomeViewControllerTests : PPAppTestCase
@end

@implementation PPHomeViewControllerTests

#pragma mark - Helpers

- (PPHomeViewController *)makeHome {
    PPHomeViewController *home = [[PPHomeViewController alloc] initWithStore:self.store];
    [self makeTestWindowWithController:home size:NSMakeSize(1060.0, 760.0)];
    [home.view layoutSubtreeIfNeeded];
    return home;
}

- (NSDictionary<NSNumber *, PPControlView *> *)cardsByModeForHome:(PPHomeViewController *)home {
    NSMutableDictionary<NSNumber *, PPControlView *> *out = [NSMutableDictionary dictionary];
    for (NSView *view in PPAppAllSubviews(home.view)) {
        if (![[view accessibilityRole] isEqualToString:NSAccessibilityRadioButtonRole]) continue;
        if (![view isKindOfClass:[PPControlView class]]) continue;
        NSInteger mode = [[view valueForKey:@"mode"] integerValue];
        out[@(mode)] = (PPControlView *)view;
    }
    return out;
}

- (NSString *)recordTextForCard:(PPControlView *)card {
    return [card valueForKey:@"recordText"];
}

#pragma mark - Mode cards

- (void)testThreeModeCardsHaveRadioSemanticsAndExpectedLabels {
    PPHomeViewController *home = [self makeHome];
    NSDictionary<NSNumber *, PPControlView *> *cards = [self cardsByModeForHome:home];
    XCTAssertEqual(cards.count, 3);
    XCTAssertNotNil(cards[@(PPGameModeClassic)]);
    XCTAssertNotNil(cards[@(PPGameModeBreakout)]);
    XCTAssertNotNil(cards[@(PPGameModeBlitz)]);

    PPControlView *classic = cards[@(PPGameModeClassic)];
    PPControlView *breakout = cards[@(PPGameModeBreakout)];
    PPControlView *blitz = cards[@(PPGameModeBlitz)];

    XCTAssertEqualObjects([classic accessibilityLabel], @"Classic Pong. First to 7. Beat the AI or a friend.");
    XCTAssertEqualObjects([breakout accessibilityLabel], @"Brick Breaker. Smash bricks. Catch power-ups.");
    XCTAssertEqualObjects([blitz accessibilityLabel], @"Blitz. 60 seconds. Stack combos.");

    for (PPControlView *card in @[ classic, breakout, blitz ]) {
        XCTAssertEqualObjects([card accessibilityRole], NSAccessibilityRadioButtonRole);
        XCTAssertTrue([card isAccessibilityElement]);
        XCTAssertGreaterThan(card.frame.size.width, 200.0);
        XCTAssertEqualWithAccuracy(card.frame.size.height, 212.0, 1.0);
    }

    // Classic is selected by default; the others are not.
    XCTAssertEqual([[classic accessibilityValue] integerValue], 1);
    XCTAssertEqual([[breakout accessibilityValue] integerValue], 0);
    XCTAssertEqual([[blitz accessibilityValue] integerValue], 0);
    XCTAssertEqualObjects([classic accessibilityHelp], @"Selected. Press to configure this mode.");
    XCTAssertEqualObjects([breakout accessibilityHelp], @"Press to select this mode.");
    XCTAssertEqualObjects([blitz accessibilityHelp], @"Press to select this mode.");
    XCTAssertEqual(home.selectedMode, PPGameModeClassic);
}

- (void)testModeCardSelectionPersistsAndUpdatesLaunchPanel {
    PPHomeViewController *home = [self makeHome];
    NSDictionary<NSNumber *, PPControlView *> *cards = [self cardsByModeForHome:home];

    // Pressing a radio card selects it, updates values and writes lastMode.
    [cards[@(PPGameModeBreakout)] performPress];
    XCTAssertEqual(home.selectedMode, PPGameModeBreakout);
    XCTAssertEqual([[cards[@(PPGameModeBreakout)] accessibilityValue] integerValue], 1);
    XCTAssertEqual([[cards[@(PPGameModeClassic)] accessibilityValue] integerValue], 0);
    XCTAssertEqual([self.store.defaults integerForKey:@"com.pongpop.ui.lastMode"], PPGameModeBreakout);

    NSTextField *panelTitle = PP_APP_OBJ(home, NSTextField *, _panelTitleLabel);
    XCTAssertEqualObjects(panelTitle.stringValue, @"Brick Breaker");
    XCTAssertEqualObjects([PP_APP_OBJ(home, PPButton *, _playButton) title], @"Play Brick Breaker");
    XCTAssertTrue(PP_APP_OBJ(home, NSStackView *, _difficultyRow).hidden);
    XCTAssertTrue(PP_APP_OBJ(home, NSStackView *, _opponentRow).hidden);
    XCTAssertTrue(PP_APP_OBJ(home, PPSegmentedControl *, _sourceControl).enabled);

    // Blitz keeps difficulty visible but has no opponent row.
    [cards[@(PPGameModeBlitz)] performPress];
    XCTAssertEqual(home.selectedMode, PPGameModeBlitz);
    XCTAssertEqual([self.store.defaults integerForKey:@"com.pongpop.ui.lastMode"], PPGameModeBlitz);
    XCTAssertEqualObjects(panelTitle.stringValue, @"Blitz");
    XCTAssertEqualObjects([PP_APP_OBJ(home, PPButton *, _playButton) title], @"Play Blitz");
    XCTAssertFalse(PP_APP_OBJ(home, NSStackView *, _difficultyRow).hidden);
    XCTAssertTrue(PP_APP_OBJ(home, NSStackView *, _opponentRow).hidden);

    // Classic shows both difficulty and opponent.
    [home selectMode:PPGameModeClassic];
    XCTAssertEqual([self.store.defaults integerForKey:@"com.pongpop.ui.lastMode"], PPGameModeClassic);
    XCTAssertEqualObjects(panelTitle.stringValue, @"Classic Pong");
    XCTAssertEqualObjects([PP_APP_OBJ(home, PPButton *, _playButton) title], @"Play Classic Pong");
    XCTAssertFalse(PP_APP_OBJ(home, NSStackView *, _difficultyRow).hidden);
    XCTAssertFalse(PP_APP_OBJ(home, NSStackView *, _opponentRow).hidden);

    // Out-of-range selections are ignored.
    [home selectMode:(PPGameMode)99];
    [home selectMode:(PPGameMode)-3];
    XCTAssertEqual(home.selectedMode, PPGameModeClassic);

    // Persisted choice is restored by a brand-new controller.
    [home selectMode:PPGameModeBlitz];
    PPHomeViewController *second = [self makeHome];
    XCTAssertEqual(second.selectedMode, PPGameModeBlitz);
    NSDictionary<NSNumber *, PPControlView *> *secondCards = [self cardsByModeForHome:second];
    XCTAssertEqual([[secondCards[@(PPGameModeBlitz)] accessibilityValue] integerValue], 1);
    XCTAssertEqual([[secondCards[@(PPGameModeClassic)] accessibilityValue] integerValue], 0);
    XCTAssertEqualObjects([PP_APP_OBJ(second, NSTextField *, _panelTitleLabel) stringValue], @"Blitz");
}

#pragma mark - Records

- (void)testRecordFootersAndSummariesPerModeAndDifficulty {
    PPHomeViewController *home = [self makeHome];
    NSDictionary<NSNumber *, PPControlView *> *cards = [self cardsByModeForHome:home];
    NSTextField *titleLabel = PP_APP_OBJ(home, NSTextField *, _summaryTitleLabel);
    NSTextField *primary = PP_APP_OBJ(home, NSTextField *, _summaryPrimaryLabel);
    NSTextField *secondary = PP_APP_OBJ(home, NSTextField *, _summarySecondaryLabel);
    NSView *summaryBox = PP_APP_OBJ(home, NSView *, _summaryBox);

    // Empty state across all three cards.
    XCTAssertEqualObjects([self recordTextForCard:cards[@(PPGameModeClassic)]], @"NO WINS YET · BEST RALLY 0");
    XCTAssertEqualObjects([self recordTextForCard:cards[@(PPGameModeBreakout)]], @"NO SCORE YET · 3 LEVELS");
    XCTAssertEqualObjects([self recordTextForCard:cards[@(PPGameModeBlitz)]], @"NO SCORE YET · 60 SEC");

    // Classic empty summary (selected by default, Normal difficulty).
    XCTAssertEqualObjects(titleLabel.stringValue, @"CLASSIC PONG  ·  NORMAL");
    XCTAssertEqualObjects(primary.stringValue, @"No matches played yet");
    XCTAssertEqualObjects(secondary.stringValue, @"First to 7 points. Win a match to start your record.");
    XCTAssertEqualObjects([summaryBox accessibilityLabel],
                          @"CLASSIC PONG  ·  NORMAL. No matches played yet. First to 7 points. Win a match to start your record.");

    // Classic record on Normal.
    [self.store recordClassicWin:YES rally:12 difficulty:PPDifficultyNormal];
    XCTAssertEqualObjects([self recordTextForCard:cards[@(PPGameModeClassic)]], @"BEST RALLY 12 · 1 WINS");
    XCTAssertEqualObjects(primary.stringValue, @"Best rally 12");
    XCTAssertEqualObjects(secondary.stringValue, @"1 wins  ·  0 losses  ·  Best rally 12");
    XCTAssertEqualObjects([summaryBox accessibilityLabel],
                          @"CLASSIC PONG  ·  NORMAL. Best rally 12. 1 wins  ·  0 losses  ·  Best rally 12");

    // Breakout empty summary, then records with comma formatting.
    [home selectMode:PPGameModeBreakout];
    XCTAssertEqualObjects(titleLabel.stringValue, @"BRICK BREAKER  ·  SOLO");
    XCTAssertEqualObjects(primary.stringValue, @"No high score yet");
    XCTAssertEqualObjects(secondary.stringValue, @"3 levels  ·  3 lives  ·  Wide Paddle and Multi-Ball pickups.");
    XCTAssertEqualObjects([summaryBox accessibilityLabel],
                          @"BRICK BREAKER  ·  SOLO. No high score yet. 3 levels  ·  3 lives  ·  Wide Paddle and Multi-Ball pickups.");

    [self.store recordBreakoutScore:1234 level:2];
    XCTAssertEqualObjects([self recordTextForCard:cards[@(PPGameModeBreakout)]], @"BEST 1,234 · LEVEL 2");
    XCTAssertEqualObjects(primary.stringValue, @"High score 1,234");
    XCTAssertEqualObjects(secondary.stringValue, @"Best level 2 of 3  ·  3 lives per run");
    XCTAssertEqualObjects([summaryBox accessibilityLabel],
                          @"BRICK BREAKER  ·  SOLO. High score 1,234. Best level 2 of 3  ·  3 lives per run");

    [self.store recordBreakoutScore:2000 level:3];
    XCTAssertEqualObjects([self recordTextForCard:cards[@(PPGameModeBreakout)]], @"BEST 2,000 · LEVEL 3");
    XCTAssertEqualObjects(secondary.stringValue, @"Best level 3 of 3  ·  3 lives per run");

    // Blitz empty summary, then records on Normal.
    [home selectMode:PPGameModeBlitz];
    XCTAssertEqualObjects(titleLabel.stringValue, @"BLITZ  ·  NORMAL");
    XCTAssertEqualObjects(primary.stringValue, @"No high score yet");
    XCTAssertEqualObjects(secondary.stringValue, @"60-second score attack  ·  Misses cost 3 seconds.");
    XCTAssertEqualObjects([summaryBox accessibilityLabel],
                          @"BLITZ  ·  NORMAL. No high score yet. 60-second score attack  ·  Misses cost 3 seconds.");

    [self.store recordBlitzScore:9876 combo:7 difficulty:PPDifficultyNormal];
    XCTAssertEqualObjects([self recordTextForCard:cards[@(PPGameModeBlitz)]], @"BEST 9,876 · COMBO ×7");
    XCTAssertEqualObjects(primary.stringValue, @"High score 9,876");
    XCTAssertEqualObjects(secondary.stringValue, @"Best combo ×7  ·  60-second score attack");

    // Switching difficulty shows that difficulty's records (and updates section titles).
    self.store.difficulty = PPDifficultyEasy;
    XCTAssertEqualObjects(titleLabel.stringValue, @"BLITZ  ·  EASY");
    XCTAssertEqualObjects(primary.stringValue, @"No high score yet");
    XCTAssertEqualObjects([self recordTextForCard:cards[@(PPGameModeBlitz)]], @"NO SCORE YET · 60 SEC");
    XCTAssertEqualObjects([self recordTextForCard:cards[@(PPGameModeBreakout)]], @"BEST 2,000 · LEVEL 3");

    [home selectMode:PPGameModeClassic];
    XCTAssertEqualObjects(titleLabel.stringValue, @"CLASSIC PONG  ·  EASY");
    XCTAssertEqualObjects(primary.stringValue, @"No matches played yet");
    XCTAssertEqualObjects([self recordTextForCard:cards[@(PPGameModeClassic)]], @"NO WINS YET · BEST RALLY 0");

    // Hard Blitz records stay isolated from Normal and Easy.
    [self.store recordBlitzScore:500 combo:2 difficulty:PPDifficultyHard];
    self.store.difficulty = PPDifficultyHard;
    [home selectMode:PPGameModeBlitz];
    XCTAssertEqualObjects(titleLabel.stringValue, @"BLITZ  ·  HARD");
    XCTAssertEqualObjects(primary.stringValue, @"High score 500");
    XCTAssertEqualObjects(secondary.stringValue, @"Best combo ×2  ·  60-second score attack");
    XCTAssertEqualObjects([self recordTextForCard:cards[@(PPGameModeBlitz)]], @"BEST 500 · COMBO ×2");

    // Reloading from the store keeps labels in sync.
    self.store.difficulty = PPDifficultyNormal;
    [home reloadFromStore];
    XCTAssertEqualObjects(titleLabel.stringValue, @"BLITZ  ·  NORMAL");
    XCTAssertEqualObjects(primary.stringValue, @"High score 9,876");
    XCTAssertEqualObjects(secondary.stringValue, @"Best combo ×7  ·  60-second score attack");
}

#pragma mark - Hints and sources

- (void)testControlHintsAndCameraUIForEachModeAndSource {
    PPHomeViewController *home = [self makeHome];
    NSTextField *hint = PP_APP_OBJ(home, NSTextField *, _hintLabel);
    NSTextField *cameraNote = PP_APP_OBJ(home, NSTextField *, _cameraNoteLabel);
    PPButton *cameraButton = PP_APP_OBJ(home, PPButton *, _cameraSetupButton);
    NSTextField *playHint = PP_APP_OBJ(home, NSTextField *, _playHintLabel);
    PPSegmentedControl *source = PP_APP_OBJ(home, PPSegmentedControl *, _sourceControl);

    NSDictionary<NSString *, NSDictionary<NSNumber *, NSString *> *> *expected = @{
        @"Classic": @{
            @0: @"Move with W / S or ↑ / ↓. Space serves; every paddle hit adds speed and spin.",
            @1: @"Move the pointer up / down over the arena. Click or press Space to serve.",
            @2: @"Move your whole hand up / down. Keep it 40–80 cm from the camera.",
        },
        @"Breakout": @{
            @0: @"Move with A / D or ← / →. Space launches the ball; clear every brick to advance.",
            @1: @"Move the pointer left / right over the arena. Click or press Space to launch.",
            @2: @"Move your whole hand left / right. Clear bricks without a paddle touch to build combos.",
        },
        @"Blitz": @{
            @0: @"Move with W / S or ↑ / ↓. Bounce the ball into the lit right-wall zones for 100 × combo.",
            @1: @"Move the pointer up / down over the arena. Hit the lit right-wall zones to score.",
            @2: @"Move your whole hand up / down. Hit the lit wall zones; misses cost 3 seconds.",
        },
    };
    NSArray<NSNumber *> *modes = @[ @(PPGameModeClassic), @(PPGameModeBreakout), @(PPGameModeBlitz) ];
    NSArray<NSString *> *modeKeys = @[ @"Classic", @"Breakout", @"Blitz" ];
    for (NSUInteger m = 0; m < modes.count; m++) {
        [home selectMode:(PPGameMode)modes[m].integerValue];
        for (NSInteger src = 0; src <= 2; src++) {
            self.store.controlSource = src;
            XCTAssertEqualObjects(hint.stringValue, expected[modeKeys[m]][@(src)],
                                  @"Hint mismatch for %@ source %ld", modeKeys[m], (long)src);
            XCTAssertEqual(source.selectedIndex, src);
            BOOL camera = (src == PPControlSourceCamera);
            XCTAssertEqual(cameraNote.hidden, !camera);
            XCTAssertEqual(cameraButton.hidden, !camera);
            XCTAssertEqualObjects(playHint.stringValue,
                                  camera ? @"Camera permission is requested on Play" : @"Press Return to launch");
            XCTAssertTrue(source.enabled);
        }
    }

    XCTAssertEqualObjects(cameraNote.stringValue,
                          @"Privacy: video stays on this Mac, is never saved or sent, and is only used to track your hand. Permission is requested when you press Play.");
    XCTAssertEqualObjects(cameraButton.title, @"Set Up & Calibrate Camera…");
    XCTAssertEqualObjects(cameraButton.accessibilityHelp, @"Open the camera preview and five-second calibration sheet.");

    // Driving the control directly writes the store.
    [home selectMode:PPGameModeClassic];
    self.store.controlSource = PPControlSourceKeyboard;
    [source setSelectedIndex:PPControlSourceCamera notify:YES];
    XCTAssertEqual(self.store.controlSource, PPControlSourceCamera);
    XCTAssertEqualObjects(hint.stringValue, expected[@"Classic"][@2]);
    XCTAssertFalse(cameraNote.hidden);
    XCTAssertFalse(cameraButton.hidden);

    [source setSelectedIndex:PPControlSourceMouse notify:YES];
    XCTAssertEqual(self.store.controlSource, PPControlSourceMouse);
    XCTAssertEqualObjects(hint.stringValue, expected[@"Classic"][@1]);
    XCTAssertTrue(cameraNote.hidden);
    XCTAssertTrue(cameraButton.hidden);
}

- (void)testLocal2POverridePersistsAcrossModeSwitches {
    self.store.controlSource = PPControlSourceCamera;
    PPHomeViewController *home = [self makeHome];
    PPSegmentedControl *opponent = PP_APP_OBJ(home, PPSegmentedControl *, _opponentControl);
    PPSegmentedControl *source = PP_APP_OBJ(home, PPSegmentedControl *, _sourceControl);
    NSStackView *opponentRow = PP_APP_OBJ(home, NSStackView *, _opponentRow);
    NSTextField *hint = PP_APP_OBJ(home, NSTextField *, _hintLabel);
    NSTextField *cameraNote = PP_APP_OBJ(home, NSTextField *, _cameraNoteLabel);
    PPButton *cameraButton = PP_APP_OBJ(home, PPButton *, _cameraSetupButton);
    NSTextField *playHint = PP_APP_OBJ(home, NSTextField *, _playHintLabel);
    NSTextField *summaryTitle = PP_APP_OBJ(home, NSTextField *, _summaryTitleLabel);
    NSTextField *summaryPrimary = PP_APP_OBJ(home, NSTextField *, _summaryPrimaryLabel);
    NSTextField *summarySecondary = PP_APP_OBJ(home, NSTextField *, _summarySecondaryLabel);
    NSView *summaryBox = PP_APP_OBJ(home, NSView *, _summaryBox);
    NSString *twoPlayerHint = @"Local 2P uses the keyboard: Player 1 moves with W / S, Player 2 with ↑ / ↓. Space serves.";
    NSString *twoPlayerSecondary = @"Player 1: W / S  ·  Player 2: ↑ / ↓  ·  First to 7 wins.";

    [opponent setSelectedIndex:1 notify:YES];
    XCTAssertEqual(opponent.selectedIndex, 1);
    XCTAssertEqualObjects(hint.stringValue, twoPlayerHint);
    XCTAssertEqual(source.selectedIndex, PPControlSourceKeyboard);
    XCTAssertFalse(source.enabled);
    XCTAssertEqualObjects(source.accessibilityHelp, @"Local 2P uses the keyboard only.");
    XCTAssertTrue(cameraNote.hidden);
    XCTAssertTrue(cameraButton.hidden);
    XCTAssertEqualObjects(playHint.stringValue, @"Press Return to launch");
    XCTAssertEqualObjects(summaryTitle.stringValue, @"LOCAL 2P");
    XCTAssertEqualObjects(summaryPrimary.stringValue, @"Head-to-head on one keyboard");
    XCTAssertEqualObjects(summarySecondary.stringValue, twoPlayerSecondary);
    NSString *twoPlayerSummary = [NSString stringWithFormat:@"LOCAL 2P. Head-to-head on one keyboard. %@", twoPlayerSecondary];
    XCTAssertEqualObjects([summaryBox accessibilityLabel], twoPlayerSummary);
    XCTAssertEqual(self.store.controlSource, PPControlSourceCamera, @"Choosing 2P must not overwrite the stored source");

    // Switch to Breakout: the stored camera source is shown again.
    [home selectMode:PPGameModeBreakout];
    XCTAssertTrue(opponentRow.hidden);
    XCTAssertTrue(source.enabled);
    XCTAssertEqual(source.selectedIndex, PPControlSourceCamera);
    XCTAssertFalse(cameraNote.hidden);
    XCTAssertFalse(cameraButton.hidden);
    XCTAssertEqualObjects(playHint.stringValue, @"Camera permission is requested on Play");
    XCTAssertEqualObjects(hint.stringValue,
                          @"Move your whole hand left / right. Clear bricks without a paddle touch to build combos.");

    // Stored source change to Mouse shows up on non-Classic modes.
    self.store.controlSource = PPControlSourceMouse;
    XCTAssertEqual(source.selectedIndex, PPControlSourceMouse);
    XCTAssertEqualObjects(hint.stringValue,
                          @"Move the pointer left / right over the arena. Click or press Space to launch.");
    XCTAssertTrue(cameraNote.hidden);

    // Blitz uses the stored mouse source.
    [home selectMode:PPGameModeBlitz];
    XCTAssertEqual(source.selectedIndex, PPControlSourceMouse);
    XCTAssertTrue(source.enabled);
    XCTAssertEqualObjects(hint.stringValue,
                          @"Move the pointer up / down over the arena. Hit the lit right-wall zones to score.");

    // Return to Classic: the 2P keyboard override is still active.
    self.store.controlSource = PPControlSourceCamera;
    [home selectMode:PPGameModeClassic];
    XCTAssertFalse(opponentRow.hidden);
    XCTAssertEqual(opponent.selectedIndex, 1);
    XCTAssertEqualObjects(hint.stringValue, twoPlayerHint);
    XCTAssertEqual(source.selectedIndex, PPControlSourceKeyboard);
    XCTAssertFalse(source.enabled);
    XCTAssertTrue(cameraNote.hidden);
    XCTAssertTrue(cameraButton.hidden);
    XCTAssertEqualObjects(playHint.stringValue, @"Press Return to launch");
    XCTAssertEqualObjects(summaryTitle.stringValue, @"LOCAL 2P");

    // Choosing 1P vs AI restores the stored camera source on Classic.
    [opponent setSelectedIndex:0 notify:YES];
    XCTAssertEqualObjects(hint.stringValue,
                          @"Move your whole hand up / down. Keep it 40–80 cm from the camera.");
    XCTAssertEqual(source.selectedIndex, PPControlSourceCamera);
    XCTAssertTrue(source.enabled);
    XCTAssertFalse(cameraNote.hidden);
    XCTAssertFalse(cameraButton.hidden);
    XCTAssertEqualObjects(playHint.stringValue, @"Camera permission is requested on Play");
    XCTAssertEqualObjects(summaryTitle.stringValue, @"CLASSIC PONG  ·  NORMAL");
    XCTAssertEqualObjects(summaryPrimary.stringValue, @"No matches played yet");
}

- (void)testSegmentedControlsRespectNotifyFlagAndReload {
    PPHomeViewController *home = [self makeHome];
    PPSegmentedControl *difficulty = PP_APP_OBJ(home, PPSegmentedControl *, _difficultyControl);
    PPSegmentedControl *opponent = PP_APP_OBJ(home, PPSegmentedControl *, _opponentControl);
    PPSegmentedControl *source = PP_APP_OBJ(home, PPSegmentedControl *, _sourceControl);
    NSTextField *hint = PP_APP_OBJ(home, NSTextField *, _hintLabel);
    NSString *defaultHint = hint.stringValue;

    XCTAssertEqual(difficulty.selectedIndex, PPDifficultyNormal);
    XCTAssertEqual(opponent.selectedIndex, 0);
    XCTAssertEqual(source.selectedIndex, PPControlSourceKeyboard);

    // notify:NO edits the control only; the store stays untouched.
    [difficulty setSelectedIndex:2 notify:NO];
    XCTAssertEqual(difficulty.selectedIndex, 2);
    XCTAssertEqual(self.store.difficulty, PPDifficultyNormal);
    [opponent setSelectedIndex:1 notify:NO];
    XCTAssertEqual(opponent.selectedIndex, 1);
    XCTAssertEqualObjects(hint.stringValue, defaultHint);
    XCTAssertTrue(source.enabled);
    [source setSelectedIndex:2 notify:NO];
    XCTAssertEqual(source.selectedIndex, 2);
    XCTAssertEqual(self.store.controlSource, PPControlSourceKeyboard);
    XCTAssertTrue(PP_APP_OBJ(home, NSTextField *, _cameraNoteLabel).hidden);

    [home reloadFromStore];
    XCTAssertEqual(difficulty.selectedIndex, PPDifficultyNormal);
    XCTAssertEqual(opponent.selectedIndex, 0);
    XCTAssertEqual(source.selectedIndex, PPControlSourceKeyboard);

    // notify:YES writes to the store.
    [difficulty setSelectedIndex:0 notify:YES];
    XCTAssertEqual(self.store.difficulty, PPDifficultyEasy);
    [difficulty setSelectedIndex:2 notify:YES];
    XCTAssertEqual(self.store.difficulty, PPDifficultyHard);
    [source setSelectedIndex:1 notify:YES];
    XCTAssertEqual(self.store.controlSource, PPControlSourceMouse);

    // External store mutation reloads controls.
    self.store.difficulty = PPDifficultyNormal;
    self.store.controlSource = PPControlSourceCamera;
    XCTAssertEqual(difficulty.selectedIndex, PPDifficultyNormal);
    XCTAssertEqual(source.selectedIndex, PPControlSourceCamera);
    XCTAssertFalse(PP_APP_OBJ(home, NSTextField *, _cameraNoteLabel).hidden);
}

#pragma mark - Launch and callbacks

- (void)testLaunchCallbacksAndKeyboardActivation {
    PPHomeViewController *home = [self makeHome];
    PPButton *playButton = PP_APP_OBJ(home, PPButton *, _playButton);
    PPButton *cameraButton = PP_APP_OBJ(home, PPButton *, _cameraSetupButton);
    NSMutableArray<NSArray<NSNumber *> *> *calls = [NSMutableArray array];
    home.onPlay = ^(PPGameMode mode, PPDifficulty difficulty, PPOpponent opponent) {
        [calls addObject:@[ @(mode), @(difficulty), @(opponent) ]];
    };
    __block NSInteger cameraSetupCalls = 0;
    home.onOpenCameraSetup = ^{ cameraSetupCalls++; };

    self.store.difficulty = PPDifficultyHard;
    [playButton performPress];
    XCTAssertEqual(calls.count, 1);
    XCTAssertEqualObjects(calls.lastObject, (@[ @(PPGameModeClassic), @(PPDifficultyHard), @(PPOpponentAI) ]));

    // Programmatic selection + Space launches.
    [home selectMode:PPGameModeBreakout];
    [home keyDown:[self keyDownEventWithKeyCode:49 characters:@" " modifiers:0]];
    XCTAssertEqual(calls.count, 2);
    XCTAssertEqualObjects(calls.lastObject, (@[ @(PPGameModeBreakout), @(PPDifficultyHard), @(PPOpponentAI) ]));

    // Return and keypad Enter also launch.
    [home selectMode:PPGameModeBlitz];
    [home keyDown:[self keyDownEventWithKeyCode:36 characters:@"\r" modifiers:0]];
    XCTAssertEqual(calls.count, 3);
    XCTAssertEqualObjects(calls.lastObject, (@[ @(PPGameModeBlitz), @(PPDifficultyHard), @(PPOpponentAI) ]));
    [home keyDown:[self keyDownEventWithKeyCode:76 characters:@"\r" modifiers:0]];
    XCTAssertEqual(calls.count, 4);
    XCTAssertEqualObjects(calls.lastObject, (@[ @(PPGameModeBlitz), @(PPDifficultyHard), @(PPOpponentAI) ]));

    // Local 2P launches as Local2P for Classic only.
    [home selectMode:PPGameModeClassic];
    [PP_APP_OBJ(home, PPSegmentedControl *, _opponentControl) setSelectedIndex:1 notify:YES];
    [home launchSelectedMode];
    XCTAssertEqual(calls.count, 5);
    XCTAssertEqualObjects(calls.lastObject, (@[ @(PPGameModeClassic), @(PPDifficultyHard), @(PPOpponentLocal2P) ]));

    [home selectMode:PPGameModeBreakout];
    [home launchSelectedMode];
    XCTAssertEqual(calls.count, 6);
    XCTAssertEqualObjects(calls.lastObject, (@[ @(PPGameModeBreakout), @(PPDifficultyHard), @(PPOpponentAI) ]));

    // Cmd+Return and unrelated keys do not launch.
    NSEvent *cmdReturn = [self keyDownEventWithKeyCode:36 characters:@"\r" modifiers:NSEventModifierFlagCommand];
    [home keyDown:cmdReturn];
    [home keyDown:[self keyDownEventWithKeyCode:0 characters:@"a" modifiers:0]];
    XCTAssertEqual(calls.count, 6, @"Cmd+Return and plain typing must not launch a match");

    // Difficulty changes flow through onPlay.
    self.store.difficulty = PPDifficultyEasy;
    [home launchSelectedMode];
    XCTAssertEqual(calls.count, 7);
    XCTAssertEqualObjects(calls.lastObject, (@[ @(PPGameModeBreakout), @(PPDifficultyEasy), @(PPOpponentAI) ]));

    // Camera setup callback fires from the launch-panel button.
    self.store.controlSource = PPControlSourceCamera;
    XCTAssertFalse(cameraButton.hidden);
    [cameraButton performPress];
    XCTAssertEqual(cameraSetupCalls, 1);

    // Without a callback, launching is a safe no-op.
    home.onPlay = nil;
    home.onOpenCameraSetup = nil;
    [home launchSelectedMode];
    [cameraButton performPress];
    XCTAssertEqual(calls.count, 7);
    XCTAssertEqual(cameraSetupCalls, 1);

    // Focus lands on the hero Play button.
    NSWindow *window = home.view.window;
    [home focusPlayButton];
    XCTAssertTrue(window.firstResponder == playButton);
    XCTAssertTrue(playButton.focusRingVisible);
}

@end
