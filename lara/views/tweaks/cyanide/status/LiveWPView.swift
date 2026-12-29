//
//  LiveWPView.swift
//  lara — Theming: video wallpaper on the Home and Lock Screen.
//  Logic ported from Cyanide / cyanide-ios (AGPL-3.0); uses lara's RemoteCall.
//

import SwiftUI
import UniformTypeIdentifiers

struct LiveWPView: View {
    @ObservedObject var mgr: laramgr
    @AppStorage("LiveWPEnabled") private var enabled: Bool = false
    @AppStorage("LiveWPVideoPath") private var videoPath: String = ""
    @State private var status = ""
    @State private var showImporter = false
    @State private var working = false

    private var docs: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var body: some View {
        List {
            Section(header: HeaderLabel(text: "Video", icon: "video")) {
                HStack {
                    Text(L("File"))
                    Spacer()
                    Text(videoPath.isEmpty ? L("None") : URL(fileURLWithPath: videoPath).lastPathComponent)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Button {
                    showImporter = true
                } label: {
                    Label(L("Import Video"), systemImage: "square.and.arrow.down")
                }
                if !status.isEmpty {
                    Text(status).font(.caption).foregroundColor(.secondary)
                }
            }

            Section {
                Button {
                    run(L("Apply")) { proc in cy_livewp_apply(proc) }
                } label: {
                    if working {
                        HStack { Label(L("Apply Wallpaper"), systemImage: "play.fill"); Spacer(); ProgressView() }
                    } else {
                        Label(L("Apply Wallpaper"), systemImage: "play.fill")
                    }
                }
                .disabled(working || !mgr.rcready || videoPath.isEmpty)
                Button {
                    run(L("Pause")) { proc in cy_livewp_pause(proc) }
                } label: {
                    Label(L("Pause"), systemImage: "pause.fill")
                }
                .disabled(working || !mgr.rcready)
                Button {
                    run(L("Resume")) { proc in cy_livewp_resume(proc) }
                } label: {
                    Label(L("Resume"), systemImage: "play.fill")
                }
                .disabled(working || !mgr.rcready)
                Button {
                    run(L("Repair")) { proc in cy_livewp_repair(proc) }
                } label: {
                    Label(L("Repair Layers"), systemImage: "wrench.and.screwdriver")
                }
                .disabled(working || !mgr.rcready)
                Button(role: .destructive) {
                    run(L("Stop")) { proc in cy_livewp_stop(proc) }
                } label: {
                    Label(L("Stop / Restore Wallpaper"), systemImage: "stop.fill")
                }
                .disabled(working || !mgr.rcready)
            } header: {
                HeaderLabel(text: "Playback", icon: "play.rectangle")
            } footer: {
                Text(L("Attaches a looping video layer in SpringBoard memory. Respring or reboot clears it; use Saved Tweaks to re-apply."))
            }

            CyanideStatusLogBox()
        }
        .navigationTitle("LiveWP")
        .onAppear { cySyncVarRW(mgr) }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.movie, .video, .mpeg4Movie, .quickTimeMovie], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let dir = docs.appendingPathComponent("LiveWP", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let dest = dir.appendingPathComponent(url.lastPathComponent)
                try? FileManager.default.removeItem(at: dest)
                do {
                    try FileManager.default.copyItem(at: url, to: dest)
                    videoPath = dest.path
                    status = L("Video imported. Tap Apply Wallpaper to activate.")
                    mgr.logmsg("[LiveWP] imported \(dest.path)")
                } catch {
                    status = error.localizedDescription
                }
            case .failure(let error):
                status = error.localizedDescription
            }
        }
    }

    private func run(_ label: String, _ work: @escaping (UnsafeMutableRawPointer) -> Bool) {
        guard !working else { return }
        guard let proc = cyProcPtr(mgr) else {
            status = L("RemoteCall on SpringBoard is not ready.")
            return
        }
        working = true
        status = L("Working…")
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = work(proc)
            DispatchQueue.main.async {
                working = false
                if ok {
                    if label == L("Apply") { enabled = true }
                    if label == L("Stop") { enabled = false }
                }
                status = ok ? LF("%@ succeeded.", label) : LF("%@ failed. Check the log.", label)
                mgr.logmsg("[LiveWP] \(label) ok=\(ok)")
            }
        }
    }
}
