import Foundation

nonisolated struct LaunchArgumentCharacterService: CharacterService, Sendable {
    func characters(page: Int) async throws -> Page<Character> {
        guard page == 1 else {
            throw APIError.unacceptableStatus(404)
        }

        return Page(
            items: [
                Character(
                    id: 1,
                    name: "",
                    status: .alive,
                    species: "",
                    gender: "",
                    origin: Place(name: "", url: ""),
                    location: Place(name: "", url: ""),
                    imageURL: URL(fileURLWithPath: "/")
                )
            ],
            nextPage: nil,
            totalPages: 1
        )
    }
}
