import CharlesProShared
import SwiftUI

@main
struct ChambersMobileBetaApp: App {
    @StateObject private var store = CharlesProMobileStore()

    var body: some Scene {
        WindowGroup {
            CharlesProAppleRootView(store: store)
        }
    }
}
