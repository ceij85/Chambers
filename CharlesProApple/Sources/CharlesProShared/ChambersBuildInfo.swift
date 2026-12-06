import Foundation
import SwiftUI

/// Bundle metadata identifies the running installed app. Compiled release values
/// cover the native Swift Package executable, which has no app Info.plist.
public struct ChambersBuildInfo: Equatable, Sendable {
    public let version: String
    public let build: String
    public let releaseName: String
    public let releaseDate: String

    public static let current = ChambersBuildInfo(infoDictionary: Bundle.main.infoDictionary ?? [:])

    public init(infoDictionary: [String: Any]) {
        let bundleVersion = Self.numberString(infoDictionary["CFBundleShortVersionString"])
        let bundleBuild = Self.numberString(infoDictionary["CFBundleVersion"])
        if bundleVersion != nil || bundleBuild != nil {
            // Never label an older installed binary with a newer source version.
            self.version = bundleVersion ?? "Unknown"
            self.build = bundleBuild ?? "Unknown"
        } else {
            self.version = ChambersRelease.version
            self.build = ChambersRelease.build
        }
        let matchesRelease = version == ChambersRelease.version && build == ChambersRelease.build
        self.releaseName = matchesRelease ? ChambersRelease.name : ""
        self.releaseDate = matchesRelease ? ChambersRelease.date : ""
    }

    public var displayVersion: String { "Version \(version) · Build \(build)" }
    public var compactVersion: String { "\(version) (\(build))" }
    public var copyDescription: String {
        ["Chambers", displayVersion, releaseName, releaseDate].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private static func numberString(_ value: Any?) -> String? {
        let text: String?
        if let value = value as? String { text = value }
        else if let value = value as? NSNumber { text = value.stringValue }
        else { text = nil }
        guard let text, text.range(of: #"^\d+(\.\d+){0,2}$"#, options: .regularExpression) != nil else { return nil }
        return text
    }
}

public struct ChambersBuildLabel: View {
    public init() {}
    public var body: some View {
        Text(ChambersBuildInfo.current.displayVersion)
            .font(ScholarType.caption)
            .foregroundStyle(ChambersEditorialTheme.inkTertiary)
            .accessibilityLabel("Chambers, version \(ChambersBuildInfo.current.version), build \(ChambersBuildInfo.current.build)")
    }
}
