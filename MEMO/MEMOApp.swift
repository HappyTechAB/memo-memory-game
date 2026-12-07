//
//  MEMOApp.swift
//  MEMO
//
//  Created by Matilda Bjerhem on 2026-12-06.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

@main
struct MEMOApp: App {
    init() {
        #if canImport(UIKit)
        // Match light-theme --bg #bcd1e3 so window/status-bar area never shows white
        UIWindow.appearance().backgroundColor = UIColor(red: 0xbc/255.0, green: 0xd1/255.0, blue: 0xe3/255.0, alpha: 1)
        #endif
    }
    var body: some Scene {
        WindowGroup {
            ContentView()
                .ignoresSafeArea()
        }
    }
}
