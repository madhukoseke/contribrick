import AuthenticationServices
import GitHubGraph

/// Shows GitHub's own page over the app. People who use GitHub in Safari are already signed in there.
///
/// The app never sees what is typed on the page. It learns the outcome by asking GitHub,
/// so the page has nothing to send back.
final class SignInPage: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func open() {
        close()
        // The system calls this back on any thread, and closing the page changes nothing.
        let session = ASWebAuthenticationSession(
            url: GitHubClient.signInPage, callback: .customScheme("contribrick")
        ) { @Sendable _, _ in }
        session.presentationContextProvider = self
        session.start()
        self.session = session
    }

    func close() {
        session?.cancel()
        session = nil
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            preconditionFailure("The page opens from a button, so there is always a window")
        }
        return scene.keyWindow ?? UIWindow(windowScene: scene)
    }
}
