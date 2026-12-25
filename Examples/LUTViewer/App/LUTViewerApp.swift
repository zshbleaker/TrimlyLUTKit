//
//  LUTViewerApp.swift
//  LUTViewer
//
//  An example of TrimlyLUTKit: grade a picture or a video with a `.cube` table.
//

import SwiftUI

@main
struct LUTViewerApp: App {
    @State private var viewer = Viewer()

    var body: some Scene {
        WindowGroup {
            ContentView(viewer: viewer)
        }
        #if os(macOS)
        .defaultSize(width: 720, height: 800)
        #endif
    }
}
