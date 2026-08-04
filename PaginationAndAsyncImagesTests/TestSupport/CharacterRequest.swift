import Foundation
@testable import PaginationAndAsyncImages

struct CharacterRequest: Hashable, Sendable {
    let page: Int
    let filter: CharacterStatusFilter
}
