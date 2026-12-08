//
//  MEMOApp.swift
//  MEMO
//
import SwiftUI
import CoreGraphics
#if canImport(UIKit)
import UIKit
#endif

extension Notification.Name {
    static let memoJoinRoom = Notification.Name("MemoJoinRoom")
}

@main
struct MEMOApp: App {
    init() {
        #if canImport(UIKit)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let bgCG = CGColor(colorSpace: space,
                           components: [0x9e/255.0, 0xa7/255.0, 0xb2/255.0, 1.0])!
        UIWindow.appearance().backgroundColor = UIColor(cgColor: bgCG)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .background(Color(.sRGB,
                    red: 0x9e/255.0, green: 0xa7/255.0,
                    blue: 0xb2/255.0, opacity: 1.0))
                .onOpenURL { url in
                    // Handles memo://join/7KQ2
                    guard url.scheme == "memo",
                          url.host == "join",
                          !url.lastPathComponent.isEmpty,
                          url.lastPathComponent != "/"
                    else { return }
                    NotificationCenter.default.post(
                        name: .memoJoinRoom,
                        object: url.lastPathComponent
                    )
                }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    // Handles Universal Link https://memo-d8bbf.web.app/join/7KQ2
                    guard let url = activity.webpageURL,
                          url.host == "memo-d8bbf.web.app",
                          url.pathComponents.count == 3,
                          url.pathComponents[1] == "join"
                    else { return }
                    NotificationCenter.default.post(
                        name: .memoJoinRoom,
                        object: url.pathComponents[2]
                    )
                }
        }
    }
}
