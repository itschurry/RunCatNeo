/*
 ProcessEnergySample.swift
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

public struct ProcessEnergySample: Sendable, Equatable {
    public let pid: Int32
    public let startAbstime: UInt64
    public let executablePath: String
    public let energyNanojoules: UInt64
    public let billedEnergyNanojoules: UInt64
    public let servicedEnergyNanojoules: UInt64
    public let cpuTimeNanoseconds: UInt64
    public let isPreventingSleep: Bool

    public init(
        pid: Int32,
        startAbstime: UInt64,
        executablePath: String,
        energyNanojoules: UInt64,
        billedEnergyNanojoules: UInt64 = .zero,
        servicedEnergyNanojoules: UInt64 = .zero,
        cpuTimeNanoseconds: UInt64 = .zero,
        isPreventingSleep: Bool = false
    ) {
        self.pid = pid
        self.startAbstime = startAbstime
        self.executablePath = executablePath
        self.energyNanojoules = energyNanojoules
        self.billedEnergyNanojoules = billedEnergyNanojoules
        self.servicedEnergyNanojoules = servicedEnergyNanojoules
        self.cpuTimeNanoseconds = cpuTimeNanoseconds
        self.isPreventingSleep = isPreventingSleep
    }

    public var netEnergyNanojoules: UInt64 {
        let gross = energyNanojoules.addingReportingOverflow(billedEnergyNanojoules)
        let grossValue = gross.overflow ? UInt64.max : gross.partialValue
        return grossValue > servicedEnergyNanojoules ? grossValue - servicedEnergyNanojoules : .zero
    }
}
