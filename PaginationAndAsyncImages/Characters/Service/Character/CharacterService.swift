import Foundation

nonisolated protocol CharacterService: Sendable {
    func characters(
        page: Int,
        filteredBy filter: CharacterStatusFilter,
        matching name: String?
    ) async throws -> Page<Character>
}
