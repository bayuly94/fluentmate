import FluentMateCore
import SwiftUI

struct MainView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 210, ideal: 232, max: 280)
        } detail: {
            Group {
                switch appState.selection {
                case .scenario:
                    ChatView()
                case .mistakes:
                    MistakesVocabView(initialTab: .mistakes)
                case .vocabulary:
                    MistakesVocabView(initialTab: .vocabulary)
                }
            }
            .background(Color(nsColor: .textBackgroundColor))
        }
    }
}
