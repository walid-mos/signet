import SwiftUI

@main
struct SignetApp: App {
    var body: some Scene {
        Window("Signet", id: "signet") {
            WorkspaceView()
                .frame(minWidth: 910, minHeight: 610)
                .font(.custom("PlusJakartaSans-Regular", size: 13))
        }
        .defaultSize(width: 1260, height: 780)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
