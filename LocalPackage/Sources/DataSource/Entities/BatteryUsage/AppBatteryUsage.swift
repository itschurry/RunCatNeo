/*
 AppBatteryUsage.swift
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

public struct AppBatteryUsage: Sendable, Equatable, Identifiable {
    public let id: String
    public let displayName: String
    public let bundlePath: String?
    public let percentage: Double
    public let energyJoules: Double
    public let averageWatts: Double
    public let isPreventingSleep: Bool
    public let processCount: Int

    public init(
        id: String,
        displayName: String,
        bundlePath: String?,
        percentage: Double,
        energyJoules: Double,
        averageWatts: Double,
        isPreventingSleep: Bool = false,
        processCount: Int = 1
    ) {
        self.id = id
        self.displayName = displayName
        self.bundlePath = bundlePath
        self.percentage = percentage
        self.energyJoules = energyJoules
        self.averageWatts = averageWatts
        self.isPreventingSleep = isPreventingSleep
        self.processCount = processCount
    }
}
