import Foundation

struct Page<T: Sendable>: Sendable {
    let items: [T]
    let nextPage: Int?
    let totalPages: Int
}
