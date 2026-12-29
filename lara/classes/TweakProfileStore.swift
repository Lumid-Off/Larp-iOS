//
//  TweakProfileStore.swift
//  lara
//
//  Centralized persistent profile for selected tweaks, enabling one-tap
//  re-apply after reboot/panic/respring and one-tap reset to stock defaults.
//

import Foundation
import Combine
import SwiftUI
import UIKit
import notify

// MARK: - Data Model

struct TweakProfile: Codable, Equatable {
    // SpringBoard / RemoteCall Effects (RemoteView)
    var snowEnabled: Bool = false
    var animeClockEnabled: Bool = false
    var gravityShakeEnabled: Bool = false
    var statusBarColorsEnabled: Bool = false
    var islandGlowEnabled: Bool = false
    var islandGlowColorHex: String = "#AF52DE"
    var statusClockFormatEnabled: Bool = false
    var hideIconLabelsEnabled: Bool = false
    var homeGridEnabled: Bool = false
    var homeGridColumns: Int = 4
    var homeGridRows: Int = 6
    var dockColumnsEnabled: Bool = false
    var dockColumns: Int = 5
    var upsideDownEnabled: Bool = false

    // Standalone SpringBoard Tweaks
    var iconShapesEnabled: Bool = false
    var floatingDockEnabled: Bool = false
    var dragCoefficientEnabled: Bool = false

    // Cyanide Home SpringBoard Patches
    var disableAppLibrary: Bool = false
    var disableIconFlyIn: Bool = false
    var hideNewAppDots: Bool = false
    var zeroWakeAnimation: Bool = false
    var zeroBacklightFade: Bool = false
    var doubleTapToLock: Bool = false
    var appSwitcherGridEnabled: Bool = false
    var homeLayoutExtrasEnabled: Bool = false
    var sbCustomizerExtrasEnabled: Bool = false
    var switcherAutoCloseEnabled: Bool = false

    // Cyanide Status RemoteCall / Daemon
    var dynamicStageEnabled: Bool = false
    var lockedPreviewsEnabled: Bool = false
    var fastLockXAlwaysOn: Bool = false
    var silentAutomationsEnabled: Bool = false

    // VFS / SSV Overwrites (lost on reboot / panic)
    var hideHomeBarEnabled: Bool = false
    var appliedFonts: [String: String] = [:]          // targetPath -> localSourcePath
    var systemColorOverrides: [String: [UInt8]] = [:] // entryName -> [r, g, b, a]

    // Persistent /var System Tweaks (tracked for active count & Reset All)
    var liquidGlassKeys: [String: Bool] = [:]
    var showHiddenIconsEnabled: Bool = false
    var lockScreenDurationEnabled: Bool = false
    var callRecordingSilenced: Bool = false
    var watchPairingOverrideEnabled: Bool = false
}

enum TweakTier: String, CaseIterable, Identifiable {
    case springBoard = "SpringBoard / RemoteCall"
    case vfs = "VFS / System Files"
    case system = "Persistent System"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .springBoard: return "sparkles"
        case .vfs: return "cpu"
        case .system: return "externaldrive.fill"
        }
    }

    var lifetimeHint: String {
        switch self {
        case .springBoard: return "Cleared on respring or reboot. Needs RemoteCall."
        case .vfs: return "Cleared on reboot or panic. Needs VFS."
        case .system: return "Survives reboot. Reverted by Reset All."
        }
    }
}

struct SavedTweakItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let tier: TweakTier
    let forget: () -> Void
}

struct TweakBatchResult: Identifiable {
    enum Status: String {
        case applied
        case restored
        case skipped
        case failed
    }

    let id = UUID()
    let name: String
    let status: Status
    let detail: String
}

struct TweakBatchSummary {
    let appliedCount: Int
    let restoredCount: Int
    let skippedCount: Int
    let failedCount: Int
    let needsRespring: Bool
    let needsReboot: Bool
    let results: [TweakBatchResult]
}

// MARK: - Store & Batch Engine

final class TweakProfileStore: ObservableObject {
    static let shared = TweakProfileStore()

    @Published private(set) var profile: TweakProfile
    @Published var isRunning: Bool = false
    @Published var currentStep: String = ""
    @Published var completedSteps: Int = 0
    @Published var totalSteps: Int = 0
    @Published var lastResults: [TweakBatchResult] = []
    @Published var lastRunWasReset: Bool = false

    private let batchQueue = DispatchQueue(label: "com.lumid.larp.profile.batch", qos: .userInitiated)
    private let fm = FileManager.default
    private let defaults = UserDefaults.standard

    static let systemColorPath = "/System/Library/PrivateFrameworks/CoreUI.framework/DesignLibrary-iOS.bundle/iOSRepositories/DarkStandard.car"
    static let homeBarAssetsPath = "/System/Library/PrivateFrameworks/MaterialKit.framework/Assets.car"
    static let lockDurationPrefsPath = "/var/mobile/Library/Preferences/com.apple.springboard.plist"
    static let nanoRegistryPlistPath = "/var/mobile/Library/Preferences/com.apple.NanoRegistry.plist"
    static let supervisionPlistPath = "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.configurationprofiles/Library/ConfigurationProfiles/CloudConfigurationDetails.plist"
    static let callRecordingTargetDir = "/var/mobile/Library/CallServices/Greetings/default"

    static let allLiquidGlassKeys: [String] = [
        "SolariumForceFallback",
        "com.apple.SwiftUI.DisableSolarium",
        "SBDisableSpecularEverywhereUsingLSSAssertion",
        "SBDisableSpecularEverywhere",
        "SolariumDisableOuterRefraction",
        "SolariumAllowHDR",
        "SBExcludeAllClearGlassShadows",
        "SBExcludeSearchShadow",
        "com.apple.SwiftUI.IgnoreSolariumLinkedOnCheck",
        "com.apple.SwiftUI.IgnoreSolariumOptOut",
        "com.apple.SwiftUI.IgnoreSolariumHardwareCheck",
        "UISolariumForceFallback",
        "SBDisallowGlassTime",
        "SBDisableGlassDock",
        "SBDisallowGlassButtons",
        "SBDisallowGlassLockScreen"
    ]

    private static let nuggetPlistKeys: [(String, String)] = [
        ("SBSuppressDynamicIslandCompletely", fileloc.springboard.rawValue),
        ("SBShowAuthenticationEngineeringUI", fileloc.springboard.rawValue),
        ("UIStatusBarShowBuildVersion", fileloc.globalprefs.rawValue),
        ("NSForceRightToLeftWritingDirection", fileloc.globalprefs.rawValue),
        ("NSForceLeftToRightWritingDirection", fileloc.globalprefs.rawValue),
        ("GesturesEnabled", fileloc.globalprefs.rawValue),
        ("SBDisableClockIconSecondsHand", fileloc.globalprefs.rawValue),
        ("SBHardwareButtonHintDropletsAlwaysVisibleInSnapshots", fileloc.globalprefs.rawValue),
        ("BKHideAppleLogoOnLaunch", fileloc.backboardd.rawValue),
        ("SBNeverBreadcrumb", fileloc.springboard.rawValue),
        ("SBShowSupervisionTextOnLockScreen", fileloc.springboard.rawValue),
        ("OverrideTimeLimitEveryoneMode", fileloc.airdrop.rawValue),
        ("SBDontLockAfterCrash", fileloc.springboard.rawValue),
        ("SBDontDimOrLockOnAC", fileloc.springboard.rawValue),
        ("SBHideLowPowerAlerts", fileloc.springboard.rawValue),
        ("SBHideACPower", fileloc.springboard.rawValue),
        ("SBAlwaysShowSystemApertureInSnapshots", fileloc.springboard.rawValue),
        ("SBExtendedDisplayOverrideSupportForAirPlayAndDontFileRadars", fileloc.springboard.rawValue),
        ("SBIconVisibility", fileloc.globalprefs.rawValue),
        ("SBSearchDisabledDomains", fileloc.globalprefs.rawValue),
        ("EnableWakeGestureHaptic", fileloc.coremotion.rawValue),
        ("PlaySoundOnPaste", fileloc.pasteboard.rawValue),
        ("AnnounceAllPastes", fileloc.pasteboard.rawValue),
        ("MetalForceHudEnabled", fileloc.globalprefs.rawValue),
        ("iMessageDiagnosticsEnabled", fileloc.globalprefs.rawValue),
        ("IDSDiagnosticsEnabled", fileloc.globalprefs.rawValue),
        ("VCDiagnosticsEnabled", fileloc.globalprefs.rawValue),
        ("AccessoryDeveloperEnabled", fileloc.globalprefs.rawValue),
        ("debugGestureEnabled", fileloc.appstore.rawValue),
        ("DebugModeEnabled", fileloc.notes.rawValue),
        ("BKDigitizerVisualizeTouches", fileloc.backboardd.rawValue)
    ]

    private static let knownFontTargets: [String] = [
        laramgr.fontpath,
        laramgr.italicfontpath,
        laramgr.monofontpath,
        "/System/Library/Fonts/Core/ADTNumeric.ttc"
    ]

    private var docsURL: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var profileURL: URL {
        docsURL.appendingPathComponent("LarpTweakProfile.json")
    }

