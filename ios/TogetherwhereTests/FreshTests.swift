import SwiftUI
import XCTest
@testable import Togetherwhere

@MainActor
final class FreshTests: XCTestCase {
    @Observable final class Phase { var now = ScenePhase.active }

    private struct Page: View {
        let phase: Phase
        let action: @MainActor () async -> Void
        var body: some View { Color.clear.whileOnScreen(action).environment(\.scenePhase, phase.now) }
    }

    func testReloadingStopsWhenTheAppIsLeft() async throws {
        let phase = Phase()
        var (starts, isRunning) = (0, false)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.rootViewController = UIHostingController(rootView: Page(phase: phase) {
            (starts, isRunning) = (starts + 1, true)
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(15)) }
            isRunning = false
        })
        window.isHidden = false
        func check(_ count: Int, _ running: Bool, _ when: String) async throws {
            for _ in 0..<50 where starts != count || isRunning != running { try await Task.sleep(for: .milliseconds(50)) }
            XCTAssertEqual(starts, count, when)
            XCTAssertEqual(isRunning, running, when)
        }
        try await check(1, true, "open")
        // Control Center, or another app beside it on an iPad
        phase.now = .inactive
        try await Task.sleep(for: .milliseconds(300))
        try await check(1, true, "covered")
        phase.now = .background
        try await check(1, false, "left")
        phase.now = .active
        try await check(2, true, "back")
        window.isHidden = true
    }

    func testNothingIsAskedWithoutASignIn() async throws {
        try XCTSkipIf(API.userId != nil, "someone is signed in on this simulator")
        do {
            try await API.checkSignIn()
            XCTFail("there is no sign-in")
        } catch { XCTAssert("\(error)".contains("sessionMissing"), "\(error)") }
    }
}
