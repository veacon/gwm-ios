import SwiftUI
import UIKit

struct SessionImportView: View {
    @ObservedObject var api: GwmAPI
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var message = ""
    @State private var working = false

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                Text("粘贴 PC 上生成的会话文本。导入后沿用官方 App 的 deviceId，不会产生新的设备登录事件。")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                TextEditor(text: $text)
                    .font(.system(size: 11, design: .monospaced))
                    .disableAutocorrection(true)
                    .autocapitalization(.none)
                    .frame(maxWidth: .infinity, minHeight: 260)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(.secondarySystemBackground))
                    )

                if !message.isEmpty {
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundColor(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button {
                    Task { await connect() }
                } label: {
                    HStack(spacing: 8) {
                        if working {
                            ProgressView().progressViewStyle(.circular).tint(.white)
                        }
                        Text(working ? "正在连接…" : "连接并读取车况")
                            .font(.system(size: 16, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.black))
                    .foregroundColor(.white)
                }
                .disabled(working || text.isEmpty)

                Button("从剪贴板粘贴") {
                    if let value = UIPasteboard.general.string {
                        text = value
                    }
                }
                .font(.system(size: 13))

                Spacer()
            }
            .padding(16)
            .navigationTitle("导入登录态")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    @MainActor
    private func connect() async {
        working = true
        message = ""
        defer { working = false }
        do {
            try await api.applyImported(text.trimmingCharacters(in: .whitespacesAndNewlines))
            dismiss()
        } catch {
            message = error.localizedDescription
        }
    }
}
