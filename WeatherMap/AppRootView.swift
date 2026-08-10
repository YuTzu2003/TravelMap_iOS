import SwiftUI // 提供登入流程、帳號設定與主分頁介面。

// MARK: - App 根畫面、帳號與登入

struct AppRootView: View {
    @EnvironmentObject private var session: AuthSession
    var body: some View {
        if session.isAuthenticated {
            TabView {
                ContentView().tabItem { Label("天氣地圖", systemImage: "map") }
                NavigationStack { TripsView() }.tabItem { Label("我的旅程", systemImage: "suitcase.rolling") }
                TravelAssistantView().tabItem { Label("旅行小助手", systemImage: "wand.and.stars") }
                NavigationStack { AccountView() }.tabItem { Label("帳號", systemImage: "person.crop.circle") }
            }
        } else {
            AuthView()
        }
    }
}

private struct AccountView: View {
    @EnvironmentObject private var session: AuthSession
    @AppStorage("app_language") private var languageRawValue = AppLanguage.traditionalChinese.rawValue
    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var confirmation = ""
    @State private var isSaving = false
    @State private var message: String?
    @State private var passwordChanged = false

    var body: some View {
        Form {
            Section("個人資料") {
                if !session.displayName.isEmpty { LabeledContent("使用者", value: session.displayName) }
                if !session.username.isEmpty { LabeledContent("帳號", value: session.username) }
            }
            Section("顯示設定") {
                Picker("語言", selection: $languageRawValue) {
                    Text("繁體中文").tag(AppLanguage.traditionalChinese.rawValue)
                    Text("English").tag(AppLanguage.english.rawValue)
                }
                .onChange(of: languageRawValue) { _, value in
                    guard let language = AppLanguage(rawValue: value) else { return }
                    NotificationCenter.default.post(name: .appLanguageChanged, object: language)
                }
            }
            Section("修改密碼") {
                SecureField("目前密碼", text: $currentPassword).textContentType(.password)
                SecureField("新密碼（至少 8 碼）", text: $newPassword).textContentType(.newPassword)
                SecureField("再次輸入新密碼", text: $confirmation).textContentType(.newPassword)
                Button { Task { await changePassword() } } label: {
                    HStack { if isSaving { ProgressView() }; Text("儲存新密碼") }
                }.disabled(!canSavePassword || isSaving)
                if let message { Text(message).font(.footnote).foregroundStyle(passwordChanged ? .green : .red) }
            }
            Section { Button("登出", role: .destructive) { Task { await session.logout() } } }
        }
        .navigationTitle("帳號")
        .task { await session.refreshProfile() }
    }

    private var canSavePassword: Bool {
        !currentPassword.isEmpty && newPassword.count >= 8 && newPassword == confirmation
    }

    private func changePassword() async {
        isSaving = true; message = nil; passwordChanged = false
        defer { isSaving = false }
        do {
            try await TravelAPI.shared.send("users/me/password", method: "PUT", body: ["current_password": currentPassword, "new_password": newPassword])
            currentPassword = ""; newPassword = ""; confirmation = ""
            passwordChanged = true; message = "密碼已更新"
        } catch {
            message = error.localizedDescription
        }
    }
}

extension Notification.Name {
    static let appLanguageChanged = Notification.Name("appLanguageChanged")
}

private struct AuthView: View {
    @EnvironmentObject private var session: AuthSession
    @State private var registerMode = false
    @State private var username = ""
    @State private var password = ""
    @State private var displayName = ""
    @State private var message: String?
    @State private var loading = false
    private let brand = Color(red: 0.02, green: 0.40, blue: 0.27)
    var body: some View {
        ZStack {
            LinearGradient(colors: [brand.opacity(0.16), Color(uiColor: .systemBackground), Color.blue.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 26) {
                    VStack(spacing: 12) {
                        Image(systemName: "map.fill").font(.system(size: 54)).symbolRenderingMode(.palette).foregroundStyle(.black, .blue).padding(18).background(.white.opacity(0.9), in: Circle()).shadow(color: .black.opacity(0.12), radius: 18, y: 8)
                        Text("TravelMap").font(.system(size: 36, weight: .black, design: .rounded))
                    }.padding(.top, 36)
                    VStack(spacing: 18) {
                        Picker("模式", selection: $registerMode) { Text("登入").tag(false); Text("建立帳號").tag(true) }.pickerStyle(.segmented)
                        if registerMode { authField("顯示名稱", icon: "person.text.rectangle", text: $displayName) }
                        authField("自訂帳號", icon: "person", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled()
                        HStack(spacing: 12) { Image(systemName: "lock").foregroundStyle(brand).frame(width: 24); SecureField("密碼（至少 8 碼）", text: $password).textContentType(registerMode ? .newPassword : .password).submitLabel(.go).onSubmit { submit() } }.padding(15).background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                        Button { submit() } label: {
                            HStack { if loading { ProgressView().tint(.white) }; Text(registerMode ? "建立帳號並開始規劃" : "登入 TravelMap").fontWeight(.bold); Image(systemName: "arrow.right") }.frame(maxWidth: .infinity).padding(.vertical, 15)
                        }.buttonStyle(.plain).foregroundStyle(.white).background(brand.gradient, in: RoundedRectangle(cornerRadius: 15)).disabled(!canSubmit || loading).opacity(canSubmit ? 1 : 0.5)
                        if let message { Label(message, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading).padding(12).background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 10)) }
                    }.padding(22).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26)).overlay { RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.7)) }.shadow(color: .black.opacity(0.08), radius: 24, y: 12)
                    Text("登入後即可建立多日旅程、搜尋 Apple 地圖地點並查看路線與天氣建議。 ").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal)
                }.padding(.horizontal, 24).padding(.bottom, 30)
            }
        }
    }
    private var canSubmit: Bool { username.count >= 3 && password.count >= 8 && (!registerMode || !displayName.trimmingCharacters(in: .whitespaces).isEmpty) }
    private func authField(_ title: String, icon: String, text: Binding<String>) -> some View { HStack(spacing: 12) { Image(systemName: icon).foregroundStyle(brand).frame(width: 24); TextField(title, text: text).textContentType(title == "顯示名稱" ? .name : .username).submitLabel(.next) }.padding(15).background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14)) }
    private func submit() { message = nil; Task { registerMode ? await register() : await login() } }
    private func register() async {
        loading = true; defer { loading = false }
        do {
            let body = ["username": username, "password": password, "display_name": displayName]
            let response: AuthResponse = try await TravelAPI.shared.request("auth/register", method: "POST", body: body, authenticated: false)
            await session.accept(response)
        } catch { message = error.localizedDescription }
    }
    private func login() async {
        loading = true; defer { loading = false }
        do {
            let response: AuthResponse = try await TravelAPI.shared.request("auth/login", method: "POST", body: ["username": username, "password": password], authenticated: false)
            await session.accept(response)
        } catch { message = error.localizedDescription }
    }
}
