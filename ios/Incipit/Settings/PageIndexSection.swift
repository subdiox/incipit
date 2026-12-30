import SwiftUI

struct PageIndexSection: View {
    struct Status: Decodable {
        let running: Bool
        let done: Int
        let total: Int
    }
    let client: IncipitClient
    @State private var status: Status?
    @State private var action = SettingsAction()
    @State private var confirm = false

    var body: some View {
        Section(String(localized: "server.indexIdle")) {
            if let status {
                LabeledContent(status.running ? String(localized: "server.indexRunning") : String(localized: "server.indexDone"), value: "\(status.done) / \(status.total)")
            }
            Button(String(localized: "server.indexRescan")) { confirm = true }
                .disabled(status?.running == true)
                .confirmationDialog(String(localized: "server.confirmRescan"), isPresented: $confirm, titleVisibility: .visible) {
                    Button(String(localized: "server.indexRescan")) {
                        Task {
                            await action.run {
                                status = try await client.decode(client.request("admin/pageindex", method: "POST"))
                            }
                        }
                    }
                }
        }
        .settingsAction(action)
        .task(id: status?.running) {
            repeat {
                if status != nil {
                    guard status?.running == true else { return }
                    do { try await Task.sleep(for: .seconds(3)) } catch { return }
                }
                guard let current: Status = try? await client.read("admin/pageindex") else { return }
                status = current
            } while !Task.isCancelled && status?.running == true
        }
    }
}
