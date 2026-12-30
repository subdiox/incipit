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
                if preview {
                    Color.black.ignoresSafeArea()
                } else if ProcessInfo.processInfo.arguments.contains("-IncipitUITests") {
                    SignInView()
                } else {
                    home
                }
                #else
                home
                #endif
            }
            .sheet(item: $account.loginRequest, onDismiss: { account.message = nil }) { request in
                ServerLoginView(request: request)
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
                ReaderView(book: .sample, client: nil, initialPage: 1, showsControls: true)
            }
            #endif
        }
    }

    @ViewBuilder private var home: some View {
        if account.restoring {
            ProgressView(String(localized: "shelves.opening"))
                .task { await account.restore() }
        } else if let connection = account.connection {
            LibraryView(connection: connection)
                .id(ObjectIdentifier(connection.images))
        } else {
            SignInView()
        }
    }
}
