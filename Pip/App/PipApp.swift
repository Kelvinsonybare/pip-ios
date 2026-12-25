import SwiftUI

@main
struct PipApp: App {
    private let launch = Result { try AppDependencies.forLaunch() }

    var body: some Scene {
        WindowGroup {
            switch launch {
            case .success(let dependencies):
                RootView(dependencies: dependencies)
            case .failure:
                LaunchFailedView()
            }
        }
    }
}
