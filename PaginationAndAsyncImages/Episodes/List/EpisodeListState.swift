enum EpisodeListState {
    case loadingFirst
    case loaded
    case loadingNext
    case refreshing
    case failedFirst(APIError)
    case failedNext(APIError)
    case endOfFeed
}
