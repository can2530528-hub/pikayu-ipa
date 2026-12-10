//
//  GameModel.swift
//  对局状态机 + 引擎调度
//

import Foundation
import Combine

enum PlayMode: String, CaseIterable, Identifiable {
    case humanRed  = "人机 · 我执红"
    case humanBlack = "人机 · 我执黑"
    case twoPlayers = "双人对下"
    case analysis   = "纯分析"

    var id: String { rawValue }
}

enum Level: Hashable, Identifiable {
    case time(Int)
    case depth(Int)

    var id: String { label }

    var label: String {
        switch self {
        case .time(let ms):
            return ms >= 1000 ? "\(ms / 1000) 秒" : "\(ms) 毫秒"
        case .depth(let d):
            return "深度 \(d)"
        }
    }

    static let all: [Level] = [
        .time(200), .time(500), .time(1000), .time(2000), .time(5000), .time(10000),
        .depth(2), .depth(3), .depth(4), .depth(5), .depth(6), .depth(8)
    ]
}

private enum Purpose { case play, hint, analysis }

final class GameModel: ObservableObject {

    // 局面
    @Published var board: [Character]
    @Published var turn: Character
    @Published var selected: Int?
    @Published var targets: Set<Int> = []
    @Published var lastMove: (Int, Int)?
    @Published var hintMove: (Int, Int)?
    @Published var flip = false
    @Published var gameOver = false

    // 引擎信息
    @Published var thinking = false
    @Published var statusText = ""
    @Published var scoreText = "—"
    @Published var infoText = "引擎启动中…"
    @Published var pvText = ""
    @Published var engineName = "Pikafish"
    @Published var engineState: EngineClient.State = .idle
    @Published var moveLog: [String] = []

    // 设置
    @Published var mode: PlayMode = .humanRed
    @Published var level: Level = .time(1000)
    @Published var threads: Int = 2
    @Published var hashMB: Int = 128

    private let engine = EngineClient()
    private var purpose: Purpose = .play
    private var history: [(board: [Character], turn: Character, move: (Int, Int)?)] = []

    init() {
        let start = XQ.parse(fen: XQ.startFEN)
        board = start.board
        turn = start.side
        statusText = "轮到红方"

        engine.onState = { [weak self] st in
            guard let self else { return }
            self.engineState = st
            self.engineName = self.engine.name
            switch st {
            case .ready:
                self.infoText = "引擎就绪"
                self.advanceIfNeeded()
            case .failed:
                self.infoText = "引擎启动失败"
            case .starting:
                self.infoText = "引擎启动中…"
            case .idle:
                self.infoText = "引擎未启动"
            }
        }
        engine.onInfo = { [weak self] info in self?.apply(info) }
        engine.onBestMove = { [weak self] mv in self?.handleBest(mv) }
        engine.onLog = { [weak self] line in
            guard let self else { return }
            if line.lowercased().contains("error") || line.contains("NNUE") {
                self.infoText = line
            }
        }

        let nnue = Bundle.main.url(forResource: "pikafish", withExtension: "nnue")?.path
                    ?? Bundle.main.path(forResource: "pikafish", ofType: "nnue")
        if let nnue {
            engine.start(nnuePath: nnue, threads: threads, hashMB: hashMB)
        } else {
            engineState = .failed
            infoText = "缺少 pikafish.nnue 资源"
        }
    }

    deinit {
        engine.stop()
    }

    // MARK: - FEN

    var fen: String { XQ.toFEN(board: board, side: turn) }
    private var redToMove: Bool { turn == "w" }

    private var humanSide: Character? {
        switch mode {
        case .humanRed: return "w"
        case .humanBlack: return "b"
        default: return nil
        }
    }

    private var isHumanTurn: Bool {
        guard let side = humanSide else { return true }
        return turn == side
    }

    // MARK: - 交互

    func tap(_ idx: Int) {
        guard !gameOver, !thinking, isHumanTurn else { return }
        let ch = board[idx]

        if let sel = selected {
            if targets.contains(idx) {
                commit((sel, idx))
                afterMove()
                return
            }
            if ch != "." && XQ.isRed(ch) == redToMove {
                select(idx)
                return
            }
            selected = nil
            targets = []
            return
        }
        if ch != "." && XQ.isRed(ch) == redToMove {
            select(idx)
        }
    }

    private func select(_ idx: Int) {
        selected = idx
        let ms = XQ.legalFrom(board, from: idx, red: redToMove)
        targets = Set(ms.map { $0.1 })
    }

    private func commit(_ mv: (Int, Int)) {
        history.append((board, turn, lastMove))
        let piece = board[mv.0]
        board = XQ.apply(board, mv)
        lastMove = mv
        hintMove = nil
        selected = nil
        targets = []
        turn = turn == "w" ? "b" : "w"

        let n = (history.count + 1) / 2
        let side = piece.isUppercase ? "红" : "黑"
        let name = XQ.glyph[piece] ?? String(piece)
        let from = "\(XQ.files[mv.0 % 9])\(9 - mv.0 / 9)"
        let to = "\(XQ.files[mv.1 % 9])\(9 - mv.1 / 9)"
        moveLog.append("\(n). \(side) \(name) \(from)→\(to)")

        checkEnd()
        updateStatus()
    }

