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
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .line
        let host = NSHostingView(rootView: GIFEditorView(recording: recording, deliver: deliver) { [weak window] in
            window?.close()
        } setSaving: { [weak window] saving in
            window?.standardWindowButton(.closeButton)?.isEnabled = !saving
        })
        host.sceneBridgingOptions = .toolbars
        window.contentView = host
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
            return "Frame \(selection.lowerBound) will play directly before frame \(selection.upperBound + 2)."
        }
        return "Drag the handles to select the frames to remove."
    }

    private func undo() {
        guard let restored = timeline.undo() else { return }
        selection = restored
        index = restored.lowerBound
    }

    private func deleteSelection() {
        do {
            try timeline.cut(selection)
            index = min(selection.lowerBound, count - 1)
            selection = index...index
        } catch { failure = error.localizedDescription }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: InterfaceStyle.spacing) {
            HStack {
                Button("Previous frame", systemImage: "chevron.left") { index -= 1 }
                    .labelStyle(.iconOnly).help("Previous frame").disabled(index == 0)
                Text("Frame \(index + 1) of \(count)")
                Button("Next frame", systemImage: "chevron.right") { index += 1 }
                    .labelStyle(.iconOnly).help("Next frame").disabled(index >= count - 1)
                Spacer()
                Text(selection.count == 1 ? "Selected: \(selection.lowerBound + 1)"
                     : "Selected: \(selection.lowerBound + 1)–\(selection.upperBound + 1)")
                    .foregroundStyle(.secondary)
                Button("Delete Selection", role: .destructive, action: deleteSelection)
                    // KeyEquivalent.delete is U+0008, but the Mac's Delete key sends U+007F.
                    .keyboardShortcut("\u{7f}", modifiers: [])
                    .help("Delete the selected frames (Delete)")
                    .disabled(selection.count == count)
            }
            .monospacedDigit()
            if count > 1 {
                FrameRangeSlider(count: count, selection: $selection, index: $index)
            }
            HStack {
                if exporting {
                    ProgressView().controlSize(.small)
                    Text(saving ? "Saving GIF…" : "Exporting GIF…")
                } else {
                    Text(deletionHint)
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(height: 18)
        }
        .disabled(exporting)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color(nsColor: InterfaceStyle.canvasColor)
                if let preview {
                    Image(decorative: preview, scale: 1).resizable().scaledToFit()
                        .padding(InterfaceStyle.canvasInset)
                } else if failure == nil {
                    ProgressView()
                }
            }
            .clipped()
            if count > 0 {
                Divider()
                controls.padding(InterfaceStyle.spacing)
            }
        }
        .frame(minWidth: 620, minHeight: 360)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button("Undo", systemImage: "arrow.uturn.backward", action: undo)
                    .keyboardShortcut("z")
                    .help("Undo (⌘Z)")
                    .disabled(!timeline.canUndo || exporting)
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Export") { exporting = true }
                    .prominentAction()
                    .keyboardShortcut(.defaultAction)
                    .help("Export the edited GIF (Return)")
                    .disabled(exporting || !timeline.canUndo)
            }
        }
        .background {
            Button("Close") { if !saving { close() } }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        }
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
    private enum Part { case first, last, grip }
    @FocusState private var focus: Part?
    @State private var showsFocus = false
    private let handleWidth: CGFloat = 14
    private let height: CGFloat = 28
    private let gripHeight: CGFloat = 12
    private let gripSpacing: CGFloat = 3

    var body: some View {
        GeometryReader { geometry in
            // Reserve a handle width between endpoints so a single frame stays selectable.
            let step = max(1, geometry.size.width - 2 * handleWidth) / CGFloat(count - 1)
            let start = CGFloat(selection.lowerBound) * step
            let end = CGFloat(selection.upperBound) * step + handleWidth
            let shape = RoundedRectangle(cornerRadius: InterfaceStyle.smallRadius)
            ZStack(alignment: .topLeading) {
                shape.fill(.quaternary).frame(height: height)
                shape.fill(Color.accentColor.opacity(0.3))
                    .frame(width: end - start + handleWidth, height: height).offset(x: start)
                if !selection.contains(index) {
                    Capsule().fill(.primary).frame(width: 2, height: height)
                        .offset(x: CGFloat(index) * step + handleWidth - 1)
                        .accessibilityHidden(true)
                }
                handle(first: true, step: step).offset(x: start)
                handle(first: false, step: step).offset(x: end)
                if selection.count == 1 {
                    grip(step: step).offset(x: start, y: height + gripSpacing)
                }
            }
        }
        // Always leave room for the grip so the controls don't shift when it appears.
        .frame(height: height + gripSpacing + gripHeight)
        .onChange(of: focus) {
            // Clicking also focuses a handle, for the arrow keys, but only Tab needs the ring.
            let event = NSApp.currentEvent
            showsFocus = event?.type == .keyDown && event?.specialKey.map { [.tab, .backTab].contains($0) } == true
        }
        // Deleting joins the handles, so the arrow keys should now move both.
        .onChange(of: count) { focusGrip() }
        .opacity(enabled ? 1 : 0.5)
    }

    private func handle(first: Bool, step: CGFloat) -> some View {
        let value = first ? selection.lowerBound : selection.upperBound
        func move(to frame: Int) {
            guard enabled else { return }
            // Reading `index` back right after setting it can return the old value.
            let range = first ? max(0, min(frame, selection.upperBound))...selection.upperBound
                : selection.lowerBound...min(count - 1, max(frame, selection.lowerBound))
            selection = range
            index = first ? range.lowerBound : range.upperBound
        }
        let radius = InterfaceStyle.smallRadius
        return UnevenRoundedRectangle(topLeadingRadius: first ? radius : 0, bottomLeadingRadius: first ? radius : 0,
                                      bottomTrailingRadius: first ? 0 : radius, topTrailingRadius: first ? 0 : radius)
            .fill(Color.accentColor)
            .overlay { Capsule().fill(.white).frame(width: 2, height: 12) }
            .frame(width: handleWidth, height: height)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { drag in
                    if dragStart == nil { dragStart = value }
                    showsFocus = false
                    move(to: (dragStart ?? value) + Int((drag.translation.width / step).rounded()))
                }
                .onEnded { _ in dragStart = nil })
            .simultaneousGesture(TapGesture(count: 2).onEnded {
                select(value)
                focusGrip()
            })
            .help("Drag to change the selection. Double-click to bring the handles together.")
            .focusable()
            .focused($focus, equals: first ? .first : .last)
            .focusEffectDisabled()
            .overlay { focusRing(first ? .first : .last) }
            .onKeyPress(.leftArrow) { move(to: value - 1); return .handled }
            .onKeyPress(.rightArrow) { move(to: value + 1); return .handled }
            .accessibilityLabel(first ? "First selected frame" : "Last selected frame")
            .accessibilityValue("Frame \(value + 1)")
            .accessibilityAdjustableAction { move(to: value + ($0 == .increment ? 1 : -1)) }
            .accessibilityAction(named: "Bring handles together") { select(value) }
    }

    /// Moves both handles to one frame.
    private func select(_ frame: Int) {
        guard enabled else { return }
        let frame = max(0, min(frame, count - 1))
        selection = frame...frame
        index = frame
    }

    @ViewBuilder
    private func focusRing(_ part: Part) -> some View {
        if showsFocus, focus == part {
            RoundedRectangle(cornerRadius: InterfaceStyle.smallRadius)
                .stroke(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3)
                .padding(-2)
                .allowsHitTesting(false)
        }
    }

    private func focusGrip() {
        // The grip exists only once the joined selection has been drawn.
        Task { if focus != nil, selection.count == 1 { focus = .grip } }
    }

    private func grip(step: CGFloat) -> some View {
        let value = selection.lowerBound
        return RoundedRectangle(cornerRadius: gripHeight / 2)
            .fill(Color.accentColor)
            .overlay { Capsule().fill(.white).frame(width: 12, height: 2) }
            .frame(width: 2 * handleWidth, height: gripHeight)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .onChanged { drag in
                    if dragStart == nil { dragStart = value }
                    showsFocus = false
                    select((dragStart ?? value) + Int((drag.translation.width / step).rounded()))
                }
                .onEnded { _ in dragStart = nil })
            .help("Drag to move both handles")
            .focusable()
            .focused($focus, equals: .grip)
            .focusEffectDisabled()
            .overlay { focusRing(.grip) }
            .onKeyPress(.leftArrow) { select(value - 1); return .handled }
            .onKeyPress(.rightArrow) { select(value + 1); return .handled }
            .accessibilityLabel("Selected frame")
            .accessibilityValue("Frame \(value + 1)")
            .accessibilityAdjustableAction { select(value + ($0 == .increment ? 1 : -1)) }
    }
}
