//
//  SavedTweaksView.swift
//  lara
//
//  One-tap Re-apply & Reset All UI backed by TweakProfileStore.
//

import SwiftUI

struct SavedTweaksSection: View {
    @ObservedObject var mgr: laramgr
    @ObservedObject private var store = TweakProfileStore.shared

    @State private var confirmReset = false
    @State private var summary: TweakBatchSummary?
    @State private var showSummary = false

    private var hasAnyCapability: Bool {
        mgr.vfsready || mgr.sbxready || mgr.rcready || mgr.dsready
    }

    var body: some View {
        Section {
            NavigationLink {
                SavedTweaksDetailView(mgr: mgr)
            } label: {
                HStack(spacing: 12) {
                    Text(L("Saved Profile"))
                    Spacer()
                    Text(store.activeCount > 0 ? LF("%d active", store.activeCount) : L("No saved tweaks"))
                        .font(.caption)
                        .foregroundColor(store.activeCount > 0 ? .accentColor : .secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            (store.activeCount > 0 ? Color.accentColor.opacity(0.14) : Color(.secondarySystemFill)),
                            in: Capsule()
                        )
                }
            }

            if store.isRunning {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        ProgressView()
                        Text(store.currentStep.isEmpty ? L("Working…") : L(store.currentStep))
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        Spacer()
                        Text("\(store.completedSteps)/\(store.totalSteps)")
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                    ProgressView(value: Double(store.completedSteps), total: Double(max(store.totalSteps, 1)))
                }
                .padding(.vertical, 2)
            } else {
                Button {
                    runReapply()
                } label: {
                    Label(L("Re-apply Saved Tweaks"), systemImage: "arrow.clockwise.circle.fill")
                        .fontWeight(.semibold)
                }
                .disabled(store.activeCount == 0 || !hasAnyCapability)

                Button(role: .destructive) {
                    confirmReset = true
                } label: {
                    Label(L("Reset All to Default"), systemImage: "arrow.uturn.backward.circle.fill")
                }
                .disabled(!store.hasAnyBackupOrTrackedChange)
            }
        } header: {
            HeaderLabel(text: "Saved Tweaks", icon: "bookmark.circle.fill")
        } footer: {
            Text(L("Your selected tweaks are saved automatically. After a reboot or kernel panic, run setup and tap Re-apply Saved Tweaks to restore them in one tap."))
        }
        .alert(L("Reset all tweaks to default?"), isPresented: $confirmReset) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("Reset All"), role: .destructive) {
                runReset()
            }
        } message: {
            Text(L("This reverts active SpringBoard effects, VFS/font/color overwrites, and backed-up system preferences to stock defaults, then clears your saved tweak profile."))
        }
        .alert(store.lastRunWasReset ? L("Reset Complete") : L("Re-apply Complete"), isPresented: $showSummary) {
            if let s = summary, s.needsRespring {
                Button(L("Respring")) { mgr.respring() }
                Button(L("Later"), role: .cancel) {}
            } else {
                Button(L("OK"), role: .cancel) {}
            }
        } message: {
            Text(summaryMessage)
        }
    }

    private var summaryMessage: String {
        guard let s = summary else { return "" }
        var lines: [String] = []
        if store.lastRunWasReset {
            lines.append(LF("Restored: %d | Skipped: %d | Failed: %d", s.restoredCount, s.skippedCount, s.failedCount))
        } else {
            lines.append(LF("Applied: %d | Skipped: %d | Failed: %d", s.appliedCount, s.skippedCount, s.failedCount))
        }
        if s.needsReboot {
            lines.append(L("A reboot is recommended for all changes to fully take effect."))
        } else if s.needsRespring {
            lines.append(L("Respring to apply visual changes."))
        }
        if s.skippedCount > 0 && !mgr.rcready {
            lines.append(L("Tip: Initialize RemoteCall to re-apply SpringBoard effects."))
        }
        return lines.joined(separator: "\n")
    }

    private func runReapply() {
        store.reapplyAll(mgr: mgr) { result in
            summary = result
            showSummary = true
        }
    }

    private func runReset() {
        store.resetAllToDefault(mgr: mgr) { result in
            summary = result
            showSummary = true
        }
    }
}

struct SavedTweaksDetailView: View {
    @ObservedObject var mgr: laramgr
    @ObservedObject private var store = TweakProfileStore.shared

    @State private var confirmReset = false
    @State private var summary: TweakBatchSummary?
    @State private var showSummary = false

    private var hasAnyCapability: Bool {
        mgr.vfsready || mgr.sbxready || mgr.rcready || mgr.dsready
    }

