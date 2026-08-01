import Foundation

nonisolated protocol CharacterService: Sendable {
    func characters(page: Int) async throws -> Page<Character>
}
