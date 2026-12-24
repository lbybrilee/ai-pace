import Foundation

struct CodexProbe: Sendable {
    private let appServer = CodexAppServer()

    func fetch() async -> ProviderSnapshot {
        do {
            let limits = try await fetchRateLimits()
            return ProviderSnapshot(
                provider: .codex,
                fiveHour: UsageWindow(
                    kind: .fiveHour,
                    usedPercentage: limits.primary?.usedPercent,
                    resetsAt: limits.primary?.resetsAt,
                    message: limits.primary == nil ? "No 5h limit returned." : nil
                ),
                weekly: UsageWindow(
                    kind: .weekly,
                    usedPercentage: limits.secondary?.usedPercent,
                    resetsAt: limits.secondary?.resetsAt,
                    message: limits.secondary == nil ? "No weekly limit returned." : nil
                ),
                detail: limits.planType.map { "Plan: \($0)" }
            )
        } catch {
            return ProviderSnapshot(
                provider: .codex,
                fiveHour: UsageWindow(kind: .fiveHour, usedPercentage: nil, resetsAt: nil, message: error.localizedDescription),
                weekly: UsageWindow(kind: .weekly, usedPercentage: nil, resetsAt: nil, message: error.localizedDescription),
                detail: nil
            )
        }
    }

    private func fetchRateLimits() async throws -> CodexRateLimits {
        guard let executable = ProcessRunner.which("codex") else {
            throw ProcessRunnerError.executableNotFound("codex")
        }

        let payload = try await appServer.readRateLimits(executable: executable)
        guard
            let result = payload["result"] as? [String: Any],
            let rateLimits = result["rateLimits"] as? [String: Any]
        else {
            throw ProcessRunnerError.invalidResponse("Codex rate limit response was missing result.rateLimits.")
        }

        return CodexRateLimits(
            primary: parseWindow(rateLimits["primary"]),
            secondary: parseWindow(rateLimits["secondary"]),
            planType: rateLimits["planType"] as? String
        )
    }

    func parseWindow(_ value: Any?) -> CodexRateLimitWindow? {
        guard let window = value as? [String: Any] else {
            return nil
        }
        guard let usedPercent = numericValue(window["usedPercent"]) else {
            return nil
        }
        let resetsAt = numericValue(window["resetsAt"]).map(Date.init(timeIntervalSince1970:))
        return CodexRateLimitWindow(usedPercent: usedPercent, resetsAt: resetsAt)
    }

    func numericValue(_ value: Any?) -> Double? {
        switch value {
        case let number as Double:
            return number.isFinite ? number : nil
        case let number as Int:
            return Double(number)
        case let number as NSNumber:
            return number.doubleValue.isFinite ? number.doubleValue : nil
        case let string as String:
            return Double(string).flatMap { $0.isFinite ? $0 : nil }
        default:
            return nil
        }
    }
}

