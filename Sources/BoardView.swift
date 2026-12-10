//
//  BoardView.swift
//  棋盘绘制（Canvas 即时绘制，随窗口尺寸自适应）
//

import SwiftUI

struct BoardMetrics {
    let cell: CGFloat
    let margin: CGFloat
    let origin: CGPoint

    init(size: CGSize) {
        let pad: CGFloat = 0.62
        let cellW = size.width / (8 + 2 * pad)
        let cellH = size.height / (9 + 2 * pad)
        cell = max(12, min(cellW, cellH))
        margin = cell * pad
        let w = 8 * cell + 2 * margin
        let h = 9 * cell + 2 * margin
        origin = CGPoint(x: (size.width - w) / 2, y: (size.height - h) / 2)
    }
}

struct BoardView: View {
    @ObservedObject var game: GameModel

    // 与桌面版同一套配色
    private let bg      = Color(red: 0.910, green: 0.804, blue: 0.608)
    private let line    = Color(red: 0.478, green: 0.322, blue: 0.188)
    private let pieceBg = Color(red: 0.965, green: 0.894, blue: 0.745)
    private let pieceBgB = Color(red: 0.937, green: 0.863, blue: 0.698)
    private let redInk  = Color(red: 0.702, green: 0.071, blue: 0.106)
    private let blackInk = Color(red: 0.106, green: 0.106, blue: 0.106)

