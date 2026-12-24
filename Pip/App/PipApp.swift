import SwiftUI

@main
struct PipApp: App {
    private let launch = Result { try AppDependencies.live() }

    var body: some Scene {
        WindowGroup {
            switch launch {
            case .success(let dependencies):
                RootView()
                    .environment(dependencies)
            case .failure:
                LaunchFailedView()
            }
        }
    }
}
