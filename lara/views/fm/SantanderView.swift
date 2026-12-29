//
//  SantanderView.swift
//  symlin2k
//
//  Created by ruter on 15.02.26.
//

import SwiftUI
import Combine

struct SantanderView: View {
    let startpath: String
    var showDismiss: Bool = false

    @Environment(\.dismiss) private var dismiss
    @AppStorage("selectedMethod") private var selectedmethod: method = .hybrid
    @ObservedObject private var mgr = laramgr.shared
    
    @State private var showsecret: Bool = false

    init(startPath: String = "/", showDismiss: Bool = false) {
        self.startpath = startPath.isEmpty ? "/" : startPath
        self.showDismiss = showDismiss
    }

    private var readsbx: Bool {
        selectedmethod != .vfs
    }

    private var writevfs: Bool {
        selectedmethod != .sbx
    }

    private var ready: Bool {
        switch selectedmethod {
        case .sbx:
            return mgr.sbxready
        case .vfs:
            return mgr.vfsready
        case .hybrid:
            return mgr.sbxready && mgr.vfsready
        }
    }

    var body: some View {
        Group {
            if ready {
                santanderroot(startpath: startpath, readsbx: readsbx, writevfs: writevfs, showDismiss: showDismiss)
            } else {
                NavigationStack {
                    VStack(spacing: 12) {
                        Image(systemName: "externaldrive.trianglebadge.exclamationmark")
                            .font(.largeTitle)
                            .foregroundColor(.orange)
                        Text(L("File Manager Not Ready"))
                            .font(.headline)
                        Text(L("Go back to the Home tab, tap Start, and then tap Prepare."))
                            .multilineTextAlignment(.center)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(24)
                    .navigationTitle(L("Files"))
                    .toolbar {
                        if showDismiss {
                            ToolbarItem(placement: .confirmationAction) {
                                Button(L("Done")) { dismiss() }
                            }
                        }
                    }
                }
            }
        }
    }
}

private struct santanderroot: View {
    let readsbx: Bool
    let writevfs: Bool
    let showDismiss: Bool

    @Environment(\.dismiss) private var dismiss
    @StateObject private var nav: santandernav

    init(startpath: String, readsbx: Bool, writevfs: Bool, showDismiss: Bool) {
        self.readsbx = readsbx
        self.writevfs = writevfs
        self.showDismiss = showDismiss
        _nav = StateObject(wrappedValue: santandernav(root: santanderitem(path: startpath, isdir: true)))
    }

    var body: some View {
        NavigationStack(path: $nav.stack) {
            santanderdirview(item: nav.root, readsbx: readsbx, writevfs: writevfs)
                .environmentObject(nav)
                .toolbar {
                    if showDismiss {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(L("Done")) { dismiss() }
                        }
                    }
                }
                .navigationDestination(for: santanderitem.self) { item in
                    if item.isdir {
                        santanderdirview(item: item, readsbx: readsbx, writevfs: writevfs)
                            .environmentObject(nav)
                    } else {
                        santanderfileview(item: item, readsbx: readsbx, writevfs: writevfs)
                    }
                }
        }
    }
}

final class santandernav: ObservableObject {
    @Published var root: santanderitem
    @Published var stack: [santanderitem] = []

    init(root: santanderitem) {
        self.root = root
    }

    func go(_ item: santanderitem) {
        root = item
        stack.removeAll()
    }
}

extension UIViewController {
    func topMostViewController() -> UIViewController {
        if let presented = presentedViewController {
            return presented.topMostViewController()
        }
        return self
    }
}
