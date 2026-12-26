#if DAYLIGHT_SESSION_DIAGNOSTICS
import Foundation
import SwiftUI
import UIKit
import Testing
@testable import Daylight

@MainActor
struct ConnectionTraceTests {
    private let studio = SampleMacs.studio

    private func setup(_ save: @escaping (ConnectionEvent) -> Void) -> Harness {
        let harness = Harness(nearby: .found([studio]), pairs: [SampleMacs.pairedStudio])
        harness.model.trace = ConnectionTrace(observePath: false, write: save)
        harness.model.becameActive()
        return harness
    }

    @Test func toolbarStopDoesNotBecomeAnAlert() async {
        var log: [ConnectionEvent] = []
        let app = setup { log.append($0) }.model
        app.connect(to: studio.id)
        await app.connectTask?.value
        app.disconnect()
        #expect(log.map(\.kind) == [.attempt, .local, .connected, .toolbarStop])
        #expect(Set(log.map(\.attemptID)).count == 1)
        #expect(app.alert == nil)
    }

    @Test func backgroundStopAndNetworkLossAreDistinctAcrossReconnect() async throws {
        var log: [ConnectionEvent] = []
        let harness = setup { log.append($0) }
        let app = harness.model
        app.connect(to: studio.id)
        await app.connectTask?.value
        app.movedToBackground()
        let first = try #require(log.last)
        #expect(log.map(\.kind).suffix(2) == [.backgroundStop, .alertQueued])
        #expect(first.reason == "ended.background")
        #expect(first.title == app.alert?.title)
        #expect(first.message?.contains("<computer>") == true)
        app.becameActive()
        app.retryAfterAlert()
        await app.connectTask?.value
        harness.connections.session?.end(.lost)
        let second = try #require(log.last)
        #expect(second.attemptID != first.attemptID)
        #expect(log.map(\.kind).suffix(2) == [.sessionEnded, .alertQueued])
        #expect(second.reason == "ended.lost")
        #expect(second.title == app.alert?.title)
        #expect(log.filter { $0.kind == .alertDismissed }.first?.attemptID == first.attemptID)
    }

    @Test func failedDialHasItsOwnAlertAndNoHostIdentity() async throws {
        var log: [ConnectionEvent] = []
        let harness = setup { log.append($0) }
        harness.connections.outcome = .fail(.noPath)
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        let last = try #require(log.last)
        #expect(last.kind == .alertQueued)
        #expect(last.reason == "failed.noPath")
        #expect(last.title?.contains("<computer>") == true)
        let text = String(decoding: try JSONEncoder().encode(log), as: UTF8.self)
        #expect(!text.contains(studio.name))
        #expect(!text.contains(studio.id.rawValue))
        #expect(harness.model.alert?.title.contains(studio.name) == true)
    }

    @Test func permissionDenialEndsPathMonitoringWithoutAnAlert() async {
        var log: [ConnectionEvent] = []
        let harness = setup { log.append($0) }
        harness.connections.outcome = .localNetworkDenied
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        #expect(log.last?.kind == .localNetworkDenied)
        #expect(harness.model.trace.id == nil)
        #expect(harness.model.alert == nil)
    }

    @Test func recordsAlertOfferedByTheActiveView() async throws {
        var log: [ConnectionEvent] = []
        let harness = setup { log.append($0) }
        harness.connections.outcome = .fail(.noPath)
        harness.model.connect(to: studio.id)
        await harness.model.connectTask?.value
        let queued = try #require(log.last)
        #expect(queued.kind == .alertQueued)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let root = RootView(model: harness.model, navigation: AppNavigation())
        let host = UIHostingController(rootView: root.environment(\.scenePhase, .active))
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        for _ in 0..<100 {
            if log.contains(where: { $0.kind == .alertOffered }) { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let offered = try #require(log.first { $0.kind == .alertOffered })
        #expect(offered.attemptID == queued.attemptID)
        #expect(offered.message == queued.message)
        #expect(offered.title == queued.title)
    }

    @Test func staleCleanupDoesNotRetireTheNextAttempt() {
        var log: [ConnectionEvent] = []
        let trace = ConnectionTrace(observePath: false) { log.append($0) }
        let old = trace.begin()
        trace.record(.cancelConnecting)
        let next = trace.begin()
        trace.record(.lateConnection, for: old)
        trace.record(.connected)
        #expect(log.map(\.attemptID) == [old, old, next, old, next])
    }
}
#endif
