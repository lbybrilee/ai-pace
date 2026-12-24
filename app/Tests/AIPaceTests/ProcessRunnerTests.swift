import Foundation
import Testing
@testable import AIPace

struct ProcessRunnerTests {
    @Test
    func expandUserPathUsesProvidedHomeDirectory() {
        #expect(ProcessRunner.expandUserPath("~/bin", homeDirectory: "/tmp/home") == "/tmp/home/bin")
        #expect(ProcessRunner.expandUserPath("/usr/bin", homeDirectory: "/tmp/home") == "/usr/bin")
    }

    @Test
    func pathDirectoriesDeduplicatesAndPreservesOrder() {
        let directories = ProcessRunner.pathDirectories(
            environment: ["PATH": "~/bin:/usr/bin:/usr/bin"],
            loginShellPath: "/custom/bin:~/.local/bin:/usr/bin",
            homeDirectory: "/tmp/home"
        )

        #expect(Array(directories.prefix(4)) == ["/tmp/home/bin", "/usr/bin", "/custom/bin", "/tmp/home/.local/bin"])
        #expect(directories.contains("/opt/homebrew/bin"))
    }

    @Test
    func environmentBuildsPathFromProvidedDirectories() {
        let environment = ProcessRunner.environment(
            base: ["LANG": "en_US.UTF-8"],
            pathDirectories: ["/usr/local/bin", "/usr/bin"]
        )

        #expect(environment["LANG"] == "en_US.UTF-8")
        #expect(environment["PATH"] == "/usr/local/bin:/usr/bin")
    }

    @Test
    func whichFindsExecutableInSpecifiedDirectories() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let executable = directory.appendingPathComponent("demo-tool")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)

        #expect(ProcessRunner.which("demo-tool", directories: [directory.path]) == executable.path)
        #expect(ProcessRunner.which("missing-tool", directories: [directory.path]) == nil)
    }

    @Test
    func runSyncReturnsOutputLargerThanThePipeBuffer() throws {
        let output = try ProcessRunner.runSync(
            executable: "/bin/sh",
            arguments: ["-c", "head -c 300000 /dev/zero | tr '\\0' e >&2; head -c 300000 /dev/zero | tr '\\0' o"],
            input: nil,
            timeout: 10,
            currentDirectory: nil
        )

        #expect(output.count == 300_000)
    }

    @Test
    func runSyncTerminatesProcessAfterTimeout() {
        let start = Date()
        #expect(throws: ProcessRunnerError.self) {
            try ProcessRunner.runSync(
                executable: "/bin/sleep",
                arguments: ["10"],
                input: nil,
                timeout: 0.2,
                currentDirectory: nil
            )
        }
        #expect(Date().timeIntervalSince(start) < 5)
    }
}
