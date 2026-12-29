//
//  TweaksView.swift
//  lara
//
//  Created by lunginspector on 5/3/26.
//

import SwiftUI

struct TweaksView: View {
    @ObservedObject var mgr: laramgr
    @ObservedObject private var profileStore = TweakProfileStore.shared
    @State private var searchText = ""

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func matches(_ title: String, _ subtitle: String) -> Bool {
        guard !trimmedSearch.isEmpty else { return true }
        return title.localizedCaseInsensitiveContains(trimmedSearch)
            || subtitle.localizedCaseInsensitiveContains(trimmedSearch)
            || L(title).localizedCaseInsensitiveContains(trimmedSearch)
            || L(subtitle).localizedCaseInsensitiveContains(trimmedSearch)
    }

    var body: some View {
        NavigationStack {
            List {
                if trimmedSearch.isEmpty {
                    Section {
                        NavigationLink {
                            SavedTweaksDetailView(mgr: mgr)
                        } label: {
                            HStack(spacing: 12) {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.accentColor)
                                    .frame(width: 30, height: 30)
                                    .overlay(Image(systemName: "bookmark.fill")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.white))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L("Saved Tweaks"))
                                        .foregroundColor(.primary)
                                    Text(L("Re-apply or reset all tweaks in one tap"))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if profileStore.activeCount > 0 {
                                    Text("\(profileStore.activeCount)")
                                        .font(.caption.monospacedDigit())
                                        .foregroundColor(.accentColor)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.accentColor.opacity(0.14), in: Capsule())
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                if matches("Effects & Customization", "Snow, gravity, island glow, colors")
                    || matches("Icon Shapes", "Shape and corners of app icons")
                    || matches("Liquid Glass", "Glassy system interface")
                    || matches("iPad Dock", "More icons in the dock")
                    || matches("Drag Coefficient", "Icon drag physics")
                    || matches("Font Overwrite", "Replace the system font")
                    || matches("SystemColor Patcher", "Recolor system colors") {
                    Section(header: HeaderLabel(text: "Appearance", icon: "paintbrush")) {
                        if matches("Effects & Customization", "Snow, gravity, island glow, colors") {
                            tweak("sparkles", .indigo, "Effects & Customization", "Snow, gravity, island glow, colors",
                                  locked: !mgr.rcready, lockReason: "Needs RC") { RemoteView(mgr: mgr) }
                        }
                        if matches("Icon Shapes", "Shape and corners of app icons") {
                            tweak("app.dashed", .blue, "Icon Shapes", "Shape and corners of app icons",
                                  locked: !mgr.rcready, lockReason: "Needs RC") { IconShapesView(mgr: mgr) }
                        }
                        if matches("Liquid Glass", "Glassy system interface") {
                            tweak("drop.fill", .cyan, "Liquid Glass", "Glassy system interface",
                                  locked: !mgr.vfsready, lockReason: "Needs VFS") { LiquidGlassView() }
                        }
                        if matches("iPad Dock", "More icons in the dock") {
                            tweak("dock.rectangle", .teal, "iPad Dock", "More icons in the dock",
                                  locked: !mgr.rcready, lockReason: "Needs RC") { FloatingDockView(mgr: mgr) }
                        }
                        if matches("Drag Coefficient", "Icon drag physics") {
                            tweak("hand.draw", .mint, "Drag Coefficient", "Icon drag physics",
                                  locked: !mgr.rcready, lockReason: "Needs RC") { DragCoefficientView(mgr: mgr) }
                        }
                        if matches("Font Overwrite", "Replace the system font") {
                            tweak("textformat", .pink, "Font Overwrite", "Replace the system font",
                                  locked: !mgr.vfsready, lockReason: "Needs VFS") { FontPicker(mgr: mgr) }
                        }
                        if matches("SystemColor Patcher", "Recolor system colors") {
                            tweak("paintpalette.fill", .orange, "SystemColor Patcher", "Recolor system colors",
                                  locked: !mgr.sbxready || !mgr.vfsready, lockReason: "Needs VFS & SBX") { SystemColor(mgr: mgr) }
                        }
                    }
                }

                if matches("Passcode Theme", "Custom passcode screen") {
                    Section(header: HeaderLabel(text: "Lock Screen", icon: "lock")) {
                        tweak("lock.rectangle.stack.fill", .gray, "Passcode Theme", "Custom passcode screen",
                              locked: !mgr.sbxready, lockReason: "Needs SBX") { PasscodeView(mgr: mgr) }
                    }
                }

                if matches("Card Overwrite", "Replace app cards")
                    || matches("App Decrypt", "Decrypt apps (for devs)")
                    || matches("3 App Bypass", "Bypass the 3-app limit")
                    || matches("Unblacklist", "Re-enable blacklisted apps")
                    || matches("JIT Enabler", "Faster app launches")
                    || matches("Camera Tweaks", "Hidden camera switches") {
                    Section(header: HeaderLabel(text: "Apps", icon: "app")) {
                        if matches("Card Overwrite", "Replace app cards") {
                            tweak("rectangle.on.rectangle", .blue, "Card Overwrite", "Replace app cards",
                                  locked: !mgr.vfsready, lockReason: "Needs VFS") { CardView() }
                        }
                        if matches("App Decrypt", "Decrypt apps (for devs)") {
                            tweak("lock.open.fill", .green, "App Decrypt", "Decrypt apps (for devs)",
                                  locked: !mgr.sbxready, lockReason: "Needs SBX") { DecryptView() }
                        }
                        if matches("3 App Bypass", "Bypass the 3-app limit") {
                            tweak("app.badge", .purple, "3 App Bypass", "Bypass the 3-app limit",
                                  locked: !mgr.sbxready, lockReason: "Needs SBX") { AppsView() }
                        }
                        if matches("Unblacklist", "Re-enable blacklisted apps") {
                            tweak("checkmark.shield.fill", .green, "Unblacklist", "Re-enable blacklisted apps",
                                  locked: !mgr.sbxready, lockReason: "Needs SBX") { WhitelistView() }
                        }
                        if matches("JIT Enabler", "Faster app launches") {
                            tweak("bolt.fill", .yellow, "JIT Enabler", "Faster app launches",
                                  locked: !mgr.sbxready, lockReason: "Needs SBX") { JitView() }
                        }
                        if matches("Camera Tweaks", "Hidden camera switches") {
                            tweak("camera.fill", .gray, "Camera Tweaks", "Hidden camera switches",
                                  locked: !mgr.sbxready && !mgr.vfsready, lockReason: "Needs System") { CameraTweaksView(mgr: mgr) }
                        }
                    }
                }

                if matches("Animation Tweaks", "System animation switches")
                    || matches("dirtyZero", "MobileGestalt-free tweaks")
                    || matches("Show Hidden Icons", "Reveal hidden system icons")
                    || matches("MobileGestalt", "Device capability flags") {
                    Section(header: HeaderLabel(text: "User Interface", icon: "eye")) {
                        if matches("Animation Tweaks", "System animation switches") {
                            tweak("wand.and.rays", .indigo, "Animation Tweaks", "System animation switches",
                                  locked: !mgr.sbxready && !mgr.vfsready, lockReason: "Needs System") { AnimationTweaksView(mgr: mgr) }
                        }
                        if matches("dirtyZero", "MobileGestalt-free tweaks") {
                            tweak("number", .teal, "dirtyZero", "MobileGestalt-free tweaks",
                                  locked: !mgr.vfsready, lockReason: "Needs VFS") { dirtyZeroView() }
                        }
                        if matches("Show Hidden Icons", "Reveal hidden system icons") {
                            tweak("eye.fill", .blue, "Show Hidden Icons", "Reveal hidden system icons",
                                  locked: !mgr.sbxready && !mgr.vfsready, lockReason: "Needs System") { ShowHiddenIconsView(mgr: mgr) }
                        }
                        if matches("MobileGestalt", "Device capability flags") {
                            tweak("cpu", .gray, "MobileGestalt", "Device capability flags",
                                  locked: !mgr.sbxready, lockReason: "Needs SBX") { GestaltView(mgr: mgr) }
                        }
                    }
                }

                if matches("System Tweaks", "Hidden SpringBoard switches")
                    || matches("Flag Flipper", "Experimental feature flags")
                    || matches("VarClean", "Clean /var leftovers")
                    || matches("Custom Overwrite", "Overwrite any file")
                    || matches("OTA Updates", "Manage software updates")
                    || matches("Screen Time", "Screen Time controls") {
                    Section(header: HeaderLabel(text: "System", icon: "gear")) {
                        if matches("System Tweaks", "Hidden SpringBoard switches") {
                            tweak("gearshape.2.fill", .gray, "System Tweaks", "Hidden SpringBoard switches",
                                  locked: !mgr.sbxready && !mgr.vfsready, lockReason: "Needs System") { SystemTweaksView(mgr: mgr) }
                        }
                        if matches("Flag Flipper", "Experimental feature flags") {
                            tweak("flag.fill", .red, "Flag Flipper", "Experimental feature flags",
                                  locked: !mgr.sbxready && !mgr.vfsready, lockReason: "Needs System") { FeatureFlagsView(mgr: mgr) }
                        }
                        if matches("VarClean", "Clean /var leftovers") {
                            tweak("trash.fill", .orange, "VarClean", "Clean /var leftovers",
                                  locked: !mgr.sbxready, lockReason: "Needs SBX") { VarCleanView() }
                        }
                        if matches("Custom Overwrite", "Overwrite any file") {
                            tweak("doc.badge.gearshape", .brown, "Custom Overwrite", "Overwrite any file",
                                  locked: !mgr.vfsready, lockReason: "Needs VFS") { CustomView(mgr: mgr) }
                        }
                        if matches("OTA Updates", "Manage software updates") {
                            tweak("arrow.triangle.2.circlepath", .blue, "OTA Updates", "Manage software updates",
                                  locked: !mgr.vfsready, lockReason: "Needs VFS") { OTAView(mgr: mgr) }
                        }
                        if matches("Screen Time", "Screen Time controls") {
                            tweak("hourglass", .indigo, "Screen Time", "Screen Time controls",
                                  locked: !mgr.vfsready || !mgr.sbxready, lockReason: "Needs VFS & SBX") { ScreenTimeView(mgr: mgr) }
                        }
                    }
                }

                if matches("Home / SpringBoard / Lock Screen", "Home, SpringBoard, Lock Screen")
                    || matches("Status / Theming / System", "Status bar, theming, system")
                    || matches("Tools & JS Tweaks", "Tools and JS tweaks") {
                    Section(header: HeaderLabel(text: "Cyanide Ports", icon: "shippingbox")) {
                        if matches("Home / SpringBoard / Lock Screen", "Home, SpringBoard, Lock Screen") {
                            tweak("house.fill", .blue, "Home / SpringBoard / Lock Screen", "Home, SpringBoard, Lock Screen",
                                  locked: !mgr.dsready, lockReason: "Needs Exploit") { CyanideHomeTweaksView(mgr: mgr) }
                        }
                        if matches("Status / Theming / System", "Status bar, theming, system") {
                            tweak("paintbrush.fill", .pink, "Status / Theming / System", "Status bar, theming, system",
                                  locked: !mgr.dsready, lockReason: "Needs Exploit") { CyanideStatusHubView(mgr: mgr) }
                        }
                        if matches("Tools & JS Tweaks", "Tools and JS tweaks") {
                            tweak("wrench.and.screwdriver.fill", .gray, "Tools & JS Tweaks", "Tools and JS tweaks",
                                  locked: !mgr.dsready, lockReason: "Needs Exploit") { CyanideToolsView() }
                        }
                    }
                }

                if matches("Tweak Loader", "Load Lara tweaks")
                    || matches("Extra Tools", "Kernel info, Pocket Poster, sandbox tokens") {
                    Section(header: HeaderLabel(text: "More", icon: "ellipsis.circle")) {
                        if matches("Tweak Loader", "Load Lara tweaks") {
                            tweak("puzzlepiece.extension.fill", .green, "Tweak Loader", "Load Lara tweaks",
                                  locked: false) { LaraLoaderScreen() }
                        }
                        if matches("Extra Tools", "Kernel info, Pocket Poster, sandbox tokens") {
                            tweak("hammer.fill", .gray, "Extra Tools", "Kernel info, Pocket Poster, sandbox tokens",
                                  locked: false) { ToolsView() }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: Text(L("Search tweaks")))
            .navigationTitle("Tweaks")
        }
    }

    /// One tweak entry: keeps the original NavigationLink destination and the
    /// readiness gate, but shows an icon, a one-line description and a clear
    /// "needs setup" state instead of a bare greyed-out row.
    @ViewBuilder
    private func tweak<Destination: View>(_ icon: String, _ color: Color,
                                          _ title: String, _ subtitle: String,
                                          locked: Bool,
                                          lockReason: String = "Needs setup",
                                          @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink {
            destination()
        } label: {
            TweakRowLabel(icon: icon, color: color, title: title, subtitle: subtitle, locked: locked, lockReason: lockReason)
        }
        .disabled(locked)
    }
}

struct TweakRowLabel: View {
    let icon: String
    let color: Color
    let title: String
    let subtitle: String
    let locked: Bool
    var lockReason: String = "Needs setup"

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(locked ? Color.gray.opacity(0.45) : color)
                .frame(width: 30, height: 30)
                .overlay(Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white))

            VStack(alignment: .leading, spacing: 2) {
                Text(L(title))
                    .foregroundColor(locked ? .secondary : .primary)
                Text(L(subtitle))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            if locked {
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: "lock.fill")
                    Text(L(lockReason))
                }
                .font(.caption2)
                .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
