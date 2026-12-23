import Foundation
import Testing
@testable import AIPace

struct AntigravityProbeTests {
    @Test
    func parsesGeminiQuotaAsUsedPercentages() throws {
        let json = """
        {"status":"SUCCESS","command":{"name":"usage","data":{"groups":[
          {"name":"Claude and GPT models","buckets":[
            {"id":"3p-weekly","window":"weekly","remaining_fraction":0.1},
            {"id":"3p-5h","window":"5h","remaining_fraction":0.1}]},
          {"name":"Gemini Models","buckets":[
            {"id":"gemini-weekly","window":"weekly","remaining_fraction":0.75,"reset_time":"2026-12-27T17:00:22Z"},
            {"id":"gemini-5h","window":"5h","remaining_fraction":1}]}]}}}
        """
        let snapshot = try AntigravityProbe().parseSnapshot(Data(json.utf8))

        #expect(snapshot.provider == .antigravity)
        #expect(snapshot.weekly.usedPercentage == 25)
        #expect(snapshot.weekly.resetsAt == Date(timeIntervalSince1970: 1_798_390_822))
        #expect(snapshot.fiveHour.usedPercentage == 0)
        #expect(snapshot.fiveHour.resetsAt == nil)
        #expect(snapshot.detail == "Gemini Models")
    }

    @Test
    func rejectsResponsesWithoutGeminiQuota() {
        for json in ["", "{}", #"{"command":{"data":{"groups":[]}}}"#] {
            #expect(throws: ProcessRunnerError.self) {
                try AntigravityProbe().parseSnapshot(Data(json.utf8))
            }
        }
    }
}
