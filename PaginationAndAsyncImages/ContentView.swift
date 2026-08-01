import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "swift")
                .font(.system(size: 56))
                .foregroundStyle(.tint)

            Text(AppInfo.displayName)
                .font(.largeTitle.bold())
                .accessibilityIdentifier("appTitle")

            Text(AppInfo.bundleIdentifier)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}

#Preview {
    ContentView()
}
