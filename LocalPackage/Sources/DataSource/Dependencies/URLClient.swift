/*
 URLClient.swift
 DataSource

 Created by Takuto Nakamura on 2026/06/06.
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

public struct URLClient: DependencyClient {
    public var create: @Sendable (Data, URL.BookmarkResolutionOptions) throws -> (Bool, URL)
    public var bookmarkData: @Sendable (URL, URL.BookmarkCreationOptions) throws -> Data
    public var startAccessingSecurityScopedResource: @Sendable (URL) -> Bool
    public var stopAccessingSecurityScopedResource: @Sendable (URL) -> Void

    public static let liveValue = Self(
        create: { data, options in
            var isStale = false
            do {
                let url = try URL(resolvingBookmarkData: data, options: options, bookmarkDataIsStale: &isStale)
                return (isStale, url)
            } catch where options.contains(.withSecurityScope) {
                let url = try URL(
                    resolvingBookmarkData: data,
                    options: options.subtracting(.withSecurityScope),
                    bookmarkDataIsStale: &isStale
                )
                return (isStale, url)
            }
        },
        bookmarkData: { url, options in
            do {
                return try url.bookmarkData(options: options)
            } catch where options.contains(.withSecurityScope) {
                return try url.bookmarkData(options: options.subtracting(.withSecurityScope))
            }
        },
        startAccessingSecurityScopedResource: {
            $0.startAccessingSecurityScopedResource()
                || FileManager.default.isReadableFile(atPath: $0.path(percentEncoded: false))
        },
        stopAccessingSecurityScopedResource: {
            $0.stopAccessingSecurityScopedResource()
        }
    )

    public static let testValue = Self(
        create: { _, _ in throw URLError(.unknown) },
        bookmarkData: { _, _ in throw URLError(.unknown) },
        startAccessingSecurityScopedResource: { _ in false },
        stopAccessingSecurityScopedResource: { _ in }
    )
}
