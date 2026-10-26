import SwiftUI

@main
struct StationWeatherApp: App {
    var body: some Scene {
        WindowGroup {
            NavigationStack { ForecastSettingsView() }
        }
    }
}
