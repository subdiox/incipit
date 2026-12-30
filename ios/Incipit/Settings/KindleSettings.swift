import SwiftUI

struct KindleSettings: View {
    struct Status: Decodable {
        struct Region: Decodable { let code, label: String }
        let enabled, linked: Bool
        let account, device, defaultRegion: String
        let regions: [Region]
    }
    struct Device: Decodable { let name, serial: String }
    struct Prompt: Decodable {
        let url, code: String
        let interval: Int
    }
    struct LinkResult: Decodable { let pending: Bool? }

    let client: IncipitClient
    @State private var action = SettingsAction()
    @State private var status: Status?
    @State private var region = ""
    @State private var devices: [Device] = []
    @State private var prompt: Prompt?
    @State private var confirm = false

    var body: some View {
        Form {
            if let status {
                if status.linked {
                    Section(String(localized: "kindle.amazonAccount")) {
                        LabeledContent(String(localized: "kindle.linkedStatus"), value: status.account)
                        Button(String(localized: "kindle.unlink"), role: .destructive) { confirm = true }
                            .confirmationDialog(String(localized: "kindle.confirmUnlink"), isPresented: $confirm, titleVisibility: .visible) {
                                Button(String(localized: "kindle.unlink"), role: .destructive) {
                                    Task {
                                        await action.run {
                                            try await client.delete("me/kindle")
                                            try await load()
                                        }
                                    }
                                }
                            }
                    }
                    Section(String(localized: "kindle.device")) {
                        target(String(localized: "kindle.deviceAll"), serial: "", selected: status.device)
                        ForEach(devices, id: \.serial) { target($0.name, serial: $0.serial, selected: status.device) }
                    }
                } else if !status.enabled {
                    Text(String(localized: "kindle.unavailable"))
                } else if let prompt {
                    Section(String(localized: "kindle.register")) {
                        Text(String(localized: "kindle.codeInstructions"))
                        Text(verbatim: prompt.url).textSelection(.enabled)
                        Text(verbatim: prompt.code).font(.title2.monospaced()).textSelection(.enabled)
                        ProgressView(String(localized: "kindle.awaitingApproval"))
                        Button(String(localized: "common.cancel"), role: .cancel) { self.prompt = nil }
                    }
                    .task(id: prompt.code) { await poll(prompt) }
                } else {
                    Picker(String(localized: "kindle.store"), selection: $region) {
                        ForEach(status.regions, id: \.code) { Text($0.label).tag($0.code) }
                    }
                    Button(String(localized: "kindle.showCode")) {
                        Task {
                            await action.run {
                                prompt = try await client.decode(client.request("me/kindle/link", method: "POST", query: ["region": region]))
                            }
                        }
                    }
                }
            } else if !action.busy {
                Button(String(localized: "common.reload")) { Task { await action.run { try await load() } } }
            }
        }
        .navigationTitle(String(localized: "kindle.title"))
        .navigationBarTitleDisplayMode(.inline)
        .settingsAction(action)
        .task { await action.run { try await load() } }
    }

    private func target(_ name: String, serial: String, selected: String) -> some View {
        Button {
            Task {
                await action.run {
                    try await client.submit("me/kindle", ["device": serial])
                    try await load()
                }
            }
        } label: {
            HStack {
                Text(name).foregroundStyle(.primary)
                Spacer()
                if serial == selected { Image(systemName: "checkmark") }
            }
        }
        .accessibilityAddTraits(serial == selected ? .isSelected : [])
    }

    private func load() async throws {
        let value: Status = try await client.read("me/kindle")
        region = value.defaultRegion
        status = value
        if value.linked {
            let result: [Device]? = try await client.read("me/kindle/devices")
            devices = result ?? []
        }
    }

    private func poll(_ prompt: Prompt) async {
        do {
            while !Task.isCancelled {
                try await Task.sleep(for: .seconds(max(prompt.interval, 2)))
                let result: LinkResult = try await client.decode(client.request("me/kindle/link/poll", method: "POST"))
                if result.pending != true {
                    try await load()
                    self.prompt = nil
                    return
                }
            }
        } catch {
            if !Task.isCancelled {
                self.prompt = nil
                action.error = error.localizedDescription
            }
        }
    }
}
