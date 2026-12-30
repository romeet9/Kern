import Foundation

// Claude Code, the program on this Mac that Claude in the side panel is
// reached through. It keeps the sign-in; Search never sees it, asks for it
// or reads its files. All Search does is run the program you installed: once
// to ask whether you are signed in, and once per chat to talk with it.
//
// It is run with none of Claude Code's own tools, no connected servers, none
// of your settings, hooks or instructions, in an empty folder: what a page
// says can't reach this Mac through it. All it can do is ask Search to use
// the tabs you show it (ClaudeHands.swift), and Search decides.
// Nothing of a chat is saved by it either (--no-session-persistence).

enum ClaudeCode {
    // MARK: finding it

    /// Where the installer and the usual package managers put it.
    static func places(home: String) -> [String] {
        [".local/bin", ".claude/local", ".npm-global/bin", ".bun/bin", ".volta/bin"].map { "\(home)/\($0)/claude" }
            + ["/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
    }

    static func find() -> URL? {
        // A test run's own stand-in, or the lack of one.
        if Store.testing, let named = getenv("SEARCH_CLAUDE") {
            let path = String(cString: named)
            return FileManager.default.isExecutableFile(atPath: path) ? URL(fileURLWithPath: path) : nil
        }
        return places(home: NSHomeDirectory()).first { FileManager.default.isExecutableFile(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }

    /// How to call it in Terminal. The installer's own folder may not be in
    /// Terminal's path yet, so from there it is called by its whole name.
    static func name(_ program: URL?) -> String {
        program?.path == NSHomeDirectory() + "/.local/bin/claude" ? "~/.local/bin/claude" : "claude"
    }

    /// The little it needs to run. No key or token of the environment's goes
    /// along: the sign-in is the one you made in Claude Code.
    static func environment(for program: URL) -> [String: String] {
        let own = ProcessInfo.processInfo.environment
        var given: [String: String] = [:]
        for name in ["HOME", "USER", "LOGNAME", "TMPDIR", "LANG", "HTTPS_PROXY", "HTTP_PROXY", "NO_PROXY", "NODE_EXTRA_CA_CERTS", "CLAUDE_CONFIG_DIR"] {
            given[name] = own[name]
        }
        given["PATH"] = ([program.deletingLastPathComponent().path] + ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(separator: ":")
        given["TERM"] = "dumb"
        // A tool can wait on your answer to a question: an hour.
        given["MCP_TOOL_TIMEOUT"] = "3600000"
        return given
    }

    /// An empty folder to run in, whose name says nothing about you: Claude
    /// is told where it runs.
    static var room: URL {
        let room = FileManager.default.temporaryDirectory.appendingPathComponent("search-claude", isDirectory: true)
        try? FileManager.default.createDirectory(at: room, withIntermediateDirectories: true)
        return room
    }

    // MARK: the sign-in

    /// Whether you are signed in, as Claude Code says it. Nil when it gives
    /// no answer: too old to know the question, or broken.
    static func signedIn(_ program: URL) async -> Bool? {
        await run(program, ["auth", "status", "--json"]).flatMap { signedIn($0) }
    }

    /// Who is signed in, as Claude Code says it: shown in the panel's
    /// settings and kept nowhere.
    struct Account: Equatable { let email: String?, plan: String? }

    static func account(_ program: URL) async -> Account? {
        await run(program, ["auth", "status", "--json"]).flatMap { account($0) }
    }

    static func account(_ said: Data) -> Account? {
        guard let said = try? JSONSerialization.jsonObject(with: said) as? [String: Any], said["loggedIn"] as? Bool == true else { return nil }
        func word(_ key: String) -> String? { (said[key] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        return Account(email: word("email"), plan: word("subscriptionType").map { $0.prefix(1).uppercased() + $0.dropFirst() })
    }

    /// Claude Code's own way out. It ends the sign-in for all of this Mac.
    static func logOut(_ program: URL) async { _ = await run(program, ["auth", "logout"]) }

    /// What the program says to a short question.
    private static func run(_ program: URL, _ arguments: [String]) async -> Data? {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process(), output = Pipe()
                process.executableURL = program
                process.arguments = arguments
                process.environment = environment(for: program)
                process.currentDirectoryURL = room
                process.standardInput = FileHandle.nullDevice
                process.standardOutput = output
                process.standardError = FileHandle.nullDevice
                do { try process.run() } catch { return done.resume(returning: nil) }
                DispatchQueue.global().asyncAfter(deadline: .now() + 15) { if process.isRunning { process.terminate() } }
                let said = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                done.resume(returning: said)
            }
        }
    }

    static func signedIn(_ said: Data) -> Bool? {
        (try? JSONSerialization.jsonObject(with: said) as? [String: Any])?["loggedIn"] as? Bool
    }

    // MARK: a chat

    static func arguments(system: String, model: String) -> [String] {
        ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
         "--no-session-persistence", "--tools", "", "--strict-mcp-config", "--setting-sources", "", "--disable-slash-commands",
         "--permission-prompts", "none", "--allowedTools", "mcp__\(ClaudeTools.server)", "--model", model, "--system-prompt", system]
    }

    static func message(_ text: String) -> [String: Any] {
        ["type": "user", "message": ["role": "user", "content": [["type": "text", "text": text]]], "parent_tool_use_id": NSNull()]
    }

    static func control(_ request: [String: Any]) -> [String: Any] {
        ["type": "control_request", "request_id": UUID().uuidString, "request": request]
    }

    struct Model: Equatable, Identifiable {
        let id: String
        let name: String
        let about: String
    }

    /// Why no answer came.
    enum Trouble: Equatable {
        case signedOut, busy, offline, quit
        case limit(Date?)
        /// In Claude Code's own words.
        case other(String)
    }

    enum Event: Equatable {
        case models([Model])
        /// An answer begins; again, and the one before it is taken back.
        case begins
        case text(String)
        /// A piece of what it is thinking, where it says.
        case thought(String)
        /// It is trying again by itself.
        case retrying(Trouble, attempt: Int)
        /// Close to the plan's limit, and when it starts over if it says.
        case nearLimit(Date?)
        case atLimit(Date?)
        case failed(Trouble)
        case ends(failed: String?)
        /// It asks for one of Search's tools: which request, the call's own
        /// id and what it gives, as JSON.
        case tool(request: String, rpc: String, name: String, given: String)
    }

    /// What one line of its output says, if it is anything the chat shows.
    static func event(_ line: Data) -> Event? {
        guard let said = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { return nil }
        switch said["type"] as? String {
        case "control_response":
            let answer = (said["response"] as? [String: Any])?["response"] as? [String: Any]
            guard let models = answer?["models"] as? [[String: Any]] else { return nil }
            return .models(models.compactMap { model in
                guard let id = model["value"] as? String, let name = model["displayName"] as? String else { return nil }
                return Model(id: id, name: name, about: model["description"] as? String ?? "")
            })
        case "control_request":
            guard let request = said["request"] as? [String: Any], request["server_name"] as? String == ClaudeTools.server,
                  let message = request["message"] as? [String: Any], message["method"] as? String == "tools/call",
                  let id = said["request_id"] as? String, let rpc = message["id"],
                  let params = message["params"] as? [String: Any], let name = params["name"] as? String,
                  let given = try? JSONSerialization.data(withJSONObject: params["arguments"] ?? [String: Any]()),
                  let number = try? JSONSerialization.data(withJSONObject: rpc, options: .fragmentsAllowed) else { return nil }
            return .tool(request: id, rpc: String(decoding: number, as: UTF8.self), name: name, given: String(decoding: given, as: UTF8.self))
        case "stream_event":
            guard let event = said["event"] as? [String: Any] else { return nil }
            if event["type"] as? String == "message_start" { return .begins }
            guard let delta = event["delta"] as? [String: Any] else { return nil }
            if delta["type"] as? String == "text_delta", let text = delta["text"] as? String { return .text(text) }
            if delta["type"] as? String == "thinking_delta", let text = delta["thinking"] as? String, !text.isEmpty { return .thought(text) }
            return nil
        case "system" where said["subtype"] as? String == "api_retry":
            return .retrying(trouble(said["error"] as? String, ""), attempt: said["attempt"] as? Int ?? 1)
        case "rate_limit_event":
            guard let info = said["rate_limit_info"] as? [String: Any] else { return nil }
            let resets = (info["resetsAt"] as? Double).map { Date(timeIntervalSince1970: $0 > 100_000_000_000 ? $0 / 1000 : $0) }
            switch info["status"] as? String {
            case "allowed_warning": return .nearLimit(resets)
            case "rejected": return .atLimit(resets)
            default: return nil
            }
        case "assistant":
            guard let error = said["error"] as? String else { return nil }
            let content = (said["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
            return .failed(trouble(error, content.compactMap { $0["text"] as? String }.joined(separator: " ")))
        case "result":
            guard said["is_error"] as? Bool == true else { return .ends(failed: nil) }
            return .ends(failed: said["result"] as? String ?? (said["errors"] as? [String])?.first ?? "")
        default:
            return nil
        }
    }

    static func trouble(_ error: String?, _ words: String) -> Trouble {
        switch error {
        case "authentication_failed": .signedOut
        case "rate_limit": .limit(nil)
        case "overloaded", "server_error": .busy
        default: .other(String(words.prefix(300)))
        }
    }
}

/// A pipe whose ends are each closed once, and kept out of anything else
/// Search starts meanwhile (as HostPipe.Ends, which needs a newer macOS).
private final class ClaudePipe: @unchecked Sendable {
    let fileHandleForReading: FileHandle
    let fileHandleForWriting: FileHandle
    let made: Bool
    private let lock = NSLock()
    private var fds: [Int32] = [-1, -1]

    init() {
        made = Darwin.pipe(&fds) == 0
        fds.forEach { if $0 >= 0 { _ = fcntl($0, F_SETFD, FD_CLOEXEC) } }
        fileHandleForReading = FileHandle(fileDescriptor: fds[0], closeOnDealloc: false)
        fileHandleForWriting = FileHandle(fileDescriptor: fds[1], closeOnDealloc: false)
    }

    var reading: Int32 { lock.lock(); defer { lock.unlock() }; return fds[0] }
    var writing: Int32 { lock.lock(); defer { lock.unlock() }; return fds[1] }
    func closeReading() { close(0) }
    func closeWriting() { close(1) }

    private func close(_ end: Int) {
        lock.lock(); defer { lock.unlock() }
        if fds[end] >= 0 { _ = Darwin.close(fds[end]) }
        fds[end] = -1
    }

    deinit { fds.forEach { if $0 >= 0 { _ = Darwin.close($0) } } }
}

/// One chat's Claude Code, running: messages go in and events come out, one
/// line each. It goes when it is stopped, and by itself with Search, whose
/// end of its input closes.
final class ClaudeLine: @unchecked Sendable {
    private let process = Process()
    private let input = ClaudePipe()
    private let output = ClaudePipe()
    private let writing = DispatchQueue(label: "Search.claude.write")
    private var reader: DispatchSourceRead?
    private var buffer = Data()
    private let lock = NSLock()
    private var over = false
    /// Stopped from here: nothing it still had to say is passed on.
    private var hushed = false

    /// Both on the main thread; `ended` once, and not after stop().
    private let heard: @MainActor (ClaudeCode.Event) -> Void
    private let ended: @MainActor () -> Void

    init?(program: URL, system: String, model: String,
          heard: @escaping @MainActor (ClaudeCode.Event) -> Void, ended: @escaping @MainActor () -> Void) {
        self.heard = heard
        self.ended = ended
        guard input.made, output.made else { return nil }
        process.executableURL = program
        process.arguments = ClaudeCode.arguments(system: system, model: model)
        process.environment = ClaudeCode.environment(for: program)
        process.currentDirectoryURL = ClaudeCode.room
        process.standardInput = input.fileHandleForReading
        process.standardOutput = output.fileHandleForWriting
        process.standardError = FileHandle.nullDevice
        // Writing to one that has gone only fails, rather than ending Search.
        _ = fcntl(input.writing, F_SETNOSIGPIPE, 1)
        do { try process.run() } catch { return nil }
        input.closeReading()
        output.closeWriting()
        let fd = output.reading, ends = output
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: DispatchQueue(label: "Search.claude.read"))
        source.setEventHandler { [weak self] in
            var bytes = [UInt8](repeating: 0, count: 65_536)
            let count = Darwin.read(fd, &bytes, bytes.count)
            if count < 0, errno == EAGAIN || errno == EINTR { return }
            guard count > 0 else {
                source.cancel()
                self?.finish()
                return
            }
            self?.take(bytes[0..<count])
        }
        source.setCancelHandler { ends.closeReading() }
        reader = source
        source.resume()
        // Which models there are to choose from.
        send(ClaudeCode.control(["subtype": "initialize", "sdkMcpServers": [ClaudeTools.server]]))
        // Its thinking in a few words, for the chat to show: left out unless
        // asked for. One that doesn't know how says so, and goes on.
        send(ClaudeCode.control(["subtype": "set_max_thinking_tokens", "max_thinking_tokens": NSNull(), "thinking_display": "summarized"]))
    }

    deinit { stop() }

    func send(_ message: [String: Any]) {
        guard var line = try? JSONSerialization.data(withJSONObject: message) else { return }
        line.append(0x0A)
        let input = input
        writing.async {
            let fd = input.writing
            guard fd >= 0 else { return }
            line.withUnsafeBytes { bytes in
                var gone = 0
                while gone < bytes.count {
                    let count = Darwin.write(fd, bytes.baseAddress! + gone, bytes.count - gone)
                    if count < 0, errno == EINTR { continue }
                    guard count > 0 else { return }
                    gone += count
                }
            }
        }
    }

    func stop() {
        lock.lock(); hushed = true; lock.unlock()
        guard close() else { return }
        reader?.cancel()
        if process.isRunning { process.terminate() }
        // A write still waiting ends with the process; then the input shuts.
        let input = input, process = process
        writing.async { input.closeWriting() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { if process.isRunning { kill(process.processIdentifier, SIGKILL) } }
    }

    private func close() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if over { return false }
        over = true
        return true
    }

    private func finish() {
        guard close() else { return }
        let input = input, ended = ended
        writing.async { input.closeWriting() }
        DispatchQueue.main.async { MainActor.assumeIsolated { ended() } }
    }

    private func take(_ bytes: ArraySlice<UInt8>) {
        buffer.append(contentsOf: bytes)
        var events: [ClaudeCode.Event] = []
        while let end = buffer.firstIndex(of: 0x0A) {
            let line = buffer.subdata(in: buffer.startIndex..<end)
            if let event = ClaudeCode.event(line) { events.append(event) } else { answer(line) }
            buffer.removeSubrange(buffer.startIndex...end)
        }
        guard !events.isEmpty else { return }
        let heard = heard
        DispatchQueue.main.async { [weak self] in
            for event in events {
                guard let self, !self.stopped else { return }
                MainActor.assumeIsolated { heard(event) }
            }
        }
    }

    /// What it asks that needs nothing of the browser: which tools there are.
    private func answer(_ line: Data) {
        guard let said = try? JSONSerialization.jsonObject(with: line) as? [String: Any], said["type"] as? String == "control_request",
              let id = said["request_id"] as? String else { return }
        let request = said["request"] as? [String: Any]
        guard request?["subtype"] as? String == "mcp_message", request?["server_name"] as? String == ClaudeTools.server,
              let message = request?["message"] as? [String: Any], let result = ClaudeTools.answer(message) else { return send(ClaudeTools.refuse(id)) }
        send(ClaudeTools.reply(to: id, rpc: message["id"] ?? 0, result: result))
    }

    /// A tool's answer, back to the call it is for.
    func give(_ result: [String: Any], request: String, rpc: String) {
        let id = (try? JSONSerialization.jsonObject(with: Data(rpc.utf8), options: .fragmentsAllowed)) ?? 0
        send(ClaudeTools.reply(to: request, rpc: id, result: result))
    }

    private var stopped: Bool { lock.lock(); defer { lock.unlock() }; return hushed }
}
