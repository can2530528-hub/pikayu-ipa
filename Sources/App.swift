//
//  App.swift
//

import SwiftUI
import UIKit

@main
struct XiangqiApp: App {
    @StateObject private var game = GameModel()

    var body: some Scene {
        WindowGroup {
            ContentView(game: game)
                .onAppear {
                    UIApplication.shared.isIdleTimerDisabled = true
                }
        }
    }
}
