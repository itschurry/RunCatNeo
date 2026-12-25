import AllocatedUnfairLock
import Foundation
import SystemInfoKit
import Testing

@testable import DataSource
@testable import Model

struct BatteryUsageServiceTests {
    @Test
    func resolveAppGroup_groups_nested_helper_under_outermost_app_bundle() {
        let helperPath = "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Versions/130/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)"
        #expect(
            BatteryUsageService.resolveAppGroup(from: helperPath) == .init(
                id: "/Applications/Google Chrome.app",
                displayName: "Google Chrome",
                bundlePath: "/Applications/Google Chrome.app"
            )
        )
    }

    @Test
    func resolveAppGroup_groups_webkit_xpc_services_together() {
        let webContent = "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.WebContent.xpc/Contents/MacOS/com.apple.WebKit.WebContent"
        let gpu = "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.GPU.xpc/Contents/MacOS/com.apple.WebKit.GPU"
        #expect(
            BatteryUsageService.resolveAppGroup(from: webContent) == .init(
                id: "xpc:com.apple.WebKit",
                displayName: "WebKit",
                bundlePath: nil
            )
        )
        #expect(
            BatteryUsageService.resolveAppGroup(from: gpu) == .init(
                id: "xpc:com.apple.WebKit",
                displayName: "WebKit",
                bundlePath: nil
            )
        )
    }

    @Test
    func recordSample_computes_deltas_percentages_and_power_filter() {
        let appState = AllocatedUnfairLock<AppState>(initialState: .init())
        let now = AllocatedUnfairLock<Date>(initialState: Date(timeIntervalSince1970: 10_000))
        let samples = AllocatedUnfairLock<[ProcessEnergySample]>(initialState: [
            ProcessEnergySample(
                pid: 100,
                startAbstime: 1,
                executablePath: "/Applications/Claude.app/Contents/MacOS/Claude",
                energyNanojoules: 10_000_000_000,
                isPreventingSleep: true
            ),
            ProcessEnergySample(
                pid: 101,
                startAbstime: 2,
                executablePath: "/Applications/Safari.app/Contents/MacOS/Safari",
                energyNanojoules: 5_000_000_000
            ),
        ])
        let defaults = testDependency(of: UserDefaultsClient.self) {
            $0.bool = { $0 == .monitorsAppBatteryUsage }
        }
        let dependencies = AppDependencies.testDependencies(
            appStateClient: .testDependency(appState),
            dateClient: testDependency(of: DateClient.self) {
                $0.now = { now.withLock { $0 } }
            },
            processEnergyClient: testDependency(of: ProcessEnergyClient.self) {
                $0.sampleProcesses = { samples.withLock { $0 } }
            },
            userDefaultsClient: defaults
        )
        let service = BatteryUsageService(dependencies)
        let batteryOnDischarge = BatteryInfo(
            percentage: .init(rawValue: 0.8),
            isInstalled: true,
            isCharging: false,
            adapterName: nil,
            powerInput: nil,
            maxCapacity: .init(rawValue: 0.95),
            cycleCount: 20,
            temperature: .init(value: 32)
        )
        service.recordSample(from: batteryOnDischarge)

        let initialReport = service.report(timeRange: .live, powerFilter: .all)
        #expect(initialReport.isEstimatedSnapshot)
        #expect(initialReport.items.count == 2)
        #expect(initialReport.items.first?.displayName == "Claude")

        now.withLock { $0 = Date(timeIntervalSince1970: 10_010) }
        samples.withLock {
            $0 = [
                ProcessEnergySample(
                    pid: 100,
                    startAbstime: 1,
                    executablePath: "/Applications/Claude.app/Contents/MacOS/Claude",
                    energyNanojoules: 40_000_000_000,
                    isPreventingSleep: true
                ),
                ProcessEnergySample(
                    pid: 101,
                    startAbstime: 2,
                    executablePath: "/Applications/Safari.app/Contents/MacOS/Safari",
                    energyNanojoules: 15_000_000_000
                ),
            ]
        }
        service.recordSample(from: batteryOnDischarge)

        let liveReport = service.report(timeRange: .live, powerFilter: .batteryOnly)
        #expect(!liveReport.isEstimatedSnapshot)
        #expect(liveReport.isOnBattery)
        #expect(liveReport.trackedDurationSeconds == 10.0)
        #expect(liveReport.items.count == 2)
        #expect(liveReport.items[0].displayName == "Claude")
        #expect(abs(liveReport.items[0].percentage - 75.0) < 0.01)
        #expect(abs(liveReport.items[0].averageWatts - 3.0) < 0.01)
        #expect(liveReport.items[0].isPreventingSleep)
        #expect(liveReport.items[1].displayName == "Safari")
        #expect(abs(liveReport.items[1].percentage - 25.0) < 0.01)

        let oneHourReport = service.report(timeRange: .oneHour, powerFilter: .batteryOnly)
        #expect(oneHourReport.items.count == 2)
        #expect(abs(oneHourReport.items[0].percentage - 75.0) < 0.01)
    }

    @Test
    func clearHistory_removes_recorded_buckets_and_slices() {
        let appState = AllocatedUnfairLock<AppState>(initialState: .init())
        let now = Date(timeIntervalSince1970: 20_000)
        appState.withLock {
            $0.batteryUsageHistory = BatteryUsageHistory(buckets: [
                BatteryUsageBucket(
                    timestamp: 19_980,
                    durationSeconds: 60,
                    isOnBattery: true,
                    entries: [
                        "/Applications/Claude.app": .init(
                            displayName: "Claude",
                            bundlePath: "/Applications/Claude.app",
                            energyJoules: 120
                        ),
                    ]
                ),
            ])
        }
        let service = BatteryUsageService(
            .testDependencies(
                appStateClient: .testDependency(appState),
                dateClient: testDependency(of: DateClient.self) { $0.now = { now } },
                userDefaultsClient: testDependency(of: UserDefaultsClient.self) {
                    $0.bool = { $0 == .monitorsAppBatteryUsage }
                }
            )
        )
        #expect(!service.report(timeRange: .oneHour, powerFilter: .all).items.isEmpty)
        service.clearHistory()
        #expect(service.report(timeRange: .oneHour, powerFilter: .all).items.isEmpty)
    }
}
