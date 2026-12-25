/*
 BatteryUsageHistory.swift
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

public struct BatteryUsageBucketEntry: Codable, Sendable, Equatable {
    public var displayName: String
    public var bundlePath: String?
    public var energyJoules: Double

    public init(
        displayName: String,
        bundlePath: String?,
        energyJoules: Double
    ) {
        self.displayName = displayName
        self.bundlePath = bundlePath
        self.energyJoules = energyJoules
    }
}

public struct BatteryUsageBucket: Codable, Sendable, Equatable {
    public let timestamp: TimeInterval
    public var durationSeconds: Double
    public var isOnBattery: Bool
    public var entries: [String: BatteryUsageBucketEntry]

    public init(
        timestamp: TimeInterval,
        durationSeconds: Double = .zero,
        isOnBattery: Bool,
        entries: [String: BatteryUsageBucketEntry] = [:]
    ) {
        self.timestamp = timestamp
        self.durationSeconds = durationSeconds
        self.isOnBattery = isOnBattery
        self.entries = entries
    }
}

public struct BatteryUsageHistory: Codable, Sendable, Equatable {
    public static let bucketIntervalSeconds = 60.0
    public static let retentionSeconds = 86_400.0

    public var buckets: [BatteryUsageBucket]

    public init(buckets: [BatteryUsageBucket] = []) {
        self.buckets = buckets
    }
}
