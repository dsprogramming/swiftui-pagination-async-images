enum CharacterListState {
    case loadingFirst
    case loaded
    case loadingNext
    case failedFirst(APIError)
    case failedNext(APIError)
    case noResults
    case endOfFeed
}
