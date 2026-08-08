enum CharacterListState {
    case loadingFirst
    case loaded
    case loadingNext
    case refreshing
    case failedFirst(APIError)
    case failedNext(APIError)
    case noResults
    case endOfFeed
}
