# Incipit – Comic Reader privacy policy

[日本語](#日本語) · Last updated January 2, 2027

Incipit is an iPhone and iPad reader for local files and servers you choose. Its developer, subdiox, does not receive your credentials, library, or reading activity when you use your own server. The app includes no advertising, third-party analytics, or cross-app tracking.

## What stays on your device

Incipit includes no books. You can read without an account. When you open a book from Files, iCloud Drive, SMB, or WebDAV, Incipit stores a private copy on your device. Local reading positions and favorites stay with that copy. Incipit does not upload these books or their reading history to a library server. Your file provider and device backup settings may affect where files are stored.

The app saves display preferences and your last server address in local settings. For each signed-in Incipit server, it stores the session token, expiration date, server address, site name, and username in the device Keychain. For Komga, Kavita, SMB and WebDAV, the app saves the connection address, username and password in the device Keychain so it can reconnect. The Incipit server connection uses a session token instead of a saved password. It caches book images in memory while you browse and read.

## What goes to your server

When you connect, Incipit authenticates with the server you specify. Choose a server you trust and use HTTPS for web services. Use SMB only on trusted networks. An HTTP connection does not encrypt this information in transit.

Komga and Kavita receive requests for books, images and reading progress. Kavita requires the account API key in page requests. SMB and WebDAV servers receive folder listings and download requests.

For an Incipit server the app sends requests to load books and pages, search and filter, save reading progress and history, and manage favorites, shelves, and preferences. It can refresh site names from other saved servers. The server can see your IP address and may log requests. If you use optional features such as Kindle linking or server administration, the settings and device details you submit go to that server and may be processed by services its operator has configured.

The server operator controls who can see shared shelves, how long server records are kept, and how to delete them. Contact the operator for access, correction, or deletion. The app does not send your reading data to a developer-operated analytics service or sell it.

## Your choices

Press and hold a local cover to delete the app’s copy and its reading data. This leaves the original file intact. Sign out of each server to remove its saved credentials from the Keychain. For an Incipit connection the app also requests that the server end the session. Signing out leaves your server account, shelves, and history intact. You can replace the last address on your next sign-in. Deleting the app removes its local settings. Sign out before deleting the app to clear the saved sessions.

For questions about the app, use [Incipit support](https://github.com/subdiox/incipit/issues). GitHub issues are public. Do not post credentials, private addresses, or reading records. External links open in your browser and are subject to the destination site's privacy policy.

---

## 日本語

最終更新日　2027年1月2日

Incipit は、端末内のファイルや自分で選んだサーバーの本を読める iPhone・iPad 用のリーダーです。ご自身のサーバーを使用する場合、開発者の subdiox がログイン情報、蔵書、読書履歴を受け取ることはありません。アプリに広告、第三者のアクセス解析、アプリをまたぐ追跡の機能はありません。

### 端末に保存する情報

アプリに本は含まれていません。アカウントなしでも本を読めます。「ファイル」、iCloud Drive、SMB、WebDAV から開いた本は、端末内のアプリ専用領域にコピーし、読書位置とお気に入りもここに保存します。アプリはこの本や読書履歴を書庫サーバーに送信しません。ファイル提供元や端末のバックアップ設定によっては端末以外にも保存されます。

表示設定と最後に接続したサーバーのアドレスは端末の設定に保存します。ログインした Incipit サーバーごとに、セッショントークン、有効期限、サーバーのアドレス、サイト名、ユーザー名を端末のキーチェーンに保存します。Incipit サーバーのパスワードは保存しません。Komga、Kavita、SMB、WebDAV には再接続できるよう、接続先とユーザー名、パスワードを端末のキーチェーンに保存します。閲覧中の書籍画像は一時的にメモリに保持します。

### サーバーに送信する情報

接続時に、指定したサーバーで認証します。信頼できるサーバーを選び、Web サービスには HTTPS を、SMB には信頼できるネットワークを使用してください。HTTP 接続では通信内容が暗号化されません。

Komga と Kavita には書籍や画像の取得、読書位置の同期に必要な情報を送ります。Kavita では画像の取得時にアカウントの API キーを送ります。SMB と WebDAV にはフォルダの一覧取得とファイルのダウンロードを要求します。

Incipit サーバーには、書籍やページの取得、検索、絞り込み、読書位置や履歴の保存、お気に入り、本棚、個人設定の管理に必要な情報を接続先へ送信します。保存した他のサーバーにも、サイト名を更新するために接続することがあります。接続先は IP アドレスを確認でき、通信を記録する場合があります。Kindle 連携やサーバー管理を使う場合は、入力した設定や端末情報をサーバーに送信し、管理者が設定した外部サービスが処理することがあります。

共有本棚の公開範囲やデータの保存期間、削除方法は、接続先の管理者が決めます。サーバー上のデータの照会、訂正、削除については、管理者にお問い合わせください。アプリは読書データを開発者の分析サービスへ送信したり、販売したりしません。

### ログアウトとお問い合わせ

端末内の本の表紙を長押しして削除すると、元のファイルはそのまま残り、アプリ内のコピーと読書データが消えます。サーバーごとにログアウトすると、該当する認証情報をキーチェーンから削除します。Incipit サーバーにはセッションの終了も要求します。サーバー上のアカウント、本棚、履歴は残ります。最後に接続したアドレスは、次のログイン時に変更できます。アプリを削除すると端末内の設定は消去されます。キーチェーンのセッション情報を消すには、アプリを削除する前に各サーバーからログアウトしてください。

アプリについては [Incipit のサポート窓口](https://github.com/subdiox/incipit/issues) までお問い合わせください。GitHub の投稿は公開されるため、認証情報、非公開のアドレス、読書履歴は書き込まないでください。外部リンクはブラウザで開き、リンク先のプライバシーポリシーが適用されます。
