//
//  ContentView.swift
//  MEMO
//
//  Created by Matilda Bjerhem on 2026-12-06.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        WebView()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
    }
}

#Preview {
    ContentView()
}
