import Foundation
import SwiftUI
import Testing
@testable import PaginationAndAsyncImages

@Suite("RemoteImage")
struct RemoteImageTests {
    @Test("the image loader environment value is replaceable")
    func imageLoaderEnvironmentValueIsReplaceable() {
        let loader = ImageLoader()
        var environment = EnvironmentValues()

        environment.imageLoader = loader

        #expect(environment.imageLoader === loader)
    }

    @Test("Swift source does not use the system remote-image component")
    func swiftSourceDoesNotUseSystemRemoteImageComponent() throws {
        let bannedTypeName = ["Async", "Image"].joined()
        let sourceFiles = try swiftSourceFiles(in: repositoryRoot)

        for sourceFile in sourceFiles {
            let source = try String(contentsOf: sourceFile, encoding: .utf8)
            let containsBannedType = source.range(
                of: "\\b\(bannedTypeName)\\b",
                options: .regularExpression
            ) != nil
            #expect(!containsBannedType, "Found \(bannedTypeName) in \(sourceFile.path())")
        }
    }

    private var repositoryRoot: URL {
        URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func swiftSourceFiles(in directory: URL) throws -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else {
            Issue.record("Could not enumerate Swift source files.")
            return []
        }

        return try enumerator.compactMap { element in
            guard let url = element as? URL,
                  url.pathExtension == "swift",
                  try url.resourceValues(forKeys: Set(keys)).isRegularFile == true else {
                return nil
            }
            return url
        }
    }
}
