//
//  EngineClient.swift
//  UCI 客户端：把 Pikafish 的输出行解析成结构化事件
//

import Foundation

struct EngineInfo {
    var depth = 0
    var seldepth = 0
    var cp: Int?
    var mate: Int?
    var nps = 0
    var nodes = 0
    var timeMs = 0
    var pv: [String] = []
    var multipv = 1
}

final class EngineClient {

    enum State: String {
        case idle = "未启动"
        case starting = "启动中"
        case ready = "就绪"
        case failed = "启动失败"
    }

    private(set) var state: State = .idle
    private(set) var name = "Pikafish"

    var onState: ((State) -> Void)?
    var onInfo: ((EngineInfo) -> Void)?
    var onBestMove: ((String) -> Void)?
    var onLog: ((String) -> Void)?

    private var readerThread: Thread?
    private var running = false

    // MARK: - 生命周期

    /// nnuePath 一般是 Bundle 里的 pikafish.nnue
    func start(nnuePath: String, threads: Int, hashMB: Int) {
        guard state == .idle || state == .failed else { return }
        setState(.starting)

        let rc = pk_start()
        guard rc == 0 else {
            setState(.failed)
            onLog?("pk_start 失败，错误码 \(rc)")
            return
        }

        running = true
        let t = Thread { [weak self] in self?.readLoop() }
        t.name = "pikafish-reader"
        t.stackSize = 512 * 1024
        readerThread = t
        t.start()

        send("uci")
        send("setoption name Threads value \(threads)")
        send("setoption name Hash value \(hashMB)")
        send("setoption name EvalFile value \(nnuePath)")
        send("isready")
    }

    func stop() {
        guard running else { return }
        running = false
        pk_stop()
        setState(.idle)
    }

    func setThreads(_ n: Int) {
        send("setoption name Threads value \(n)")
        send("isready")
    }

    func setHash(_ mb: Int) {
        send("setoption name Hash value \(mb)")
        send("isready")
    }

    func newGame() {
        send("ucinewgame")
        send("isready")
    }

    func position(fen: String) {
        send("position fen \(fen)")
    }

    func goTime(_ ms: Int) {
        send("go movetime \(ms)")
    }

    func goDepth(_ n: Int) {
        send("go depth \(n)")
    }

    func stopSearch() {
        send("stop")
    }

    // MARK: - 内部

    private func send(_ cmd: String) {
        pk_send(cmd)
    }

    private func setState(_ s: State) {
        state = s
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.onState?(s)
        }
    }

    private func readLoop() {
        var buffer = [CChar](repeating: 0, count: 8192)
        while running {
            let n = pk_read_line(&buffer, Int32(buffer.count))
            if n <= 0 { break }
            let line = String(cString: buffer)
            handle(line: line)
        }
        running = false
        if state != .idle { setState(.failed) }
    }

    private func handle(line: String) {
        if line.hasPrefix("id name ") {
            let n = String(line.dropFirst("id name ".count))
            name = n
            return
        }
        if line == "uciok" {
            return
        }
        if line == "readyok" {
            setState(.ready)
            return
        }
        if line.hasPrefix("bestmove") {
            let parts = line.split(separator: " ")
            let mv = parts.count > 1 ? String(parts[1]) : ""
            DispatchQueue.main.async { [weak self] in self?.onBestMove?(mv) }
            return
        }
        if line.hasPrefix("info ") {
            if line.contains(" pv ") || line.contains(" score ") {
                if let info = Self.parseInfo(line) {
                    DispatchQueue.main.async { [weak self] in self?.onInfo?(info) }
                }
            } else if line.contains("string") {
                let msg = line.replacingOccurrences(of: "info string ", with: "")
                DispatchQueue.main.async { [weak self] in self?.onLog?(msg) }
            }
            return
        }
        // 其他行（引擎横幅等）
        DispatchQueue.main.async { [weak self] in self?.onLog?(line) }
    }

    static func parseInfo(_ line: String) -> EngineInfo? {
        var info = EngineInfo()
        let t = line.split(separator: " ").map(String.init)
        var i = 0
        while i < t.count {
            switch t[i] {
            case "depth" where i + 1 < t.count:
                info.depth = Int(t[i + 1]) ?? info.depth
                i += 2
            case "seldepth" where i + 1 < t.count:
                info.seldepth = Int(t[i + 1]) ?? info.seldepth
                i += 2
            case "multipv" where i + 1 < t.count:
                info.multipv = Int(t[i + 1]) ?? 1
                i += 2
            case "nps" where i + 1 < t.count:
                info.nps = Int(t[i + 1]) ?? info.nps
                i += 2
            case "nodes" where i + 1 < t.count:
                info.nodes = Int(t[i + 1]) ?? info.nodes
                i += 2
            case "time" where i + 1 < t.count:
                info.timeMs = Int(t[i + 1]) ?? info.timeMs
                i += 2
            case "score" where i + 2 < t.count:
                if t[i + 1] == "cp" { info.cp = Int(t[i + 2]) }
                else if t[i + 1] == "mate" { info.mate = Int(t[i + 2]) }
                i += 3
            case "pv":
                info.pv = Array(t[(i + 1)...])
                i = t.count
            default:
                i += 1
            }
        }
        return info.depth > 0 ? info : nil
    }
}
