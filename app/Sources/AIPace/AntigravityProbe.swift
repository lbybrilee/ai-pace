import Foundation

struct AntigravityProbe: Sendable {
    func fetch() async -> ProviderSnapshot {
        do {
            // Each run writes its own log file by default, which would pile up with auto refresh.
            let output = try await ProcessRunner.run(
                executable: "agy",
                arguments: ["--log-file", "/dev/null", "usage", "--json"],
                currentDirectory: FileManager.default.homeDirectoryForCurrentUser
            )
            return try parseSnapshot(Data(output.utf8))
        } catch {
            let message = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            return ProviderSnapshot(
                provider: .antigravity,
                fiveHour: UsageWindow(kind: .fiveHour, usedPercentage: nil, resetsAt: nil, message: message),
                weekly: UsageWindow(kind: .weekly, usedPercentage: nil, resetsAt: nil, message: message),
                detail: nil
            )
        }
    }

    /// Antigravity reports separate quotas for Gemini and for third-party models; this shows the Gemini one.
    func parseSnapshot(_ data: Data) throws -> ProviderSnapshot {
        guard
            let response = try? JSONDecoder().decode(AntigravityUsageResponse.self, from: data),
            let group = response.command.data.groups.first(where: { group in
                group.buckets.contains { $0.id.hasPrefix("gemini-") }
            })
        else {
            throw ProcessRunnerError.invalidResponse("Antigravity usage response was missing the Gemini quota.")
        }

        func window(_ kind: UsageWindowKind, named name: String) -> UsageWindow {
            let bucket = group.buckets.first { $0.window == name }
            let used = bucket?.remainingFraction.map { (1 - $0) * 100 }
            return UsageWindow(
                kind: kind,
                usedPercentage: used,
                resetsAt: bucket?.resetTime.flatMap { try? Date($0, strategy: .iso8601) },
                message: used == nil ? "No \(name) limit returned." : nil
            )
        }

        return ProviderSnapshot(
            provider: .antigravity,
            fiveHour: window(.fiveHour, named: "5h"),
            weekly: window(.weekly, named: "weekly"),
            detail: group.name
        )
    }
}

private struct AntigravityUsageResponse: Decodable {
    let command: Command

    struct Command: Decodable {
        let data: Usage
    }

    struct Usage: Decodable {
        let groups: [Group]
    }

    struct Group: Decodable {
        let name: String
        let buckets: [Bucket]
    }

    struct Bucket: Decodable {
        let id: String
        let window: String
        let remainingFraction: Double?
        let resetTime: String?

        enum CodingKeys: String, CodingKey {
            case id
            case window
            case remainingFraction = "remaining_fraction"
            case resetTime = "reset_time"
        }
    }
}