    private func checkEnd() {
        let lm = XQ.legalMoves(board, red: redToMove)
        guard lm.isEmpty else { return }
        gameOver = true
        let loser = redToMove ? "红方" : "黑方"
        let winner = redToMove ? "黑方" : "红方"
        let why = XQ.inCheck(board, red: redToMove) ? "被将死" : "无子可走（困毙）"
        statusText = "对局结束：\(loser)\(why)，\(winner)胜"
    }

    private func updateStatus() {
        guard !gameOver else { return }
        let side = turn == "w" ? "红方" : "黑方"
        if let hs = humanSide {
            statusText = "轮到\(side)（你执\(hs == "w" ? "红" : "黑")）"
        } else {
            statusText = "轮到\(side)"
        }
    }

    private func afterMove() {
        guard !gameOver else { return }
        advanceIfNeeded()
    }

    private func advanceIfNeeded() {
        guard !gameOver, engineState == .ready, !thinking else { return }
        switch mode {
        case .humanRed where turn == "b":
            ask(.play)
        case .humanBlack where turn == "w":
            ask(.play)
        case .analysis:
            ask(.analysis)
        default:
            break
        }
    }

    // MARK: - 引擎

    private func ask(_ p: Purpose) {
        guard engineState == .ready, !thinking else { return }
        purpose = p
        thinking = true
        engine.position(fen: fen)
        switch level {
        case .time(let ms): engine.goTime(ms)
        case .depth(let d): engine.goDepth(d)
        }
    }

    func hint() {
        guard !thinking, !gameOver, isHumanTurn else { return }
        ask(.hint)
    }

    private func handleBest(_ raw: String) {
        thinking = false
        guard let mv = XQ.parseUCI(raw) else { return }

        switch purpose {
        case .hint, .analysis:
            hintMove = mv
        case .play:
            guard XQ.legalMoves(board, red: redToMove).contains(where: { $0 == mv }) else {
                infoText = "引擎回着非法：\(raw)"
                return
            }
            commit(mv)
            guard !gameOver else { return }
            advanceIfNeeded()
        }
    }

    private func apply(_ info: EngineInfo) {
        // 评分统一成红方视角
        if let m = info.mate {
            let v = redToMove ? m : -m
            scoreText = v > 0 ? "绝杀 +\(v)" : "被绝杀 \(v)"
        } else if let cp = info.cp {
            let v = redToMove ? cp : -cp
            scoreText = String(format: "%+.2f", Double(v) / 100.0)
        }

        var parts: [String] = []
        if info.depth > 0 { parts.append("深度 \(info.depth)/\(info.seldepth)") }
        if info.nps > 0 { parts.append(String(format: "%.1fM nps", Double(info.nps) / 1_000_000)) }
        if info.timeMs > 0 { parts.append(String(format: "%.2fs", Double(info.timeMs) / 1000)) }
        infoText = parts.joined(separator: "  ")

        if !info.pv.isEmpty {
            pvText = "主变：" + info.pv.prefix(10).joined(separator: " ")
        }
    }

    // MARK: - 菜单动作

    func newGame() {
        let s = XQ.parse(fen: XQ.startFEN)
        board = s.board
        turn = s.side
        selected = nil
        targets = []
        lastMove = nil
        hintMove = nil
        gameOver = false
        moveLog = []
        pvText = ""
        scoreText = "—"
        statusText = "轮到红方"
        history = []
        engine.newGame()
        advanceIfNeeded()
    }

    func undo() {
        guard !thinking, !history.isEmpty else { return }
        let steps = (mode == .twoPlayers || mode == .analysis) ? 1 : 2
        for _ in 0..<min(steps, history.count) {
            let last = history.removeLast()
            board = last.board
            turn = last.turn
            lastMove = last.move
            if !moveLog.isEmpty { moveLog.removeLast() }
        }
        gameOver = false
        selected = nil
        targets = []
        hintMove = nil
        updateStatus()
    }

    func toggleFlip() { flip.toggle() }

    func setMode(_ m: PlayMode) {
        mode = m
        selected = nil
        targets = []
        hintMove = nil
        updateStatus()
        advanceIfNeeded()
    }

    func setLevel(_ l: Level) { level = l }

    func applyEngineSettings() {
        engine.setThreads(threads)
        engine.setHash(hashMB)
    }

    /// 一趟「巅峰分析」：手机散热限制，4 线程 / 256MB / 10 秒
    func peakMode() {
        threads = 4
        hashMB = 256
        level = .time(10000)
        mode = .analysis
        engine.setThreads(4)
        engine.setHash(256)
        updateStatus()
        ask(.analysis)
    }

    /// 练棋：1 线程 + 限深
    func trainingMode() {
        threads = 1
        hashMB = 64
        level = .depth(4)
        mode = .humanRed
        engine.setThreads(1)
        engine.setHash(64)
        updateStatus()
    }
}
