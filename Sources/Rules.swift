//
//  Rules.swift
//  中国象棋规则核心（与桌面版 Python/JS 实现逻辑一致）
//
//  坐标：board[y * 9 + x]，y = 0 是黑方底线（屏幕上方），x = 0..8 从左到右
//  UCI：列 a..i = x，行 0..9 = 9 - y
//

import Foundation

enum XQ {

    static let files = Array("abcdefghi")

    static let startFEN = "rnbakabnr/9/1c5c1/p1p1p1p1p/9/9/P1P1P1P1P/1C5C1/9/RNBAKABNR w - - 0 1"

    static let glyph: [Character: String] = [
        "K": "帅", "A": "仕", "B": "相", "N": "马", "R": "车", "C": "炮", "P": "兵",
        "k": "将", "a": "士", "b": "象", "n": "马", "r": "车", "c": "炮", "p": "卒"
    ]

    // MARK: - 基础

    static func emptyBoard() -> [Character] {
        Array(repeating: ".", count: 90)
    }

    static func parse(fen: String) -> (board: [Character], side: Character) {
        let parts = fen.split(separator: " ", omittingEmptySubsequences: true)
        var board = emptyBoard()
        if let placement = parts.first {
            let rows = placement.split(separator: "/", omittingEmptySubsequences: false)
            for (y, row) in rows.enumerated() where y < 10 {
                var x = 0
                for ch in row {
                    if ch >= "1" && ch <= "9" {
                        x += Int(String(ch)) ?? 0
                    } else {
                        if x < 9 { board[y * 9 + x] = ch }
                        x += 1
                    }
                }
            }
        }
        let side: Character = (parts.count > 1 && parts[1] == "w") ? "w" : "b"
        return (board, side)
    }

    static func toFEN(board: [Character], side: Character) -> String {
        var rows: [String] = []
        for y in 0..<10 {
            var s = ""
            var empty = 0
            for x in 0..<9 {
                let ch = board[y * 9 + x]
                if ch == "." {
                    empty += 1
                } else {
                    if empty > 0 { s += String(empty); empty = 0 }
                    s.append(ch)
                }
            }
            if empty > 0 { s += String(empty) }
            rows.append(s)
        }
        return rows.joined(separator: "/") + (side == "w" ? " w" : " b") + " - - 0 1"
    }

    static func isRed(_ ch: Character) -> Bool {
        ch != "." && ch.isUppercase
    }

    static func inBoard(_ x: Int, _ y: Int) -> Bool {
        x >= 0 && x < 9 && y >= 0 && y < 10
    }

    static func palaceOK(_ x: Int, _ y: Int, red: Bool) -> Bool {
        guard inBoard(x, y), x >= 3, x <= 5 else { return false }
        return red ? (y >= 7 && y <= 9) : (y >= 0 && y <= 2)
    }

    // MARK: - 着法生成

    static func pieceMoves(_ board: [Character], _ x: Int, _ y: Int) -> [Int] {
        let ch = board[y * 9 + x]
        let red = ch.isUppercase
        let low = Character(ch.lowercased())

        var out: [Int] = []
        func push(_ nx: Int, _ ny: Int) {
            guard inBoard(nx, ny) else { return }
            let t = board[ny * 9 + nx]
            if t == "." || t.isUppercase != red { out.append(ny * 9 + nx) }
        }

        switch low {
        case "k":
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let nx = x + dx, ny = y + dy
                if palaceOK(nx, ny, red: red) { push(nx, ny) }
            }

        case "a":
            for (dx, dy) in [(1, 1), (1, -1), (-1, 1), (-1, -1)] {
                let nx = x + dx, ny = y + dy
                if palaceOK(nx, ny, red: red) { push(nx, ny) }
            }

        case "b":
            for (dx, dy) in [(1, 1), (1, -1), (-1, 1), (-1, -1)] {
                let ex = x + dx, ey = y + dy
                let nx = x + 2 * dx, ny = y + 2 * dy
                guard inBoard(nx, ny) else { continue }
                guard board[ey * 9 + ex] == "." else { continue }     // 象眼
                if red && ny <= 4 { continue }                        // 相不过河
                if !red && ny >= 5 { continue }
                push(nx, ny)
            }

        case "n":
            let legs: [(Int, Int, Int, Int)] = [
                (1, 2, 0, 1), (-1, 2, 0, 1), (1, -2, 0, -1), (-1, -2, 0, -1),
                (2, 1, 1, 0), (2, -1, 1, 0), (-2, 1, -1, 0), (-2, -1, -1, 0)
            ]
            for (dx, dy, lx, ly) in legs {
                let nx = x + dx, ny = y + dy
                guard inBoard(nx, ny) else { continue }
                guard board[(y + ly) * 9 + (x + lx)] == "." else { continue }   // 马腿
                push(nx, ny)
            }

        case "r":
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                var nx = x + dx, ny = y + dy
                while inBoard(nx, ny) {
                    let t = board[ny * 9 + nx]
                    if t == "." {
                        out.append(ny * 9 + nx)
                    } else {
                        if t.isUppercase != red { out.append(ny * 9 + nx) }
                        break
                    }
                    nx += dx; ny += dy
                }
            }