/// Keeps one `codex app-server` running across refreshes, because launching the binary reads a lot from disk.
/// The server exits by itself when its stdin closes, so it never outlives the app.
actor CodexAppServer {
    private struct Session {
        let process: Process
        let stdin: FileHandle
        let lines: AsyncStream<String>
        let identity: [String]
        var lastRequestID = 1
    }

    private let requestTimeout: Duration
    private let authFile: URL
    private var session: Session?

    init(requestTimeout: Duration = .seconds(20), authFile: URL = CodexAppServer.defaultAuthFile) {
        self.requestTimeout = requestTimeout
        self.authFile = authFile
    }

    static var defaultAuthFile: URL {
        let home = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        return home.appendingPathComponent("auth.json")
    }

    func readRateLimits(executable: String) async throws -> sending [String: Any] {
        // A Codex update or a different login needs a fresh server.
        let identity = [
            URL(fileURLWithPath: executable).resolvingSymlinksInPath().path,
            modificationDate(of: executable),
            modificationDate(of: authFile.path),
        ]
        if let session, !session.process.isRunning || session.identity != identity {
            stop()
        }

        let isReused = session != nil
        do {
            return try await requestRateLimits(executable: executable, identity: identity)
        } catch where isReused && !Task.isCancelled {
            return try await requestRateLimits(executable: executable, identity: identity)
        }
    }

    private func requestRateLimits(executable: String, identity: [String]) async throws -> sending [String: Any] {
        do {
            if session == nil {
                let started = try start(executable: executable, identity: identity)
                session = started
                try writeJSONLine([
                    "jsonrpc": "2.0",
                    "id": 1,
                    "method": "initialize",
                    "params": [
                        "clientInfo": [
                            "name": "aipace",
                            "version": "0.1.0",
                        ],
                    ],
                ], to: started.stdin)
                _ = try await response(withID: 1, from: started)
                try writeJSONLine([
                    "jsonrpc": "2.0",
                    "method": "initialized",
                    "params": [:],
                ], to: started.stdin)
            }

            session?.lastRequestID += 1
            guard let session else {
                throw ProcessRunnerError.invalidResponse("Codex app-server is not running.")
            }
            try writeJSONLine([
                "jsonrpc": "2.0",
                "id": session.lastRequestID,
                "method": "account/rateLimits/read",
                "params": [:],
            ], to: session.stdin)
            return try await response(withID: session.lastRequestID, from: session)
        } catch {
            stop()
            throw error
        }
    }

    private func start(executable: String, identity: [String]) throws -> Session {
        let process = Process()
        let stdin = Pipe()
        let stdout = Pipe()

        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["-s", "read-only", "-a", "never", "app-server"]
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.environment = ProcessRunner.environment()

        // Writing to a server that has died should throw instead of killing the app with SIGPIPE.
        _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)

        try process.run()
        return Session(
            process: process,
            stdin: stdin.fileHandleForWriting,
            lines: lineStream(from: stdout.fileHandleForReading),
            identity: identity
        )
    }

    private func response(withID id: Int, from session: Session) async throws -> sending [String: Any] {
        // Ending the process closes its stdout, which ends the read below.
        let timeout = Task { [process = session.process, requestTimeout] in
            try await Task.sleep(for: requestTimeout)
            process.terminate()
        }
        defer { timeout.cancel() }
        return try await readResponse(withID: id, from: session.lines)
    }

    private func stop() {
        if let process = session?.process, process.isRunning {
            process.terminate()
        }
        session = nil
    }

    private func modificationDate(of path: String) -> String {
        let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        let date = try? FileManager.default.attributesOfItem(atPath: resolved)[.modificationDate] as? Date
        return date.map { "\($0.timeIntervalSince1970)" } ?? ""
    }
}

private func lineStream(from handle: FileHandle) -> AsyncStream<String> {
    AsyncStream { continuation in
        // The handler is only ever called serially, so the buffer needs no lock.
        nonisolated(unsafe) var buffer = Data()
        handle.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                continuation.finish()
                return
            }
            buffer.append(data)
            while let newline = buffer.firstIndex(of: 0x0A) {
                continuation.yield(String(decoding: buffer[..<newline], as: UTF8.self))
                buffer.removeSubrange(...newline)
            }
        }
    }
}

struct CodexRateLimits {
    let primary: CodexRateLimitWindow?
    let secondary: CodexRateLimitWindow?
    let planType: String?
}

struct CodexRateLimitWindow: Sendable, Equatable {
    let usedPercent: Double
    let resetsAt: Date?
}

func writeJSONLine(_ object: [String: Any], to handle: FileHandle) throws {
    let data = try JSONSerialization.data(withJSONObject: object)
    try handle.write(contentsOf: data + [0x0A])
}

func readResponse<S: AsyncSequence>(
    withID id: Int,
    from lines: S
) async throws -> sending [String: Any] where S.Element == String {
    for try await line in lines {
        guard !line.isEmpty, let data = line.data(using: .utf8) else {
            continue
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            continue
        }

        guard let lineID = integerValue(json["id"]), lineID == id else {
            continue
        }

        if let error = json["error"] as? [String: Any],
           let message = error["message"] as? String {
            throw ProcessRunnerError.invalidResponse(message)
        }
        return json
    }
    throw ProcessRunnerError.invalidResponse("Codex app-server closed before returning response id \(id).")
}

func integerValue(_ value: Any?) -> Int? {
    switch value {
    case let number as Int:
        return number
    case let number as NSNumber:
        return number.intValue
    case let string as String:
        return Int(string)
    default:
        return nil
    }
}
