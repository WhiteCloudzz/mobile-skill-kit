---
name: ios-auth
description: Set up and implement the iOS authentication system. Sign in with Apple,
             Google Sign-In, Firebase Auth integration, AuthRepository architecture,
             user session management, Keychain token storage, sign-in/sign-out flow.
             Use when adding a new auth method, designing a session flow, or writing
             token management.
argument-hint: "[what to do: Apple sign-in, Google sign-in, session state, sign out, etc.]"
---

# iOS Authentication Reference

## CORE PRINCIPLES

1. **Sign in with Apple is required** — App Store guideline: if third-party auth is present, Apple must be included too
2. **Nonce is required** — SHA256 nonce is needed for security in Firebase + Apple integration
3. **Tokens in Keychain** — Firebase tokens or additional tokens go in Keychain, not UserDefaults
4. **Auth state via Publisher** — `currentUser: AnyPublisher<AuthUser?, Never>` flows through all layers
5. **Errors are never silently swallowed** — every auth error is propagated upward via `AuthError`

---

## SETUP

### Dependencies (Package.swift / SPM)

```swift
// Firebase — already in the project
// GoogleSignIn
.package(url: "https://github.com/google/GoogleSignIn-iOS", from: "7.0.0")

// Add to target
.product(name: "GoogleSignIn", package: "GoogleSignIn-iOS"),
.product(name: "GoogleSignInSwift", package: "GoogleSignIn-iOS"),
```

### Xcode Configuration

```
Signing & Capabilities → + Capability → Sign in with Apple

Info.plist:
  CFBundleURLTypes:
    - CFBundleURLSchemes: [REVERSED_CLIENT_ID]  ← from GoogleService-Info.plist

GoogleService-Info.plist → Add to project (Build Phases → Copy Bundle Resources)
```

### Firebase & App Initialization

```swift
// SwiftUI App struct — Firebase must be configured
import FirebaseCore

@main
struct NureverApp: App {
    init() {
        FirebaseApp.configure()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onOpenURL { url in
                    GIDSignIn.sharedInstance.handle(url)
                }
        }
    }
}

// UIKit — AppDelegate
class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        FirebaseApp.configure()
        return true
    }
}
```

### SceneDelegate / AppDelegate URL Routing

```swift
// SceneDelegate.swift
func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    guard let url = URLContexts.first?.url else { return }
    GIDSignIn.sharedInstance.handle(url)
}
```

---

## SECTION 1 — DATA MODEL

```swift
// Domain/Auth/AuthUser.swift
struct AuthUser: Equatable {
    let id: String
    let email: String?
    let displayName: String?
    let photoURL: URL?
    let provider: AuthProvider
}

enum AuthProvider: String {
    case apple  = "apple.com"
    case google = "google.com"
}

// Domain/Auth/AuthError.swift
enum AuthError: LocalizedError {
    case cancelled
    case missingToken
    case invalidNonce
    case firebaseError(Error)
    case unknown

    var errorDescription: String? {
        switch self {
        case .cancelled:          return "Sign-in was cancelled."
        case .missingToken:       return "Authentication token could not be retrieved."
        case .invalidNonce:       return "Security verification failed."
        case .firebaseError(let e): return e.localizedDescription
        case .unknown:            return "An unknown error occurred."
        }
    }
}
```

---

## SECTION 2 — AUTH REPOSITORY