        case "c":
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                var nx = x + dx, ny = y + dy
                while inBoard(nx, ny) && board[ny * 9 + nx] == "." {
                    out.append(ny * 9 + nx)
                    nx += dx; ny += dy
                }
                // 越过炮架，找第一个子
                if inBoard(nx, ny) {
                    nx += dx; ny += dy
                    while inBoard(nx, ny) && board[ny * 9 + nx] == "." {
                        nx += dx; ny += dy
                    }
                    if inBoard(nx, ny) {
                        let t = board[ny * 9 + nx]
                        if t != "." && t.isUppercase != red { out.append(ny * 9 + nx) }
                    }
                }
            }

        case "p":
            let fy = red ? -1 : 1
            push(x, y + fy)
            let crossed = red ? (y <= 4) : (y >= 5)
            if crossed {
                push(x - 1, y)
                push(x + 1, y)
            }

        default:
            break
        }
        return out
    }

    static func allMoves(_ board: [Character], red: Bool) -> [(Int, Int)] {
        var out: [(Int, Int)] = []
        for y in 0..<10 {
            for x in 0..<9 {
                let ch = board[y * 9 + x]
                if ch == "." || ch.isUppercase != red { continue }
                for t in pieceMoves(board, x, y) { out.append((y * 9 + x, t)) }
            }
        }
        return out
    }

    static func kingSquare(_ board: [Character], red: Bool) -> Int? {
        let target: Character = red ? "K" : "k"
        for i in 0..<90 where board[i] == target { return i }
        return nil
    }

    static func inCheck(_ board: [Character], red: Bool) -> Bool {
        guard let kp = kingSquare(board, red: red) else { return false }
        let kx = kp % 9, ky = kp / 9

        for y in 0..<10 {
            for x in 0..<9 {
                let ch = board[y * 9 + x]
                if ch == "." || ch.isUppercase == red { continue }
                if Character(ch.lowercased()) == "k" { continue }
                if pieceMoves(board, x, y).contains(kp) { return true }
            }
        }

        // 飞将
        if let okp = kingSquare(board, red: !red), okp % 9 == kx {
            let oy = okp / 9
            let lo = min(oy, ky), hi = max(oy, ky)
            var blocked = false
            for r in (lo + 1)..<hi where board[r * 9 + kx] != "." {
                blocked = true
                break
            }
            if !blocked { return true }
        }
        return false
    }

    static func apply(_ board: [Character], _ move: (Int, Int)) -> [Character] {
        var nb = board
        nb[move.1] = nb[move.0]
        nb[move.0] = "."
        return nb
    }

    static func legalMoves(_ board: [Character], red: Bool) -> [(Int, Int)] {
        allMoves(board, red: red).filter { !inCheck(apply(board, $0), red: red) }
    }

    static func legalFrom(_ board: [Character], from: Int, red: Bool) -> [(Int, Int)] {
        legalMoves(board, red: red).filter { $0.0 == from }
    }

    static func uci(_ move: (Int, Int)) -> String {
        "\(files[move.0 % 9])\(9 - move.0 / 9)\(files[move.1 % 9])\(9 - move.1 / 9)"
    }

    static func parseUCI(_ s: String) -> (Int, Int)? {
        let a = Array(s)
        guard a.count >= 4,
              let x1 = files.firstIndex(of: a[0]),
              let x2 = files.firstIndex(of: a[2]),
              let r1 = Int(String(a[1])), let r2 = Int(String(a[3])) else { return nil }
        return ((9 - r1) * 9 + x1, (9 - r2) * 9 + x2)
    }
}
