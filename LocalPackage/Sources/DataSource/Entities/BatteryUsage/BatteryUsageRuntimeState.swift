/*
 BatteryUsageRuntimeState.swift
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

public struct ProcessIdentity: Hashable, Sendable {
    public let pid: Int32
    public let startAbstime: UInt64

    public init(pid: Int32, startAbstime: UInt64) {
        self.pid = pid
        self.startAbstime = startAbstime
    }
}

public struct BatteryUsageDeltaSlice: Sendable, Equatable {
    public let timestamp: Date
    public let durationSeconds: Double
    public let isOnBattery: Bool
    public let entries: [String: BatteryUsageBucketEntry]

    public init(
        timestamp: Date,
        durationSeconds: Double,
        isOnBattery: Bool,
        entries: [String: BatteryUsageBucketEntry]
    ) {
        self.timestamp = timestamp
        self.durationSeconds = durationSeconds
        self.isOnBattery = isOnBattery
        self.entries = entries
    }
}

public struct BatteryUsageRuntimeState: Sendable {
    public var hasLoadedHistory = false
    public var previousEnergyByProcess = [ProcessIdentity: UInt64]()
    public var lastSampleDate: Date?
    public var lastSaveDate: Date?
    public var liveSlices = [BatteryUsageDeltaSlice]()
    public var initialSnapshot = [ProcessEnergySample]()
    public var preventingSleepAppIDs = Set<String>()
    public var activeProcessCounts = [String: Int]()
    public var isOnBattery = false

    public init() {}
}
