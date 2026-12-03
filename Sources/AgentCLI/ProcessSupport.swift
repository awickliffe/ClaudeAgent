import Foundation

/// Splits a command-line string into words the way a shell would, without running anything.
/// Quotes group words ("--append-system-prompt 'be brief'"), a backslash escapes the next
/// character, and a leading "~" or "~/" means the home folder. Operators such as ; | & $ and
/// backticks stay plain text, because every word is quoted again before it reaches the shell.
enum ShellWords {
    static func split(_ text: String) -> [String] {
        var words: [String] = []
        var current = ""
        var inWord = false
        var quote: Character? = nil
        var escaped = false
        var startsUnquotedTilde = false

        func finish() {
            guard inWord else { return }
            if startsUnquotedTilde, current == "~" || current.hasPrefix("~/") {
                current = NSHomeDirectory() + current.dropFirst()
            }
            words.append(current)
            current = ""; inWord = false; startsUnquotedTilde = false
        }

        for ch in text {
            if escaped { current.append(ch); escaped = false; inWord = true; continue }
            if let q = quote {
                if ch == q { quote = nil }
                else if ch == "\\" && q == "\"" { escaped = true }
                else { current.append(ch) }
                continue
            }
            switch ch {
            case "\\": escaped = true; inWord = true
            case "'", "\"": quote = ch; inWord = true
            case _ where ch.isWhitespace: finish()
            default:
                if !inWord && ch == "~" { startsUnquotedTilde = true }
                current.append(ch); inWord = true
            }
        }
        finish()
        return words
    }
}

/// Runs a short-lived helper process and collects its standard output, with a timeout that
/// can't hang: output is read as it arrives, the process is stopped (then killed) when time
/// runs out, and a grandchild that keeps the pipe open can't keep the caller waiting.
enum ProcessRunner {
    struct Output {
        let data: Data
        let timedOut: Bool
    }

    /// Blocks the calling thread (never call it on the main thread). `process` must not be running.
    static func run(_ process: Process, timeout: TimeInterval) throws -> Output {
        let pipe = Pipe()
        process.standardOutput = pipe

        let lock = NSLock()
        var collected = Data()
        let reachedEOF = DispatchSemaphore(value: 0)
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                reachedEOF.signal()
            } else {
                lock.lock(); collected.append(chunk); lock.unlock()
            }
        }

        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        do { try process.run() } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            throw error
        }

        var timedOut = false
        if exited.wait(timeout: .now() + timeout) == .timedOut {
            timedOut = true
            process.terminate()                                   // SIGTERM first
            if exited.wait(timeout: .now() + 2) == .timedOut {
                kill(process.processIdentifier, SIGKILL)          // then make sure
                exited.wait()
            }
        }

        // Let the last output arrive, but don't wait on a grandchild still holding the pipe.
        _ = reachedEOF.wait(timeout: .now() + 1)
        pipe.fileHandleForReading.readabilityHandler = nil

        lock.lock(); let data = collected; lock.unlock()
        return Output(data: data, timedOut: timedOut)
    }
}