```swift
// Domain/Auth/AuthRepository.swift
protocol AuthRepository {
    var currentUser: AnyPublisher<AuthUser?, Never> { get }
    var isLoggedIn: Bool { get }
    func signInWithApple() async throws -> AuthUser
    func signInWithGoogle(presentingViewController: UIViewController) async throws -> AuthUser
    func signOut() throws
    func deleteAccount() async throws
}

// Data/Auth/FirebaseAuthRepository.swift
import FirebaseAuth
import GoogleSignIn
import AuthenticationServices
import CryptoKit
import Combine

final class FirebaseAuthRepository: NSObject, AuthRepository {

    private let auth = Auth.auth()
    private var currentNonce: String?

    // Continuation for ASAuthorizationController
    private var authContinuation: CheckedContinuation<AuthUser, Error>?

    // MARK: — currentUser

    private let userSubject: CurrentValueSubject<AuthUser?, Never>

    var currentUser: AnyPublisher<AuthUser?, Never> {
        userSubject.eraseToAnyPublisher()
    }

    var isLoggedIn: Bool { auth.currentUser != nil }

    private var authStateHandle: AuthStateDidChangeListenerHandle?

    override init() {
        let initial = auth.currentUser.map(AuthUser.init)
        userSubject = CurrentValueSubject(initial)
        super.init()

        authStateHandle = auth.addStateDidChangeListener { [weak self] _, user in
            self?.userSubject.send(user.map(AuthUser.init))
        }
    }

    deinit {
        if let handle = authStateHandle {
            auth.removeStateDidChangeListener(handle)
        }
    }

    // MARK: — Sign In with Apple

    func signInWithApple() async throws -> AuthUser {
        return try await withCheckedThrowingContinuation { continuation in
            authContinuation = continuation
            let nonce = randomNonceString()
            currentNonce = nonce

            let request = ASAuthorizationAppleIDProvider().createRequest()
            request.requestedScopes = [.fullName, .email]
            request.nonce = sha256(nonce)

            let controller = ASAuthorizationController(authorizationRequests: [request])
            controller.delegate = self
            controller.presentationContextProvider = self
            controller.performRequests()
        }
    }

    // MARK: — Sign In with Google

    func signInWithGoogle(presentingViewController: UIViewController) async throws -> AuthUser {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw AuthError.missingToken
        }

        let config = GIDConfiguration(clientID: clientID)
        GIDSignIn.sharedInstance.configuration = config

        let result = try await GIDSignIn.sharedInstance.signIn(
            withPresenting: presentingViewController
        )

        guard let idToken = result.user.idToken?.tokenString else {
            throw AuthError.missingToken
        }

        let credential = GoogleAuthProvider.credential(
            withIDToken: idToken,
            accessToken: result.user.accessToken.tokenString
        )

        return try await signIn(with: credential, provider: .google)
    }

    // MARK: — Sign Out

    func signOut() throws {
        GIDSignIn.sharedInstance.signOut()
        try auth.signOut()
    }

    // MARK: — Delete Account

    func deleteAccount() async throws {
        guard let user = auth.currentUser else { return }
        try await user.delete()
    }

    // MARK: — Helper

    private func signIn(with credential: AuthCredential, provider: AuthProvider) async throws -> AuthUser {
        do {
            let result = try await auth.signIn(with: credential)
            guard let user = AuthUser(result.user, provider: provider) else {
                throw AuthError.unknown
            }
            return user
        } catch {
            throw AuthError.firebaseError(error)
        }
    }
}

// MARK: — ASAuthorizationControllerDelegate

extension FirebaseAuthRepository: ASAuthorizationControllerDelegate {

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard
            let appleCredential = authorization.credential as? ASAuthorizationAppleIDCredential,
            let tokenData = appleCredential.identityToken,
            let token = String(data: tokenData, encoding: .utf8),
            let nonce = currentNonce
        else {
            authContinuation?.resume(throwing: AuthError.missingToken)
            authContinuation = nil
            return
        }

        let credential = OAuthProvider.appleCredential(
            withIDToken: token,
            rawNonce: nonce,
            fullName: appleCredential.fullName
        )

        Task {
            do {
                let user = try await signIn(with: credential, provider: .apple)
                authContinuation?.resume(returning: user)
            } catch {
                authContinuation?.resume(throwing: error)
            }
            authContinuation = nil
        }
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        let authError: AuthError = (error as? ASAuthorizationError)?.code == .canceled
            ? .cancelled
            : .firebaseError(error)
        authContinuation?.resume(throwing: authError)
        authContinuation = nil
    }
}

// MARK: — ASAuthorizationControllerPresentationContextProviding

extension FirebaseAuthRepository: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow } ?? UIWindow()
    }
}
```

---

## SECTION 3 — NONCE HELPERS

```swift
// Utilities/CryptoUtils.swift
import CryptoKit
import Foundation

func randomNonceString(length: Int = 32) -> String {
    precondition(length > 0)
    var randomBytes = [UInt8](repeating: 0, count: length)
    let errorCode = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
    precondition(errorCode == errSecSuccess, "Could not generate nonce")
    return randomBytes.map { String(format: "%02x", $0) }.joined()
}

func sha256(_ input: String) -> String {
    let inputData = Data(input.utf8)
    let hashedData = SHA256.hash(data: inputData)
    return hashedData.compactMap { String(format: "%02x", $0) }.joined()
}
```

