# Charles Pro — Multiplatform Apple Package (iPhone, iPad, Mac, Apple Watch)

`CharlesProApple` packages the shared **Modern Scholar + Liquid Glass** design system, `Codable` Deferred Learning models, offline JSON session cache, Tailscale HTTPS client (MacBook Pro `30B-A3B` primary → OMEN `8B` fallback), adaptive **iPhone / iPad** views, and **Apple Watch** Socratic Flashcards + Voice Ask Charles view into one clean Swift Package (`CharlesProShared`).

## 1. Create the Xcode Multiplatform App (iPhone, iPad, Watch)
1. Open **Xcode** → **File → New → Project...** → choose **Multiplatform → App** (name it `CharlesProMobile`, SwiftUI, Swift).
2. Add the **Apple Watch** target: **File → New → Target...** → **watchOS → Watch App for Existing iOS App** (name it `CharlesProWatch`).
3. Add this local package: **File → Add Package Dependencies...** → **Add Local...** → select this `CharlesProApple` folder, and link **`CharlesProShared`** to both your iOS/iPadOS target and your watchOS target.
4. Replace your iOS/iPadOS `ContentView` (or `@main App`) body with:
   ```swift
   import SwiftUI
   import CharlesProShared

   @main
   struct CharlesProMobileApp: App {
       @StateObject private var store = CharlesProMobileStore()
       var body: some Scene {
           WindowGroup {
               CharlesProAppleRootView(store: store)
           }
       }
   }
   ```
5. Replace your watchOS `@main App` body with:
   ```swift
   import SwiftUI
   import CharlesProShared

   @main
   struct CharlesProWatchApp: App {
       @StateObject private var store = CharlesProMobileStore()
       var body: some Scene {
           WindowGroup {
               CharlesProWatchRootView(store: store)
           }
       }
   }
   ```

## 2. Apple Watch Install Checklist (Fix Stalled Watch Installs)
1. **Enable Developer Mode on BOTH devices:**
   - iPhone: **Settings → Privacy & Security → Developer Mode → ON**
   - Apple Watch: **Settings → Privacy & Security → Developer Mode → ON** (Watch will reboot)
2. **Match Bundle ID prefix & Signing Team:**
   - iOS target: `com.<yourname>.CharlesProMobile`
   - Watch target: `com.<yourname>.CharlesProMobile.watchkitapp`
   - Both targets must use the exact same **Team** in **Signing & Capabilities**.
3. **Match watchOS Deployment Target:** Set the Watch target's **Minimum Deployments → watchOS** to be `<=` the watchOS version currently installed on your Watch.
4. **First Install on Wi-Fi + Charger:** Place your unlocked Watch on its charger on the same Wi-Fi network as your Mac, select the **Watch scheme** in Xcode, and press **Run (`⌘R`)**.

## 3. Connect Over Private Tailscale
In **Queue → Tailscale Private Hosts**, enter:
- **Primary URL:** Your MacBook Pro's private Tailscale HTTPS URL (for `30B-A3B Pro` when awake)
- **Fallback URL:** Your OMEN (`BLESSEDBOOK3`) private Tailscale HTTPS URL (for `8B Duo` anytime)
- **Bearer Token:** Your existing Tailscale bearer token
