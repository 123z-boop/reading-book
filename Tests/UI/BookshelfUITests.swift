import XCTest

final class BookshelfUITests: XCTestCase {
    private func app(demo: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset"] + (demo ? ["--screenshots"] : [])
        app.launch(); return app
    }
    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testCreateRecordSearchAndRelaunch() {
        let app = app()
        app.buttons["work.add"].tap()
        let title = app.textFields["work.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("My Reading")
        app.buttons["editor.save"].tap()
        let work = app.buttons["work.My Reading"]
        XCTAssertTrue(work.waitForExistence(timeout: 5)); work.tap()
        XCTAssertTrue(app.buttons["note.add"].waitForExistence(timeout: 5)); app.buttons["note.add"].tap()
        let text = app.textViews["note.text"]
        XCTAssertTrue(text.waitForExistence(timeout: 5)); text.tap(); text.typeText("A thought worth keeping.")
        app.buttons["editor.save"].tap()
        XCTAssertTrue(app.staticTexts["A thought worth keeping."].waitForExistence(timeout: 5))
        app.terminate(); app.launchArguments = ["--ui-testing"]; app.launch()
        XCTAssertTrue(app.buttons["work.My Reading"].waitForExistence(timeout: 5))
        let search = app.textFields["shelf.search"]; search.tap(); search.typeText("missing")
        XCTAssertTrue(app.staticTexts["没有找到作品"].waitForExistence(timeout: 3))
    }
    func testDiscardAndInvalidImageLinkPreserveEditor() {
        let app = app()
        app.buttons["work.add"].tap()
        let title = app.textFields["work.title"]; title.tap(); title.typeText("Draft")
        let link = app.textFields["cover.link"]; link.tap(); link.typeText("http://invalid.example/image.jpg")
        app.buttons["下载这张封面"].tap()
        XCTAssertTrue(app.alerts["未能完成操作"].waitForExistence(timeout: 5))
        app.alerts.buttons["好"].tap()
        XCTAssertEqual(title.value as? String, "Draft")
        app.buttons["取消"].tap()
        XCTAssertTrue(app.buttons["放弃修改"].waitForExistence(timeout: 5)); app.buttons["放弃修改"].tap()
        XCTAssertFalse(app.buttons["work.Draft"].exists)
    }
    func testShelfFiltersNotesAndScreenshots() {
        let app = app(demo: true)
        XCTAssertTrue(app.buttons["work.山间来信"].waitForExistence(timeout: 10))
        screenshot("01-书架首页")
        app.buttons["filter.电影"].tap()
        XCTAssertTrue(app.buttons["work.光影之间"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["work.山间来信"].exists)
        app.buttons["filter.纪录片"].tap()
        XCTAssertTrue(app.buttons["work.蓝色星球"].waitForExistence(timeout: 5))
        app.buttons["filter.全部"].tap(); app.buttons["work.山间来信"].tap()
        XCTAssertTrue(app.buttons["note.add"].waitForExistence(timeout: 5)); screenshot("02-图文灵感")
        app.buttons["note.add"].tap()
        XCTAssertTrue(app.textViews["note.text"].waitForExistence(timeout: 5)); screenshot("03-记录编辑")
    }
    func testLargeShelfAndLongTitles() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset", "--screenshots", "--large-shelf"]
        app.launch()
        XCTAssertTrue(app.buttons["work.山间来信"].waitForExistence(timeout: 15))
        app.swipeUp(); app.swipeUp(); app.swipeDown(); app.swipeDown()
        app.buttons["work.add"].tap()
        let title = app.textFields["work.title"]; title.tap()
        title.typeText("A Very Long Book Title That Should Wrap Across Multiple Lines")
        app.buttons["editor.save"].tap()
        let item = app.buttons["work.A Very Long Book Title That Should Wrap Across Multiple Lines"]
        XCTAssertTrue(item.waitForExistence(timeout: 5)); item.tap()
        XCTAssertTrue(app.buttons["note.add"].waitForExistence(timeout: 5))
    }
    func testImageViewerAndConfirmedDeletion() {
        let app = app(demo: true)
        XCTAssertTrue(app.buttons["work.山间来信"].waitForExistence(timeout: 10))
        app.buttons["work.山间来信"].tap()
        let photo = app.buttons["查看第 1 张图片"]
        XCTAssertTrue(photo.waitForExistence(timeout: 5)); photo.tap()
        XCTAssertTrue(app.buttons["关闭图片"].waitForExistence(timeout: 5)); app.buttons["关闭图片"].tap()
        app.buttons["记录操作"].tap(); app.buttons["删除记录"].tap()
        XCTAssertTrue(app.alerts["删除这条记录？"].waitForExistence(timeout: 3))
        app.alerts.buttons["取消"].tap()
        XCTAssertTrue(app.buttons["查看第 1 张图片"].exists)
        app.buttons["记录操作"].tap(); app.buttons["删除记录"].tap()
        app.alerts.buttons["删除记录"].tap()
        XCTAssertTrue(app.staticTexts["记住此刻的触动"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let work = app.buttons["work.山间来信"]
        XCTAssertTrue(work.waitForExistence(timeout: 5)); work.press(forDuration: 1.2)
        app.buttons["删除作品"].tap()
        XCTAssertTrue(app.alerts["删除作品？"].waitForExistence(timeout: 3))
        app.alerts.buttons["删除作品与记录"].tap()
        XCTAssertFalse(app.buttons["work.山间来信"].exists)
    }
    func testSavedNotesRefreshWithoutLeavingBook() {
        let app = app(demo: true)
        app.buttons["work.山间来信"].tap()
        for index in 1...2 {
            app.buttons["note.add"].tap()
            let editor = app.textViews["note.text"]
            XCTAssertTrue(editor.waitForExistence(timeout: 5))
            editor.tap(); editor.typeText("Immediate thought \(index)")
            app.buttons["editor.save"].tap()
            XCTAssertTrue(app.staticTexts["Immediate thought \(index)"].waitForExistence(timeout: 3),
                          "A saved note must appear in the same book without navigating away.")
            XCTAssertEqual(app.staticTexts["notes.count"].label, "\(index + 1) 条灵感")
        }
        let savedNote = app.staticTexts["Immediate thought 2"]
        let textIdentifier = savedNote.identifier
        XCTAssertTrue(textIdentifier.hasPrefix("note.text."))
        let noteID = String(textIdentifier.dropFirst("note.text.".count))
        app.buttons["note.actions." + noteID].tap()
        app.buttons["编辑记录"].tap()
        let editor = app.textViews["note.text"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        XCTAssertEqual(editor.value as? String, "Immediate thought 2")
        editor.tap(); editor.typeText(" updated")
        guard let editedText = editor.value as? String else { return XCTFail("Missing editable text") }
        XCTAssertTrue(editedText.contains("updated"))
        app.buttons["editor.save"].tap()
        let updatedNote = app.staticTexts[textIdentifier]
        XCTAssertTrue(updatedNote.waitForExistence(timeout: 3))
        let updated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", editedText.trimmingCharacters(in: .whitespacesAndNewlines)), object: updatedNote)
        XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 3), .completed,
                       "The same record must immediately display exactly the text saved in the editor. Actual: \(updatedNote.label)")
    }
    private func waitForZoom(_ image: XCUIElement, enlarged: Bool) {
        let predicate = NSPredicate { element, _ in
            guard let image = element as? XCUIElement, let value = image.value as? String,
                  let percent = Int(value.replacingOccurrences(of: "%", with: "")) else { return false }
            return enlarged ? percent > 120 : abs(percent - 100) <= 2
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: image)], timeout: 5), .completed)
    }
    func testEditorPhotoPreviewSupportsPinchAndDoubleTap() {
        let app = app(demo: true)
        app.buttons["work.山间来信"].tap()
        app.buttons["记录操作"].tap(); app.buttons["编辑记录"].tap()
        let draft = app.textViews["note.text"].value as? String
        app.buttons["editor.image.0"].tap()
        let image = app.images["viewer.image.0"]
        XCTAssertTrue(image.waitForExistence(timeout: 10))
        image.doubleTap(); waitForZoom(image, enlarged: true)
        image.doubleTap(); waitForZoom(image, enlarged: false)
        image.pinch(withScale: 2, velocity: 1)
        waitForZoom(image, enlarged: true)
        app.swipeLeft(velocity: .slow)
        waitForZoom(image, enlarged: true)
        screenshot("04-图片放大")
        app.buttons["关闭图片"].tap()
        XCTAssertTrue(app.textViews["note.text"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textViews["note.text"].value as? String, draft)
    }
    func testPhotoGallerySwipesAndCoverCanBeEnlarged() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset", "--screenshots", "--gallery-fixture"]
        app.launch()
        app.buttons["work.山间来信"].tap()
        app.buttons["查看第 1 张图片"].tap()
        XCTAssertTrue(app.images["viewer.image.0"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["viewer.page"].label, "1 / 2")
        app.swipeLeft()
        XCTAssertTrue(app.images["viewer.image.1"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["viewer.page"].label, "2 / 2")
        app.buttons["关闭图片"].tap()
        app.buttons["查看作品封面"].tap()
        XCTAssertTrue(app.images["viewer.image.0"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["viewer.page"].label, "1 / 1")
        app.buttons["关闭图片"].tap()
        XCTAssertTrue(app.buttons["note.add"].exists)
    }
}
