import Foundation

struct Character: Hashable, Identifiable, Sendable {
    let id: Int
    let name: String
    let status: Status
    let species: String
    let gender: String
    let origin: Place
    let location: Place
    let imageURL: URL
}
