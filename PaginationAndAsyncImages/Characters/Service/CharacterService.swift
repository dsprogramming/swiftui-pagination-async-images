import Foundation

nonisolated protocol CharacterService: Sendable {
    func characters(
        page: Int,
        filteredBy filter: CharacterStatusFilter
    ) async throws -> Page<Character>
}
