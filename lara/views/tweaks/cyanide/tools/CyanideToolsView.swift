//
//  CyanideToolsView.swift
//  lara
//
//  Navigation hub for tools ported from Cyanide (AGPL-3.0).
//  Integration snippet for TweaksView is in PORT_NOTES.md.
//

import SwiftUI

struct CyanideToolsView: View {
    @ObservedObject private var mgr = laramgr.shared

    var body: some View {
        List {
            Section(header: HeaderLabel(text: "JavaScript Tweaks", icon: "bolt.fill")) {
                row("bolt.fill", .yellow, "QuickLoader", "Run local JS tweaks",
                    locked: !mgr.rcready, lockReason: "Needs RC") { QuickLoaderView() }
                row("tray.and.arrow.down.fill", .blue, "RepoTweaks", "Install tweaks from repos",
                    locked: !mgr.rcready, lockReason: "Needs RC") { RepoTweaksView() }
                row("list.bullet.rectangle", .teal, "Sources", "Manage JS tweak repositories",
                    locked: false) { InstallerSourcesView() }
                row("shippingbox", .indigo, "Installer", "Browse and install packages",
                    locked: false) { InstallerView() }
                row("doc.text", .gray, "Build a JS Tweak", "Developer documentation",
                    locked: false) { JSTweakDocsView(mode: .tweak) }
                row("server.rack", .gray, "Set Up a Repo", "Repository format guide",
                    locked: false) { JSTweakDocsView(mode: .repo) }
            }

            Section(header: HeaderLabel(text: "System Tools", icon: "wrench.and.screwdriver.fill")) {
                row("trash.fill", .orange, "Cache Cleaner", "Clean app caches & crash logs",
                    locked: !mgr.sbxready, lockReason: "Needs SBX") { CacheCleanerView() }
                row("gearshape.2.fill", .gray, "Daemon Manager", "Inspect launchd disabled.plist",
                    locked: !mgr.sbxready || !mgr.vfsready, lockReason: "Needs VFS & SBX") { DaemonManagerView() }
                row("info.circle.fill", .blue, "System Info", "Hardware & OS details",
                    locked: false) { SystemInfoView() }
                row("list.bullet.indent", .purple, "Plist Editor", "Inspect and edit property lists",
                    locked: false) { PlistEditorHomeView() }
            }

            Section(header: HeaderLabel(text: "Enhancements", icon: "sparkles")) {
                row("waveform.badge.mic", .green, "Keep Alive (Enhanced)", "Background audio keep-alive",
                    locked: false) { KeepAliveView() }
                row("arrow.triangle.2.circlepath", .cyan, "Update Checker", "Check for Larp updates",
                    locked: false) { UpdateCheckerView() }
                row("star.fill", .yellow, "File Browser Favorites", "Quick links in file manager",
                    locked: false) { FavoritesView() }
                row("chart.pie.fill", .pink, "Folder Size Analyzer", "Find large /var directories",
                    locked: !mgr.sbxready, lockReason: "Needs SBX") { SizeAnalyzerView() }
            }
        }
        .navigationTitle("Cyanide Tools")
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
