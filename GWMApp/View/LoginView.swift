import SwiftUI

struct LoginView: View {
    @ObservedObject var api: GwmAPI
    @State private var phone = ""
    @State private var code = ""
    @State private var sending = false
    @State private var info = ""
    @State private var showImport = false

    private var canSend: Bool {
        phone.count == 11 && !sending
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.08, blue: 0.14),
                                    Color(red: 0.09, green: 0.12, blue: 0.20)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 16) {
                Spacer().frame(height: 40)

                Text("长城车控")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(.white)
                Text("个人自用版 · 车况 / 远控")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.55))

                Spacer().frame(height: 16)

                TextField("手机号", text: $phone)
                    .keyboardType(.numberPad)
                    .textContentType(.telephoneNumber)
                    .padding(14)
                    .background(fieldBackground)
                    .foregroundColor(.white)

                HStack(spacing: 10) {
                    TextField("短信验证码", text: $code)
                        .keyboardType(.numberPad)
                        .padding(14)
                        .background(fieldBackground)
                        .foregroundColor(.white)

                    Button {
                        Task { await requestCode() }
                    } label: {
                        Text(sending ? "发送中" : "获取验证码")
                            .font(.system(size: 13, weight: .medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 14)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.white.opacity(canSend ? 0.16 : 0.08))
                            )
                            .foregroundColor(.white.opacity(canSend ? 1 : 0.4))
                    }
                    .disabled(!canSend)
                }

                Button {
                    Task { await doLogin() }
                } label: {
                    HStack {
                        if api.busy { ProgressView().progressViewStyle(.circular).tint(.black) }
                        Text(api.busy ? "登录中…" : "登录")
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                    .foregroundColor(.black)
                }
                .disabled(phone.count != 11 || code.isEmpty || api.busy)
                .opacity(phone.count == 11 && !code.isEmpty ? 1 : 0.5)

                if !info.isEmpty {
                    Text(info)
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.7))
                }

                if !api.errorText.isEmpty {
                    Text(api.errorText)
                        .font(.system(size: 12))
                        .foregroundColor(Color(red: 1, green: 0.45, blue: 0.45))
                }

                Spacer()

                Button {
                    showImport = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.down")
                        Text("导入官方 App 登录态（推荐）")
                    }
                    .font(.system(size: 14, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.white.opacity(0.12))
                    )
                    .foregroundColor(.white)
                }

                Text("导入不会产生新的设备登录，风控风险最低；短信登录会让服务端看到一台新设备。")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.4))
                    .frame(maxWidth: .infinity, alignment: .leading)

                Spacer()

                VStack(alignment: .leading, spacing: 4) {
                    Text("仅本机保存登录态 · 不经过任何第三方服务器")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.35))
                    Text(Crypto.selfTest() ? "签名自检通过" : "签名自检异常，请勿使用")
                        .font(.system(size: 11))
                        .foregroundColor(Crypto.selfTest() ? .green.opacity(0.7) : .red)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .sheet(isPresented: $showImport) {
            SessionImportView(api: api)
        }
    }

    private var fieldBackground: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.white.opacity(0.08))
    }

    @MainActor
    private func requestCode() async {
        sending = true
        info = ""
        api.errorText = ""
        defer { sending = false }
        do {
            try await api.sendSms(phone: phone)
            info = "验证码已发送，请查收短信"
        } catch {
            api.errorText = error.localizedDescription
        }
    }

    @MainActor
    private func doLogin() async {
        api.errorText = ""
        info = ""
        do {
            try await api.login(phone: phone, code: code)
        } catch {
            api.errorText = error.localizedDescription
        }
    }
}
