import XCTest

final class EasyProQuickStartSmokeUITests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testProBaselinePreservesExistingHomeShell() {
        let app = UITestLaunch.app(start: "home", reset: true, seed: false)
        app.launch()

        let calendar = app.el("Home.Tile.Calendar")
        if !calendar.waitForExistence(timeout: 6) {
            attachUITestDebug(app, name: "EasyPro_ProHomeMissing")
        }
        XCTAssertTrue(calendar.exists, "Expected existing installations and legacy UI suites to retain the Pro Home shell.")
        XCTAssertFalse(app.el("Easy.Home.JustStartTimer").exists)
    }

    func testEasyHomeExposesThreeStartsAndLaunchesCardioTimer() {
        let app = easyApp()
        app.launch()

        let follow = app.el("Easy.Home.FollowWorkout")
        let freestyle = app.el("Easy.Home.GymFreestyle")
        let timer = app.el("Easy.Home.JustStartTimer")
        if !timer.waitForExistence(timeout: 6) {
            attachUITestDebug(app, name: "EasyPro_EasyHomeMissing")
        }
        XCTAssertTrue(follow.exists)
        XCTAssertTrue(freestyle.exists)
        XCTAssertTrue(timer.exists)

        timer.tap()
        let cardio = app.el("QuickStart.Style.cardio")
        if !cardio.waitForExistence(timeout: 4) {
            attachUITestDebug(app, name: "EasyPro_TimerStylesMissing")
        }
        XCTAssertTrue(cardio.exists)
        cardio.tap()

        let session = app.el("QuickStart.Session.Screen")
        if !session.waitForExistence(timeout: 6) {
            attachUITestDebug(app, name: "EasyPro_TimerSessionMissing")
        }
        XCTAssertTrue(session.exists)
        XCTAssertTrue(app.el("QuickStart.Session.Pause").exists)
        XCTAssertTrue(app.staticTexts["Cardio"].exists)
    }


    func testEasyGymFreestyleStartsUnnamedExercise() {
        let app = easyApp()
        app.launch()

        let gym = app.el("Easy.Home.GymFreestyle")
        XCTAssertTrue(gym.waitForExistence(timeout: 6))
        gym.tap()

        let startUnnamed = app.el("GymFreestyle.StartUnnamed")
        if !startUnnamed.waitForExistence(timeout: 4) {
            attachUITestDebug(app, name: "EasyPro_GymFreestyleStartMissing")
        }
        XCTAssertTrue(startUnnamed.exists)
        startUnnamed.tap()

        let session = app.el("GymFreestyle.Session.Screen")
        if !session.waitForExistence(timeout: 6) {
            attachUITestDebug(app, name: "EasyPro_GymFreestyleSessionMissing")
        }
        XCTAssertTrue(session.exists)

        let finish = app.el("GymFreestyle.FinishExercise")
        if !finish.waitForExistence(timeout: 4) {
            attachUITestDebug(app, name: "EasyPro_GymFreestyleFinishMissing")
        }
        XCTAssertTrue(finish.exists)
        finish.tap()

        let picker = app.el("ExercisePicker.Screen")
        if !picker.waitForExistence(timeout: 4) {
            attachUITestDebug(app, name: "EasyPro_GymFreestyleNextPickerMissing")
        }
        XCTAssertTrue(picker.exists)
        app.buttons["Close"].tap()
        XCTAssertTrue(app.staticTexts["Exercise finished"].waitForExistence(timeout: 4))
    }

    func testEasyGymFreestyleCanResumeFromLauncher() {
        let app = easyApp()
        app.launch()
        let gym = app.el("Easy.Home.GymFreestyle")
        XCTAssertTrue(gym.waitForExistence(timeout: 6))
        gym.tap()
        let start = app.el("GymFreestyle.StartUnnamed")
        XCTAssertTrue(start.waitForExistence(timeout: 4))
        start.tap()
        XCTAssertTrue(app.el("GymFreestyle.Session.Screen").waitForExistence(timeout: 6))
        let back = app.buttons["BackButton"]
        if !back.waitForExistence(timeout: 4) {
            attachUITestDebug(app, name: "EasyPro_FreestyleBackMissing")
        }
        XCTAssertTrue(back.exists)
        back.tap()
        let resume = app.el("GymFreestyle.Resume")
        if !resume.waitForExistence(timeout: 6) {
            attachUITestDebug(app, name: "EasyPro_FreestyleResumeMissing")
        }
        XCTAssertTrue(resume.exists)
        XCTAssertFalse(app.el("GymFreestyle.StartUnnamed").exists)
        resume.tap()
        XCTAssertTrue(app.el("GymFreestyle.Session.Screen").waitForExistence(timeout: 6))
        XCTAssertTrue(app.el("GymFreestyle.FinishExercise").exists)
    }

    func testFreestyleWorkoutControlsAndCompletedSummary() {
        let app = easyApp()
        app.launch()
        let gym = app.el("Easy.Home.GymFreestyle")
        XCTAssertTrue(gym.waitForExistence(timeout: 6))
        gym.tap()
        let start = app.el("GymFreestyle.StartUnnamed")
        XCTAssertTrue(start.waitForExistence(timeout: 4))
        start.tap()
        XCTAssertTrue(app.el("GymFreestyle.Session.Screen").waitForExistence(timeout: 6))

        let pause = app.el("GymFreestyle.PauseWorkout")
        if !pause.waitForExistence(timeout: 4) {
            attachUITestDebug(app, name: "EasyPro_FreestylePauseMissing")
        }
        XCTAssertTrue(pause.exists)
        pause.tap()
        let resume = app.el("GymFreestyle.ResumeWorkout")
        XCTAssertTrue(resume.waitForExistence(timeout: 4))
        resume.tap()

        let finishExercise = app.el("GymFreestyle.FinishExercise")
        XCTAssertTrue(finishExercise.waitForExistence(timeout: 4))
        finishExercise.tap()
        let picker = app.el("ExercisePicker.Screen")
        XCTAssertTrue(picker.waitForExistence(timeout: 4))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.el("GymFreestyle.CompletedList").waitForExistence(timeout: 4))

        let another = app.el("GymFreestyle.StartAnotherUnnamed")
        XCTAssertTrue(another.waitForExistence(timeout: 4))
        another.tap()
        XCTAssertTrue(app.el("GymFreestyle.FinishExercise").waitForExistence(timeout: 4))

        let finishWorkout = app.el("GymFreestyle.FinishWorkout")
        XCTAssertTrue(finishWorkout.waitForExistence(timeout: 4))
        finishWorkout.tap()
        let confirm = app.el("GymFreestyle.ConfirmFinishWorkout")
        XCTAssertTrue(confirm.waitForExistence(timeout: 4))
        confirm.tap()
        let summary = app.el("GymFreestyle.WorkoutSummary")
        if !summary.waitForExistence(timeout: 6) {
            attachUITestDebug(app, name: "EasyPro_FreestyleSummaryMissing")
        }
        XCTAssertTrue(summary.exists)
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "GymFreestyle.SummaryExercise").count, 2)
        XCTAssertFalse(app.el("GymFreestyle.FinishWorkout").exists)
    }

    func testFreestyleCatalogChoiceRequiresExplicitStart() {
        let app = UITestLaunch.app(
            start: "home", reset: true, seed: true,
            extraEnv: ["UITESTS_EASY_MODE": "1", "UITESTS_FREESTYLE_CATALOG": "1"]
        )
        app.launch()
        let gym = app.el("Easy.Home.GymFreestyle")
        XCTAssertTrue(gym.waitForExistence(timeout: 6))
        gym.tap()
        let choose = app.el("GymFreestyle.ChooseFirst")
        XCTAssertTrue(choose.waitForExistence(timeout: 4))
        choose.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 6))
        search.tap()
        search.typeText("UITest Row Machine")
        let row = app.staticTexts["UITest Row Machine"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        row.tap()
        let start = app.el("GymFreestyle.StartSelected")
        XCTAssertTrue(start.waitForExistence(timeout: 6))
        XCTAssertFalse(app.el("GymFreestyle.Session.Screen").exists)
        start.tap()
        XCTAssertTrue(app.el("GymFreestyle.FinishExercise").waitForExistence(timeout: 6))
        app.el("GymFreestyle.FinishExercise").tap()
        let nextSearch = app.searchFields.firstMatch
        XCTAssertTrue(nextSearch.waitForExistence(timeout: 6))
        nextSearch.tap()
        nextSearch.typeText("UITest Row Machine")
        let nextPicker = app.el("ExercisePicker.Screen")
        XCTAssertTrue(nextPicker.waitForExistence(timeout: 6))
        let nextRow = nextPicker.staticTexts["UITest Row Machine"].firstMatch
        if !nextRow.waitForExistence(timeout: 6) {
            attachUITestDebug(app, name: "EasyPro_FreestyleNextCatalogRowMissing")
        }
        XCTAssertTrue(nextRow.exists)
        nextRow.tap()
        let startNext = app.el("GymFreestyle.StartSelectedNext")
        XCTAssertTrue(startNext.waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Exercise finished"].exists)
        XCTAssertFalse(app.el("GymFreestyle.FinishExercise").exists)
        startNext.tap()
        XCTAssertTrue(app.el("GymFreestyle.FinishExercise").waitForExistence(timeout: 6))
    }

    func testCompletedFreestyleWorkoutAppearsInHistory() {
        let app = easyApp()
        app.launch()
        let gym = app.el("Easy.Home.GymFreestyle")
        XCTAssertTrue(gym.waitForExistence(timeout: 6))
        gym.tap()
        let start = app.el("GymFreestyle.StartUnnamed")
        XCTAssertTrue(start.waitForExistence(timeout: 4))
        start.tap()
        let finish = app.el("GymFreestyle.FinishWorkout")
        XCTAssertTrue(finish.waitForExistence(timeout: 6))
        finish.tap()
        let confirm = app.el("GymFreestyle.ConfirmFinishWorkout")
        XCTAssertTrue(confirm.waitForExistence(timeout: 4))
        confirm.tap()
        let done = app.el("GymFreestyle.SummaryDone")
        XCTAssertTrue(done.waitForExistence(timeout: 6))
        done.tap()
        let back = app.buttons["BackButton"]
        XCTAssertTrue(back.waitForExistence(timeout: 4))
        back.tap()
        let follow = app.el("Easy.Home.FollowWorkout")
        XCTAssertTrue(follow.waitForExistence(timeout: 6))
        follow.tap()
        let history = app.staticTexts["Workout History"].firstMatch
        XCTAssertTrue(history.waitForExistence(timeout: 6))
        history.tap()

        let row = app.el("History.Freestyle.Row")
        if !row.waitForExistence(timeout: 6) {
            attachUITestDebug(app, name: "EasyPro_FreestyleHistoryMissing")
        }
        XCTAssertTrue(row.exists)
        row.tap()
        let summary = app.el("GymFreestyle.WorkoutSummary")
        XCTAssertTrue(summary.waitForExistence(timeout: 6))
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "GymFreestyle.SummaryExercise").count, 1)
    }

    func testEasyTimerPauseResumeAndFinishExposeCommittedState() {
        let app = easyApp()
        app.launch()

        let timer = app.el("Easy.Home.JustStartTimer")
        XCTAssertTrue(timer.waitForExistence(timeout: 6))
        timer.tap()

        let cardio = app.el("QuickStart.Style.cardio")
        XCTAssertTrue(cardio.waitForExistence(timeout: 4))
        cardio.tap()

        let pause = app.el("QuickStart.Session.Pause")
        XCTAssertTrue(pause.waitForExistence(timeout: 6))
        pause.tap()

        let resume = app.el("QuickStart.Session.Resume")
        XCTAssertTrue(resume.waitForExistence(timeout: 4))
        resume.tap()

        let finish = app.el("QuickStart.Session.Finish")
        XCTAssertTrue(finish.waitForExistence(timeout: 4))
        finish.tap()

        let done = app.el("QuickStart.Session.Done")
        if !done.waitForExistence(timeout: 4) {
            attachUITestDebug(app, name: "EasyPro_TimerCompletionMissing")
        }
        XCTAssertTrue(done.exists)
        XCTAssertTrue(app.staticTexts["Completed"].exists)
    }


    func testEasySettingsSwitchesToProWhenIdle() {
        let app = easyApp()
        app.launch()

        let settings = app.el("Easy.Home.Settings")
        XCTAssertTrue(settings.waitForExistence(timeout: 6))
        settings.tap()

        let pro = app.el("Settings.Experience.Pro")
        if !pro.waitForExistence(timeout: 6) {
            attachUITestDebug(app, name: "EasyPro_ModeSwitchMissing")
        }
        XCTAssertTrue(pro.exists)
        pro.tap()

        let back = app.buttons["BackButton"]
        if !back.waitForExistence(timeout: 4) {
            attachUITestDebug(app, name: "EasyPro_SettingsBackMissing")
        }
        XCTAssertTrue(back.exists)
        back.tap()

        let calendar = app.el("Home.Tile.Calendar")
        if !calendar.waitForExistence(timeout: 6) {
            attachUITestDebug(app, name: "EasyPro_ProHomeAfterReturningFromSettingsMissing")
        }
        XCTAssertTrue(calendar.exists)
    }


    func testProSettingsSwitchesToEasyWhenIdle() {
        let app = UITestLaunch.app(start: "home", reset: true, seed: false)
        app.launch()

        let settings = app.el("Home.Tile.Settings")
        XCTAssertTrue(settings.waitForExistence(timeout: 6))
        settings.tap()

        let easy = app.el("Settings.Experience.Easy")
        if !easy.waitForExistence(timeout: 6) {
            attachUITestDebug(app, name: "EasyPro_ReverseModeSwitchMissing")
        }
        XCTAssertTrue(easy.exists)
        easy.tap()

        let back = app.buttons["BackButton"]
        if !back.waitForExistence(timeout: 4) {
            attachUITestDebug(app, name: "EasyPro_ReverseSettingsBackMissing")
        }
        XCTAssertTrue(back.exists)
        back.tap()

        let quickStart = app.el("Easy.Home.JustStartTimer")
        if !quickStart.waitForExistence(timeout: 6) {
            attachUITestDebug(app, name: "EasyPro_EasyHomeAfterReturningFromSettingsMissing")
        }
        XCTAssertTrue(quickStart.exists)
    }

    private func easyApp() -> XCUIApplication {
        UITestLaunch.app(
            start: "home",
            reset: true,
            seed: false,
            extraEnv: ["UITESTS_EASY_MODE": "1"]
        )
    }
}
