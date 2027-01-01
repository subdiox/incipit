import SwiftUI

struct SignInView: View {
    @Environment(Account.self) private var account
    @State private var sample = false

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 20) {
                    BrandMark()
                    Text(String(localized: "login.incipit"))
                        .font(.title.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Theme.text)
                    if !account.servers.isEmpty {
                        Menu {
                            Section(String(localized: "servers.switch")) {
                                ForEach(account.servers) { server in
                                    Button {
                                        Task { await account.switchServer(to: server) }
                                    } label: {
                                        Label(server.name, systemImage: "server.rack")
                                        Text(server.subtitle)
                                    }
                                    .disabled(account.busy)
                                }
                            }
                        } label: {
                            Label(String(localized: "servers.saved"), systemImage: "server.rack")
                        }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                        .accessibilityIdentifier("savedServers")
                    }
                    LoginForm(address: account.address)
                        .padding(.top, 6)
                    Button(L10n.format("login.sample", Book.sample.title), systemImage: "book.pages") { sample = true }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.link)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("sample")
                    PrivacyPolicyLink()
                        .font(.footnote)
                        .foregroundStyle(Theme.link)
                }
                .frame(maxWidth: 384)
                .padding(.horizontal, 16)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background {
            ZStack {
                Theme.background
                RadialGradient(colors: [Theme.purple.opacity(0.19), .clear], center: .top,
                               startRadius: 0, endRadius: 430)
                RadialGradient(colors: [Theme.deepPurple.opacity(0.09), .clear], center: .bottomTrailing,
                               startRadius: 0, endRadius: 330)
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $sample) {
            ReaderView(book: .sample, client: nil)
        }
    }
}
