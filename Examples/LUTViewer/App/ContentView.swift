//
//  ContentView.swift
//  LUTViewer
//
//  The graded picture or video on top, the settings below it.
//

import TrimlyMediaKit
import SwiftUI
import TrimlyLUTKit
import UniformTypeIdentifiers

struct ContentView: View {
    @Bindable var viewer: Viewer
    @State private var isChoosingSource = false
    @State private var isChoosingTable = false

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if viewer.isShowingVideo {
                    PlayerSurface(player: viewer.player)
                } else if let picture = viewer.picture {
                    Image(decorative: picture, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .allowedDynamicRange(.high)
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Form {
                Section {
                    Button("Open Picture or Video…") { isChoosingSource = true }
                        .fileImporter(isPresented: $isChoosingSource, allowedContentTypes: [.image, .movie]) { result in
                            if case let .success(url) = result { viewer.openSource(url) }
                        }
                    Button("Open .cube File…") { isChoosingTable = true }
                        // The system declares no type for `.cube`.
                        .fileImporter(isPresented: $isChoosingTable, allowedContentTypes: [.data]) { result in
                            if case let .success(url) = result { viewer.openTable(url) }
                        }
                    Button("Use Generated Table") { viewer.useGeneratedTable() }
                    LabeledContent("Table", value: viewer.tableName)
                }
                Section {
                    Picker("Table expects", selection: $viewer.input) {
                        Text("Automatic").tag(LUTInput.automatic)
                        Text("Camera log").tag(LUTInput.cameraLog)
                    }
                    Picker("Table writes", selection: $viewer.output) {
                        Text("SDR").tag(MediaDynamicRange.sdr)
                        Text("HLG").tag(MediaDynamicRange.hlg)
                        Text("PQ").tag(MediaDynamicRange.pq)
                    }
                    LabeledContent("Intensity") {
                        Slider(value: $viewer.intensity, in: 0...1)
                    }
                    if let plan = viewer.plan {
                        LabeledContent("Tone-mapped first", value: plan.toneMapToSDR ? "Yes" : "No")
                    }
                    if let failure = viewer.failure {
                        Text(failure).foregroundStyle(.red)
                    }
                }
            }
            .formStyle(.grouped)
            .frame(maxHeight: 400)
        }
    }
}
