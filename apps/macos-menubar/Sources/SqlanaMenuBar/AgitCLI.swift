import Foundation

/// One `sqln --json` result. The app reads sqln's state only through this envelope; it never
/// parses the human output of a command.
struct CLIResult {
    let ok: Bool
    let exitCode: Int
    /// `result.kind`; `parse_error` means this sqln does not know the command.
    let kind: String?
    /// `result.value` as raw JSON, present when the command emitted one JSON document.
    let value: Data?
    /// stderr diagnostics with level `error`, in order.
    let errors: [String]
    /// The first error with the hint and continuation lines sqln printed under it, which often
    /// hold the next step.
    var explanation: [String] = []
    /// The envelope's `refusal`: a code the app may act on, and the sentence sqln wrote for the
    /// person. The codes are an open set; an unknown one is shown by its text.
    var refusalCode: String?
    var refusalText: String?
    /// The refusal's other string fields, such as the repositories a move is between.
    var refusalFields: [String: String] = [:]

    /// Why the command failed, in sqln's words: the refusal's sentence when sqln gave one, else
    /// its error lines, else a plain sentence. An exit code means nothing to the person reading it.
    var reason: String {
        if let refusalText, !refusalText.isEmpty { return refusalText }
        if !explanation.isEmpty { return explanation.joined(separator: "\n") }
        return errors.first ?? "sqln stopped without saying why."
    }

    func decode<T: Decodable>(_ type: T.Type) throws -> T {
        guard let value else { throw CLIError.noValue }
        return try JSONDecoder.sqln.decode(T.self, from: value)
    }
}

enum CLIError: LocalizedError {
    case notFound
    case noValue
    case unreadable(String)
    case timedOut

    var errorDescription: String? {
        switch self {
        case .notFound: return "sqln is not installed, or it is not where this app looks for it."
        case .noValue: return "sqln answered without the expected data."
        case .unreadable(let detail): return "sqln's answer could not be read (\(detail))."
        case .timedOut: return "sqln did not answer in time."
        }
    }
}

extension JSONDecoder {
    static let sqln: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }()
}

/// Runs the installed sqln. Every call adds `--json`, closes stdin and passes no credentials:
/// sqln reads its own credential store.
struct SqlnCLI {
    /// Defaults key for an explicit binary, set from the app or with
    /// `defaults write com.agentgit.menubar sqlnPath /path/to/sqln`.
    static let pathKey = "sqlnPath"

    let executable: URL

    /// The first sqln release with `sqln project list`, which the folder list reads.
    static let listingVersion = "0.2.30"

    /// The binary the user chose, then `SQLN_MENUBAR_CLI`, then the usual install locations, then
    /// the login shell's PATH: an app started from Finder does not inherit a terminal's PATH.
    static func locate() -> SqlnCLI? {
        let fileManager = FileManager.default
        if let path = candidatePaths().first(where: fileManager.isExecutableFile(atPath:)) {
            return SqlnCLI(executable: URL(fileURLWithPath: path))
        }
        if let path = loginShellLookup(), fileManager.isExecutableFile(atPath: path) {
            return SqlnCLI(executable: URL(fileURLWithPath: path))
        }
        return nil
    }

    /// Every other sqln installed in the fixed places, in `locate`'s order, for a read the chosen
    /// one cannot answer.
    func alternatives() -> [SqlnCLI] {
        Self.candidatePaths()
            .filter { $0 != executable.path && FileManager.default.isExecutableFile(atPath: $0) }
            .map { SqlnCLI(executable: URL(fileURLWithPath: $0)) }
    }

    /// The sqln a login shell finds, when it is neither the chosen one nor in a fixed place. Asked
    /// off the main thread, after the fixed places: a login shell can take a while.
    func shellAlternative() async -> SqlnCLI? {
        guard let path = await Task.detached(operation: { Self.loginShellLookup() }).value,
              path != executable.path, !Self.candidatePaths().contains(path),
              FileManager.default.isExecutableFile(atPath: path)
        else { return nil }
        return SqlnCLI(executable: URL(fileURLWithPath: path))
    }

