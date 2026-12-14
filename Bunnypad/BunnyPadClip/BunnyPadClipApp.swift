//
//  BunnyPadClipApp.swift
//  BunnyPadClip
//
//  Created by Daniel Mcvittie on 17/11/2026.
//

import SwiftUI

@main
struct BunnyPadClipApp: App {
    @StateObject private var noteModel = AppClipNoteModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: noteModel)
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { userActivity in
                    if let incomingURL = userActivity.webpageURL {
                        noteModel.handleIncomingURL(incomingURL)
                    }
                }
                .onOpenURL { url in
                    noteModel.handleIncomingURL(url)
                }
        }
    }
}
