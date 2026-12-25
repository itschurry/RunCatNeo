/*
 BatteryUsageTimeRange.swift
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

public enum BatteryUsageTimeRange: String, CaseIterable, Codable, Sendable, Identifiable {
    case live
    case oneHour
    case twelveHours
    case twentyFourHours

    public static let `default` = Self.live

    public var id: String { rawValue }

    public var duration: TimeInterval {
        switch self {
        case .live: 120
        case .oneHour: 3_600
        case .twelveHours: 43_200
        case .twentyFourHours: 86_400
        }
    }
}