---

## SECTION 4 — AuthUser EXTENSION

```swift
// Data/Auth/AuthUser+Firebase.swift
import FirebaseAuth

extension AuthUser {
    init?(_ firebaseUser: FirebaseAuth.User) {
        // Retrieve provider info from providerData
        let providerID = firebaseUser.providerData.first?.providerID ?? ""
        let provider = AuthProvider(rawValue: providerID) ?? .google

        self.init(
            id:          firebaseUser.uid,
            email:       firebaseUser.email,
            displayName: firebaseUser.displayName,
            photoURL:    firebaseUser.photoURL,
            provider:    provider
        )
    }

    init?(_ firebaseUser: FirebaseAuth.User, provider: AuthProvider) {
        self.init(
            id:          firebaseUser.uid,
            email:       firebaseUser.email,
            displayName: firebaseUser.displayName,
            photoURL:    firebaseUser.photoURL,
            provider:    provider
        )
    }
}
```

---

## SECTION 5 — DI SETUP

```swift
// DI/AppContainer.swift (or Coordinator)
final class AppContainer {
    static let shared = AppContainer()

    lazy var authRepository: AuthRepository = FirebaseAuthRepository()

    // ViewModel factory
    func makeLoginViewModel() -> LoginViewModel {
        LoginViewModel(authRepository: authRepository)
    }
}
```

---

## SECTION 6 — VIEWMODEL

```swift
// UI/Auth/LoginViewModel.swift
@Observable
final class LoginViewModel {
    var isLoading = false
    var error: AuthError?

    private let authRepository: AuthRepository

    init(authRepository: AuthRepository) {
        self.authRepository = authRepository
    }

    func signInWithApple() async {
        isLoading = true
        defer { isLoading = false }
        do {
            _ = try await authRepository.signInWithApple()
            // Navigation is handled via the currentUser Publisher in AuthRepository
        } catch let e as AuthError {
            error = e
        } catch {
            self.error = .unknown
        }
    }

    func signInWithGoogle(from viewController: UIViewController) async {
        isLoading = true
        defer { isLoading = false }
        do {
            _ = try await authRepository.signInWithGoogle(
                presentingViewController: viewController
            )
        } catch let e as AuthError where e == .cancelled {
            // User cancelled — pass silently
        } catch let e as AuthError {
            error = e
        } catch {
            self.error = .unknown
        }
    }

    func signOut() {
        try? authRepository.signOut()
    }
}

// AuthError Equatable conformance
extension AuthError: Equatable {
    static func == (lhs: AuthError, rhs: AuthError) -> Bool {
        switch (lhs, rhs) {
        case (.cancelled, .cancelled),
             (.missingToken, .missingToken),
             (.invalidNonce, .invalidNonce),
             (.unknown, .unknown):
            return true
        case (.firebaseError(let l), .firebaseError(let r)):
            return l.localizedDescription == r.localizedDescription
        default:
            return false
        }
    }
}
```

---

## SECTION 7 — LOGIN SCREEN (SwiftUI)