    var body: some View {
        GeometryReader { geo in
            let m = BoardMetrics(size: geo.size)
            Canvas { ctx, size in
                draw(ctx: &ctx, size: size, m: m)
            }
            .background(bg)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { value in
                        if let idx = hitTest(value.location, m: m, size: geo.size) {
                            game.tap(idx)
                        }
                    }
            )
        }
    }

    // MARK: - 坐标换算

    private func point(_ idx: Int, _ m: BoardMetrics) -> CGPoint {
        let x = idx % 9, y = idx / 9
        let dx = game.flip ? 8 - x : x
        let dy = game.flip ? 9 - y : y
        return CGPoint(x: m.origin.x + m.margin + CGFloat(dx) * m.cell,
                       y: m.origin.y + m.margin + CGFloat(dy) * m.cell)
    }

    private func hitTest(_ p: CGPoint, m: BoardMetrics, size: CGSize) -> Int? {
        var best = -1
        var bestD = CGFloat.greatestFiniteMagnitude
        for i in 0..<90 {
            let c = point(i, m)
            let d = (c.x - p.x) * (c.x - p.x) + (c.y - p.y) * (c.y - p.y)
            if d < bestD { bestD = d; best = i }
        }
        let limit = (m.cell * 0.55) * (m.cell * 0.55)
        return bestD <= limit ? best : nil
    }

    // MARK: - 绘制

    private func draw(ctx: inout GraphicsContext, size: CGSize, m: BoardMetrics) {
        let cell = m.cell
        let x0 = m.origin.x + m.margin
        let y0 = m.origin.y + m.margin
        let x8 = x0 + 8 * cell
        let y9 = y0 + 9 * cell
        let lw = max(1, cell * 0.03)

        // 外框
        let border = cell * 0.30
        ctx.stroke(Path(CGRect(x: x0 - border, y: y0 - border,
                               width: x8 - x0 + 2 * border,
                               height: y9 - y0 + 2 * border)),
                   with: .color(line), lineWidth: lw * 1.4)

        // 横线
        for y in 0..<10 {
            var p = Path()
            p.move(to: CGPoint(x: x0, y: y0 + CGFloat(y) * cell))
            p.addLine(to: CGPoint(x: x8, y: y0 + CGFloat(y) * cell))
            ctx.stroke(p, with: .color(line), lineWidth: lw)
        }

        // 竖线（中间断开成楚河汉界）
        for x in 0..<9 {
            let sx = x0 + CGFloat(x) * cell
            var p = Path()
            if x == 0 || x == 8 {
                p.move(to: CGPoint(x: sx, y: y0))
                p.addLine(to: CGPoint(x: sx, y: y9))
            } else {
                p.move(to: CGPoint(x: sx, y: y0))
                p.addLine(to: CGPoint(x: sx, y: y0 + 4 * cell))
                p.move(to: CGPoint(x: sx, y: y0 + 5 * cell))
                p.addLine(to: CGPoint(x: sx, y: y9))
            }
            ctx.stroke(p, with: .color(line), lineWidth: lw)
        }

        // 九宫斜线
        let palaces: [(Int, Int, Int, Int)] = [(3, 0, 5, 2), (5, 0, 3, 2), (3, 7, 5, 9), (5, 7, 3, 9)]
        for (fx, fy, tx, ty) in palaces {
            var p = Path()
            p.move(to: point(fy * 9 + fx, m))
            p.addLine(to: point(ty * 9 + tx, m))
            ctx.stroke(p, with: .color(line), lineWidth: lw)
        }

        // 楚河汉界
        let riverFont = Font.system(size: cell * 0.28, weight: .bold)
        ctx.draw(Text("楚 河").font(riverFont).foregroundColor(line),
                 at: CGPoint(x: x0 + 2 * cell, y: y0 + 4.5 * cell))
        ctx.draw(Text("汉 界").font(riverFont).foregroundColor(line),
                 at: CGPoint(x: x0 + 6 * cell, y: y0 + 4.5 * cell))

        // 兵/炮位小十字
        for ty in [3, 6] {
            for tx in stride(from: 0, through: 8, by: 2) {
                let c = point(ty * 9 + tx, m)
                for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                    var p = Path()
                    p.move(to: CGPoint(x: c.x + CGFloat(dx) * cell * 0.09,
                                       y: c.y + CGFloat(dy) * cell * 0.09))
                    p.addLine(to: CGPoint(x: c.x + CGFloat(dx) * cell * 0.22,
                                          y: c.y + CGFloat(dy) * cell * 0.22))
                    ctx.stroke(p, with: .color(line), lineWidth: max(1, lw * 0.8))
                }
            }
        }

        // 上一步
        if let last = game.lastMove {
            let r = cell * 0.46
            for idx in [last.0, last.1] {
                let c = point(idx, m)
                let rect = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
                ctx.stroke(Path(rect), with: .color(Color(red: 0.29, green: 0.565, blue: 0.851)),
                           style: StrokeStyle(lineWidth: lw * 1.6, dash: [3, 2]))
            }
        }

        // 提示箭头
        if let hint = game.hintMove {
            let a = point(hint.0, m)
            let b = point(hint.1, m)
            let ang = atan2(b.y - a.y, b.x - a.x)
            let len = cell * 0.36
            let shade = Color(red: 0.12, green: 0.62, blue: 0.33)

            // 杆：从起点画到箭头尾部，避免穿透箭头
            let tail = CGPoint(x: b.x - len * 0.85 * cos(ang), y: b.y - len * 0.85 * sin(ang))
            var shaft = Path()
            shaft.move(to: a)
            shaft.addLine(to: tail)
            ctx.stroke(shaft, with: .color(shade),
                       style: StrokeStyle(lineWidth: cell * 0.085, lineCap: .round))

            // 箭头头部
            var head = Path()
            head.move(to: b)
            head.addLine(to: CGPoint(x: b.x - len * cos(ang - 0.45),
                                     y: b.y - len * sin(ang - 0.45)))
            head.addLine(to: CGPoint(x: b.x - len * cos(ang + 0.45),
                                     y: b.y - len * sin(ang + 0.45)))
            head.closeSubpath()
            ctx.fill(head, with: .color(shade))
        }

        // 棋子
        let r = cell * 0.435
        let pieceFont = Font.system(size: cell * 0.33, weight: .bold)
        for idx in 0..<90 {
            let ch = game.board[idx]
            if ch == "." { continue }
            let c = point(idx, m)
            let red = ch.isUppercase
            let circle = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
            ctx.fill(Path(ellipseIn: circle), with: .color(red ? pieceBg : pieceBgB))
            ctx.stroke(Path(ellipseIn: circle), with: .color(red ? redInk : blackInk), lineWidth: lw)
            let inner = circle.insetBy(dx: r * 0.14, dy: r * 0.14)
            ctx.stroke(Path(ellipseIn: inner), with: .color(red ? redInk : blackInk),
                       lineWidth: max(1, lw * 0.7))
            ctx.draw(Text(XQ.glyph[ch] ?? String(ch))
                        .font(pieceFont)
                        .foregroundColor(red ? redInk : blackInk),
                     at: CGPoint(x: c.x, y: c.y + cell * 0.02))

            if game.selected == idx {
                let ring = circle.insetBy(dx: -r * 0.12, dy: -r * 0.12)
                ctx.stroke(Path(ellipseIn: ring),
                           with: .color(Color(red: 0.88, green: 0.54, blue: 0)),
                           lineWidth: lw * 1.8)
            }
        }

        // 可走点
        for t in game.targets {
            let c = point(t, m)
            if game.board[t] == "." {
                let d = cell * 0.11
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - d, y: c.y - d, width: 2 * d, height: 2 * d)),
                         with: .color(Color(red: 0.23, green: 0.48, blue: 0.34)))
            } else {
                let rr = cell * 0.46
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr,
                                                  width: 2 * rr, height: 2 * rr)),
                           with: .color(Color(red: 0.23, green: 0.48, blue: 0.34)),
                           lineWidth: lw * 1.6)
            }
        }
    }
}
