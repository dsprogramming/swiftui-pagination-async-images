import SwiftUI
import UIKit

/// Applies identifiers to the native tab items that own the runtime button semantics.
///
/// SwiftUI's `TabContent.accessibilityIdentifier` metadata is not propagated to the
/// `UITabBarButton` elements on the supported runtime, so applying identifiers only
/// in the SwiftUI tree leaves UI automation and assistive tooling without stable IDs.
@MainActor
struct TabBarAccessibilityIdentifierInstaller: UIViewControllerRepresentable {
    let identifiers: [String]

    func makeUIViewController(context: Context) -> InstallerViewController {
        InstallerViewController(identifiers: identifiers)
    }

    func updateUIViewController(_ viewController: InstallerViewController, context: Context) {
        viewController.identifiers = identifiers
        viewController.installIdentifiersIfPossible()
    }

    @MainActor
    final class InstallerViewController: UIViewController {
        var identifiers: [String]

        init(identifiers: [String]) {
            self.identifiers = identifiers
            super.init(nibName: nil, bundle: nil)
            view.isAccessibilityElement = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            nil
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            installIdentifiersIfPossible()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            installIdentifiersIfPossible()
        }

        func installIdentifiersIfPossible() {
            let tabBarController = tabBarController
                ?? findTabBarController(from: view.window?.rootViewController)
            guard let tabBarController,
                  let items = tabBarController.tabBar.items,
                  items.count == identifiers.count else {
                return
            }

            let controls = descendantControls(in: tabBarController.tabBar)
            for (item, identifier) in zip(items, identifiers) {
                item.accessibilityIdentifier = identifier
                let label = item.accessibilityLabel ?? item.title
                let matchingControl = controls.first { $0.accessibilityLabel == label }
                matchingControl?.accessibilityIdentifier = identifier
            }
        }

        private func findTabBarController(
            from viewController: UIViewController?
        ) -> UITabBarController? {
            guard let viewController else {
                return nil
            }
            if let tabBarController = viewController as? UITabBarController {
                return tabBarController
            }
            if let presented = findTabBarController(from: viewController.presentedViewController) {
                return presented
            }
            for child in viewController.children {
                if let tabBarController = findTabBarController(from: child) {
                    return tabBarController
                }
            }
            return nil
        }

        private func descendantControls(in view: UIView) -> [UIControl] {
            view.subviews.flatMap { subview in
                let control = (subview as? UIControl).map { [$0] } ?? []
                return control + descendantControls(in: subview)
            }
        }
    }
}