    var body: some View {
        let items = store.activeSavedItems
        List {
            Section {
                if store.isRunning {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            ProgressView()
                            Text(store.currentStep.isEmpty ? L("Working…") : L(store.currentStep))
                                .font(.subheadline)
                            Spacer()
                            Text("\(store.completedSteps)/\(store.totalSteps)")
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                        ProgressView(value: Double(store.completedSteps), total: Double(max(store.totalSteps, 1)))
                    }
                    .padding(.vertical, 2)
                } else {
                    Button {
                        store.reapplyAll(mgr: mgr) { result in
                            summary = result
                            showSummary = true
                        }
                    } label: {
                        Label(L("Re-apply Saved Tweaks"), systemImage: "arrow.clockwise.circle.fill")
                            .fontWeight(.semibold)
                    }
                    .disabled(items.isEmpty || !hasAnyCapability)

                    Button(role: .destructive) {
                        confirmReset = true
                    } label: {
                        Label(L("Reset All to Default"), systemImage: "arrow.uturn.backward.circle.fill")
                    }
                    .disabled(!store.hasAnyBackupOrTrackedChange)
                }
            } header: {
                HeaderLabel(text: "Actions", icon: "bolt.circle")
            } footer: {
                statusReadinessFooter
            }

            if items.isEmpty {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "bookmark.slash")
                            .font(.title2)
                            .foregroundColor(.secondary)
                        Text(L("No saved tweaks yet"))
                            .font(.headline)
                        Text(L("Enable tweaks anywhere in the app and they will appear here for one-tap restore after a reboot or panic."))
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
            } else {
                ForEach(TweakTier.allCases) { tier in
                    let group = items.filter { $0.tier == tier }
                    if !group.isEmpty {
                        Section {
                            ForEach(group) { item in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(L(item.title))
                                            .font(.body)
                                        Text(L(item.subtitle))
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    tierBadge(for: tier)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        item.forget()
                                    } label: {
                                        Label(L("Forget"), systemImage: "trash")
                                    }
                                }
                            }
                        } header: {
                            HeaderLabel(text: tier.rawValue, icon: tier.icon)
                        } footer: {
                            Text(L(tier.lifetimeHint))
                        }
                    }
                }
            }

            if !store.lastResults.isEmpty {
                Section(header: HeaderLabel(text: "Last Run Results", icon: "list.bullet.clipboard")) {
                    ForEach(store.lastResults) { res in
                        HStack(spacing: 10) {
                            Image(systemName: iconName(for: res.status))
                                .foregroundColor(iconColor(for: res.status))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L(res.name))
                                    .font(.subheadline)
                                Text(res.detail)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                            }
                            Spacer()
                            Text(L(res.status.rawValue.capitalized))
                                .font(.caption2)
                                .foregroundColor(iconColor(for: res.status))
                        }
                    }
                }
            }
        }
        .navigationTitle(L("Saved Tweaks"))
        .alert(L("Reset all tweaks to default?"), isPresented: $confirmReset) {
            Button(L("Cancel"), role: .cancel) {}
            Button(L("Reset All"), role: .destructive) {
                store.resetAllToDefault(mgr: mgr) { result in
                    summary = result
                    showSummary = true
                }
            }
        } message: {
            Text(L("This reverts active SpringBoard effects, VFS/font/color overwrites, and backed-up system preferences to stock defaults, then clears your saved tweak profile."))
        }
        .alert(store.lastRunWasReset ? L("Reset Complete") : L("Re-apply Complete"), isPresented: $showSummary) {
            if let s = summary, s.needsRespring {
                Button(L("Respring")) { mgr.respring() }
                Button(L("Later"), role: .cancel) {}
            } else {
                Button(L("OK"), role: .cancel) {}
            }
        } message: {
            if let s = summary {
                Text(store.lastRunWasReset
                     ? LF("Restored: %d | Skipped: %d | Failed: %d", s.restoredCount, s.skippedCount, s.failedCount)
                     : LF("Applied: %d | Skipped: %d | Failed: %d", s.appliedCount, s.skippedCount, s.failedCount))
            }
        }
    }

    private var statusReadinessFooter: some View {
        HStack(spacing: 12) {
            readinessDot("VFS", ready: mgr.vfsready)
            readinessDot("SBX", ready: mgr.sbxready)
            readinessDot("RC", ready: mgr.rcready)
        }
    }

    private func readinessDot(_ label: String, ready: Bool) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(ready ? Color.green : Color.secondary.opacity(0.4))
                .frame(width: 7, height: 7)
            Text("\(label): \(L(ready ? "Ready" : "Off"))")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    @ViewBuilder
    private func tierBadge(for tier: TweakTier) -> some View {
        let ready: Bool = {
            switch tier {
            case .springBoard: return mgr.rcready || mgr.dsready
            case .vfs: return mgr.vfsready
            case .system: return mgr.sbxready || mgr.vfsready
            }
        }()
        Circle()
            .fill(ready ? Color.green : Color.orange.opacity(0.7))
            .frame(width: 8, height: 8)
            .accessibilityLabel(Text(L(ready ? "Ready" : "Needs setup")))
    }

    private func iconName(for status: TweakBatchResult.Status) -> String {
        switch status {
        case .applied, .restored: return "checkmark.circle.fill"
        case .skipped: return "minus.circle.fill"
        case .failed: return "xmark.circle.fill"
        }
    }

    private func iconColor(for status: TweakBatchResult.Status) -> Color {
        switch status {
        case .applied, .restored: return .green
        case .skipped: return .orange
        case .failed: return .red
        }
    }
}
