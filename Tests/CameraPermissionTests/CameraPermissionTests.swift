import XCTest
import AVFoundation
import AppKit
@testable import DarkSleep

final class CameraPermissionTests: XCTestCase {
    private func drain() {
        let done = expectation(description: "Main queue")
        DispatchQueue.main.async { done.fulfill() }
        wait(for: [done], timeout: 1)
    }

    func testPermissionDenialAfterResetAndSessionChangeDisablesMonitoring() {
        for sessionChange in [false, true] {
            var reply: ((Bool) -> Void)?
            let model = Model(authorizationStatus: { .notDetermined }, requestAccess: { reply = $0 })
            model.setEnabled(true)
            if sessionChange {
                NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
            } else {
                model.reset() // Same shared reset invoked by interval/threshold changes.
            }
            reply?(false)
            drain()
            XCTAssertFalse(model.enabled)
            XCTAssertEqual(model.status, L("Camera access denied. Allow it in macOS Settings."))
        }
    }

    func testPermissionRequestIsSharedAcrossToggleChanges() {
        var requests = 0
        var reply: ((Bool) -> Void)?
        let model = Model(authorizationStatus: { .notDetermined }, requestAccess: { requests += 1; reply = $0 })
        model.testCamera()
        model.setEnabled(true)
        model.setEnabled(false)
        model.setEnabled(true)
        XCTAssertEqual(requests, 1)
        XCTAssertFalse(model.canTestCamera)
        reply?(false)
        drain()
        XCTAssertFalse(model.enabled)
        XCTAssertTrue(model.canTestCamera)
    }

    func testCancelledManualPermissionCannotCapture() {
        var reply: ((Bool) -> Void)?
        let model = Model(authorizationStatus: { .notDetermined }, requestAccess: { reply = $0 })
        model.testCamera()
        model.setEnabled(false)
        reply?(true)
        drain()
        XCTAssertEqual(model.status, L("Off"))
        XCTAssertTrue(model.canTestCamera)
        XCTAssertFalse(model.promptVisible)
    }

    func testCameraAvailabilityTracksSessionAndPrompt() {
        let model = Model(authorizationStatus: { .denied })
        XCTAssertTrue(model.canTestCamera)
        model.promptVisible = true
        XCTAssertFalse(model.canTestCamera)
        model.promptVisible = false
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        XCTAssertFalse(model.canTestCamera)
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        XCTAssertTrue(model.canTestCamera)
    }

    func testManualTestRequestsPermissionWithoutEnablingMonitoring() {
        var requests = 0
        let model = Model(authorizationStatus: { .notDetermined }, requestAccess: { _ in requests += 1 })
        model.testCamera()
        model.testCamera()
        XCTAssertEqual(requests, 1)
        XCTAssertFalse(model.enabled)
        XCTAssertFalse(model.promptVisible)
    }

    func testDeniedAndRestrictedDoNotRequestAgainOrEnableMonitoring() {
        for status in [AVAuthorizationStatus.denied, .restricted] {
            let model = Model(authorizationStatus: { status }, requestAccess: { _ in XCTFail("Must not request again") })
            model.testCamera()
            XCTAssertFalse(model.enabled)
            XCTAssertFalse(model.promptVisible)
            XCTAssertEqual(model.status, L("Camera access denied. Allow it in macOS Settings."))
        }
    }

    func testPermissionResponseForMonitoring() {
        for granted in [true, false] {
            var reply: ((Bool) -> Void)?
            let model = Model(authorizationStatus: { .notDetermined }, requestAccess: { reply = $0 })
            model.setEnabled(true)
            reply?(granted)
            let drained = expectation(description: "Permission response")
            DispatchQueue.main.async { drained.fulfill() }
            wait(for: [drained], timeout: 1)
            XCTAssertEqual(model.enabled, granted)
            XCTAssertFalse(model.promptVisible)
            model.setEnabled(false)
        }
    }

    func testCancelledPermissionResultCannotRestartMonitoring() {
        var reply: ((Bool) -> Void)?
        let model = Model(authorizationStatus: { .notDetermined }, requestAccess: { reply = $0 })
        model.setEnabled(true)
        XCTAssertNotNil(reply)
        model.setEnabled(false)
        reply?(true)
        let drained = expectation(description: "Permission callback processed")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 1)
        XCTAssertFalse(model.enabled)
        XCTAssertFalse(model.promptVisible)
        XCTAssertEqual(model.status, L("Off"))
    }
}
