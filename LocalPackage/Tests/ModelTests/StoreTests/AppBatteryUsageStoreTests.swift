import AllocatedUnfairLock
import Foundation
import Testing

@testable import DataSource
@testable import Model

struct AppBatteryUsageStoreTests {
    @MainActor @Test
    func send_timeRangeSelected_persists_and_refreshes_report() async {
        let appState = AllocatedUnfairLock<AppState>(initialState: .init())
        let now = Date(timeIntervalSince1970: 50_000)
        appState.withLock {
            $0.batteryUsageHistory = BatteryUsageHistory(buckets: [
                BatteryUsageBucket(
                    timestamp: 49_980,
                    durationSeconds: 60,
                    isOnBattery: true,
                    entries: [
                        "/Applications/Safari.app": .init(
                            displayName: "Safari",
                            bundlePath: "/Applications/Safari.app",
                            energyJoules: 80
                        ),
                    ]
                ),
            ])
        }
        let storedStrings = AllocatedUnfairLock<[String: String]>(initialState: [:])
        let defaults = testDependency(of: UserDefaultsClient.self) {
            $0.bool = { $0 == .monitorsAppBatteryUsage }
            $0.string = { key in storedStrings.withLock { $0[key] } }
            $0.set = { value, key in
                if let stringValue = value as? String {
                    storedStrings.withLock { $0[key] = stringValue }
                }
            }
        }
        let sut = AppBatteryUsageStore(
            .testDependencies(
                appStateClient: .testDependency(appState),
                dateClient: testDependency(of: DateClient.self) { $0.now = { now } },
                userDefaultsClient: defaults
            )
        )
        await sut.send(.timeRangeSelected(.twentyFourHours))
        #expect(sut.timeRange == .twentyFourHours)
        #expect(sut.report.items.count == 1)
        #expect(sut.report.items.first?.displayName == "Safari")
        #expect(UserDefaultsRepository(defaults).batteryUsageTimeRange == .twentyFourHours)
    }

    @MainActor @Test
    func send_expandToggleButtonTapped_switches_visible_item_limit() async {
        let items = (1 ... 8).map { index in
            AppBatteryUsage(
                id: "app-\(index)",
                displayName: "App \(index)",
                bundlePath: nil,
                percentage: Double(20 - index),
                energyJoules: Double(100 - index),
                averageWatts: 1.0
            )
        }
        let sut = AppBatteryUsageStore(
            .testDependencies(),
            isEnabled: true,
            report: BatteryUsageReport(items: items, totalEnergyJoules: 500)
        )
        #expect(sut.visibleItems.count == 5)
        #expect(sut.canToggleExpand)
        #expect(sut.hiddenItemCount == 3)
        await sut.send(.expandToggleButtonTapped)
        #expect(sut.isExpanded)
        #expect(sut.visibleItems.count == 8)
    }
}