    /// Where sqln is looked for. The app's own support folder comes last: a build placed there
    /// can serve what a released sqln that predates the app does not.
    private static func candidatePaths() -> [String] {
        var candidates: [String] = []
        if let chosen = UserDefaults.standard.string(forKey: pathKey) { candidates.append(chosen) }
        if let env = ProcessInfo.processInfo.environment["SQLN_MENUBAR_CLI"] { candidates.append(env) }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        candidates += [
            "\(home)/.local/bin/sqln",
            "/usr/local/bin/sqln",
            "/opt/homebrew/bin/sqln",
            "\(home)/.npm-global/bin/sqln",
            "\(home)/Library/Application Support/SqlanaMenuBar/sqln-dev",
        ]
        var seen = Set<String>()
        return candidates.filter { seen.insert($0).inserted }
    }

    /// How long a login shell may take to say where sqln is.
    private static let loginShellLimit: TimeInterval = 10

    /// The last line `command -v sqln` prints in a login shell; startup scripts may print before
    /// it.
    private static func loginShellLookup() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lc", "command -v sqln"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        let collected = OutputBuffer()
        let closed = DispatchSemaphore(value: 0)
        let exited = DispatchSemaphore(value: 0)
        // Read as it is written: a startup script that prints more than a pipe holds would
        // otherwise stop the shell on its write while this side waits for it to exit.
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                closed.signal()
            } else {
                collected.append(chunk)
            }
        }
        process.terminationHandler = { _ in exited.signal() }
        do { try process.run() } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            return nil
        }
        // A shell that hangs, or leaves its output open behind it, is given up on.
        let deadline = DispatchTime.now() + loginShellLimit
        guard closed.wait(timeout: deadline) == .success, exited.wait(timeout: deadline) == .success,
              process.terminationStatus == 0
        else {
            pipe.fileHandleForReading.readabilityHandler = nil
            if process.isRunning { process.terminate() }
            return nil
        }
        let lines = String(data: collected.data, encoding: .utf8)?.split(whereSeparator: \.isNewline) ?? []
        guard let last = lines.last?.trimmingCharacters(in: .whitespaces), !last.isEmpty else { return nil }
        return last
    }

    /// The resolved program and when it was last written, read without running it: it changes
    /// when the program is replaced or another one is chosen.
    var stamp: String {
        let resolved = executable.resolvingSymlinksInPath()
        let written = (try? FileManager.default.attributesOfItem(atPath: resolved.path))?[.modificationDate] as? Date
        return "\(resolved.path)@\(written?.timeIntervalSince1970 ?? 0)"
    }

    /// The one line `sqln --version` prints, shown to the user as is.
    func version() async -> String? {
        guard let (data, _) = try? await launch(["--version"], timeout: 10) else { return nil }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether this sqln has the command `arguments` names: its help exits 0, and an sqln that
    /// predates the command rejects it as unrecognized.
    func knows(_ arguments: [String]) async -> Bool {
        guard let (_, status) = try? await launch(arguments + ["--help"], timeout: 10) else { return false }
        return status == 0
    }

    /// `path` as sqln writes a program into a hook command: bare when every character is one a
    /// shell reads as itself, otherwise in single quotes, with `'\''` for a quote inside.
    static func shellWord(_ path: String) -> String {
        let plain = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "/._-+=:,@%"))
        if !path.isEmpty, path.unicodeScalars.allSatisfy({ $0.isASCII && plain.contains($0) }) {
            return path
        }
        return "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Runs `sqln --json <arguments>` and decodes the envelope. A failed command is a result with
    /// `ok == false`, not a thrown error; only a missing or unreadable answer throws.
    func run(_ arguments: [String], timeout: TimeInterval = 60) async throws -> CLIResult {
        let (data, status) = try await launch(["--json", "--no-color"] + arguments, timeout: timeout)
        guard let document = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CLIError.unreadable("it was not the JSON this app reads")
        }
        let result = document["result"] as? [String: Any]
        let value = result?["value"].flatMap {
            try? JSONSerialization.data(withJSONObject: $0, options: [.fragmentsAllowed])
        }
        let diagnostics = (document["diagnostics"] as? [String: Any])?["stderr"] as? [[String: Any]] ?? []
        let rows = diagnostics.map { ($0["level"] as? String ?? "", $0["message"] as? String ?? "") }
        let errors = rows.filter { $0.0 == "error" }.map(\.1)
        var explanation: [String] = []
        if let first = rows.firstIndex(where: { $0.0 == "error" }) {
            explanation.append(rows[first].1)
            for row in rows[(first + 1)...] {
                guard row.0 == "hint" || row.0 == "info" else { break }
                explanation.append(row.1)
            }
        }
        return CLIResult(
            ok: document["ok"] as? Bool ?? false,
            exitCode: document["exit_code"] as? Int ?? Int(status),
            kind: result?["kind"] as? String,
            value: value,
            errors: errors,
            explanation: explanation,
            refusalCode: (document["refusal"] as? [String: Any])?["code"] as? String,
            refusalText: (document["refusal"] as? [String: Any])?["text"] as? String,
            refusalFields: ((document["refusal"] as? [String: Any]) ?? [:]).compactMapValues { $0 as? String }
        )
    }

    /// sqln's exit code for a refusal that needs a person's answer (`ExitCode::Interactive`).
    static let needsAnswer = 8

    /// The variables by which sqln tells it runs inside an agent session (`SQLN_SESSION` and the
    /// runtimes' own, as `infra::runtime_session::ENV_SESSIONS` lists them).
    static let sessionVariables = [
        "SQLN_SESSION", "SQLN_RUNTIME_SESSION",
        "CODEBUDDY_SESSION_ID", "HERMES_SESSION_ID", "OPENCLAW_SESSION_ID",
        "CLAUDE_CODE_SESSION_ID", "CLAUDE_SESSION_ID", "CODEX_SESSION_ID", "CODEX_THREAD_ID",
        "OPENCODE_SESSION_ID",
    ]

    private func launch(_ arguments: [String], timeout: TimeInterval) async throws -> (Data, Int32) {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        // A session variable inherited from a terminal or an agent would make sqln act on that
        // session, and would make a click here count as an agent's rather than the person's.
        for name in Self.sessionVariables { environment.removeValue(forKey: name) }
        environment["SQLN_TUI"] = "0"
        // Every action here follows this app's own question, which for a repository it did not
        // know to be public was not the public one: sqln then asks for the public consent
        // instead of taking `--yes` as the answer.
        environment["SQLN_MENUBAR_ASKED"] = "1"
        process.environment = environment
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.standardInput = FileHandle.nullDevice
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        return try await withCheckedThrowingContinuation { continuation in
            let collected = OutputBuffer()
            output.fileHandleForReading.readabilityHandler = { handle in
                collected.append(handle.availableData)
            }
            let timer = DispatchSource.makeTimerSource(queue: .global())
            timer.schedule(deadline: .now() + timeout)
            timer.setEventHandler {
                collected.timedOut = true
                process.terminate()
            }
            process.terminationHandler = { process in
                timer.cancel()
                output.fileHandleForReading.readabilityHandler = nil
                collected.append(output.fileHandleForReading.readDataToEndOfFile())
                if collected.timedOut {
                    continuation.resume(throwing: CLIError.timedOut)
                } else {
                    continuation.resume(returning: (collected.data, process.terminationStatus))
                }
            }
            do {
                try process.run()
                timer.resume()
            } catch {
                output.fileHandleForReading.readabilityHandler = nil
                continuation.resume(throwing: CLIError.notFound)
            }
        }
    }
}

/// stdout collected from a reader thread while the process runs, so a large answer never fills
/// the pipe and stalls sqln.
private final class OutputBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = Data()
    private var expired = false

    func append(_ chunk: Data) {
        lock.lock()
        buffer.append(chunk)
        lock.unlock()
    }

    var data: Data {
        lock.lock()
        defer { lock.unlock() }
        return buffer
    }

    var timedOut: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return expired
        }
        set {
            lock.lock()
            expired = newValue
            lock.unlock()
        }
    }
}