    static var systemColorBackupURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SystemColor", isDirectory: true)
            .appendingPathComponent("DarkStandard.car.orig")
    }

    private var homeBarBackupURL: URL {
        docsURL.appendingPathComponent("CH_MaterialKit_Assets.car.backup")
    }

    private var globalPrefsBackupURL: URL {
        docsURL.appendingPathComponent("SavedGlobalPrefs.plist")
    }

    private var gestaltBackupURL: URL {
        docsURL.appendingPathComponent("SavedGestalt.plist")
    }

    private var mgExtrasOriginalURL: URL {
        docsURL.appendingPathComponent("MobileGestalt", isDirectory: true)
            .appendingPathComponent("Original.plist")
    }

    private var supervisionBackupURL: URL {
        docsURL.appendingPathComponent("SupervisionBackup.plist")
    }

    private var callRecordingBackupDir: URL {
        docsURL.appendingPathComponent("CallRecordingSoundBackups", isDirectory: true)
    }

    private var passcodeBackupDir: URL {
        docsURL.appendingPathComponent("PasscodeBackups", isDirectory: true)
    }

    private init() {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LarpTweakProfile.json")
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(TweakProfile.self, from: data) {
            self.profile = decoded
        } else {
            self.profile = TweakProfile()
        }
    }

    // MARK: - Persistence

    func update(_ mutate: @escaping (inout TweakProfile) -> Void) {
        let apply = {
            var copy = self.profile
            mutate(&copy)
            if copy != self.profile {
                self.profile = copy
                self.saveLocked(copy)
            }
        }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.async(execute: apply)
        }
    }

    func notifyExternalDefaultsChanged() {
        let notify = { self.objectWillChange.send() }
        if Thread.isMainThread {
            notify()
        } else {
            DispatchQueue.main.async(execute: notify)
        }
    }

    private func saveLocked(_ value: TweakProfile) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: profileURL, options: .atomic)
    }

    // MARK: - Derived External States

    private func enabledDirtyZeroTweaks() -> [ZeroTweak] {
        guard let raw = defaults.string(forKey: "tweakArrayV2"),
              let sections = [ZeroSection](rawValue: raw) else {
            return []
        }
        return sections.flatMap { $0.tweaks }.filter { $0.isOn }
    }

    private var snowBoardLiteActive: Bool {
        defaults.bool(forKey: "SnowBoardLiteEnabled") && cy_sbl_has_selected()
    }

    private var liveWPActive: Bool {
        let path = defaults.string(forKey: "LiveWPVideoPath") ?? ""
        return defaults.bool(forKey: "LiveWPEnabled") && !path.isEmpty && fm.fileExists(atPath: path)
    }

    private var powercuffLevel: String {
        let level = defaults.string(forKey: "cy.powercuff.level") ?? "off"
        return level.isEmpty ? "off" : level
    }

    private var hasSystemColorBackup: Bool {
        fm.fileExists(atPath: Self.systemColorBackupURL.path)
    }

    private var hasFontBackups: Bool {
        let dir = docsURL.appendingPathComponent("Fonts/Originals", isDirectory: true)
        let files = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
        return !files.isEmpty
    }

    private var hasPasscodeBackups: Bool {
        let files = (try? fm.contentsOfDirectory(atPath: passcodeBackupDir.path)) ?? []
        return !files.isEmpty
    }

    private var hasCallRecordingBackups: Bool {
        let files = (try? fm.contentsOfDirectory(atPath: callRecordingBackupDir.path)) ?? []
        return files.contains { $0.hasSuffix(".orig") }
    }

    // MARK: - Active Saved Tweaks Listing

    var activeSavedItems: [SavedTweakItem] {
        var items: [SavedTweakItem] = []
        let p = profile

        // Tier: SpringBoard / RemoteCall
        if p.snowEnabled {
            items.append(SavedTweakItem(
                id: "snow", title: "Home Screen Snow",
                subtitle: "Density \(Int(defaultsDouble("homeSnowDensity", fallback: 20))), size \(Int(defaultsDouble("homeSnowSize", fallback: 4))) pt",
                tier: .springBoard
            ) { [weak self] in self?.update { $0.snowEnabled = false } })
        }
        if p.animeClockEnabled {
            items.append(SavedTweakItem(
                id: "animeClock", title: "Anime Clock",
                subtitle: "Scale \(Int((defaultsDouble("animeClockScale", fallback: 1.0) * 100).rounded()))%",
                tier: .springBoard
            ) { [weak self] in self?.update { $0.animeClockEnabled = false } })
        }
        if p.gravityShakeEnabled {
            items.append(SavedTweakItem(
                id: "gravity", title: "Gravity Shake Toggle",
                subtitle: "Shake to drop/restore icons",
                tier: .springBoard
            ) { [weak self] in self?.update { $0.gravityShakeEnabled = false } })
        }
        if p.statusBarColorsEnabled {
            items.append(SavedTweakItem(
                id: "statusBarColors", title: "Status Bar Colors",
                subtitle: "Custom Wi-Fi, signal, network, battery tints",
                tier: .springBoard
            ) { [weak self] in self?.update { $0.statusBarColorsEnabled = false } })
        }
        if p.islandGlowEnabled {
            items.append(SavedTweakItem(
                id: "islandGlow", title: "Dynamic Island Glow",
                subtitle: "\(p.islandGlowColorHex), radius \(Int(defaultsDouble("nativeIslandGlowRadius", fallback: 18))) pt",
                tier: .springBoard
            ) { [weak self] in self?.update { $0.islandGlowEnabled = false } })
        }
        if p.statusClockFormatEnabled {
            let fmt = defaults.string(forKey: "statusBarTimeFormat") ?? "HH:mm"
            items.append(SavedTweakItem(
                id: "statusClockFormat", title: "Status Bar Time Format",
                subtitle: fmt,
                tier: .springBoard
            ) { [weak self] in self?.update { $0.statusClockFormatEnabled = false } })
        }
        if p.hideIconLabelsEnabled {
            items.append(SavedTweakItem(
                id: "hideIconLabels", title: "Hide Icon Labels",
                subtitle: "RemoteCall SpringBoard patch",
                tier: .springBoard
            ) { [weak self] in self?.update { $0.hideIconLabelsEnabled = false } })
        }
        if p.homeGridEnabled {
            items.append(SavedTweakItem(
                id: "homeGrid", title: "Home Screen Grid",
                subtitle: "\(p.homeGridColumns)×\(p.homeGridRows)",
                tier: .springBoard
            ) { [weak self] in self?.update { $0.homeGridEnabled = false } })
        }
        if p.dockColumnsEnabled {
            items.append(SavedTweakItem(
                id: "dockColumns", title: "Dock Columns",
                subtitle: "\(p.dockColumns) icons",
                tier: .springBoard
            ) { [weak self] in self?.update { $0.dockColumnsEnabled = false } })
        }
        if p.upsideDownEnabled {
            items.append(SavedTweakItem(
                id: "upsideDown", title: "Upside Down Rotation",
                subtitle: "SpringBoard orientation patch",
                tier: .springBoard
            ) { [weak self] in self?.update { $0.upsideDownEnabled = false } })
        }
        if p.iconShapesEnabled {
            let names = ["Circle", "Heart", "Triple Drop"]
            let idx = max(0, min(2, defaults.integer(forKey: "iconShapeSelection")))
            items.append(SavedTweakItem(
                id: "iconShapes", title: "Icon Shapes",
                subtitle: names[idx],
                tier: .springBoard
            ) { [weak self] in self?.update { $0.iconShapesEnabled = false } })
        }
        if p.floatingDockEnabled {
            items.append(SavedTweakItem(
                id: "floatingDock", title: "iPad Floating Dock",
                subtitle: "SpringBoard floating dock",
                tier: .springBoard
            ) { [weak self] in self?.update { $0.floatingDockEnabled = false } })
        }
        if p.dragCoefficientEnabled {
            let coeff = defaultsDouble("ch_drag_coefficient", fallback: 1.0)
            items.append(SavedTweakItem(
                id: "dragCoefficient", title: "Drag Coefficient",
                subtitle: "\(Int((coeff * 100).rounded()))%",
                tier: .springBoard
            ) { [weak self] in self?.update { $0.dragCoefficientEnabled = false } })
        }
        if p.disableAppLibrary {
            items.append(SavedTweakItem(id: "disableAppLibrary", title: "Disable App Library", subtitle: "SpringBoard patch", tier: .springBoard) { [weak self] in self?.update { $0.disableAppLibrary = false } })
        }
        if p.disableIconFlyIn {
            items.append(SavedTweakItem(id: "disableIconFlyIn", title: "Disable Icon Fly-In", subtitle: "SpringBoard patch", tier: .springBoard) { [weak self] in self?.update { $0.disableIconFlyIn = false } })
        }
        if p.hideNewAppDots {
            items.append(SavedTweakItem(id: "hideNewAppDots", title: "Hide New App Dots", subtitle: "SpringBoard patch", tier: .springBoard) { [weak self] in self?.update { $0.hideNewAppDots = false } })
        }
        if p.zeroWakeAnimation {
            items.append(SavedTweakItem(id: "zeroWakeAnimation", title: "Zero Wake Animation", subtitle: "SpringBoard patch", tier: .springBoard) { [weak self] in self?.update { $0.zeroWakeAnimation = false } })
        }
        if p.zeroBacklightFade {
            items.append(SavedTweakItem(id: "zeroBacklightFade", title: "Zero Backlight Fade", subtitle: "SpringBoard patch", tier: .springBoard) { [weak self] in self?.update { $0.zeroBacklightFade = false } })
        }
        if p.doubleTapToLock {
            items.append(SavedTweakItem(id: "doubleTapToLock", title: "Double-Tap to Lock", subtitle: "SpringBoard gesture recognizers", tier: .springBoard) { [weak self] in self?.update { $0.doubleTapToLock = false } })
        }
        if p.appSwitcherGridEnabled {
            items.append(SavedTweakItem(id: "appSwitcherGrid", title: "App Switcher Grid", subtitle: "Grid switcher style", tier: .springBoard) { [weak self] in self?.update { $0.appSwitcherGridEnabled = false } })
        }
        if p.homeLayoutExtrasEnabled {
            items.append(SavedTweakItem(id: "homeLayoutExtras", title: "Home Layout Extras", subtitle: "Custom padding & icon scaling", tier: .springBoard) { [weak self] in self?.update { $0.homeLayoutExtrasEnabled = false } })
        }
        if p.sbCustomizerExtrasEnabled {
            items.append(SavedTweakItem(id: "sbCustomizerExtras", title: "SBCustomizer Extras", subtitle: "Page capacities & dock/label tweaks", tier: .springBoard) { [weak self] in self?.update { $0.sbCustomizerExtrasEnabled = false } })
        }
        if p.switcherAutoCloseEnabled {
            items.append(SavedTweakItem(id: "switcherAutoClose", title: "Switcher Auto-Close", subtitle: "Auto-remove quit app cards", tier: .springBoard) { [weak self] in self?.update { $0.switcherAutoCloseEnabled = false } })
        }
        if snowBoardLiteActive {
            items.append(SavedTweakItem(id: "snowBoardLite", title: "SnowBoard Lite Theme", subtitle: selectedSnowBoardThemeName(), tier: .springBoard) { [weak self] in
                self?.defaults.set(false, forKey: "SnowBoardLiteEnabled")
                self?.notifyExternalDefaultsChanged()
            })
        }
        if liveWPActive {
            let path = defaults.string(forKey: "LiveWPVideoPath") ?? ""
            items.append(SavedTweakItem(id: "liveWP", title: "LiveWP Wallpaper", subtitle: URL(fileURLWithPath: path).lastPathComponent, tier: .springBoard) { [weak self] in
                self?.defaults.set(false, forKey: "LiveWPEnabled")
                self?.notifyExternalDefaultsChanged()
            })
        }
        if p.dynamicStageEnabled {
            let slots = max(1, min(4, defaults.integer(forKey: "cy.stage.slots") == 0 ? 4 : defaults.integer(forKey: "cy.stage.slots")))
            items.append(SavedTweakItem(id: "dynamicStage", title: "Dynamic Stage Lite", subtitle: "\(slots) slot(s)", tier: .springBoard) { [weak self] in self?.update { $0.dynamicStageEnabled = false } })
        }
        if p.lockedPreviewsEnabled {
            items.append(SavedTweakItem(id: "lockedPreviews", title: "Locked App Previews", subtitle: "BulletinBoard override", tier: .springBoard) { [weak self] in self?.update { $0.lockedPreviewsEnabled = false } })
        }
        if p.fastLockXAlwaysOn {
            items.append(SavedTweakItem(id: "fastLockX", title: "FastLockX Always-On", subtitle: "Face ID retry timer", tier: .springBoard) { [weak self] in self?.update { $0.fastLockXAlwaysOn = false } })
        }
        if p.silentAutomationsEnabled {
            items.append(SavedTweakItem(id: "silentAutomations", title: "Silent Automations", subtitle: "Hide Shortcuts banners", tier: .springBoard) { [weak self] in self?.update { $0.silentAutomationsEnabled = false } })
        }
        if powercuffLevel != "off" {
            items.append(SavedTweakItem(id: "powercuff", title: "Powercuff", subtitle: "Level: \(powercuffLevel)", tier: .springBoard) { [weak self] in
                self?.defaults.set("off", forKey: "cy.powercuff.level")
                self?.notifyExternalDefaultsChanged()
            })
        }

        // Tier: VFS / System Files
        let dz = enabledDirtyZeroTweaks()
        if !dz.isEmpty {
            items.append(SavedTweakItem(id: "dirtyZero", title: "dirtyZero Tweaks", subtitle: "\(dz.count) enabled", tier: .vfs) { [weak self] in
                self?.resetDirtyZeroSelection()
                self?.notifyExternalDefaultsChanged()
            })
        }
        if p.hideHomeBarEnabled {
            items.append(SavedTweakItem(id: "hideHomeBar", title: "Hide Home Bar", subtitle: "MaterialKit Assets.car", tier: .vfs) { [weak self] in self?.update { $0.hideHomeBarEnabled = false } })
        }
        if !p.appliedFonts.isEmpty {
            items.append(SavedTweakItem(id: "fonts", title: "Custom Fonts", subtitle: "\(p.appliedFonts.count) target(s)", tier: .vfs) { [weak self] in self?.update { $0.appliedFonts = [:] } })
        }
        if !p.systemColorOverrides.isEmpty {
            items.append(SavedTweakItem(id: "systemColors", title: "SystemColor Overrides", subtitle: "\(p.systemColorOverrides.count) color(s)", tier: .vfs) { [weak self] in self?.update { $0.systemColorOverrides = [:] } })
        }

        // Tier: Persistent System
        if !p.liquidGlassKeys.isEmpty {
            items.append(SavedTweakItem(id: "liquidGlass", title: "Liquid Glass", subtitle: "\(p.liquidGlassKeys.count) key(s)", tier: .system) { [weak self] in self?.update { $0.liquidGlassKeys = [:] } })
        }
        if p.showHiddenIconsEnabled {
            items.append(SavedTweakItem(id: "showHiddenIcons", title: "Show Hidden Icons", subtitle: "SBIconVisibility", tier: .system) { [weak self] in self?.update { $0.showHiddenIconsEnabled = false } })
        }
        if p.lockScreenDurationEnabled {
            let secs = defaults.string(forKey: "ch_lock_duration_seconds") ?? "30"
            items.append(SavedTweakItem(id: "lockScreenDuration", title: "Lock Screen Duration", subtitle: "\(secs)s", tier: .system) { [weak self] in self?.update { $0.lockScreenDurationEnabled = false } })
        }
        if defaults.bool(forKey: "lara.ota.disabled") {
            items.append(SavedTweakItem(id: "otaDisabled", title: "OTA Updates Blocked", subtitle: "launchd disabled.plist", tier: .system) { [weak self] in
                self?.defaults.set(false, forKey: "lara.ota.disabled")
                self?.notifyExternalDefaultsChanged()
            })
        }
        if defaults.bool(forKey: "lara.screentime.disabled") {
            items.append(SavedTweakItem(id: "screenTimeDisabled", title: "Screen Time Disabled", subtitle: "launchd disabled.plist", tier: .system) { [weak self] in
                self?.defaults.set(false, forKey: "lara.screentime.disabled")
                self?.notifyExternalDefaultsChanged()
            })
        }
        if p.callRecordingSilenced {
            items.append(SavedTweakItem(id: "callRecording", title: "Call Recording Sound", subtitle: "Disclosure sounds silenced", tier: .system) { [weak self] in self?.update { $0.callRecordingSilenced = false } })
        }
        if p.watchPairingOverrideEnabled {
            items.append(SavedTweakItem(id: "watchPairing", title: "Watch Pairing Override", subtitle: "NanoRegistry range", tier: .system) { [weak self] in self?.update { $0.watchPairingOverrideEnabled = false } })
        }

        return items
    }

    var activeCount: Int {
        activeSavedItems.count
    }

    var hasAnyBackupOrTrackedChange: Bool {
        if activeCount > 0 { return true }
        if fm.fileExists(atPath: homeBarBackupURL.path) { return true }
        if fm.fileExists(atPath: globalPrefsBackupURL.path) { return true }
        if fm.fileExists(atPath: gestaltBackupURL.path) { return true }
        if fm.fileExists(atPath: mgExtrasOriginalURL.path) { return true }
        if fm.fileExists(atPath: supervisionBackupURL.path) { return true }
        if hasSystemColorBackup || hasFontBackups || hasPasscodeBackups || hasCallRecordingBackups { return true }
        if PreferenceStore.shared.hasBackup(domains: Set(PrefDomain.allCases)) { return true }
        if PreferenceStore.shared.hasAnyFeatureFlagBackup { return true }
        return false
    }

    // MARK: - Re-apply All Saved Tweaks

    func reapplyAll(mgr: laramgr, completion: @escaping (TweakBatchSummary) -> Void) {
        guard !isRunning else { return }
        let snapshot = profile
        let dzTweaks = enabledDirtyZeroTweaks()
        let otaDisabled = defaults.bool(forKey: "lara.ota.disabled")
        let sblActive = snowBoardLiteActive
        let liveWP = liveWPActive
        let pcLevel = powercuffLevel
        let generation = mgr.lifecycleGeneration
        let canUseRC = mgr.rcready && !mgr.appInBackground && !mgr.lifecycleTeardownInFlight
            && !mgr.backgroundSuspendInFlight && mgr.sbProc != nil && !(mgr.sbProc?.isBroken ?? true)

        CyanideHomeRuntime.bootstrap()
        cySyncVarRW(mgr)

        var stepCount = 0
        if !dzTweaks.isEmpty { stepCount += 1 }
        if snapshot.hideHomeBarEnabled { stepCount += 1 }
        stepCount += snapshot.appliedFonts.count
        if !snapshot.systemColorOverrides.isEmpty { stepCount += 1 }
        if !snapshot.liquidGlassKeys.isEmpty { stepCount += 1 }
        if snapshot.showHiddenIconsEnabled { stepCount += 1 }
        if snapshot.lockScreenDurationEnabled { stepCount += 1 }
        if otaDisabled { stepCount += 1 }
        if snapshot.callRecordingSilenced { stepCount += 1 }
        if snapshot.watchPairingOverrideEnabled { stepCount += 1 }

        let rcFlags: [Bool] = [
            snapshot.snowEnabled, snapshot.animeClockEnabled, snapshot.gravityShakeEnabled,
            snapshot.statusBarColorsEnabled, snapshot.islandGlowEnabled, snapshot.statusClockFormatEnabled,
            snapshot.hideIconLabelsEnabled, snapshot.homeGridEnabled, snapshot.dockColumnsEnabled,
            snapshot.upsideDownEnabled, snapshot.iconShapesEnabled, snapshot.floatingDockEnabled,
            snapshot.dragCoefficientEnabled, snapshot.disableAppLibrary, snapshot.disableIconFlyIn,
            snapshot.hideNewAppDots, snapshot.zeroWakeAnimation, snapshot.zeroBacklightFade,
            snapshot.doubleTapToLock, snapshot.appSwitcherGridEnabled, snapshot.homeLayoutExtrasEnabled,
            snapshot.sbCustomizerExtrasEnabled, snapshot.switcherAutoCloseEnabled,
            sblActive, liveWP, snapshot.dynamicStageEnabled, snapshot.lockedPreviewsEnabled,
            snapshot.fastLockXAlwaysOn, snapshot.silentAutomationsEnabled
        ]
        stepCount += rcFlags.filter { $0 }.count
        if pcLevel != "off" { stepCount += 1 }

        isRunning = true
        lastRunWasReset = false
        completedSteps = 0
        totalSteps = max(stepCount, 1)
        currentStep = L("Preparing…")
        lastResults = []

        batchQueue.async { [weak self] in
            guard let self else { return }
            var results: [TweakBatchResult] = []
            var needsRespring = false
            var needsReboot = false
            var done = 0

            func report(_ name: String, _ status: TweakBatchResult.Status, _ detail: String) {
                done += 1
                results.append(TweakBatchResult(name: name, status: status, detail: detail))
                DispatchQueue.main.async {
                    self.currentStep = name
                    self.completedSteps = done
                }
            }

            // ---- Tier A: VFS / SSV Overwrites ----
            if !dzTweaks.isEmpty {
                if mgr.vfsready {
                    var pathsZeroed = 0
                    for tweak in dzTweaks {
                        for path in tweak.paths {
                            if mgr.vfszeropage(at: path, dumb: true) { pathsZeroed += 1 }
                        }
                    }
                    needsRespring = true
                    report("dirtyZero", pathsZeroed > 0 ? .applied : .failed, "\(pathsZeroed) file(s) zeroed")
                } else {
                    report("dirtyZero", .skipped, "VFS not ready")
                }
            }

            if snapshot.hideHomeBarEnabled {
                if mgr.vfsready {
                    if !self.fm.fileExists(atPath: self.homeBarBackupURL.path),
                       let data = mgr.vfsread(path: Self.homeBarAssetsPath, maxSize: 32 * 1024 * 1024),
                       !data.isEmpty {
                        try? data.write(to: self.homeBarBackupURL, options: .atomic)
                    }
                    let ok = mgr.vfszeropage(at: Self.homeBarAssetsPath, dumb: true)
                    if ok { needsRespring = true }
                    report("Hide Home Bar", ok ? .applied : .failed, ok ? "Assets.car zeroed" : "VFS zero failed")
                } else {
                    report("Hide Home Bar", .skipped, "VFS not ready")
                }
            }

            if !snapshot.appliedFonts.isEmpty {
                var anyApplied = false
                for (target, sourcePath) in snapshot.appliedFonts.sorted(by: { $0.key < $1.key }) {
                    let targetName = (target as NSString).lastPathComponent
                    guard mgr.vfsready || mgr.sbxready else {
                        report("Font: \(targetName)", .skipped, "VFS/SBX not ready")
                        continue
                    }
                    guard self.fm.fileExists(atPath: sourcePath) else {
                        report("Font: \(targetName)", .failed, "Saved source font missing")
                        continue
                    }
                    let res = FontOverwriteSafety.backupAndOverwrite(
                        mgr: mgr, target: target, sourceURL: URL(fileURLWithPath: sourcePath)
                    )
                    if res.ok { anyApplied = true }
                    report("Font: \(targetName)", res.ok ? .applied : .failed, res.message)
                }
                if anyApplied {
                    lara_flush_font_caches()
                    needsRespring = true
                }
            }

            if !snapshot.systemColorOverrides.isEmpty {
                if mgr.vfsready || mgr.sbxready {
                    let res = self.reapplySystemColors(mgr: mgr, overrides: snapshot.systemColorOverrides)
                    if res.ok { needsRespring = true }
                    report("SystemColors", res.ok ? .applied : .failed, res.message)
                } else {
                    report("SystemColors", .skipped, "VFS/SBX not ready")
                }
            }

            // ---- Tier B: Persistent /var Tweaks ----
            if !snapshot.liquidGlassKeys.isEmpty {
                if mgr.sbxready || mgr.vfsready {
                    let res = self.reapplyLiquidGlass(mgr: mgr, keys: snapshot.liquidGlassKeys)
                    if res.ok { needsRespring = true }
                    report("Liquid Glass", res.ok ? .applied : .failed, res.message)
                } else {
                    report("Liquid Glass", .skipped, "VFS/SBX not ready")
                }
            }

            if snapshot.showHiddenIconsEnabled {
                if mgr.sbxready || mgr.vfsready {
                    let res = mgr.setplistvalue(path: fileloc.globalprefs.rawValue, key: ("SBIconVisibility", true), force: true)
                    report("Show Hidden Icons", res.ok ? .applied : .failed, res.message)
                } else {
                    report("Show Hidden Icons", .skipped, "VFS/SBX not ready")
                }
            }

            if snapshot.lockScreenDurationEnabled {
                if mgr.sbxready || mgr.vfsready {
                    let raw = self.defaults.string(forKey: "ch_lock_duration_seconds") ?? "30"
                    let secs = max(1, Int64(raw.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 30)
                    let res = mgr.setplistvalue(path: Self.lockDurationPrefsPath, key: ("SBMinimumLockscreenIdleTime", NSNumber(value: secs)), force: true)
                    if res.ok {
                        lara_flush_cfprefsd()
                        needsRespring = true
                    }
                    report("Lock Screen Duration", res.ok ? .applied : .failed, res.ok ? "\(secs)s" : res.message)
                } else {
                    report("Lock Screen Duration", .skipped, "VFS/SBX not ready")
                }
            }

            if otaDisabled {
                if mgr.vfsready {
                    let ok = ota_set_disabled(true)
                    if ok { needsReboot = true }
                    report("OTA Updates Blocked", ok ? .applied : .failed, ok ? "Reboot required" : "ota_set_disabled failed")
                } else {
                    report("OTA Updates Blocked", .skipped, "VFS not ready")
                }
            }

            if snapshot.callRecordingSilenced {
                if mgr.sbxready {
                    let ok = self.applyCallRecordingSilence(mgr: mgr)
                    report("Call Recording Sound", ok ? .applied : .failed, ok ? "Silenced" : "Failed to silence")
                } else {
                    report("Call Recording Sound", .skipped, "SBX not ready")
                }
            }

            if snapshot.watchPairingOverrideEnabled {
                if mgr.sbxready {
                    let ok = self.applyWatchPairingOverride(mgr: mgr)
                    report("Watch Pairing Override", ok ? .applied : .failed, ok ? "Written" : "Failed to write")
                } else {
                    report("Watch Pairing Override", .skipped, "SBX not ready")
                }
            }

            // ---- Tier C: SpringBoard / RemoteCall Tweaks ----
            if rcFlags.contains(true) {
                if canUseRC, let proc = mgr.sbProc, mgr.lifecycleGeneration == generation, ch_remote_begin_operation() {
                    defer { ch_remote_end_operation() }
                    ch_remote_set_session(proc)
                    let cyProc = Unmanaged.passUnretained(proc).toOpaque()

                    if snapshot.snowEnabled {
                        let d = self.defaultsDouble("homeSnowDensity", fallback: 20)
                        let s = self.defaultsDouble("homeSnowSize", fallback: 4)
                        let sp = self.defaultsDouble("homeSnowSpeed", fallback: 55)
                        let fill = self.defaults.object(forKey: "homeSnowFillScreen") as? Bool ?? true
                        let msg = lara_home_snow(proc, true, d, s, sp, fill) ?? "No result"
                        let ok = !self.isRemoteCallFailure(msg)
                        report("Home Screen Snow", ok ? .applied : .failed, msg)
                    }
                    if snapshot.animeClockEnabled {
                        let anim = self.defaults.object(forKey: "animeClockAnimated") as? Bool ?? true
                        let secs = self.defaults.bool(forKey: "animeClockSeconds")
                        let scale = self.defaultsDouble("animeClockScale", fallback: 1.0)
                        let tintOn = self.defaults.bool(forKey: "animeClockTintEnabled")
                        let tintHex = tintOn ? (self.defaults.string(forKey: "animeClockTintHex") ?? "#FF9500") : nil
                        let offset = self.defaultsDouble("animeClockOffset", fallback: 0.0)
                        let msg = lara_flexclock(proc, true, anim, 92.0 * scale, offset, tintHex, secs) ?? "No result"
                        let ok = !self.isRemoteCallFailure(msg)
                        report("Anime Clock", ok ? .applied : .failed, msg)
                    }
                    if snapshot.gravityShakeEnabled {
                        let msg = lara_gravity_toggle(proc) ?? "No result"
                        let ok = !self.isRemoteCallFailure(msg)
                        report("Gravity Shake Toggle", ok ? .applied : .failed, msg)
                    }
                    if snapshot.statusBarColorsEnabled {
                        let palette: [String: String] = [
                            "wifi": self.defaults.string(forKey: "statusTintWiFi") ?? "#39D5FF",
                            "cellular": self.defaults.string(forKey: "statusTintCellular") ?? "#A783FF",
                            "network": self.defaults.string(forKey: "statusTintNetwork") ?? "#FFB755",
                            "battery": self.defaults.string(forKey: "statusTintBattery") ?? "#4BDF88"
                        ]
                        let json = (try? JSONSerialization.data(withJSONObject: palette)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
                        let msg = status_bar_apply_colors(proc, true, json) ?? "No result"
                        let ok = !self.isRemoteCallFailure(msg)
                        report("Status Bar Colors", ok ? .applied : .failed, msg)
                    }
                    if snapshot.islandGlowEnabled {
                        let (r, g, b) = Self.hexToRGB(snapshot.islandGlowColorHex)
                        let radius = self.defaultsDouble("nativeIslandGlowRadius", fallback: 18.0)
                        let opacity = self.defaultsDouble("nativeIslandGlowOpacity", fallback: 0.8)
                        let keep = self.defaults.object(forKey: "nativeIslandGlowKeepVisible") as? Bool ?? true
                        let msg = dynamic_island_apply_native(proc, true, r, g, b, radius, opacity, keep) ?? "No result"
                        let ok = !self.isRemoteCallFailure(msg)
                        report("Dynamic Island Glow", ok ? .applied : .failed, msg)
                    }
                    if snapshot.statusClockFormatEnabled {
                        let fmt = self.defaults.string(forKey: "statusBarTimeFormat") ?? "HH:mm"
                        let msg = lara_status_clock(proc, true, fmt) ?? "No result"
                        let ok = !self.isRemoteCallFailure(msg)
                        report("Status Bar Time Format", ok ? .applied : .failed, msg)
                    }
                    if snapshot.hideIconLabelsEnabled {
                        let hidden = hide_icon_labels(proc)
                        report("Hide Icon Labels", .applied, "hide_icon_labels -> \(hidden)")
                    }
                    if snapshot.homeGridEnabled {
                        let ok = patch_homescreen_grid(proc, Int32(snapshot.homeGridColumns), Int32(snapshot.homeGridRows))
                        report("Home Screen Grid", ok ? .applied : .failed, "\(snapshot.homeGridColumns)×\(snapshot.homeGridRows)")
                    }
                    if snapshot.dockColumnsEnabled {
                        let rc = set_dock_icon_count(proc, Int32(snapshot.dockColumns))
                        report("Dock Columns", rc == 0 ? .applied : .failed, "columns=\(snapshot.dockColumns) rc=\(rc)")
                    }
                    if snapshot.upsideDownEnabled {
                        let rc = enable_upside_down(proc)
                        report("Upside Down Rotation", rc == 0 ? .applied : .failed, "rc=\(rc)")
                    }
                    if snapshot.iconShapesEnabled {
                        let shape = Int32(max(0, min(2, self.defaults.integer(forKey: "iconShapeSelection"))))
                        let msg = lara_icon_shapes(proc, true, shape) ?? "No result"
                        let ok = msg.contains("mask applied")
                        report("Icon Shapes", ok ? .applied : .failed, msg)
                    }
                    if snapshot.floatingDockEnabled {
                        let ok = ch_floatingdock_apply()
                        if ok {
                            let recent = self.defaults.object(forKey: "larpFloatingDockRecent") as? Bool ?? true
                            let lib = self.defaults.object(forKey: "larpFloatingDockLibrary") as? Bool ?? true
                            _ = ch_floatingdock_set_options(recent, lib)
                        }
                        report("iPad Floating Dock", ok ? .applied : .failed, ok ? "Enabled" : "Failed")
                    }
                    if snapshot.dragCoefficientEnabled {
                        let raw = self.defaultsDouble("ch_drag_coefficient", fallback: 1.0)
                        let clamped = raw.isFinite ? min(2.0, max(0.01, raw)) : 1.0
                        let ok = ch_drag_coefficient_apply(clamped)
                        report("Drag Coefficient", ok ? .applied : .failed, String(format: "%.2f", clamped))
                    }
                    if snapshot.disableAppLibrary {
                        let ok = ch_disable_app_library()
                        report("Disable App Library", ok ? .applied : .failed, ok ? "Applied" : "Failed")
                    }
                    if snapshot.disableIconFlyIn {
                        let ok = ch_disable_icon_fly_in()
                        report("Disable Icon Fly-In", ok ? .applied : .failed, ok ? "Applied" : "Failed")
                    }
                    if snapshot.hideNewAppDots {
                        let ok = ch_hide_new_app_dots()
                        report("Hide New App Dots", ok ? .applied : .failed, ok ? "Applied" : "Failed")
                    }
                    if snapshot.zeroWakeAnimation {
                        let ok = ch_zero_wake_animation()
                        report("Zero Wake Animation", ok ? .applied : .failed, ok ? "Applied" : "Failed")
                    }
                    if snapshot.zeroBacklightFade {
                        let ok = ch_zero_backlight_fade()
                        report("Zero Backlight Fade", ok ? .applied : .failed, ok ? "Applied" : "Failed")
                    }
                    if snapshot.doubleTapToLock {
                        let ok = ch_double_tap_to_lock()
                        report("Double-Tap to Lock", ok ? .applied : .failed, ok ? "Applied" : "Failed")
                    }
                    if snapshot.appSwitcherGridEnabled {
                        let ok = ch_appswitchergrid_apply()
                        report("App Switcher Grid", ok ? .applied : .failed, ok ? "Applied" : "Failed")
                    }
                    if snapshot.homeLayoutExtrasEnabled {
                        ch_layout_prepare_device_info()
                        let l = self.defaultsDouble("ch_layout_left", fallback: 0)
                        let r = self.defaultsDouble("ch_layout_right", fallback: 0)
                        let t = self.defaultsDouble("ch_layout_top", fallback: 0)
                        let b = self.defaultsDouble("ch_layout_bottom", fallback: 0)
                        let dl = self.defaultsDouble("ch_layout_dock_left", fallback: 0)
                        let dr = self.defaultsDouble("ch_layout_dock_right", fallback: 0)
                        let hs = self.defaultsDouble("ch_layout_home_scale", fallback: 100) / 100.0
                        let ds = self.defaultsDouble("ch_layout_dock_scale", fallback: 100) / 100.0
                        let ok = ch_layout_apply_in_session(l, r, t, b, dl, dr, hs, ds)
                        report("Home Layout Extras", ok ? .applied : .failed, ok ? "Applied" : "Failed")
                    }
                    if snapshot.sbCustomizerExtrasEnabled {
                        let dock = Int32(self.defaultsInt("ch_sbc_dock", fallback: 4))
                        let cols = Int32(self.defaultsInt("ch_sbc_cols", fallback: 4))
                        let rows = Int32(self.defaultsInt("ch_sbc_rows", fallback: 6))
                        let hide = self.defaults.bool(forKey: "ch_sbc_hide_labels")
                        let arrange = self.defaults.bool(forKey: "ch_sbc_arrange")
                        let firstPage = Int32(self.defaultsInt("ch_sbc_first_page", fallback: 24))
                        let otherPage = Int32(self.defaultsInt("ch_sbc_other_page", fallback: 24))
                        let autoDock = self.defaults.bool(forKey: "ch_sbc_auto_dock")
                        let bundle = (self.defaults.string(forKey: "ch_sbc_dock_bundle") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        let ok = ch_sbcustomizer_apply(dock, cols, rows, hide, arrange, firstPage, otherPage, autoDock, bundle.isEmpty ? nil : (bundle as NSString).utf8String)
                        if hide {
                            _ = ch_sbcustomizer_swizzle_home_labels_hidden()
                            _ = ch_sbcustomizer_hide_home_labels()
                        }
                        if ok { needsRespring = true }
                        report("SBCustomizer Extras", ok ? .applied : .failed, ok ? "Applied" : "Failed")
                    }
                    if snapshot.switcherAutoCloseEnabled {
                        let list = self.defaults.string(forKey: "ch_autoclose_bundles") ?? ""
                        if list.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            report("Switcher Auto-Close", .skipped, "No bundle IDs configured")
                        } else {
                            let ok = ch_autoclose_apply(list)
                            report("Switcher Auto-Close", ok ? .applied : .failed, ok ? "Observers installed" : "Failed")
                        }
                    }
                    if sblActive {
                        let ok = cy_sbl_apply(cyProc)
                        report("SnowBoard Lite Theme", ok ? .applied : .failed, ok ? "Applied" : "Failed")
                    }
                    if liveWP {
                        let ok = cy_livewp_apply(cyProc)
                        report("LiveWP Wallpaper", ok ? .applied : .failed, ok ? "Applied" : "Failed")
                    }
                    if snapshot.dynamicStageEnabled {
                        let slots = Int32(max(1, min(4, self.defaultsInt("cy.stage.slots", fallback: 4))))
                        let ok = cy_stagestrip_apply(cyProc, slots)
                        if ok { cy_stagestrip_start_loop() }
                        report("Dynamic Stage Lite", ok ? .applied : .failed, ok ? "Installed" : "Failed")
                    }
                    if snapshot.lockedPreviewsEnabled {
                        let ok = cy_lockedpreviews_apply(cyProc)
                        report("Locked App Previews", ok ? .applied : .failed, ok ? "Applied" : "Failed")
                    }
                    if snapshot.fastLockXAlwaysOn {
                        let pulse = self.defaults.object(forKey: "cy.flx.pulse") as? Bool ?? true
                        let unlock = self.defaults.bool(forKey: "cy.flx.unlock")
                        let blockMusic = self.defaults.object(forKey: "cy.flx.blockMusic") as? Bool ?? true
                        let blockFlash = self.defaults.object(forKey: "cy.flx.blockFlash") as? Bool ?? true
                        let blockLPM = self.defaults.bool(forKey: "cy.flx.blockLPM")
                        let diag = self.defaults.bool(forKey: "cy.flx.diag")
                        let interval = self.defaultsDouble("cy.flx.interval", fallback: 1.0)
                        let ok = cy_fastlockx_always_on(cyProc, true, pulse, unlock, blockMusic, blockFlash, blockLPM, diag, interval)
                        report("FastLockX Always-On", ok ? .applied : .failed, ok ? "Enabled" : "Failed")
                    }
                    if snapshot.silentAutomationsEnabled {
                        let rc = cy_silentautomations_set(cyProc, true)
                        report("Silent Automations", rc >= 0 ? .applied : .failed, "result=\(rc)")
                    }
                } else {
                    let rcNames: [(Bool, String)] = [
                        (snapshot.snowEnabled, "Home Screen Snow"),
                        (snapshot.animeClockEnabled, "Anime Clock"),
                        (snapshot.gravityShakeEnabled, "Gravity Shake Toggle"),
                        (snapshot.statusBarColorsEnabled, "Status Bar Colors"),
                        (snapshot.islandGlowEnabled, "Dynamic Island Glow"),
                        (snapshot.statusClockFormatEnabled, "Status Bar Time Format"),
                        (snapshot.hideIconLabelsEnabled, "Hide Icon Labels"),
                        (snapshot.homeGridEnabled, "Home Screen Grid"),
                        (snapshot.dockColumnsEnabled, "Dock Columns"),
                        (snapshot.upsideDownEnabled, "Upside Down Rotation"),
                        (snapshot.iconShapesEnabled, "Icon Shapes"),
                        (snapshot.floatingDockEnabled, "iPad Floating Dock"),
                        (snapshot.dragCoefficientEnabled, "Drag Coefficient"),
                        (snapshot.disableAppLibrary, "Disable App Library"),
                        (snapshot.disableIconFlyIn, "Disable Icon Fly-In"),
                        (snapshot.hideNewAppDots, "Hide New App Dots"),
                        (snapshot.zeroWakeAnimation, "Zero Wake Animation"),
                        (snapshot.zeroBacklightFade, "Zero Backlight Fade"),
                        (snapshot.doubleTapToLock, "Double-Tap to Lock"),
                        (snapshot.appSwitcherGridEnabled, "App Switcher Grid"),
                        (snapshot.homeLayoutExtrasEnabled, "Home Layout Extras"),
                        (snapshot.sbCustomizerExtrasEnabled, "SBCustomizer Extras"),
                        (snapshot.switcherAutoCloseEnabled, "Switcher Auto-Close"),
                        (sblActive, "SnowBoard Lite Theme"),
                        (liveWP, "LiveWP Wallpaper"),
                        (snapshot.dynamicStageEnabled, "Dynamic Stage Lite"),
                        (snapshot.lockedPreviewsEnabled, "Locked App Previews"),
                        (snapshot.fastLockXAlwaysOn, "FastLockX Always-On"),
                        (snapshot.silentAutomationsEnabled, "Silent Automations")
                    ]
                    for (enabled, name) in rcNames where enabled {
                        report(name, .skipped, "Initialize RemoteCall first")
                    }
                }
            }

            if pcLevel != "off" {
                if mgr.dsready {
                    let ok = pcLevel.withCString { cy_powercuff_apply($0) }
                    report("Powercuff", ok ? .applied : .failed, "level=\(pcLevel)")
                } else {
                    report("Powercuff", .skipped, "Kernel access not ready")
                }
            }

            let summary = TweakBatchSummary(
                appliedCount: results.filter { $0.status == .applied }.count,
                restoredCount: 0,
                skippedCount: results.filter { $0.status == .skipped }.count,
                failedCount: results.filter { $0.status == .failed }.count,
                needsRespring: needsRespring,
                needsReboot: needsReboot,
                results: results
            )
            DispatchQueue.main.async {
                self.lastResults = results
                self.isRunning = false
                self.currentStep = ""
                mgr.logmsg("[Profile] re-apply done: applied=\(summary.appliedCount) skipped=\(summary.skippedCount) failed=\(summary.failedCount)")
                completion(summary)
            }
        }
    }

    // MARK: - Reset All to Default

    func resetAllToDefault(mgr: laramgr, completion: @escaping (TweakBatchSummary) -> Void) {
        guard !isRunning else { return }
        let snapshot = profile
        let dzHadActive = !enabledDirtyZeroTweaks().isEmpty
        let otaWasDisabled = defaults.bool(forKey: "lara.ota.disabled")
        let stWasDisabled = defaults.bool(forKey: "lara.screentime.disabled")
        let sblWasActive = defaults.bool(forKey: "SnowBoardLiteEnabled")
        let liveWPWasActive = defaults.bool(forKey: "LiveWPEnabled")
        let pcWasActive = powercuffLevel != "off"
        let generation = mgr.lifecycleGeneration
        let canUseRC = mgr.rcready && !mgr.appInBackground && !mgr.lifecycleTeardownInFlight
            && !mgr.backgroundSuspendInFlight && mgr.sbProc != nil && !(mgr.sbProc?.isBroken ?? true)

        CyanideHomeRuntime.bootstrap()
        cySyncVarRW(mgr)

        isRunning = true
        lastRunWasReset = true
        completedSteps = 0
        totalSteps = 12
        currentStep = L("Restoring defaults…")
        lastResults = []

        batchQueue.async { [weak self] in
            guard let self else { return }
            var results: [TweakBatchResult] = []
            var needsRespring = false
            var needsReboot = false
            var done = 0

            func report(_ name: String, _ status: TweakBatchResult.Status, _ detail: String) {
                done += 1
                results.append(TweakBatchResult(name: name, status: status, detail: detail))
                DispatchQueue.main.async {
                    self.currentStep = name
                    self.completedSteps = done
                }
            }

            // 1. RemoteCall / SpringBoard reverts
            if canUseRC, let proc = mgr.sbProc, mgr.lifecycleGeneration == generation, ch_remote_begin_operation() {
                defer { ch_remote_end_operation() }
                ch_remote_set_session(proc)
                let cyProc = Unmanaged.passUnretained(proc).toOpaque()

                if snapshot.snowEnabled { _ = lara_home_snow(proc, false, 20, 4, 55, true) }
                if snapshot.animeClockEnabled { _ = lara_flexclock(proc, false, true, 92, 0, nil, false) }
                if snapshot.gravityShakeEnabled { _ = lara_gravity(proc, false, 1.0, 0.35) }
                if snapshot.statusBarColorsEnabled { _ = status_bar_apply_colors(proc, false, "{}") }
                if snapshot.islandGlowEnabled { _ = dynamic_island_apply_native(proc, false, 0, 0, 0, 18, 0.8, false) }
                if snapshot.statusClockFormatEnabled { _ = lara_status_clock(proc, false, "HH:mm") }
                if snapshot.iconShapesEnabled { _ = lara_icon_shapes(proc, false, 0) }

                if snapshot.floatingDockEnabled { _ = ch_floatingdock_stop() }
                if snapshot.dragCoefficientEnabled { _ = ch_drag_coefficient_apply(1.0) }
                if snapshot.disableAppLibrary || ch_tweak_undo_pending_i(0) { _ = ch_tweak_undo_i(0) }
                if snapshot.disableIconFlyIn || ch_tweak_undo_pending_i(1) { _ = ch_tweak_undo_i(1) }
                if snapshot.hideNewAppDots || ch_tweak_undo_pending_i(2) { _ = ch_tweak_undo_i(2) }
                if snapshot.zeroWakeAnimation || ch_tweak_undo_pending_i(3) { _ = ch_tweak_undo_i(3) }
                if snapshot.zeroBacklightFade || ch_tweak_undo_pending_i(4) { _ = ch_tweak_undo_i(4) }
                if snapshot.doubleTapToLock || ch_tweak_undo_pending_i(5) { _ = ch_tweak_undo_i(5) }
                if snapshot.appSwitcherGridEnabled { _ = ch_appswitchergrid_stop() }
                if snapshot.homeLayoutExtrasEnabled { _ = ch_layout_restore_in_session() }
                if snapshot.sbCustomizerExtrasEnabled { _ = ch_sbcustomizer_restore_home_labels() }
                if snapshot.switcherAutoCloseEnabled { _ = ch_autoclose_stop() }

                if sblWasActive { _ = cy_sbl_stop(cyProc) }
                if liveWPWasActive { _ = cy_livewp_stop(cyProc) }
                if snapshot.dynamicStageEnabled {
                    _ = cy_stagestrip_stop(cyProc)
                    cy_stagestrip_forget()
                }
                if snapshot.lockedPreviewsEnabled {
                    _ = cy_lockedpreviews_stop(cyProc)
                    cy_lockedpreviews_forget()
                }
                if snapshot.fastLockXAlwaysOn { _ = cy_fastlockx_disable_always_on(cyProc) }
                if snapshot.silentAutomationsEnabled { _ = cy_silentautomations_set(cyProc, false) }
                if snapshot.lockScreenDurationEnabled { _ = ch_clear_lockscreen_duration() }

                if snapshot.hideIconLabelsEnabled || snapshot.homeGridEnabled || snapshot.dockColumnsEnabled || snapshot.upsideDownEnabled {
                    needsRespring = true
                }
                report("SpringBoard Effects", .restored, "Live patches reverted")
            }

            if pcWasActive {
                if mgr.dsready {
                    let ok = "off".withCString { cy_powercuff_apply($0) }
                    report("Powercuff", ok ? .restored : .failed, ok ? "Reset to off" : "Failed")
                } else {
                    report("Powercuff", .skipped, "Kernel access not ready")
                }
            }

            // 2. VFS / SSV restores
            if self.fm.fileExists(atPath: self.homeBarBackupURL.path) {
                if mgr.vfsready || mgr.sbxready,
                   let data = try? Data(contentsOf: self.homeBarBackupURL) {
                    let res = mgr.lara_overwritefile(target: Self.homeBarAssetsPath, data: data)
                    if res.ok { needsRespring = true }
                    report("Hide Home Bar", res.ok ? .restored : .failed, res.ok ? "Assets.car restored" : res.message)
                } else {
                    report("Hide Home Bar", .skipped, "VFS/SBX not ready")
                }
            }

            if self.hasFontBackups {
                if mgr.vfsready || mgr.sbxready {
                    var restored = 0
                    for target in Self.knownFontTargets {
                        let backup = FontOverwriteSafety.backupURL(for: target)
                        guard self.fm.fileExists(atPath: backup.path) else { continue }
                        let res = FontOverwriteSafety.restore(mgr: mgr, target: target)
                        if res.ok { restored += 1 }
                    }
                    if restored > 0 { needsRespring = true }
                    report("Fonts", restored > 0 ? .restored : .skipped, "\(restored) font(s) restored")
                } else {
                    report("Fonts", .skipped, "VFS/SBX not ready")
                }
            }

            if self.hasSystemColorBackup {
                if mgr.vfsready || mgr.sbxready {
                    let res = mgr.lara_overwritefile(target: Self.systemColorPath, source: Self.systemColorBackupURL.path)
                    if res.ok { needsRespring = true }
                    report("SystemColors", res.ok ? .restored : .failed, res.ok ? "Original restored" : res.message)
                } else {
                    report("SystemColors", .skipped, "VFS/SBX not ready")
                }
            }

            if dzHadActive {
                needsReboot = true
                report("dirtyZero", .restored, "Selection cleared; reboot restores zeroed files")
            }

            // 3. Persistent /var restores
            if self.fm.fileExists(atPath: self.globalPrefsBackupURL.path) && !snapshot.liquidGlassKeys.isEmpty {
                if mgr.sbxready || mgr.vfsready {
                    let res = self.restoreLiquidGlass(mgr: mgr)
                    if res.ok { needsRespring = true }
                    report("Liquid Glass", res.ok ? .restored : .failed, res.message)
                } else {
                    report("Liquid Glass", .skipped, "VFS/SBX not ready")
                }
            }

            if PreferenceStore.shared.hasBackup(domains: Set(PrefDomain.allCases)) {
                if mgr.sbxready || mgr.vfsready {
                    let res = PreferenceStore.shared.restore(domains: Set(PrefDomain.allCases), mgr: mgr)
                    if res.ok { needsRespring = true }
                    report("System/Camera/Animation Prefs", res.ok ? .restored : .failed, res.message)
                } else {
                    report("System/Camera/Animation Prefs", .skipped, "VFS/SBX not ready")
                }
            }

            if PreferenceStore.shared.hasAnyFeatureFlagBackup {
                if mgr.sbxready || mgr.vfsready {
                    let res = PreferenceStore.shared.restoreFeatureFlags(mgr: mgr)
                    if res.ok { needsReboot = true }
                    report("Feature Flags", res.ok ? .restored : .failed, res.message)
                } else {
                    report("Feature Flags", .skipped, "VFS/SBX not ready")
                }
            }

            if self.fm.fileExists(atPath: self.gestaltBackupURL.path) || self.fm.fileExists(atPath: self.mgExtrasOriginalURL.path) {
                if mgr.sbxready {
                    let source = self.fm.fileExists(atPath: self.gestaltBackupURL.path) ? self.gestaltBackupURL : self.mgExtrasOriginalURL
                    do {
                        let dict = try loadMutablePlistDictionary(from: source)
                        let data = try verifyPlist(dict, targetPath: mgCurrentPath)
                        let res = mgr.lara_overwritefile(target: mgCurrentPath, data: data, fallback_vfs: false)
                        if res.ok { needsRespring = true }
                        report("MobileGestalt", res.ok ? .restored : .failed, res.ok ? "Backup restored" : res.message)
                    } catch {
                        report("MobileGestalt", .failed, error.localizedDescription)
                    }
                    for (key, path) in Self.nuggetPlistKeys {
                        _ = mgr.setplistvalue(path: path, key: (key, nil), force: true)
                    }
                } else {
                    report("MobileGestalt", .skipped, "SBX not ready")
                }
            }

            if snapshot.showHiddenIconsEnabled {
                if mgr.sbxready || mgr.vfsready {
                    let res = mgr.setplistvalue(path: fileloc.globalprefs.rawValue, key: ("SBIconVisibility", nil), force: true)
                    report("Show Hidden Icons", res.ok ? .restored : .failed, res.ok ? "Preference removed" : res.message)
                } else {
                    report("Show Hidden Icons", .skipped, "VFS/SBX not ready")
                }
            }

            if snapshot.lockScreenDurationEnabled && !canUseRC {
                if mgr.sbxready || mgr.vfsready {
                    let res = mgr.setplistvalue(path: Self.lockDurationPrefsPath, key: ("SBMinimumLockscreenIdleTime", nil), force: true)
                    if res.ok {
                        lara_flush_cfprefsd()
                        needsRespring = true
                    }
                    report("Lock Screen Duration", res.ok ? .restored : .failed, res.ok ? "Preference removed" : res.message)
                } else {
                    report("Lock Screen Duration", .skipped, "VFS/SBX not ready")
                }
            }

            if otaWasDisabled {
                if mgr.vfsready {
                    let ok = ota_set_disabled(false)
                    if ok { needsReboot = true }
                    report("OTA Updates", ok ? .restored : .failed, ok ? "Enabled; reboot required" : "Failed")
                } else {
                    report("OTA Updates", .skipped, "VFS not ready")
                }
            }

            if stWasDisabled {
                if mgr.vfsready {
                    let ok = screentime_enable()
                    if ok { needsReboot = true }
                    report("Screen Time", ok ? .restored : .failed, ok ? "Enabled; reboot required" : "Failed")
                } else {
                    report("Screen Time", .skipped, "VFS not ready")
                }
            }

            if self.hasPasscodeBackups {
                if mgr.sbxready {
                    let basePath = self.resolveTelephonyBasePath()
                    if let basePath {
                        do {
                            try PasscodeThemeManager.shared.restoreAll(basePath: basePath) { mgr.logmsg($0) }
                            report("Passcode Theme", .restored, "Original digits restored")
                        } catch {
                            report("Passcode Theme", .failed, error.localizedDescription)
                        }
                    } else {
                        report("Passcode Theme", .skipped, "TelephonyUI cache not found")
                    }
                } else {
                    report("Passcode Theme", .skipped, "SBX not ready")
                }
            }

            if self.hasCallRecordingBackups {
                if mgr.sbxready {
                    let count = self.restoreCallRecordingSounds(mgr: mgr)
                    report("Call Recording Sound", count > 0 ? .restored : .failed, "\(count) sound(s) restored")
                } else {
                    report("Call Recording Sound", .skipped, "SBX not ready")
                }
            }

            if self.fm.fileExists(atPath: self.supervisionBackupURL.path) {
                if mgr.sbxready {
                    if let data = try? Data(contentsOf: self.supervisionBackupURL) {
                        let res = mgr.lara_overwritefile(target: Self.supervisionPlistPath, data: data)
                        if res.ok { self.defaults.removeObject(forKey: "cy.supervision.originals") }
                        report("Supervision", res.ok ? .restored : .failed, res.ok ? "Backup restored" : res.message)
                    }
                } else {
                    report("Supervision", .skipped, "SBX not ready")
                }
            }

            if snapshot.watchPairingOverrideEnabled {
                if mgr.sbxready {
                    let ok = self.clearWatchPairingOverride(mgr: mgr)
                    report("Watch Pairing Override", ok ? .restored : .failed, ok ? "Keys cleared" : "Failed")
                } else {
                    report("Watch Pairing Override", .skipped, "SBX not ready")
                }
            }

            // 4. Clear saved tweak states & tweak UserDefaults parameters (leave app settings untouched!)
            DispatchQueue.main.async {
                let fresh = TweakProfile()
                self.profile = fresh
                self.saveLocked(fresh)
                self.resetTweakUserDefaults()

                let summary = TweakBatchSummary(
                    appliedCount: 0,
                    restoredCount: results.filter { $0.status == .restored }.count,
                    skippedCount: results.filter { $0.status == .skipped }.count,
                    failedCount: results.filter { $0.status == .failed }.count,
                    needsRespring: needsRespring,
                    needsReboot: needsReboot,
                    results: results
                )
                self.lastResults = results
                self.isRunning = false
                self.currentStep = ""
                mgr.logmsg("[Profile] reset all done: restored=\(summary.restoredCount) skipped=\(summary.skippedCount) failed=\(summary.failedCount)")
                completion(summary)
            }
        }
    }

    // MARK: - Helpers

    private func resetDirtyZeroSelection() {
        guard let raw = defaults.string(forKey: "tweakArrayV2"),
              var sections = [ZeroSection](rawValue: raw) else { return }
        for si in sections.indices {
            for ti in sections[si].tweaks.indices {
                sections[si].tweaks[ti].isOn = false
            }
        }
        defaults.set(sections.rawValue, forKey: "tweakArrayV2")
    }

    private func resetTweakUserDefaults() {
        resetDirtyZeroSelection()
        defaults.set(false, forKey: "SnowBoardLiteEnabled")
        defaults.set(false, forKey: "LiveWPEnabled")
        defaults.set("off", forKey: "cy.powercuff.level")
        defaults.set(false, forKey: "lara.ota.disabled")
        defaults.set(false, forKey: "lara.screentime.disabled")

        // RemoteView parameters
        defaults.removeObject(forKey: "homeSnowDensity")
        defaults.removeObject(forKey: "homeSnowSize")
        defaults.removeObject(forKey: "homeSnowSpeed")
        defaults.removeObject(forKey: "homeSnowFillScreen")
        defaults.removeObject(forKey: "animeClockAnimated")
        defaults.removeObject(forKey: "animeClockSeconds")
        defaults.removeObject(forKey: "animeClockScale")
        defaults.removeObject(forKey: "animeClockTintEnabled")
        defaults.removeObject(forKey: "animeClockTintHex")
        defaults.removeObject(forKey: "animeClockOffset")
        defaults.removeObject(forKey: "statusTintWiFi")
        defaults.removeObject(forKey: "statusTintCellular")
        defaults.removeObject(forKey: "statusTintNetwork")
        defaults.removeObject(forKey: "statusTintBattery")
        defaults.removeObject(forKey: "nativeIslandGlowRadius")
        defaults.removeObject(forKey: "nativeIslandGlowOpacity")
        defaults.removeObject(forKey: "nativeIslandGlowKeepVisible")
        defaults.removeObject(forKey: "statusBarTimeFormat")

        // Cyanide Home / Standalone parameters
        defaults.removeObject(forKey: "iconShapeSelection")
        defaults.removeObject(forKey: "ch_drag_coefficient")
        defaults.removeObject(forKey: "ch_layout_left")
        defaults.removeObject(forKey: "ch_layout_right")
        defaults.removeObject(forKey: "ch_layout_top")
        defaults.removeObject(forKey: "ch_layout_bottom")
        defaults.removeObject(forKey: "ch_layout_dock_left")
        defaults.removeObject(forKey: "ch_layout_dock_right")
        defaults.removeObject(forKey: "ch_layout_home_scale")
        defaults.removeObject(forKey: "ch_layout_dock_scale")
        defaults.removeObject(forKey: "ch_sbc_dock")
        defaults.removeObject(forKey: "ch_sbc_cols")
        defaults.removeObject(forKey: "ch_sbc_rows")
        defaults.removeObject(forKey: "ch_sbc_hide_labels")
        defaults.removeObject(forKey: "ch_sbc_arrange")
        defaults.removeObject(forKey: "ch_sbc_first_page")
        defaults.removeObject(forKey: "ch_sbc_other_page")
        defaults.removeObject(forKey: "ch_sbc_auto_dock")
        defaults.removeObject(forKey: "ch_sbc_dock_bundle")
        defaults.removeObject(forKey: "ch_autoclose_bundles")
        defaults.removeObject(forKey: "ch_lock_duration_seconds")
        defaults.removeObject(forKey: "larpFloatingDockRecent")
        defaults.removeObject(forKey: "larpFloatingDockLibrary")
        defaults.removeObject(forKey: "cy.nano.max")
        defaults.removeObject(forKey: "cy.nano.min")
        defaults.removeObject(forKey: "cy.nano.minChip")
        defaults.removeObject(forKey: "cy.nano.minQuick")
    }

    private func reapplySystemColors(mgr: laramgr, overrides: [String: [UInt8]]) -> (ok: Bool, message: String) {
        let sourceURL = hasSystemColorBackup ? Self.systemColorBackupURL : URL(fileURLWithPath: Self.systemColorPath)
        guard var data = try? Data(contentsOf: sourceURL) else {
            return (false, "Could not read DarkStandard.car")
        }
        if !hasSystemColorBackup {
            try? fm.createDirectory(at: Self.systemColorBackupURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: Self.systemColorBackupURL, options: .atomic)
        }
        do {
            let parsed = try carparser.parse(data)
            var patched = 0
            for e in parsed {
                guard let rgba = overrides[e.name], rgba.count == 4 else { continue }
                data[e.coloroff]     = rgba[2] // B
                data[e.coloroff + 1] = rgba[1] // G
                data[e.coloroff + 2] = rgba[0] // R
                data[e.coloroff + 3] = rgba[3] // A
                patched += 1
            }
            guard patched > 0 else { return (false, "No matching color entries") }
            let tmp = NSTemporaryDirectory() + "larp_profile_patched.car"
            try data.write(to: URL(fileURLWithPath: tmp))
            defer { try? fm.removeItem(atPath: tmp) }
            let res = mgr.lara_overwritefile(target: Self.systemColorPath, source: tmp)
            return (res.ok, res.ok ? "\(patched) color(s) applied" : res.message)
        } catch {
            return (false, error.localizedDescription)
        }
    }

    private func reapplyLiquidGlass(mgr: laramgr, keys: [String: Bool]) -> (ok: Bool, message: String) {
        let path = PrefDomain.globalPreferences.path
        let currentURL = URL(fileURLWithPath: path)
        do {
            if !fm.fileExists(atPath: globalPrefsBackupURL.path) {
                try? fm.copyItem(at: currentURL, to: globalPrefsBackupURL)
                chmod(globalPrefsBackupURL.path, 0o644)
            }
            let dict = try NSMutableDictionary(contentsOf: currentURL, error: ())
            for key in Self.allLiquidGlassKeys {
                if let enabled = keys[key] {
                    if key == "SolariumAllowHDR" {
                        if !enabled { dict[key] = false } else { dict.removeObject(forKey: key) }
                    } else if enabled {
                        dict[key] = true
                    } else {
                        dict.removeObject(forKey: key)
                    }
                }
            }
            PreferenceStore.shared.flushPreferencesDaemon(for: .globalPreferences)
            let data = try verifyPlist(dict, targetPath: path)
            let res = mgr.lara_overwritefile(target: path, data: data)
            if res.ok {
                PreferenceStore.shared.flushPreferencesDaemon(for: .globalPreferences)
                lara_flush_cfprefsd()
            }
            return (res.ok, res.ok ? "\(keys.count) key(s) applied" : res.message)
        } catch {
            return (false, error.localizedDescription)
        }
    }

    private func restoreLiquidGlass(mgr: laramgr) -> (ok: Bool, message: String) {
        let path = PrefDomain.globalPreferences.path
        do {
            let restored = try NSMutableDictionary(contentsOf: globalPrefsBackupURL, error: ())
            let data = try verifyPlist(restored, targetPath: path)
            PreferenceStore.shared.flushPreferencesDaemon(for: .globalPreferences)
            let res = mgr.lara_overwritefile(target: path, data: data)
            if res.ok {
                PreferenceStore.shared.flushPreferencesDaemon(for: .globalPreferences)
                lara_flush_cfprefsd()
            }
            return (res.ok, res.ok ? "GlobalPreferences restored" : res.message)
        } catch {
            return (false, error.localizedDescription)
        }
    }

    private func callRecordingPayloadURL(base: String, ext: String) -> URL? {
        Bundle.main.url(forResource: base, withExtension: ext)
            ?? Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "cyanide_status")
            ?? Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "classes/cyanide_status")
    }

    private func applyCallRecordingSilence(mgr: laramgr) -> Bool {
        let payloads = [
            ("StartDisclosureWithTone.m4a", "StartDisclosureWithTone", "m4a"),
            ("StopDisclosure.caf", "StopDisclosure", "caf")
        ]
        try? fm.createDirectory(at: callRecordingBackupDir, withIntermediateDirectories: true)
        var okCount = 0
        for (name, base, ext) in payloads {
            guard let url = callRecordingPayloadURL(base: base, ext: ext),
                  let pData = try? Data(contentsOf: url) else { continue }
            let target = Self.callRecordingTargetDir + "/" + name
            let backup = callRecordingBackupDir.appendingPathComponent(name + ".orig")
            if !fm.fileExists(atPath: backup.path),
               let current = try? Data(contentsOf: URL(fileURLWithPath: target)),
               current != pData {
                try? current.write(to: backup, options: .atomic)
            }
            if mgr.lara_overwritefile(target: target, data: pData).ok { okCount += 1 }
        }
        return okCount > 0
    }

    private func restoreCallRecordingSounds(mgr: laramgr) -> Int {
        let names = ["StartDisclosureWithTone.m4a", "StopDisclosure.caf"]
        var count = 0
        for name in names {
            let target = Self.callRecordingTargetDir + "/" + name
            let backup = callRecordingBackupDir.appendingPathComponent(name + ".orig")
            guard let data = try? Data(contentsOf: backup) else { continue }
            if mgr.lara_overwritefile(target: target, data: data).ok { count += 1 }
        }
        return count
    }

    private func applyWatchPairingOverride(mgr: laramgr) -> Bool {
        let keys = [
            ("maxPairingCompatibilityVersion", defaultsInt("cy.nano.max", fallback: 99)),
            ("minPairingCompatibilityVersion", defaultsInt("cy.nano.min", fallback: 23)),
            ("minPairingCompatibilityVersionWithChipID", defaultsInt("cy.nano.minChip", fallback: 10)),
            ("minQuickSwitchCompatibilityVersion", defaultsInt("cy.nano.minQuick", fallback: 6))
        ]
        var plist = NSMutableDictionary()
        if let data = try? Data(contentsOf: URL(fileURLWithPath: Self.nanoRegistryPlistPath)),
           let parsed = try? PropertyListSerialization.propertyList(from: data, options: [.mutableContainersAndLeaves], format: nil) as? NSMutableDictionary {
            plist = parsed
        }
        for (k, v) in keys { plist[k] = v }
        guard let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0) else { return false }
        let res = mgr.lara_overwritefile(target: Self.nanoRegistryPlistPath, data: data)
        if res.ok {
            try? fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: Self.nanoRegistryPlistPath)
            notify_post("com.apple.nanoregistry.pairingcompatibilityversion")
        }
        return res.ok
    }

    private func clearWatchPairingOverride(mgr: laramgr) -> Bool {
        let keys = [
            "maxPairingCompatibilityVersion",
            "minPairingCompatibilityVersion",
            "minPairingCompatibilityVersionWithChipID",
            "minQuickSwitchCompatibilityVersion"
        ]
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: Self.nanoRegistryPlistPath)),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [.mutableContainersAndLeaves], format: nil) as? NSMutableDictionary else {
            return true
        }
        var changed = false
        for k in keys where plist[k] != nil {
            plist.removeObject(forKey: k)
            changed = true
        }
        guard changed else { return true }
        guard let out = try? PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0) else { return false }
        let res = mgr.lara_overwritefile(target: Self.nanoRegistryPlistPath, data: out)
        if res.ok {
            try? fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: Self.nanoRegistryPlistPath)
            notify_post("com.apple.nanoregistry.pairingcompatibilityversion")
        }
        return res.ok
    }

    private func resolveTelephonyBasePath() -> String? {
        for v in stride(from: 15, through: 8, by: -1) {
            let candidate = "/var/mobile/Library/Caches/TelephonyUI-\(v)"
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: candidate, isDirectory: &isDir), isDir.boolValue {
                return candidate
            }
        }
        return nil
    }

    private func selectedSnowBoardThemeName() -> String {
        var buf = cyCStringBuffer(256)
        cy_sbl_selected_name(&buf, buf.count)
        let name = cyString(from: buf)
        return name.isEmpty ? "Selected theme" : name
    }

    private func defaultsDouble(_ key: String, fallback: Double) -> Double {
        guard defaults.object(forKey: key) != nil else { return fallback }
        return defaults.double(forKey: key)
    }

    private func defaultsInt(_ key: String, fallback: Int) -> Int {
        guard defaults.object(forKey: key) != nil else { return fallback }
        return defaults.integer(forKey: key)
    }

    private func isRemoteCallFailure(_ result: String) -> Bool {
        let first = result.components(separatedBy: .newlines).first?.lowercased() ?? ""
        return first.contains("failed") || first.contains("could not") ||
            first.contains("unavailable") || first.contains("invalid") ||
            first.contains("not ready") || first.contains("not initialized") ||
            first.hasPrefix("anime clock:") || first.hasPrefix("status bar:") ||
            first.hasPrefix("status live:") || first.contains("-> -1")
    }

    static func hexToRGB(_ hex: String) -> (Double, Double, Double) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        let value = UInt32(cleaned, radix: 16) ?? 0xAF52DE
        return (
            Double((value >> 16) & 255) / 255.0,
            Double((value >> 8) & 255) / 255.0,
            Double(value & 255) / 255.0
        )
    }
}
