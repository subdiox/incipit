import SwiftUI

@main
struct IncipitApp: App {
    @State private var account = Account()
    @AppStorage("appearance") private var appearance = "system"

    #if DEBUG && targetEnvironment(simulator)
    @State private var preview = ProcessInfo.processInfo.arguments.contains("-IncipitReaderPreview")
    #endif

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG && targetEnvironment(simulator)
                if preview || ProcessInfo.processInfo.arguments.contains("-IncipitUITests") {
                    DeviceLibrary()
                } else {
                    home
                }
                #else
                home
                #endif
            }
            .onOpenURL { url in
                guard url.isFileURL else { return }
                account.incoming.append(url)
                if !account.restoring { account.useDevice() }
            }
            .sheet(item: $account.loginRequest, onDismiss: { account.message = nil }) { request in
                ServerLoginView(request: request)
            }
            .sheet(item: $account.addingSource) { kind in
                AddRemoteServer(kind: kind)
            }
            .alert(String(localized: "servers.connection"), isPresented: $account.showsSwitchError) {
                Button(String(localized: "common.close"), role: .cancel) {}
            } message: {
                Text(account.switchError ?? "")
            }
            .environment(account)
            .preferredColorScheme(appearance == "system" ? nil : (appearance == "light" ? .light : .dark))
            .task(id: account.restoring) {
                if !account.restoring { await account.refreshSavedNames() }
            }
            #if DEBUG && targetEnvironment(simulator)
            .fullScreenCover(isPresented: $preview) {
                let cover = ProcessInfo.processInfo.arguments.contains("-IncipitPreviewCover")
                ReaderView(book: ReaderPreview.book, client: nil, initialPage: cover ? 0 : 1, showsControls: !cover)
            }
            #endif
        }
    }

    @ViewBuilder private var home: some View {
        if account.restoring {
            ProgressView(String(localized: "shelves.opening"))
                .task { await account.restore() }
        } else if let source = account.currentSource {
            RemoteBrowser(server: source).id(source.id)
        } else if let connection = account.connection {
            LibraryView(connection: connection)
                .id(ObjectIdentifier(connection.images))
        } else {
            DeviceLibrary()
        }
    }
}
