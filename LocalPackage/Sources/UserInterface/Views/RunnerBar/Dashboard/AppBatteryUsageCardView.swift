/*
 AppBatteryUsageCardView.swift
 UserInterface

 Copyright 2026 Kyome22 (Takuto Nakamura)

 Licensed under the Apache License, Version 2.0 (the "License");
 you may not use this file except in compliance with the License.
 You may obtain a copy of the License at

 http://www.apache.org/licenses/LICENSE-2.0

 Unless required by applicable law or agreed to in writing, software
 distributed under the License is distributed on an "AS IS" BASIS,
 WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 See the License for the specific language governing permissions and
 limitations under the License.
 */

import AppKit
import DataSource
import Model
import SwiftUI

struct AppBatteryUsageCardView: View {
    @StateObject var store: AppBatteryUsageStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            headerView
            controlsView
            contentView
            footerView
        }
        .frame(minWidth: 268, maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(.fill.quaternary, in: .rect(cornerRadius: 12))
        .task {
            await store.send(.viewAppeared)
        }
        .onDisappear {
            Task {
                await store.send(.viewDisappeared)
            }
        }
    }

    private var headerView: some View {
        HStack(spacing: 8) {
            Image(systemName: store.report.isOnBattery ? "battery.75percent" : "battery.100percent.bolt")
                .resizable()
                .scaledToFit()
                .frame(width: 18, height: 18)
                .foregroundStyle(store.report.isOnBattery ? .green : .secondary)
            Text("appBatteryUsage", tableName: "BatteryUsage", bundle: .module)
                .fontWeight(.medium)
            Spacer(minLength: 4)
            if store.report.totalAverageWatts >= 0.05 {
                Text(verbatim: formattedWatts(store.report.totalAverageWatts))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Text(
                store.report.isOnBattery ? "powerStateBattery" : "powerStateAC",
                tableName: "BatteryUsage",
                bundle: .module
            )
                .font(.caption2)
                .fontWeight(.medium)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    (store.report.isOnBattery ? Color.green : Color.secondary).opacity(0.18),
                    in: Capsule()
                )
                .foregroundStyle(store.report.isOnBattery ? .green : .secondary)
        }
    }

    private var controlsView: some View {
        VStack(spacing: 6) {
            Picker(selection: Binding<BatteryUsageTimeRange>(
                get: { store.timeRange },
                asyncSet: { await store.send(.timeRangeSelected($0)) }
            )) {
                ForEach(BatteryUsageTimeRange.allCases) { range in
                    Text(timeRangeKey(for: range), tableName: "BatteryUsage", bundle: .module)
                        .tag(range)
                }
            } label: {
                EmptyView()
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)

            HStack(spacing: 6) {
                Picker(selection: Binding<BatteryUsagePowerFilter>(
                    get: { store.powerFilter },
                    asyncSet: { await store.send(.powerFilterSelected($0)) }
                )) {
                    ForEach(BatteryUsagePowerFilter.allCases) { filter in
                        Text(powerFilterKey(for: filter), tableName: "BatteryUsage", bundle: .module)
                            .tag(filter)
                    }
                } label: {
                    EmptyView()
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.mini)
                .frame(maxWidth: 140)

                Spacer(minLength: 4)

                Text(statusSummaryText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    @ViewBuilder
    private var contentView: some View {
        if store.visibleItems.isEmpty {
            Text(emptyStateKey, tableName: "BatteryUsage", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 12)
        } else if store.isExpanded {
            ScrollView {
                appRowsView
            }
            .frame(maxHeight: 230)
        } else {
            appRowsView
        }
    }

    private var appRowsView: some View {
        VStack(spacing: 7) {
            ForEach(store.visibleItems) { item in
                AppBatteryUsageRowView(
                    item: item,
                    isOnBattery: store.report.isOnBattery
                )
            }
        }
    }

    private var footerView: some View {
        HStack {
            if store.canToggleExpand {
                Button {
                    Task {
                        await store.send(.expandToggleButtonTapped)
                    }
                } label: {
                    if store.isExpanded {
                        Text("showLessApps", tableName: "BatteryUsage", bundle: .module)
                    } else {
                        Text("showMoreApps\(store.hiddenItemCount)", tableName: "BatteryUsage", bundle: .module)
                    }
                }
                .buttonStyle(.plain)
                .font(.caption2)
                .foregroundStyle(Color.accentColor)
            }
            Spacer()
            Button {
                Task {
                    await store.send(.resetHistoryButtonTapped)
                }
            } label: {
                Label {
                    Text("resetBatteryUsageHistory", tableName: "BatteryUsage", bundle: .module)
                } icon: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .labelStyle(.titleAndIcon)
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    private var emptyStateKey: LocalizedStringKey {
        switch store.powerFilter {
        case .all: "batteryUsageCollecting"
        case .batteryOnly: "batteryUsageNoBatteryData"
        }
    }

    private var statusSummaryText: String {
        if store.report.isEstimatedSnapshot {
            return String(localized: "batteryUsageSessionEstimate", table: "BatteryUsage", bundle: .module)
        }
        let seconds = Int(store.report.trackedDurationSeconds.rounded())
        guard seconds > .zero else {
            return ""
        }
        let formattedDuration: String
        if seconds < 60 {
            formattedDuration = String(localized: "durationSeconds\(seconds)", table: "BatteryUsage", bundle: .module)
        } else if seconds < 3_600 {
            let minutes = seconds / 60
            formattedDuration = String(localized: "durationMinutes\(minutes)", table: "BatteryUsage", bundle: .module)
        } else {
            let hours = seconds / 3_600
            let minutes = (seconds % 3_600) / 60
            formattedDuration = String(
                localized: "durationHoursMinutes\(hours)\(minutes)",
                table: "BatteryUsage",
                bundle: .module
            )
        }
        return String(localized: "batteryUsageTracked\(formattedDuration)", table: "BatteryUsage", bundle: .module)
    }

    private func timeRangeKey(for range: BatteryUsageTimeRange) -> LocalizedStringKey {
        switch range {
        case .live: "batteryRangeLive"
        case .oneHour: "batteryRangeOneHour"
        case .twelveHours: "batteryRangeTwelveHours"
        case .twentyFourHours: "batteryRangeTwentyFourHours"
        }
    }

    private func powerFilterKey(for filter: BatteryUsagePowerFilter) -> LocalizedStringKey {
        switch filter {
        case .all: "batteryFilterAll"
        case .batteryOnly: "batteryFilterBatteryOnly"
        }
    }

    private func formattedWatts(_ watts: Double) -> String {
        String(format: "%.1f W", watts)
    }
}

private struct AppBatteryUsageRowView: View {
    var item: AppBatteryUsage
    var isOnBattery: Bool

    private var barColor: Color {
        if item.percentage >= 35 {
            return .orange
        }
        return isOnBattery ? .green : .accentColor
    }

    private var formattedPercentage: String {
        if item.percentage >= 10 {
            String(format: "%.0f%%", item.percentage)
        } else if item.percentage >= 0.1 {
            String(format: "%.1f%%", item.percentage)
        } else {
            "<0.1%"
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            appIconView
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(verbatim: item.displayName)
                        .font(.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if item.isPreventingSleep {
                        Image(systemName: "moon.zzz.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.orange)
                            .help(Text("preventingSleep", tableName: "BatteryUsage", bundle: .module))
                    }
                    Spacer(minLength: 4)
                    if item.averageWatts >= 0.05 {
                        Text(verbatim: String(format: "%.1fW", item.averageWatts))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Text(verbatim: formattedPercentage)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .frame(minWidth: 36, alignment: .trailing)
                }
                GeometryReader { proxy in
                    let fillWidth = max(3, proxy.size.width * min(1, max(0, item.percentage / 100)))
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.quaternary)
                        Capsule()
                            .fill(barColor)
                            .frame(width: fillWidth)
                    }
                }
                .frame(height: 5)
            }
        }
    }

    @ViewBuilder
    private var appIconView: some View {
        if let icon = AppIconCache.shared.icon(for: item.bundlePath) {
            Image(nsImage: icon)
                .resizable()
                .scaledToFit()
                .frame(width: 20, height: 20)
        } else {
            Image(systemName: item.id.hasPrefix("xpc:") ? "gearshape.fill" : "terminal.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 16, height: 16)
                .padding(2)
                .foregroundStyle(.secondary)
        }
    }
}

@MainActor
private final class AppIconCache {
    static let shared = AppIconCache()
    private var icons = [String: NSImage]()

    func icon(for bundlePath: String?) -> NSImage? {
        guard let bundlePath else {
            return nil
        }
        if let cached = icons[bundlePath] {
            return cached
        }
        guard FileManager.default.fileExists(atPath: bundlePath) else {
            return nil
        }
        let icon = NSWorkspace.shared.icon(forFile: bundlePath)
        icon.size = NSSize(width: 20, height: 20)
        icons[bundlePath] = icon
        return icon
    }
}

extension AppBatteryUsageStore: ObservableObject {}
