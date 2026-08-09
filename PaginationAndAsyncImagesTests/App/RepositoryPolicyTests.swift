import Foundation
import Testing

@Suite("Repository policy")
struct RepositoryPolicyTests {
    @Test("localization catalog entries are referenced by production source")
    func localizationCatalogEntriesAreReferenced() throws {
        let catalogData = try Data(
            contentsOf: productionRoot.appending(path: "Localizable.xcstrings")
        )
        let catalog = try #require(
            JSONSerialization.jsonObject(with: catalogData) as? [String: Any]
        )
        let strings = try #require(catalog["strings"] as? [String: Any])
        let productionSource = try source(in: productionRoot)

        for key in strings.keys.sorted() {
            #expect(
                productionSource.contains("\"\(key)\""),
                "Unused localization key: \(key)"
            )
        }
    }

    @Test("direct static UI strings use catalog keys")
    func directStaticUIStringsUseCatalogKeys() throws {
        let catalogData = try Data(
            contentsOf: productionRoot.appending(path: "Localizable.xcstrings")
        )
        let catalog = try #require(
            JSONSerialization.jsonObject(with: catalogData) as? [String: Any]
        )
        let strings = try #require(catalog["strings"] as? [String: Any])
        let catalogKeys = Set(strings.keys)
        let expression = try NSRegularExpression(
            pattern: #"(?:Text|Button|Label|Tab|navigationTitle|accessibilityLabel|accessibilityValue)\s*\(\s*"([^"]+)""#
        )

        for file in try swiftFiles(in: productionRoot) {
            let fileSource = try String(contentsOf: file, encoding: .utf8)
            let range = NSRange(fileSource.startIndex..., in: fileSource)
            for match in expression.matches(in: fileSource, range: range) {
                guard let keyRange = Range(match.range(at: 1), in: fileSource) else {
                    continue
                }
                let key = String(fileSource[keyRange])
                #expect(
                    catalogKeys.contains(key),
                    "Direct UI literal is not a catalog key: \(key) in \(file.path())"
                )
            }
        }
    }

    @Test("source contains none of the project-banned constructs")
    func sourceContainsNoBannedConstructs() throws {
        let policyFile = URL(filePath: #filePath).standardizedFileURL
        let patterns = [
            ["TO", "DO"].joined(),
            ["FIX", "ME"].joined(),
            #"\bprint\s*\("#,
            #"\btry\s*!"#,
            #"\bas\s*!"#,
            #"(?<=[A-Za-z0-9_\)\]])!(?!=)"#,
            #"^\s*//\s*(?:let|var|func|if|guard|for|while|switch|return)\b"#,
            "\\b\(["Async", "Image"].joined())\\b"
        ]

        for file in try swiftFiles(in: repositoryRoot)
        where file.standardizedFileURL != policyFile {
            let fileSource = try String(contentsOf: file, encoding: .utf8)
            for pattern in patterns {
                let expression = try NSRegularExpression(
                    pattern: pattern,
                    options: [.anchorsMatchLines]
                )
                let range = NSRange(fileSource.startIndex..., in: fileSource)
                #expect(
                    expression.firstMatch(in: fileSource, range: range) == nil,
                    "Banned source construct matched \(pattern) in \(file.path())"
                )
            }
        }
    }

    @Test("folder dependency boundaries remain intact")
    func folderDependencyBoundariesRemainIntact() throws {
        let modelDirectories = [
            productionRoot.appending(path: "Model"),
            productionRoot.appending(path: "Characters/Model"),
            productionRoot.appending(path: "Episodes/Model")
        ]
        for directory in modelDirectories {
            for file in try swiftFiles(in: directory) {
                let imports = try String(contentsOf: file, encoding: .utf8)
                    .split(separator: "\n")
                    .filter { $0.hasPrefix("import ") }
                #expect(
                    imports.allSatisfy { $0 == "import Foundation" },
                    "Model file imports outside Foundation: \(file.path())"
                )
            }
        }

        let networkingSource = try source(
            in: productionRoot.appending(path: "Networking")
        )
        let imageSource = try source(in: productionRoot.appending(path: "Images"))
        for featureType in ["Character", "Episode", "Place"] {
            let networkingContainsFeature = try containsWord(
                featureType,
                in: networkingSource
            )
            let imagesContainFeature = try containsWord(featureType, in: imageSource)
            #expect(
                !networkingContainsFeature,
                "Networking references feature type \(featureType)."
            )
            #expect(
                !imagesContainFeature,
                "Images references feature type \(featureType)."
            )
        }

        for file in try swiftFiles(in: productionRoot)
        where !file.path().contains("/Service/") {
            let fileSource = try String(contentsOf: file, encoding: .utf8)
            let containsDTO = try matches(#"\b[A-Za-z0-9_]+DTO\b"#, in: fileSource)
            #expect(
                !containsDTO,
                "DTO reference escaped its service folder: \(file.path())"
            )
        }

        for feature in ["Characters", "Episodes"] {
            let featureRoot = productionRoot.appending(path: feature)
            for file in try swiftFiles(in: featureRoot)
            where file.lastPathComponent.hasSuffix("View.swift")
                || file.lastPathComponent.hasSuffix("Row.swift")
                || file.lastPathComponent.hasSuffix("Card.swift") {
                let fileSource = try String(contentsOf: file, encoding: .utf8)
                for boundaryType in ["CharacterService", "EpisodeService", "APIClient"] {
                    let referencesBoundary = try containsWord(boundaryType, in: fileSource)
                    #expect(
                        !referencesBoundary,
                        "View references service boundary \(boundaryType): \(file.path())"
                    )
                }
            }
        }
    }

    @Test("logger categories match the documented areas")
    func loggerCategoriesMatchDocumentedAreas() throws {
        let productionSource = try source(in: productionRoot)
        let expression = try NSRegularExpression(
            pattern: #"category:\s*"([^"]+)""#
        )
        let range = NSRange(productionSource.startIndex..., in: productionSource)
        let categories: Set<String> = Set(
            expression.matches(in: productionSource, range: range).compactMap { match in
                guard let categoryRange = Range(match.range(at: 1), in: productionSource) else {
                    return nil
                }
                return String(productionSource[categoryRange])
            }
        )

        #expect(categories == ["networking", "images", "pagination"])
    }

    @Test("project settings enforce warnings as errors")
    func projectSettingsEnforceWarningPolicy() throws {
        let projectFile = repositoryRoot.appending(
            path: "PaginationAndAsyncImages.xcodeproj/project.pbxproj"
        )
        let projectSource = try String(contentsOf: projectFile, encoding: .utf8)
        for setting in [
            "GCC_TREAT_WARNINGS_AS_ERRORS = YES;",
            "SWIFT_TREAT_WARNINGS_AS_ERRORS = YES;"
        ] {
            let occurrenceCount = projectSource.components(separatedBy: setting).count - 1
            #expect(
                occurrenceCount == 2,
                "Expected project-level Debug and Release setting: \(setting)"
            )
        }
    }

    @Test("the test action forces offline fixture services")
    func testActionForcesOfflineFixtureServices() throws {
        let schemeFile = repositoryRoot.appending(
            path: "PaginationAndAsyncImages.xcodeproj/xcshareddata/xcschemes/PaginationAndAsyncImages.xcscheme"
        )
        let schemeSource = try String(contentsOf: schemeFile, encoding: .utf8)
        let testActionStart = try #require(schemeSource.range(of: "<TestAction"))
        let sourceFromTestAction = schemeSource[testActionStart.lowerBound...]
        let testActionEnd = try #require(sourceFromTestAction.range(of: "</TestAction>"))
        let testAction = sourceFromTestAction[..<testActionEnd.upperBound]
        let fixtureName = "argument = \"USE_LAUNCH_ARGUMENT_FIXTURE_SERVICES\""
        let fixtureOccurrenceCount = testAction.components(separatedBy: fixtureName).count - 1
        #expect(fixtureOccurrenceCount == 1)
        let fixtureNameRange = try #require(testAction.range(of: fixtureName))
        let sourceFromFixtureName = testAction[fixtureNameRange.lowerBound...]
        let fixtureElementEnd = try #require(
            sourceFromFixtureName.range(of: "</CommandLineArgument>")
        )
        let fixtureElement = sourceFromFixtureName[..<fixtureElementEnd.upperBound]

        #expect(fixtureElement.contains("isEnabled = \"YES\""))
    }

    private var repositoryRoot: URL {
        URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private var productionRoot: URL {
        repositoryRoot.appending(path: "PaginationAndAsyncImages")
    }

    private func source(in directory: URL) throws -> String {
        try swiftFiles(in: directory)
            .map { try String(contentsOf: $0, encoding: .utf8) }
            .joined(separator: "\n")
    }

    private func swiftFiles(in directory: URL) throws -> [URL] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: Array(keys),
            options: [.skipsHiddenFiles]
        ) else {
            throw CocoaError(.fileReadUnknown)
        }

        return try enumerator.compactMap { element in
            guard let url = element as? URL,
                  url.pathExtension == "swift",
                  try url.resourceValues(forKeys: keys).isRegularFile == true else {
                return nil
            }
            return url
        }
    }

    private func containsWord(_ word: String, in source: String) throws -> Bool {
        try matches("\\b\(NSRegularExpression.escapedPattern(for: word))\\b", in: source)
    }

    private func matches(_ pattern: String, in source: String) throws -> Bool {
        let expression = try NSRegularExpression(
            pattern: pattern,
            options: [.anchorsMatchLines]
        )
        let range = NSRange(source.startIndex..., in: source)
        return expression.firstMatch(in: source, range: range) != nil
    }
}
