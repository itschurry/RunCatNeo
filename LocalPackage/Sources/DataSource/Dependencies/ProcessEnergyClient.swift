/*
 ProcessEnergyClient.swift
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

import Darwin
import Foundation
import IOKit.pwr_mgt

public struct ProcessEnergyClient: DependencyClient {
    public var sampleProcesses: @Sendable () -> [ProcessEnergySample]

    public static let liveValue = Self(
        sampleProcesses: {
            sampleRunningProcesses()
        }
    )

    public static let testValue = Self(
        sampleProcesses: { [] }
    )
}

private func sampleRunningProcesses() -> [ProcessEnergySample] {
    let bufferCount = proc_listallpids(nil, .zero)
    guard bufferCount > .zero else {
        return []
    }
    var pids = [pid_t](repeating: .zero, count: Int(bufferCount) * 2)
    let byteCount = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
    guard byteCount > .zero else {
        return []
    }
    let processCount = Int(byteCount) / MemoryLayout<pid_t>.size
    let sleepPreventingPIDs = fetchSleepPreventingPIDs()
    let timebase = machTimebaseInfo()
    var pathBuffer = [CChar](repeating: .zero, count: 4 * Int(MAXPATHLEN))
    var samples = [ProcessEnergySample]()
    samples.reserveCapacity(processCount)
    for index in 0 ..< processCount {
        let pid = pids[index]
        guard pid > .zero else {
            continue
        }
        var usage = rusage_info_v6()
        let result = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rebound in
                proc_pid_rusage(pid, RUSAGE_INFO_V6, rebound)
            }
        }
        guard result == .zero else {
            continue
        }
        let pathLength = proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count))
        let executablePath = pathLength > .zero ? String(cString: pathBuffer) : "pid:\(pid)"
        let cpuTicks = usage.ri_user_time.addingReportingOverflow(usage.ri_system_time).partialValue
        let cpuNanoseconds = timebase.denom > .zero
            ? (cpuTicks / UInt64(timebase.denom)) * UInt64(timebase.numer)
            : cpuTicks
        samples.append(ProcessEnergySample(
            pid: pid,
            startAbstime: usage.ri_proc_start_abstime,
            executablePath: executablePath,
            energyNanojoules: usage.ri_energy_nj,
            billedEnergyNanojoules: usage.ri_billed_energy,
            servicedEnergyNanojoules: usage.ri_serviced_energy,
            cpuTimeNanoseconds: cpuNanoseconds,
            isPreventingSleep: sleepPreventingPIDs.contains(pid)
        ))
    }
    return samples
}

private func fetchSleepPreventingPIDs() -> Set<pid_t> {
    var assertionsRef: Unmanaged<CFDictionary>?
    guard IOPMCopyAssertionsByProcess(&assertionsRef) == kIOReturnSuccess,
          let assertions = assertionsRef?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else {
        return []
    }
    let sleepTypes: Set<String> = [
        "PreventUserIdleSystemSleep",
        "PreventSystemSleep",
        "NoIdleSleepAssertion",
        "PreventUserIdleDisplaySleep",
        "NoDisplaySleepAssertion",
    ]
    var result = Set<pid_t>()
    for (pidNumber, list) in assertions {
        let preventsSleep = list.contains { entry in
            guard let type = entry["AssertType"] as? String else {
                return false
            }
            return sleepTypes.contains(type)
        }
        if preventsSleep {
            result.insert(pidNumber.int32Value)
        }
    }
    return result
}

private func machTimebaseInfo() -> mach_timebase_info_data_t {
    var info = mach_timebase_info_data_t()
    mach_timebase_info(&info)
    return info
}
