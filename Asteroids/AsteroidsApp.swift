//
//  AsteroidsApp.swift
//  Asteroids
//
//  Created by J K on 12/8/26.
//

import SwiftUI

@main
struct AsteroidsApp: App {
    @State private var router = AppRouter()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(router)
                .frame(minWidth: 960, minHeight: 640)
        }
    }
}
