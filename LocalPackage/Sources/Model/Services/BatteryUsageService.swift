/*
 BatteryUsageService.swift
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
import SystemInfoKit

public struct BatteryUsageService: Sendable {
    private static let maxElapsedSeconds = 300.0
    private static let saveIntervalSeconds = 60.0
    private static let nanojoulesPerJoule = 1_000_000_000.0
    private static let maxReportedApps = 20

    private let appStateClient: AppStateClient
    private let dateClient: DateClient
    private let processEnergyClient: ProcessEnergyClient
    private let applicationSupportRepository: ApplicationSupportRepository
    private let userDefaultsRepository: UserDefaultsRepository

    public init(_ appDependencies: AppDependencies) {
        self.appStateClient = appDependencies.appStateClient
        self.dateClient = appDependencies.dateClient
        self.processEnergyClient = appDependencies.processEnergyClient
        self.applicationSupportRepository = .init(appDependencies.dataClient, appDependencies.fileManagerClient)
        self.userDefaultsRepository = .init(appDependencies.userDefaultsClient)
    }

    public func setup() {
        let loadedHistory = applicationSupportRepository.loadBatteryUsageHistory()
        let now = dateClient.now()
        let cutoff = now.timeIntervalSince1970 - BatteryUsageHistory.retentionSeconds
        let prunedBuckets = loadedHistory.buckets.filter { $0.timestamp >= cutoff }
        appStateClient.withLock { state in
            state.batteryUsageHistory = BatteryUsageHistory(buckets: prunedBuckets)
            state.batteryUsageRuntimeState.hasLoadedHistory = true
        }
        recordSample(from: nil)
    }

    public func recordSample(from batteryInfo: BatteryInfo?) {
        guard userDefaultsRepository.monitorsAppBatteryUsage else {
            return
        }
        let samples = processEnergyClient.sampleProcesses()
        let now = dateClient.now()
        let historyToSave: BatteryUsageHistory? = appStateClient.withLock { state in
            let isOnBattery: Bool = if let batteryInfo {
                batteryInfo.isInstalled && batteryInfo.adapterName == nil && !batteryInfo.isCharging
            } else {
                state.batteryUsageRuntimeState.isOnBattery
            }
            state.batteryUsageRuntimeState.isOnBattery = isOnBattery

            let usesNanojoules = samples.contains { $0.netEnergyNanojoules > .zero }
            var currentEnergyByProcess = [ProcessIdentity: UInt64]()
            currentEnergyByProcess.reserveCapacity(samples.count)
            var preventingSleepAppIDs = Set<String>()
            var activeProcessCounts = [String: Int]()

            let previousEnergyByProcess = state.batteryUsageRuntimeState.previousEnergyByProcess
            let lastSampleDate = state.batteryUsageRuntimeState.lastSampleDate
            let elapsed = lastSampleDate.map { now.timeIntervalSince($0) } ?? .zero
            let canRecordDelta = lastSampleDate != nil && elapsed > .zero && elapsed <= Self.maxElapsedSeconds

            var deltaEntries = [String: BatteryUsageBucketEntry]()
            for sample in samples {
                let identity = ProcessIdentity(pid: sample.pid, startAbstime: sample.startAbstime)
                let metricValue = usesNanojoules ? sample.netEnergyNanojoules : sample.cpuTimeNanoseconds
                currentEnergyByProcess[identity] = metricValue

                let group = Self.resolveAppGroup(from: sample.executablePath)
                activeProcessCounts[group.id, default: .zero] += 1
                if sample.isPreventingSleep {
                    preventingSleepAppIDs.insert(group.id)
                }

                guard canRecordDelta else {
                    continue
                }
                let deltaUnits: UInt64 = if let previous = previousEnergyByProcess[identity] {
                    metricValue >= previous ? metricValue - previous : .zero
                } else {
                    metricValue
                }
                guard deltaUnits > .zero else {
                    continue
                }
                let deltaJoules = Double(deltaUnits) / Self.nanojoulesPerJoule
                if var existing = deltaEntries[group.id] {
                    existing.energyJoules += deltaJoules
                    deltaEntries[group.id] = existing
                } else {
                    deltaEntries[group.id] = BatteryUsageBucketEntry(
                        displayName: group.displayName,
                        bundlePath: group.bundlePath,
                        energyJoules: deltaJoules
                    )
                }
            }

            if state.batteryUsageRuntimeState.initialSnapshot.isEmpty {
                state.batteryUsageRuntimeState.initialSnapshot = samples
            }
            state.batteryUsageRuntimeState.previousEnergyByProcess = currentEnergyByProcess
            state.batteryUsageRuntimeState.preventingSleepAppIDs = preventingSleepAppIDs
            state.batteryUsageRuntimeState.activeProcessCounts = activeProcessCounts
            state.batteryUsageRuntimeState.lastSampleDate = now

            if canRecordDelta {
                let slice = BatteryUsageDeltaSlice(
                    timestamp: now,
                    durationSeconds: elapsed,
                    isOnBattery: isOnBattery,
                    entries: deltaEntries
                )
                state.batteryUsageRuntimeState.liveSlices.append(slice)
                let liveCutoff = now.addingTimeInterval(-BatteryUsageTimeRange.live.duration)
                state.batteryUsageRuntimeState.liveSlices.removeAll { $0.timestamp < liveCutoff }

                Self.merge(slice: slice, into: &state.batteryUsageHistory, now: now)
            }

            let shouldSave = if let lastSaveDate = state.batteryUsageRuntimeState.lastSaveDate {
                now.timeIntervalSince(lastSaveDate) >= Self.saveIntervalSeconds
            } else {
                canRecordDelta
            }
            if shouldSave {
                state.batteryUsageRuntimeState.lastSaveDate = now
                return state.batteryUsageHistory
            }
            return nil
        }

        if let historyToSave {
            try? applicationSupportRepository.saveBatteryUsageHistory(historyToSave)
        }
        appStateClient.send(\.batteryUsageUpdates, ())
    }

    public func handleSleep() {
        let history = appStateClient.withLock { state -> BatteryUsageHistory in
            state.batteryUsageRuntimeState.lastSampleDate = nil
            state.batteryUsageRuntimeState.lastSaveDate = dateClient.now()
            return state.batteryUsageHistory
        }
        try? applicationSupportRepository.saveBatteryUsageHistory(history)
    }

    public func flushHistory() {
        let history = appStateClient.withLock { state -> BatteryUsageHistory in
            state.batteryUsageRuntimeState.lastSaveDate = dateClient.now()
            return state.batteryUsageHistory
        }
        try? applicationSupportRepository.saveBatteryUsageHistory(history)
    }

    public func clearHistory() {
        appStateClient.withLock { state in
            state.batteryUsageHistory = BatteryUsageHistory()
            state.batteryUsageRuntimeState.liveSlices = []
            state.batteryUsageRuntimeState.initialSnapshot = []
            state.batteryUsageRuntimeState.previousEnergyByProcess = [:]
            state.batteryUsageRuntimeState.lastSampleDate = nil
            state.batteryUsageRuntimeState.lastSaveDate = dateClient.now()
        }
        try? applicationSupportRepository.saveBatteryUsageHistory(BatteryUsageHistory())
        recordSample(from: nil)
    }

    public func report(
        timeRange: BatteryUsageTimeRange,
        powerFilter: BatteryUsagePowerFilter
    ) -> BatteryUsageReport {
        let now = dateClient.now()
        return appStateClient.withLock { state in
            let runtime = state.batteryUsageRuntimeState
            switch timeRange {
            case .live:
                let cutoff = now.addingTimeInterval(-timeRange.duration)
                let matchingSlices = runtime.liveSlices.filter { slice in
                    slice.timestamp >= cutoff && (powerFilter == .all || slice.isOnBattery)
                }
                if !matchingSlices.isEmpty {
                    var totals = [String: BatteryUsageBucketEntry]()
                    var durationSeconds = 0.0
                    for slice in matchingSlices {
                        durationSeconds += slice.durationSeconds
                        Self.accumulate(entries: slice.entries, into: &totals)
                    }
                    return Self.buildReport(
                        entries: totals,
                        trackedDurationSeconds: durationSeconds,
                        isOnBattery: runtime.isOnBattery,
                        isEstimatedSnapshot: false,
                        preventingSleepAppIDs: runtime.preventingSleepAppIDs,
                        activeProcessCounts: runtime.activeProcessCounts
                    )
                }
                if powerFilter == .all || runtime.isOnBattery {
                    return Self.buildEstimatedSnapshotReport(
                        samples: runtime.initialSnapshot,
                        isOnBattery: runtime.isOnBattery,
                        preventingSleepAppIDs: runtime.preventingSleepAppIDs,
                        activeProcessCounts: runtime.activeProcessCounts
                    )
                }
                return BatteryUsageReport(isOnBattery: runtime.isOnBattery)

            case .oneHour, .twelveHours, .twentyFourHours:
                let cutoff = now.timeIntervalSince1970 - timeRange.duration
                let matchingBuckets = state.batteryUsageHistory.buckets.filter { bucket in
                    bucket.timestamp >= cutoff && (powerFilter == .all || bucket.isOnBattery)
                }
                var totals = [String: BatteryUsageBucketEntry]()
                var durationSeconds = 0.0
                for bucket in matchingBuckets {
                    durationSeconds += bucket.durationSeconds
                    Self.accumulate(entries: bucket.entries, into: &totals)
                }
                if !totals.isEmpty {
                    return Self.buildReport(
                        entries: totals,
                        trackedDurationSeconds: durationSeconds,
                        isOnBattery: runtime.isOnBattery,
                        isEstimatedSnapshot: false,
                        preventingSleepAppIDs: runtime.preventingSleepAppIDs,
                        activeProcessCounts: runtime.activeProcessCounts
                    )
                }
                return BatteryUsageReport(
                    trackedDurationSeconds: durationSeconds,
                    isOnBattery: runtime.isOnBattery
                )
            }
        }
    }

    static func resolveAppGroup(from executablePath: String) -> AppGroup {
        if let appRange = executablePath.range(of: ".app/") {
            let bundlePath = String(executablePath[..<appRange.upperBound].dropLast())
            let displayName = URL(fileURLWithPath: bundlePath)
                .deletingPathExtension()
                .lastPathComponent
            return AppGroup(id: bundlePath, displayName: displayName, bundlePath: bundlePath)
        }
        if let xpcRange = executablePath.range(of: ".xpc/") {
            let xpcPath = String(executablePath[..<xpcRange.upperBound].dropLast())
            let rawName = URL(fileURLWithPath: xpcPath)
                .deletingPathExtension()
                .lastPathComponent
            if rawName.hasPrefix("com.apple.WebKit.") {
                return AppGroup(id: "xpc:com.apple.WebKit", displayName: "WebKit", bundlePath: nil)
            }
            let displayName = rawName.hasPrefix("com.apple.")
                ? String(rawName.dropFirst("com.apple.".count))
                : rawName
            return AppGroup(id: "xpc:\(rawName)", displayName: displayName, bundlePath: nil)
        }
        if let appexRange = executablePath.range(of: ".appex/") {
            let appexPath = String(executablePath[..<appexRange.upperBound].dropLast())
            let displayName = URL(fileURLWithPath: appexPath)
                .deletingPathExtension()
                .lastPathComponent
            return AppGroup(id: appexPath, displayName: displayName, bundlePath: appexPath)
        }
        let name = URL(fileURLWithPath: executablePath).lastPathComponent
        return AppGroup(id: executablePath, displayName: name.isEmpty ? executablePath : name, bundlePath: nil)
    }

    private static func merge(
        slice: BatteryUsageDeltaSlice,
        into history: inout BatteryUsageHistory,
        now: Date
    ) {
        let interval = BatteryUsageHistory.bucketIntervalSeconds
        let bucketTimestamp = floor(slice.timestamp.timeIntervalSince1970 / interval) * interval
        if let index = history.buckets.lastIndex(where: {
            $0.timestamp == bucketTimestamp && $0.isOnBattery == slice.isOnBattery
        }) {
            history.buckets[index].durationSeconds += slice.durationSeconds
            accumulate(entries: slice.entries, into: &history.buckets[index].entries)
        } else {
            history.buckets.append(BatteryUsageBucket(
                timestamp: bucketTimestamp,
                durationSeconds: slice.durationSeconds,
                isOnBattery: slice.isOnBattery,
                entries: slice.entries
            ))
        }
        let cutoff = now.timeIntervalSince1970 - BatteryUsageHistory.retentionSeconds
        history.buckets.removeAll { $0.timestamp < cutoff }
    }

    private static func accumulate(
        entries: [String: BatteryUsageBucketEntry],
        into totals: inout [String: BatteryUsageBucketEntry]
    ) {
        for (id, entry) in entries {
            if var existing = totals[id] {
                existing.energyJoules += entry.energyJoules
                totals[id] = existing
            } else {
                totals[id] = entry
            }
        }
    }

    private static func buildEstimatedSnapshotReport(
        samples: [ProcessEnergySample],
        isOnBattery: Bool,
        preventingSleepAppIDs: Set<String>,
        activeProcessCounts: [String: Int]
    ) -> BatteryUsageReport {
        guard !samples.isEmpty else {
            return BatteryUsageReport(isOnBattery: isOnBattery)
        }
        let usesNanojoules = samples.contains { $0.netEnergyNanojoules > .zero }
        var totals = [String: BatteryUsageBucketEntry]()
        for sample in samples {
            let units = usesNanojoules ? sample.netEnergyNanojoules : sample.cpuTimeNanoseconds
            guard units > .zero else {
                continue
            }
            let group = resolveAppGroup(from: sample.executablePath)
            let joules = Double(units) / nanojoulesPerJoule
            if var existing = totals[group.id] {
                existing.energyJoules += joules
                totals[group.id] = existing
            } else {
                totals[group.id] = BatteryUsageBucketEntry(
                    displayName: group.displayName,
                    bundlePath: group.bundlePath,
                    energyJoules: joules
                )
            }
        }
        return buildReport(
            entries: totals,
            trackedDurationSeconds: .zero,
            isOnBattery: isOnBattery,
            isEstimatedSnapshot: true,
            preventingSleepAppIDs: preventingSleepAppIDs,
            activeProcessCounts: activeProcessCounts
        )
    }

    private static func buildReport(
        entries: [String: BatteryUsageBucketEntry],
        trackedDurationSeconds: Double,
        isOnBattery: Bool,
        isEstimatedSnapshot: Bool,
        preventingSleepAppIDs: Set<String>,
        activeProcessCounts: [String: Int]
    ) -> BatteryUsageReport {
        let totalEnergy = entries.values.reduce(0.0) { $0 + $1.energyJoules }
        guard totalEnergy > .zero else {
            return BatteryUsageReport(
                trackedDurationSeconds: trackedDurationSeconds,
                isOnBattery: isOnBattery,
                isEstimatedSnapshot: isEstimatedSnapshot
            )
        }
        let sorted = entries
            .sorted { lhs, rhs in
                if lhs.value.energyJoules != rhs.value.energyJoules {
                    return lhs.value.energyJoules > rhs.value.energyJoules
                }
                return lhs.value.displayName < rhs.value.displayName
            }
            .prefix(maxReportedApps)
        let items = sorted.map { id, entry in
            let percentage = (entry.energyJoules / totalEnergy) * 100.0
            let watts = trackedDurationSeconds > .zero ? entry.energyJoules / trackedDurationSeconds : .zero
            return AppBatteryUsage(
                id: id,
                displayName: entry.displayName,
                bundlePath: entry.bundlePath,
                percentage: percentage,
                energyJoules: entry.energyJoules,
                averageWatts: watts,
                isPreventingSleep: preventingSleepAppIDs.contains(id),
                processCount: activeProcessCounts[id] ?? 1
            )
        }
        let totalWatts = trackedDurationSeconds > .zero ? totalEnergy / trackedDurationSeconds : .zero
        return BatteryUsageReport(
            items: items,
            totalEnergyJoules: totalEnergy,
            totalAverageWatts: totalWatts,
            trackedDurationSeconds: trackedDurationSeconds,
            isOnBattery: isOnBattery,
            isEstimatedSnapshot: isEstimatedSnapshot
        )
    }

    struct AppGroup: Equatable {
        let id: String
        let displayName: String
        let bundlePath: String?
    }
}
