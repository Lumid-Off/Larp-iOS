//
//  CyanideStatusHubView.swift
//  lara — Hub for the ported Status Bar / Theming / System / Experimental tweaks.
//  Ported from Cyanide (kolbicz/Cyanide, AGPL-3.0). Feature logic only; all
//  privileged operations use lara's existing RemoteCall / VFS / SBX primitives.
//

import SwiftUI

struct CyanideStatusHubView: View {
    @ObservedObject var mgr: laramgr

    var body: some View {
        List {
            Section(header: HeaderLabel(text: "Status Bar", icon: "battery.75")) {
                row("speedometer", .blue, "StatBar", "Temp, CPU, RAM and network overlay",
                    locked: !mgr.rcready, lockReason: "Needs RC") { StatBarView(mgr: mgr) }
                row("network", .teal, "NSBar", "Compact network speed indicator",
                    locked: !mgr.rcready, lockReason: "Needs RC") { NSBarView(mgr: mgr) }
            }

            Section(header: HeaderLabel(text: "Theming", icon: "paintbrush")) {
                row("square.grid.2x2.fill", .pink, "SnowBoard Lite", "Local icon theme packs",
                    locked: !mgr.rcready, lockReason: "Needs RC") { SnowBoardLiteView(mgr: mgr) }
                row("video.fill", .purple, "LiveWP", "Video wallpaper for Home & Lock Screen",
                    locked: !mgr.rcready, lockReason: "Needs RC") { LiveWPView(mgr: mgr) }
                row("lock.rectangle.on.rectangle.fill", .indigo, "Passcode Style (Extras)", "Live keypad preview & backup export",
                    locked: !mgr.sbxready, lockReason: "Needs SBX") { PasscodeStyleView(mgr: mgr) }
            }

            Section(header: HeaderLabel(text: "System", icon: "gear")) {
                row("thermometer.medium", .orange, "Powercuff", "Thermal throttling level override",
                    locked: !mgr.dsready, lockReason: "Needs Exploit") { PowercuffView(mgr: mgr) }
                row("location.fill", .blue, "Location Simulator", "Simulate GPS coordinates",
                    locked: !mgr.dsready, lockReason: "Needs Exploit") { LocationSimulatorView(mgr: mgr) }
                row("location.slash.fill", .gray, "Location Services", "Toggle system Location Services",
                    locked: !mgr.dsready, lockReason: "Needs Exploit") { LocationServicesView(mgr: mgr) }
                row("applewatch", .cyan, "Watch Pairing Override", "Edit NanoRegistry pairing range",
                    locked: !mgr.sbxready, lockReason: "Needs SBX") { WatchPairingOverrideView(mgr: mgr) }
                row("speaker.slash.fill", .red, "Call Recording Sound", "Silence disclosure tones with backup",
                    locked: !mgr.sbxready, lockReason: "Needs SBX") { CallRecordingSoundView(mgr: mgr) }
                row("building.2.fill", .brown, "Supervision", "Toggle supervised mode flag",
                    locked: !mgr.sbxready, lockReason: "Needs SBX") { SupervisionView(mgr: mgr) }
                row("cpu.fill", .gray, "MobileGestalt Extras", "Region, parallax & extra flags",
                    locked: !mgr.sbxready, lockReason: "Needs SBX") { MobileGestaltExtrasView(mgr: mgr) }
            }

            Section(header: HeaderLabel(text: "Experimental / Beta", icon: "flask")) {
                row("rectangle.stack.fill", .indigo, "Dynamic Stage Lite", "Floating app windows",
                    locked: !mgr.rcready, lockReason: "Needs RC") { DynamicStageLiteView(mgr: mgr) }
                row("faceid", .green, "FastLockX Lite", "Face ID retry pulse helper",
                    locked: !mgr.rcready, lockReason: "Needs RC") { FastLockXLiteView(mgr: mgr) }
                row("textformat.alt", .pink, "Font Patcher", "Weight-axis & Lock Screen clock fonts",
                    locked: !mgr.sbxready && !mgr.vfsready, lockReason: "Needs System") { FontPatcherView(mgr: mgr) }
                row("photo.stack.fill", .teal, "Tendies Wallpapers", "Install PosterBoard wallpapers",
                    locked: !mgr.sbxready, lockReason: "Needs SBX") { TendiesView(mgr: mgr) }
            }

            Section {
                row("eye.fill", .blue, "Locked App Previews", "Show previews for Face ID-locked apps",
                    locked: !mgr.rcready, lockReason: "Needs RC") { LockedPreviewsView(mgr: mgr) }
                row("bell.slash.fill", .orange, "Silent Automations", "Hide Shortcuts automation banners",
                    locked: !mgr.rcready, lockReason: "Needs RC") { SilentAutomationsView(mgr: mgr) }
                row("xmark.app.fill", .red, "Kill All Apps", "Terminate running user apps",
                    locked: !mgr.rcready, lockReason: "Needs RC") { KillAllAppsView(mgr: mgr) }
            } header: {
                HeaderLabel(text: "SpringBoard Extras", icon: "wrench.and.screwdriver")
            } footer: {
                Text(L("Uses Larp's RemoteCall, VFS and SBX primitives. Ported from Cyanide (AGPL-3.0)."))
            }
        }
        .navigationTitle("Cyanide Status")
        .onAppear { cySyncVarRW(mgr) }
        .onChange(of: mgr.sbxready) { _ in cySyncVarRW(mgr) }
        .onChange(of: mgr.vfsready) { _ in cySyncVarRW(mgr) }
    }

    @ViewBuilder
    private func row<Destination: View>(_ icon: String, _ color: Color,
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
