import SwiftUI

struct NoResultsView: View {
    var body: some View {
        ContentUnavailableView(
            String(localized: "character-list.no-results.title"),
            systemImage: "person.2.slash",
            description: Text(String(localized: "character-list.no-results.message"))
        )
    }
}
