/*
 AppBatteryUsageStore.swift
 Model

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

import DataSource
import Foundation
import Observation

@MainActor @Observable
public final class AppBatteryUsageStore: Composable {
    private static let collapsedLimit = 5
    private static let expandedLimit = 12

    private let appStateClient: AppStateClient
    private let userDefaultsRepository: UserDefaultsRepository
    private let batteryUsageService: BatteryUsageService

    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var configurationTask: Task<Void, Never>?

    public var isEnabled: Bool
    public var timeRange: BatteryUsageTimeRange
    public var powerFilter: BatteryUsagePowerFilter
    public var isExpanded: Bool
    public var report: BatteryUsageReport
    public let action: (Action) async -> Void

    public var visibleItems: [AppBatteryUsage] {
        let limit = isExpanded ? Self.expandedLimit : Self.collapsedLimit
        return Array(report.items.prefix(limit))
    }

    public var canToggleExpand: Bool {
        report.items.count > Self.collapsedLimit
    }

    public var hiddenItemCount: Int {
        max(.zero, min(report.items.count, Self.expandedLimit) - Self.collapsedLimit)
    }

    public var maxItemPercentage: Double {
        report.items.first?.percentage ?? 100.0
    }

    public init(
        _ appDependencies: AppDependencies,
        isEnabled: Bool? = nil,
        timeRange: BatteryUsageTimeRange? = nil,
        powerFilter: BatteryUsagePowerFilter? = nil,
        isExpanded: Bool = false,
        report: BatteryUsageReport = .empty,
        action: @escaping (Action) async -> Void = { _ in }
    ) {
        self.appStateClient = appDependencies.appStateClient
        self.userDefaultsRepository = .init(appDependencies.userDefaultsClient)
        self.batteryUsageService = .init(appDependencies)
        self.isEnabled = isEnabled ?? userDefaultsRepository.monitorsAppBatteryUsage
        self.timeRange = timeRange ?? userDefaultsRepository.batteryUsageTimeRange
        self.powerFilter = powerFilter ?? userDefaultsRepository.batteryUsagePowerFilter
        self.isExpanded = isExpanded
        self.report = report
        self.action = action
    }

    public func reduce(_ action: Action) async {
        switch action {
        case .viewAppeared:
            isEnabled = userDefaultsRepository.monitorsAppBatteryUsage
            refreshReport()
            updatesTask?.cancel()
            updatesTask = Task.immediate { [weak self, appStateClient] in
                let stream = appStateClient.withLock(\.batteryUsageUpdates.stream)
                for await _ in stream {
                    self?.refreshReport()
                }
            }
            configurationTask?.cancel()
            configurationTask = Task.immediate { [weak self, appStateClient] in
                let stream = appStateClient.withLock(\.systemMetricsConfigurationChanges.stream)
                for await _ in stream {
                    self?.refreshConfiguration()
                }
            }

        case .viewDisappeared:
            updatesTask?.cancel()
            updatesTask = nil
            configurationTask?.cancel()
            configurationTask = nil

        case let .timeRangeSelected(newTimeRange):
            timeRange = newTimeRange
            userDefaultsRepository.batteryUsageTimeRange = newTimeRange
            refreshReport()

        case let .powerFilterSelected(newPowerFilter):
            powerFilter = newPowerFilter
            userDefaultsRepository.batteryUsagePowerFilter = newPowerFilter
            refreshReport()

        case .expandToggleButtonTapped:
            isExpanded.toggle()

        case .resetHistoryButtonTapped:
            batteryUsageService.clearHistory()
            refreshReport()
        }
    }

    private func refreshConfiguration() {
        isEnabled = userDefaultsRepository.monitorsAppBatteryUsage
        refreshReport()
    }

    private func refreshReport() {
        guard isEnabled else {
            report = .empty
            return
        }
        report = batteryUsageService.report(timeRange: timeRange, powerFilter: powerFilter)
    }

    public enum Action: Sendable {
        case viewAppeared
        case viewDisappeared
        case timeRangeSelected(BatteryUsageTimeRange)
        case powerFilterSelected(BatteryUsagePowerFilter)
        case expandToggleButtonTapped
        case resetHistoryButtonTapped
    }
}
