import Foundation
import Testing
@testable import AIPace

@MainActor
struct StatusItemRepairDebouncerTests {
    /// Other tests can keep the main actor busy, so wait for the repair instead of a fixed sleep.
    private func waitUntil(_ condition: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(2)
        while !condition(), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    @Test
    func scheduleRunsRepairAfterDelay() async {
        var reasons: [StatusItemRepairReason] = []
        let debouncer = StatusItemRepairDebouncer(delay: .milliseconds(10)) { reason in
            reasons.append(reason)
        }

        debouncer.schedule(reason: .wake)

        await waitUntil { !reasons.isEmpty }
        #expect(reasons == [.wake])
    }

    @Test
    func scheduleCoalescesRapidRepairsUsingLatestReason() async {
        var reasons: [StatusItemRepairReason] = []
        let debouncer = StatusItemRepairDebouncer(delay: .milliseconds(40)) { reason in
            reasons.append(reason)
        }

        debouncer.schedule(reason: .wake)
        debouncer.schedule(reason: .displayChange)

        await waitUntil { !reasons.isEmpty }
        #expect(reasons == [.displayChange])
    }

    @Test
    func cancelPreventsPendingRepair() async {
        var reasons: [StatusItemRepairReason] = []
        let debouncer = StatusItemRepairDebouncer(delay: .milliseconds(20)) { reason in
            reasons.append(reason)
        }

        debouncer.schedule(reason: .displayChange)
        debouncer.cancel()

        try? await Task.sleep(for: .milliseconds(60))
        #expect(reasons.isEmpty)
    }
}
