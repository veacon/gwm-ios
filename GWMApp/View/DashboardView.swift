import SwiftUI

struct DashboardView: View {
    @ObservedObject var api: GwmAPI
    @State private var temperature = 24.0

    private var status: VehicleStatus? { api.status }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 14) {
                    header

                    if let status = status {
                        overviewCard(status)
                        if !status.openDoors.isEmpty || !status.openWindows.isEmpty {
                            warningCard(status)
                        }
                        tireCard(status)
                    } else {
                        Card("车况") {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text(api.busy ? "正在读取车况…" : "暂无数据，下拉刷新")
                                    .font(.system(size: 13))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }

                    lockCard
                    engineCard
                    climateCard
                    windowCard
                    findCard

                    if !api.errorText.isEmpty {
                        Text(api.errorText)
                            .font(.system(size: 12))
                            .foregroundColor(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                    }

                    Button {
                        Task { await api.logout() }
                    } label: {
                        Text("退出登录")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 4)

                    Spacer(minLength: 20)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(api.session?.carName ?? "长城车控")
                        .font(.system(size: 15, weight: .semibold))
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        Task { await api.reload() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(api.busy)
                }
            }
            .overlay(alignment: .bottom) {
                if !api.toast.isEmpty {
                    Text(api.toast)
                        .font(.system(size: 12))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Color.black.opacity(0.75)))
                        .padding(.bottom, 24)
                }
            }
        }
        .navigationViewStyle(.stack)
        .task {
            if api.status == nil {
                await api.reload()
            }
        }
    }

    // MARK: - 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(api.session?.carName ?? "我的车")
                    .font(.system(size: 22, weight: .bold))
                Spacer()
                if let locked = status?.locked ?? nil {
                    Label(locked ? "已上锁" : "未上锁",
                          systemImage: locked ? "lock.fill" : "lock.open.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(locked ? .green : .orange)
                }
            }
            HStack(spacing: 8) {
                if let plate = api.session?.plate, !plate.isEmpty {
                    Text(plate)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.accentColor.opacity(0.15)))
                        .foregroundColor(.accentColor)
                }
                if let updated = status?.updated {
                    Text("更新于 " + updated.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 车况卡片

    private func overviewCard(_ status: VehicleStatus) -> some View {
        Card("车况") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8),
                                GridItem(.flexible(), spacing: 8),
                                GridItem(.flexible(), spacing: 8)],
                      spacing: 8) {
                StatTile(title: "总里程", value: status.mileage ?? "--")
                StatTile(title: "续航", value: status.range ?? "--")
                StatTile(title: "油量", value: status.fuelVolume ?? "--")
                StatTile(title: "电量", value: status.evPercent ?? "--", highlight: true)
                StatTile(title: "发动机", value: status.engineText)
                StatTile(title: "空调", value: status.acOn == true ? "开启" : "关闭")
                StatTile(title: "车厢温度", value: status.cabinTemp ?? "--")
                StatTile(title: "车门", value: status.openDoors.isEmpty ? "全关" : "\(status.openDoors.count) 处开启")
                StatTile(title: "车窗", value: status.openWindows.isEmpty ? "全关" : "\(status.openWindows.count) 处开启")
            }
        }
    }

    private func warningCard(_ status: VehicleStatus) -> some View {
        Card("未关闭") {
            VStack(alignment: .leading, spacing: 6) {
                if !status.openDoors.isEmpty {
                    Label(status.openDoors.joined(separator: " · "), systemImage: "door.left.hand.open")
                        .font(.system(size: 13))
                        .foregroundColor(.orange)
                }
                if !status.openWindows.isEmpty {
                    Label(status.openWindows.joined(separator: " · "), systemImage: "rectangle.split.3x1")
                        .font(.system(size: 13))
                        .foregroundColor(.orange)
                }
            }
        }
    }

    private func tireCard(_ status: VehicleStatus) -> some View {
        Card("胎压") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8),
                                GridItem(.flexible(), spacing: 8)],
                      spacing: 8) {
                ForEach(status.tires, id: \.title) { tire in
                    HStack {
                        Text(tire.title)
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        Spacer()
                        Text(tire.pressure)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                        Text(tire.temperature)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(.tertiarySystemBackground))
                    )
                }
            }
        }
    }

    // MARK: - 控制卡片

    private var lockCard: some View {
        Card("门锁") {
            HStack(spacing: 10) {
                ActionButton(title: "解锁", symbol: "lock.open.fill", tint: .orange, disabled: api.busy) {
                    send(VehicleControl(title: "解锁", type: "VEHICLE_UNLOCK", body: nil, symbol: "lock.open.fill"))
                }
                ActionButton(title: "锁车", symbol: "lock.fill", tint: .green, disabled: api.busy) {
                    send(VehicleControl(title: "锁车", type: "VEHICLE_LOCK", body: nil, symbol: "lock.fill"))
                }
            }
        }
    }

    private var engineCard: some View {
        Card("发动机") {
            HStack(spacing: 10) {
                ActionButton(title: "远程启动 15 分钟", symbol: "car.fill", tint: .blue, disabled: api.busy) {
                    send(VehicleControl(title: "远程启动", type: "ENGINE_START",
                                        body: .obj([("operationTime", .i(900))]),
                                        symbol: "car.fill"))
                }
                ActionButton(title: "熄火", symbol: "power", tint: .red, disabled: api.busy) {
                    send(VehicleControl(title: "熄火", type: "ENGINE_STOP", body: nil, symbol: "power"))
                }
            }
        }
    }

    private var climateCard: some View {
        Card("空调") {
            VStack(spacing: 10) {
                HStack {
                    Text("目标温度")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                    Spacer()
                    Stepper("", value: $temperature, in: 16...32, step: 1)
                        .labelsHidden()
                    Text("\(Int(temperature)) ℃")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .frame(width: 54, alignment: .trailing)
                }
                HStack(spacing: 10) {
                    ActionButton(title: "开空调", symbol: "snowflake", tint: .cyan, disabled: api.busy) {
                        send(VehicleControl(title: "开空调", type: "AIR_CONDITIONER_START",
                                            body: .obj([("allowStartEng", .i(1)),
                                                        ("operationTime", .i(900)),
                                                        ("temperature", .d(temperature))]),
                                            symbol: "snowflake"))
                    }
                    ActionButton(title: "关空调", symbol: "wind", tint: .gray, disabled: api.busy) {
                        send(VehicleControl(title: "关空调", type: "AIR_CONDITIONER_STOP", body: nil, symbol: "wind"))
                    }
                }
            }
        }
    }

    private var windowCard: some View {
        Card("车窗 / 天窗") {
            HStack(spacing: 10) {
                ActionButton(title: "关闭全车窗", symbol: "arrow.down.to.line", tint: .indigo, disabled: api.busy) {
                    send(VehicleControl(title: "关全车窗", type: "WINDOW_CLOSE",
                                        body: .obj([("leftFront", .i(0)), ("leftBack", .i(0)),
                                                    ("rightFront", .i(0)), ("rightBack", .i(0))]),
                                        symbol: "arrow.down.to.line"))
                }
                ActionButton(title: "关闭天窗", symbol: "sun.max", tint: .indigo, disabled: api.busy) {
                    send(VehicleControl(title: "关天窗", type: "SKYLIGNT_CLOSE",
                                        body: .obj([("skyLight", .i(0))]),
                                        symbol: "sun.max"))
                }
            }
        }
    }

    private var findCard: some View {
        Card("找车") {
            HStack(spacing: 10) {
                ActionButton(title: "鸣笛", symbol: "speaker.wave.2.fill", tint: .pink, disabled: api.busy) {
                    send(VehicleControl(title: "鸣笛", type: "WHISTLE", body: nil, symbol: "speaker.wave.2.fill", timely: true))
                }
                ActionButton(title: "闪灯", symbol: "light.max", tint: .pink, disabled: api.busy) {
                    send(VehicleControl(title: "闪灯", type: "FLASH", body: nil, symbol: "light.max", timely: true))
                }
                ActionButton(title: "鸣笛闪灯", symbol: "bell.fill", tint: .pink, disabled: api.busy) {
                    send(VehicleControl(title: "鸣笛闪灯", type: "WHISTLE_FLASH", body: nil,
                                        symbol: "bell.fill", timely: true))
                }
            }
        }
    }

    private func send(_ control: VehicleControl) {
        Task { await api.run(control) }
    }
}
