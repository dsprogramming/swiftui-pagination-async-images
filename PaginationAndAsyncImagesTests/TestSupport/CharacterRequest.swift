import Foundation
@testable import PaginationAndAsyncImages

struct CharacterRequest: Hashable, Sendable {
    let page: Int
    let filter: CharacterStatusFilter
    let name: String?

    init(
        page: Int,
        filter: CharacterStatusFilter,
        name: String? = nil
    ) {
        self.page = page
        self.filter = filter
        self.name = name
    }
}