```swift
// UI/Auth/LoginView.swift

// Apple HIG-compliant button — ASAuthorizationAppleIDButton wrapped with UIViewRepresentable
// ⚠️ Do not use SignInWithAppleButton + onTapGesture: the button triggers its own auth flow
//    and onTapGesture triggers the ViewModel → two Apple sheets open simultaneously.
//    ASAuthorizationAppleIDButton is a UIKit button for appearance only; its action is private.
struct AppleSignInButton: UIViewRepresentable {
    let action: () -> Void

    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(
            authorizationButtonType:  .signIn,
            authorizationButtonStyle: .black
        )
        button.addTarget(context.coordinator,
                         action: #selector(Coordinator.handleTap),
                         for: .touchUpInside)
        return button
    }

    func updateUIView(_ uiView: ASAuthorizationAppleIDButton, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    class Coordinator: NSObject {
        let action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func handleTap() { action() }
    }
}

struct LoginView: View {
    @State private var viewModel: LoginViewModel

    init(viewModel: LoginViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        VStack(spacing: 16) {
            Spacer()

            Image("nurever_logo")
                .resizable().scaledToFit().frame(height: 80)

            Spacer()

            // Sign in with Apple — Apple HIG-compliant UIKit button
            AppleSignInButton {
                Task { await viewModel.signInWithApple() }
            }
            .frame(height: 54)

            // Google
            Button {
                if let vc = UIApplication.shared.topViewController {
                    Task { await viewModel.signInWithGoogle(from: vc) }
                }
            } label: {
                HStack(spacing: 8) {
                    Image("google_logo").resizable().frame(width: 20, height: 20)
                    Text("Sign in with Google")
                        .font(.system(size: 17, weight: .semibold))
                }
                .foregroundColor(.primary)
                .frame(maxWidth: .infinity).frame(height: 54)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color(.systemGray4), lineWidth: 1)
                )
            }

            Spacer().frame(height: 32)
        }
        .padding(.horizontal, 24)
        .overlay {
            if viewModel.isLoading {
                ProgressView().scaleEffect(1.5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.2))
            }
        }
        .alert("Error", isPresented: Binding(
            get: { viewModel.error != nil },
            set: { if !$0 { viewModel.error = nil } }
        )) {
            Button("OK") { viewModel.error = nil }
        } message: {
            Text(viewModel.error?.localizedDescription ?? "")
        }
    }
}

// Extension — find topmost ViewController (for Google Sign-In)
extension UIApplication {
    var topViewController: UIViewController? {
        connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }?
            .rootViewController?
            .topMost
    }
}

extension UIViewController {
    var topMost: UIViewController {
        if let presented = presentedViewController {
            return presented.topMost
        }
        if let nav = self as? UINavigationController {
            return nav.visibleViewController?.topMost ?? self
        }
        return self
    }
}
```

---

## SECTION 8 — SESSION FLOW (Coordinator)

```swift
// Coordinator — navigate based on auth state
final class AppCoordinator {
    private let authRepository: AuthRepository
    private var cancellables = Set<AnyCancellable>()

    init(authRepository: AuthRepository) {
        self.authRepository = authRepository
        observeAuthState()
    }

    private func observeAuthState() {
        authRepository.currentUser
            .receive(on: DispatchQueue.main)
            .sink { [weak self] user in
                if user != nil {
                    self?.showMainFlow()
                } else {
                    self?.showAuthFlow()
                }
            }
            .store(in: &cancellables)
    }

    private func showMainFlow() {
        // Show main tab bar / nav stack
    }

    private func showAuthFlow() {
        // Show login screen
    }
}
```

---

## ANTI-PATTERN LIST

```swift
// ❌ Apple + Firebase without nonce
let credential = OAuthProvider.credential(
    withProviderID: "apple.com", idToken: token, rawNonce: nil  // ❌
)
// → rawNonce is required; Firebase will reject the request without it

// ❌ Using SignInWithAppleButton + onTapGesture together
SignInWithAppleButton(...) { ... } onCompletion: { _ in }
.onTapGesture { Task { await viewModel.signInWithApple() } }  // ❌
// → SwiftUI button opens its own ASAuthorizationController + ViewModel opens another
// → Two Apple sheets are presented at the same time
// → Use AppleSignInButton (UIViewRepresentable) — see Section 7 above

// ❌ Not calling FirebaseApp.configure()
// → Must be called in App init() or AppDelegate.didFinishLaunching

// ❌ Reading currentUser each time via Auth.auth().currentUser without caching
// → Consume reactively via Publisher — synchronous reads can be inconsistent

// ❌ Store Google token in UserDefaults
UserDefaults.standard.set(idToken, forKey: "google_token")  // ❌
// → Firebase manages the session automatically; use Keychain for any additional tokens

// ❌ Use a custom Apple button (HIG violation)
Button { } label: { Text("Sign in with Apple") }  // ❌ custom button = rejection risk
// → Use ASAuthorizationAppleIDButton (AppleSignInButton wrapper)

// ❌ Google auth only — App Store rejection
// → Sign in with Apple is required when any third-party auth is present

// ❌ Handle auth logic in the View
struct LoginView: View {
    func signIn() async {
        let result = try await GIDSignIn.sharedInstance.signIn(...)  // ❌ business logic in View
    }
}
// → Delegate to ViewModel

// ❌ Hold presentingViewController in ViewModel
class LoginViewModel {
    weak var viewController: UIViewController?  // ❌ retain cycle
}
// → Pass it as a parameter to signInWithGoogle(from:)
```

---

## TASK

$ARGUMENTS
