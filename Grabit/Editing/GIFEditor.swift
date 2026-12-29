import AppKit
import SwiftUI

@MainActor
final class GIFEditor: NSObject, NSWindowDelegate {
    private var windows: [NSWindow: GIFRecording] = [:]

    func open(_ recording: GIFRecording, deliver: @escaping @MainActor (Data) async throws -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        if let window = windows.first(where: { $0.value === recording })?.key {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 780, height: 540),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.title = "Edit GIF"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(rootView: GIFEditorView(recording: recording, deliver: deliver) { [weak window] in
            window?.close()
        } setSaving: { [weak window] saving in
            window?.standardWindowButton(.closeButton)?.isEnabled = !saving
        })
        windows[window] = recording
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow {
            window.contentView = nil
            windows[window] = nil
        }
    }
}

private struct GIFEditorView: View {
    let recording: GIFRecording
    let deliver: @MainActor (Data) async throws -> Void
    let close: () -> Void
    let setSaving: (Bool) -> Void
    @State private var timeline = GIFTimeline(count: 0)
    @State private var selection = 0...0
    @State private var index = 0
    @State private var preview: CGImage?
    @State private var exporting = false
    @State private var saving = false
    @State private var failure: String?
    private var count: Int { timeline.frames.count }
    private var current: Int? {
        timeline.frames.indices.contains(index) ? timeline.frames[index] : nil
    }
    private var deletionHint: String {
        if selection.count == count { return "Keep at least one frame." }
        if selection.lowerBound > 0, selection.upperBound < count - 1 {
            return "After deletion, frame \(selection.lowerBound) will play directly before frame \(selection.upperBound + 2)."
        }
        return "Drag the handles to select the frames to remove."
    }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Color(nsColor: .underPageBackgroundColor)
                if let preview {
                    Image(decorative: preview, scale: 1).resizable().scaledToFit()
                } else if failure == nil {
                    ProgressView()
                }
            }
            .clipped()
            if count > 0 {
                HStack {
                    Button("Previous frame", systemImage: "chevron.left") { index -= 1 }
                        .labelStyle(.iconOnly).disabled(index == 0 || exporting)
                    Text("Frame \(index + 1) of \(count)")
                    Button("Next frame", systemImage: "chevron.right") { index += 1 }
                        .labelStyle(.iconOnly).disabled(index >= count - 1 || exporting)
                    Spacer()
                    Label("Selected for deletion: \(selection.lowerBound + 1)–\(selection.upperBound + 1)", systemImage: "circle.fill")
                        .foregroundStyle(.blue)
                }
                .monospacedDigit()
                if count > 1 {
                    FrameRangeSlider(count: count, selection: $selection, index: $index)
                        .disabled(exporting)
                }
                HStack {
                    Text(deletionHint)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Delete Selection", role: .destructive) {
                        do {
                            try timeline.cut(selection)
                            index = min(selection.lowerBound, count - 1)
                            selection = index...index
                        } catch { failure = error.localizedDescription }
                    }
                    .keyboardShortcut(.delete, modifiers: [])
                    .disabled(selection.count == count)
                }
                .disabled(exporting)
            }
            HStack {
                Button("Undo") {
                    if let restored = timeline.undo() {
                        selection = restored
                        index = restored.lowerBound
                    }
                }
                .keyboardShortcut("z")
                .disabled(!timeline.canUndo || exporting)
                if exporting {
                    ProgressView().controlSize(.small)
                    Text(saving ? "Saving GIF…" : "Exporting GIF…")
                }
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction).disabled(saving)
                Button("Export GIF") { exporting = true }
                    .keyboardShortcut(.defaultAction)
                    .disabled(exporting || !timeline.canUndo)
            }
        }
        .padding()
        .frame(minWidth: 640, minHeight: 360)
        .task {
            do {
                if count == 0 { timeline = GIFTimeline(count: try await recording.frameCount()) }
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
        .task(id: current) {
            guard let current else { return }
            do {
                let image = try await recording.preview(current)
                try Task.checkCancellation()
                preview = image
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
        .task(id: exporting) {
            guard exporting else { return }
            do {
                let result = try await recording.export(timeline.frames)
                try Task.checkCancellation()
                saving = true
                setSaving(true)
                defer {
                    saving = false
                    setSaving(false)
                }
                try await deliver(result)
                close()
            } catch {
                if !Task.isCancelled {
                    exporting = false
                    failure = error.localizedDescription
                }
            }
        }
        .alert("GIF editing failed", isPresented: Binding(
            get: { failure != nil }, set: { if !$0 { failure = nil } }
        )) { Button("OK") {} } message: { Text(failure ?? "") }
    }
}

private struct FrameRangeSlider: View {
    let count: Int
    @Binding var selection: ClosedRange<Int>
    @Binding var index: Int
    @Environment(\.isEnabled) private var enabled
    @State private var dragStart: Int?
    private let diameter: CGFloat = 20

    var body: some View {
        GeometryReader { geometry in
            // Reserve a handle width between endpoints so a single frame stays selectable.
            let step = max(1, geometry.size.width - 2 * diameter) / CGFloat(count - 1)
            let start = CGFloat(selection.lowerBound) * step
            let end = CGFloat(selection.upperBound) * step + diameter
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary).frame(height: 6)
                Capsule().fill(.blue).frame(width: end - start, height: 6).offset(x: start + diameter / 2)
                handle(first: true, step: step).offset(x: start)
                handle(first: false, step: step).offset(x: end)
            }
        }
        .frame(height: diameter)
    }

    private func handle(first: Bool, step: CGFloat) -> some View {
        let value = first ? selection.lowerBound : selection.upperBound
        func move(to frame: Int) {
            guard enabled else { return }
            if first {
                index = max(0, min(frame, selection.upperBound))
                selection = index...selection.upperBound
            } else {
                index = min(count - 1, max(frame, selection.lowerBound))
                selection = selection.lowerBound...index
            }
        }
        return Circle().fill(.white).shadow(color: .black.opacity(0.35), radius: 2, y: 1)
            .frame(width: diameter, height: diameter)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { drag in
                    if dragStart == nil { dragStart = value }
                    move(to: (dragStart ?? value) + Int((drag.translation.width / step).rounded()))
                }
                .onEnded { _ in dragStart = nil })
            .focusable()
            .onKeyPress(.leftArrow) { move(to: value - 1); return .handled }
            .onKeyPress(.rightArrow) { move(to: value + 1); return .handled }
            .accessibilityLabel(first ? "First selected frame" : "Last selected frame")
            .accessibilityValue("Frame \(value + 1)")
            .accessibilityAdjustableAction { move(to: value + ($0 == .increment ? 1 : -1)) }
    }
}
