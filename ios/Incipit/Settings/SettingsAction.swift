import SwiftUI

@MainActor @Observable
final class SettingsAction {
    private(set) var busy = false
    var error: String?

    func run(_ operation: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await operation()
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}

extension View {
    func settingsAction(_ action: SettingsAction) -> some View {
        disabled(action.busy)
            .interactiveDismissDisabled(action.busy)
            .overlay {
                if action.busy { ProgressView().padding().background(.regularMaterial, in: .circle) }
            }
            .alert(String(localized: "settings.failed"), isPresented: Binding(
                get: { action.error != nil }, set: { if !$0 { action.error = nil } }
            )) {
                Button(String(localized: "common.close"), role: .cancel) {}
            } message: { Text(action.error ?? "") }
    }

    func saveSettings(_ action: SettingsAction, enabled: Bool, save: @escaping @MainActor () async throws -> Void) -> some View {
        toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    Task { await action.run(save) }
                } label: {
                    Label(String(localized: "common.save"), systemImage: "checkmark")
                }
                .disabled(!enabled || action.busy)
                .accessibilityIdentifier("saveSettings")
            }
        }
        .settingsAction(action)
    }
}
