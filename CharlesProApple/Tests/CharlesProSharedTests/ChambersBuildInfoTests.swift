import CharlesProShared
import Foundation
import Testing

@Suite("Visible Chambers version")
struct ChambersBuildInfoTests {
    @Test("Installed bundle metadata takes precedence over source defaults")
    func installedBuild() {
        let build = ChambersBuildInfo(infoDictionary: ["CFBundleShortVersionString": "0.2.0", "CFBundleVersion": "8"])
        #expect(build.displayVersion == "Version 0.2.0 · Build 8")
        #expect(build.releaseName.isEmpty)
        #expect(build.releaseDate.isEmpty)
    }

    @Test("Native package executables use compiled release metadata")
    func packageBuild() {
        let build = ChambersBuildInfo(infoDictionary: [:])
        #expect(build.version.range(of: #"^\d+\.\d+\.\d+$"#, options: .regularExpression) != nil)
        #expect(Int(build.build) != nil)
        #expect(!build.releaseName.isEmpty && !build.releaseDate.isEmpty)
        #expect(build.copyDescription.contains(build.displayVersion))
    }

    @Test("Unexpanded Xcode settings are not displayed as an app version")
    func unexpandedBuildSettings() {
        let build = ChambersBuildInfo(infoDictionary: ["CFBundleShortVersionString": "$(MARKETING_VERSION)", "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)"])
        #expect(build == ChambersBuildInfo(infoDictionary: [:]))
    }

    @Test("Missing installed build metadata is reported honestly")
    func incompleteMetadata() {
        let build = ChambersBuildInfo(infoDictionary: ["CFBundleShortVersionString": "0.2.0"])
        #expect(build.build == "Unknown")
        #expect(build.version == "0.2.0")
        #expect(build.releaseName.isEmpty)
    }

    @Test("Numeric build values remain readable and copyable")
    func numericBuild() {
        let build = ChambersBuildInfo(infoDictionary: ["CFBundleShortVersionString": "1.2.3", "CFBundleVersion": NSNumber(value: 41)])
        #expect(build.compactVersion == "1.2.3 (41)")
        #expect(build.copyDescription == "Chambers\nVersion 1.2.3 · Build 41")
    }
}
