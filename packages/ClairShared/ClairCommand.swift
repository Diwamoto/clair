import Foundation

#if os(macOS)
  extension Process {
    /// `waitUntilExit()` spins the current run loop, so on the main thread SwiftUI re-renders mid-wait — while a
    /// `store.state` mutation that called us is still open — and traps on exclusive access. Poll there instead.
    /// Off the main thread, polling alone leaks a pipe fd per process (Foundation only reclaims it when the launching
    /// thread's run loop spins), until spawning fails with EBADF (#53) — so wait normally there.
    package func waitWithoutRunLoop() {
      if Thread.isMainThread { while isRunning { usleep(2000) } } else { waitUntilExit() }
    }
  }

  /// A short command run to its end for its output. Blocks; nothing bounds how long.
  package enum ClairCommand {
    /// nil when `executable` cannot be started. `errors`: stderr joins the output instead of being dropped.
    package static func run(
      _ executable: String, _ arguments: [String], environment: [String: String] = [:], input: Data? = nil,
      errors: Bool = false
    ) -> (status: Int32, out: Data)? {
      let process = Process(), output = Pipe(), stdin = input.map { _ in Pipe() }
      process.executableURL = URL(fileURLWithPath: executable)
      process.arguments = arguments
      if !environment.isEmpty { process.environment = ProcessInfo.processInfo.environment.merging(environment) { $1 } }
      process.standardInput = stdin ?? FileHandle.nullDevice
      process.standardOutput = output
      process.standardError = errors ? output : FileHandle.nullDevice
      guard (try? process.run()) != nil else { return nil }
      if let input, let stdin {
        stdin.fileHandleForWriting.write(input)
        try? stdin.fileHandleForWriting.close()
      }
      let out = output.fileHandleForReading.readDataToEndOfFile()
      process.waitWithoutRunLoop()
      return (process.terminationStatus, out)
    }
  }
#endif
