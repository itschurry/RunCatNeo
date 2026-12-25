/*
 BatteryUsageReport.swift
 DataSource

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

import Foundation

public struct BatteryUsageReport: Sendable, Equatable {
    public let items: [AppBatteryUsage]
    public let totalEnergyJoules: Double
    public let totalAverageWatts: Double
    public let trackedDurationSeconds: Double
    public let isOnBattery: Bool
    public let isEstimatedSnapshot: Bool

    public init(
        items: [AppBatteryUsage] = [],
        totalEnergyJoules: Double = .zero,
        totalAverageWatts: Double = .zero,
        trackedDurationSeconds: Double = .zero,
        isOnBattery: Bool = false,
        isEstimatedSnapshot: Bool = false
    ) {
        self.items = items
        self.totalEnergyJoules = totalEnergyJoules
        self.totalAverageWatts = totalAverageWatts
        self.trackedDurationSeconds = trackedDurationSeconds
        self.isOnBattery = isOnBattery
        self.isEstimatedSnapshot = isEstimatedSnapshot
    }

    public static let empty = Self()
}
