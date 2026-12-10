//
//  ContentView.swift
//  手机版界面：棋盘 + 评分/主变 + 操作 + 设置
//

import SwiftUI

struct ContentView: View {
    @ObservedObject var game: GameModel

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 8) {
                    header
                    boardArea(geo)
                    infoArea
                    controls
                    settings
                    moveList
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
        }
        .background(Color(white: 0.97))
    }

    // MARK: - 顶部状态

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(game.statusText)
                    .font(.system(size: 17, weight: .bold))
                Text("引擎：\(game.engineName) · \(game.engineState.rawValue)")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            Spacer()
            Text(game.scoreText)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundColor(scoreColor)
                .monospacedDigit()
        }
    }

    private var scoreColor: Color {
        if game.scoreText.hasPrefix("+") { return Color(red: 0.70, green: 0.07, blue: 0.11) }
        if game.scoreText.hasPrefix("-") { return Color(white: 0.15) }
        return .secondary
    }

    private func boardArea(_ geo: GeometryProxy) -> some View {
        let h = min(geo.size.width * 1.16, geo.size.height * 0.60)
        return BoardView(game: game)
            .frame(height: h)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(white: 0.85), lineWidth: 1))
    }

    // MARK: - 引擎读数

    private var infoArea: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(game.infoText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.secondary)
                if game.thinking {
                    ProgressView().scaleEffect(0.6)
                }
            }
            if !game.pvText.isEmpty {
                Text(game.pvText)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 操作按钮

    private var controls: some View {
        HStack(spacing: 8) {
            actionButton("新局") { game.newGame() }
            actionButton("悔棋") { game.undo() }
            actionButton("提示") { game.hint() }
            actionButton("翻转") { game.toggleFlip() }
        }
    }

    private func actionButton(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .medium))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(Color(white: 0.92))
                .foregroundColor(.primary)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 设置

    private var settings: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(PlayMode.allCases) { m in
                        Button(m.rawValue) { game.setMode(m) }
                    }
                } label: {
                    chip("模式：" + game.mode.rawValue)
                }

                Menu {
                    ForEach(Level.all) { l in
                        Button(l.label) { game.setLevel(l) }
                    }
                } label: {
                    chip("思考：" + game.level.label)
                }
            }

            HStack(spacing: 8) {
                Menu {
                    ForEach([1, 2, 3, 4, 6, 8], id: \.self) { n in
                        Button("\(n) 线程") {
                            game.threads = n
                            game.applyEngineSettings()
                        }
                    }
                } label: {
                    chip("线程：\(game.threads)")
                }

                Menu {
                    ForEach([32, 64, 128, 256, 512, 1024], id: \.self) { mb in
                        Button("\(mb) MB") {
                            game.hashMB = mb
                            game.applyEngineSettings()
                        }
                    }
                } label: {
                    chip("哈希：\(game.hashMB)MB")
                }
            }

            HStack(spacing: 8) {
                Button {
                    game.peakMode()
                } label: {
                    chip("巅峰分析", tint: Color(red: 0.70, green: 0.07, blue: 0.11))
                }
                Button {
                    game.trainingMode()
                } label: {
                    chip("练棋档", tint: Color(red: 0.12, green: 0.45, blue: 0.30))
                }
            }
        }
    }

    private func chip(_ text: String, tint: Color = .primary) -> some View {
        Text(text)
            .font(.system(size: 13))
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .foregroundColor(tint)
            .background(Color(white: 0.92))
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - 着法

    private var moveList: some View {
        Group {
            if game.moveLog.isEmpty {
                Text("尚无着法")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(game.moveLog.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 12, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .frame(height: 76)
                .padding(6)
                .background(Color(white: 0.95))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}
