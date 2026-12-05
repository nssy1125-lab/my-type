import Foundation

/// Whisper, kept loaded in a helper so each recording takes well under a second.
final class Listener {
  private var proc: Process?
  private var input: FileHandle?
  private var output: FileHandle?
  private var buffer = Data()
  private let queue = DispatchQueue(label: "listener")
  private(set) var ready = false
  var onState: ((String?) -> Void)?

  static func uv() -> String? {
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    return ["\(home)/.local/bin/uv", "/opt/homebrew/bin/uv", "/usr/local/bin/uv", "\(home)/.cargo/bin/uv"].first { FileManager.default.isExecutableFile(atPath: $0) }
  }

  func start() {
    queue.async { self.launch() }
  }

  private func launch() {
    guard let uv = Listener.uv() else { onState?("没有 uv：打开「终端机」跑 brew install uv"); return }
    guard let script = Bundle.main.path(forResource: "listen", ofType: "py") else { onState?("App 少了 listen.py"); return }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: uv)
    // the first time it may fetch mlx-whisper; after that it runs offline
    p.arguments = ["run", "--no-project", "--with", "mlx-whisper", "python", script]
    var env = ProcessInfo.processInfo.environment
    env["HF_HUB_OFFLINE"] = FileManager.default.fileExists(atPath: NSHomeDirectory() + "/.cache/huggingface/hub/models--mlx-community--whisper-large-v3-turbo") ? "1" : "0"
    env["HF_HUB_DISABLE_PROGRESS_BARS"] = "1"
    env["PYTHONUNBUFFERED"] = "1"
    env["PATH"] = "\(NSHomeDirectory())/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
    p.environment = env
    let i = Pipe(), o = Pipe()
    p.standardInput = i
    p.standardOutput = o
    p.standardError = FileHandle(forWritingAtPath: "/dev/null")
    p.terminationHandler = { [weak self] _ in
      guard let self else { return }
      self.ready = false
      self.onState?("听写的部分停了，正在重开")
      self.queue.asyncAfter(deadline: .now() + 2) { self.launch() }
    }
    do { try p.run() } catch { onState?("开不了听写：\(error.localizedDescription)"); return }
    proc = p
    input = i.fileHandleForWriting
    output = o.fileHandleForReading
    buffer = Data()
    onState?("正在载入听写（第一次要等一下）")
    if let first = readLine(), first.contains("\"ready\"") {
      ready = true
      onState?(nil)
    }
  }

  private func readLine() -> String? {
    guard let out = output else { return nil }
    while true {
      if let r = buffer.firstIndex(of: 10) {
        let line = buffer[..<r]
        buffer.removeSubrange(...r)
        return String(decoding: line, as: UTF8.self)
      }
      let chunk = out.availableData
      if chunk.isEmpty { return nil }
      buffer.append(chunk)
    }
  }

  /// Words of a WAV file. Calls back on the main thread.
  func hear(_ file: URL, language: String, prompt: String, whisper: Bool = false, done: @escaping (Result<String, Error>) -> Void) {
    queue.async {
      func finish(_ r: Result<String, Error>) { DispatchQueue.main.async { done(r) } }
      guard self.ready, let input = self.input else { return finish(.failure(Problem("听写还没准备好，再等几秒"))) }
      let req: [String: Any] = ["file": file.path, "language": language, "prompt": prompt, "whisper": whisper]
      guard var line = try? JSONSerialization.data(withJSONObject: req) else { return }
      line.append(10)
      input.write(line)
      guard let answer = self.readLine(), let j = try? JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any] else { return finish(.failure(Problem("听写没有回应"))) }
      if let t = j["text"] as? String { finish(.success(t)) } else { finish(.failure(Problem(j["error"] as? String ?? "听写出错"))) }
    }
  }

  func stop() {
    proc?.terminationHandler = nil
    proc?.terminate()
  }
}

struct Problem: LocalizedError {
  let errorDescription: String?
  init(_ s: String) { errorDescription = s }
}
