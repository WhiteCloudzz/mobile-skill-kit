---
name: ios-iap
description: Design and implement iOS In-App Purchases. StoreKit 2 API, product loading,
             purchase flow, subscription management, entitlement checks, restore,
             paywall UI design, and server-side validation. Use when adding a purchase
             feature, checking subscription status, or designing a paywall.
argument-hint: "[what to do: product loading, purchase, subscription status, paywall, etc.]"
---

# In-App Purchase (StoreKit 2) Reference

## CORE PRINCIPLES

1. **Transaction listener starts at app launch** — no purchase is missed
2. **Entitlement is checked on every feature call** — caching is risky
3. **Restore runs when the user requests it** — not automatically
4. **Server-side validation for critical operations** — client-only validation is not enough
5. **Test in Sandbox, verify in production** — every flow must pass in Sandbox

---

## SECTION 1 — PRODUCT DEFINITION

### Product ID Enum

```swift
// All product IDs in one place — no scattered string literals
enum ProductID: String, CaseIterable {
    // Subscriptions
    case premiumMonthly  = "com.nurever.premium.monthly"
    case premiumAnnual   = "com.nurever.premium.annual"

    // One-time purchases
    case dhikrPack       = "com.nurever.dhikr.pack"
    case adRemoval       = "com.nurever.noads"
}
```

---

## SECTION 2 — STORE SERVICE

```swift
import StoreKit

@MainActor
final class StoreService: ObservableObject {
    @Published private(set) var products: [Product] = []
    @Published private(set) var purchasedProductIDs: Set<String> = []
    @Published private(set) var isLoading = false

    private var transactionListener: Task<Void, Never>?

    init() {
        transactionListener = listenForTransactions()
    }

    deinit {
        transactionListener?.cancel()
    }

    // MARK: - Transaction Listener (active throughout the app)

    private func listenForTransactions() -> Task<Void, Never> {
        Task(priority: .background) { [weak self] in
            for await result in Transaction.updates {
                await self?.handle(transactionResult: result)
            }
        }
    }

    private func handle(transactionResult result: VerificationResult<Transaction>) async {
        switch result {
        case .verified(let transaction):
            await updatePurchasedProducts()
            await transaction.finish()
        case .unverified:
            break // invalid signature — ignore
        }
    }

    // MARK: - Product Loading

    func loadProducts() async {
        isLoading = true
        defer { isLoading = false }
        do {
            products = try await Product.products(
                for: ProductID.allCases.map(\.rawValue)
            )
            // Sort by price
            products.sort { $0.price < $1.price }
        } catch {
            products = []
        }
    }

    // MARK: - Purchase

    enum PurchaseError: LocalizedError {
        case cancelled
        case pending
        case failed(Error)
        case verificationFailed

        var errorDescription: String? {
            switch self {
            case .cancelled:           return L("iap.error.cancelled")
            case .pending:             return L("iap.error.pending")
            case .verificationFailed:  return L("iap.error.verification")
            case .failed:              return L("iap.error.failed")
            }
        }
    }

    func purchase(_ product: Product) async throws {
        let result = try await product.purchase()
        switch result {
        case .success(let verification):
            switch verification {
            case .verified(let transaction):
                await updatePurchasedProducts()
                await transaction.finish()
            case .unverified:
                throw PurchaseError.verificationFailed
            }
        case .userCancelled:
            throw PurchaseError.cancelled
        case .pending:
            throw PurchaseError.pending
        @unknown default:
            break
        }
    }

    // MARK: - Entitlement Check

    func isEntitled(to productID: ProductID) async -> Bool {
        // Fresh check on every call — do not cache
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == productID.rawValue,
               transaction.revocationDate == nil {
                return true
            }
        }
        return false
    }

    // Subscription status
    func subscriptionStatus() async -> Product.SubscriptionInfo.Status? {
        guard let product = products.first(where: {
            $0.productID == ProductID.premiumAnnual.rawValue ||
            $0.productID == ProductID.premiumMonthly.rawValue
        }) else { return nil }

        let statuses = try? await product.subscription?.status
        return statuses?.first { $0.state == .subscribed }
    }

    // MARK: - Restore

    func restorePurchases() async throws {
        try await AppStore.sync()
        await updatePurchasedProducts()
    }

    // MARK: - Helpers

    private func updatePurchasedProducts() async {
        var ids = Set<String>()
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result, tx.revocationDate == nil {
                ids.insert(tx.productID)
            }
        }
        purchasedProductIDs = ids
    }

    func product(for id: ProductID) -> Product? {
        products.first { $0.productID == id.rawValue }
    }
}
```

---

## SECTION 3 — SUBSCRIPTION STATUS

```swift
// Subscription info model
struct SubscriptionInfo {
    let isActive: Bool
    let expirationDate: Date?
    let isInGracePeriod: Bool
    let willAutoRenew: Bool
    let productID: String

    var daysRemaining: Int? {
        guard let exp = expirationDate else { return nil }
        return Calendar.current.dateComponents([.day], from: Date(), to: exp).day
    }
}

extension StoreService {
    func currentSubscriptionInfo() async -> SubscriptionInfo? {
        guard let monthlyProduct = product(for: .premiumMonthly) ??
                                   product(for: .premiumAnnual) else { return nil }

        guard let statuses = try? await monthlyProduct.subscription?.status else { return nil }

        for status in statuses {
            guard case .verified(let transaction) = status.transaction,
                  case .verified(let renewalInfo) = status.renewalInfo else { continue }

            return SubscriptionInfo(
                isActive: status.state == .subscribed || status.state == .inGracePeriod,
                expirationDate: transaction.expirationDate,
                isInGracePeriod: status.state == .inGracePeriod,
                willAutoRenew: renewalInfo.willAutoRenew,
                productID: transaction.productID
            )
        }
        return nil
    }
}
```

---

## SECTION 4 — PAYWALL UI

```swift
// Paywall ViewModel
@MainActor
final class PaywallViewModel: ObservableObject {
    @Published var products: [Product] = []
    @Published var isLoading = false
    @Published var isPurchasing = false
    @Published var errorMessage: String?
    @Published var selectedProduct: Product?

    private let store: StoreService
    var onPurchaseSuccess: (() -> Void)?

    init(store: StoreService) {
        self.store = store
    }

    func onAppear() async {
        isLoading = true
        await store.loadProducts()
        products = store.products
        selectedProduct = products.first { $0.productID == ProductID.premiumAnnual.rawValue }
        isLoading = false
    }

    func purchase() async {
        guard let product = selectedProduct else { return }
        isPurchasing = true
        errorMessage = nil
        defer { isPurchasing = false }
        do {
            try await store.purchase(product)
            onPurchaseSuccess?()
        } catch StoreService.PurchaseError.cancelled {
            // silent — user cancelled
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restore() async {
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            try await store.restorePurchases()
            if !store.purchasedProductIDs.isEmpty {
                onPurchaseSuccess?()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func savings(for annual: Product, monthly: Product) -> String? {
        let annualMonthly = annual.price / 12
        let monthly = monthly.price
        guard monthly > 0 else { return nil }
        let saving = ((monthly - annualMonthly) / monthly * 100)
        return "%\(Int(saving.rounded())) \(L("iap.savings"))"
    }
}

// Paywall SwiftUI View
struct PaywallView: View {
    @StateObject private var vm: PaywallViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            // Header
            PaywallHeaderView()

            // Features
            PaywallFeaturesView()

            Spacer()

            // Products
            VStack(spacing: 12) {
                ForEach(vm.products, id: \.id) { product in
                    ProductRowView(
                        product: product,
                        isSelected: vm.selectedProduct?.id == product.id,
                        savingsText: savingsText(for: product)
                    ) {
                        vm.selectedProduct = product
                    }
                }
            }
            .padding(.horizontal)

            // Purchase button
            Button {
                Task { await vm.purchase() }
            } label: {
                if vm.isPurchasing {
                    ProgressView()
                } else {
                    Text(L("iap.subscribe"))
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(vm.isPurchasing || vm.selectedProduct == nil)
            .padding()

            // Restore
            Button(L("iap.restore")) {
                Task { await vm.restore() }
            }
            .font(.footnote)
            .foregroundColor(.secondary)

            // Terms
            PaywallFooterView() // Privacy, Terms of Use links
        }
        .task { await vm.onAppear() }
        .alert(L("common.error"), isPresented: .constant(vm.errorMessage != nil)) {
            Button(L("common.ok")) { vm.errorMessage = nil }
        } message: {
            Text(vm.errorMessage ?? "")
        }
    }

    private func savingsText(for product: Product) -> String? {
        guard product.productID == ProductID.premiumAnnual.rawValue,
              let monthly = vm.products.first(where: { $0.productID == ProductID.premiumMonthly.rawValue })
        else { return nil }
        return vm.savings(for: product, monthly: monthly)
    }
}
```

---

## SECTION 5 — FEATURE GATE (Entitlement Check)

```swift
// Premium feature protection
struct PremiumGate<Content: View>: View {
    @EnvironmentObject private var store: StoreService
    @State private var isEntitled = false
    @State private var showPaywall = false
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        Group {
            if isEntitled {
                content
            } else {
                Button(L("iap.unlockPremium")) {
                    showPaywall = true
                }
                .sheet(isPresented: $showPaywall) {
                    PaywallView(store: store)
                }
            }
        }
        .task {
            isEntitled = await store.isEntitled(to: .premiumMonthly)
                      || await store.isEntitled(to: .premiumAnnual)
        }
    }
}

// Usage
struct AdvancedDhikrView: View {
    var body: some View {
        PremiumGate {
            // Only premium users see this
            DhikrContentView()
        }
    }
}
```

---

## SECTION 6 — SERVER-SIDE VALIDATION

```swift
// Send App Store Receipt to server for critical operations
// (subscription status, fraud check)

extension StoreService {
    // Send JWS transaction token to server
    func verifyWithServer(transaction: Transaction) async throws -> Bool {
        // Get the JWS representation of the transaction
        guard let jwsRepresentation = transaction.jwsRepresentation else { return false }

        // Send to your server — server validates against Apple's certificate
        let response = try await apiService.post(
            endpoint: "/v1/iap/verify",
            body: ["jws": jwsRepresentation]
        )
        return response.isValid
    }
}

// Node.js server side (coordinated with backend-arch)
// POST /v1/iap/verify
// Body: { jws: "eyJhbGciOiJFUzI1NiIsIng1YyI6..." }
// Validate Apple's JWS format with node-apple-jws or manual ECDSA
```

---

## SANDBOX TESTING

```swift
// For Sandbox testing:
// 1. Simulator or real device — both work
// 2. Settings > App Store > Sandbox Account — add test account
// 3. Purchase → no card required outside TestFlight
// 4. Subscription renewal is accelerated in Sandbox:
//    1 week = 3 minutes, monthly = 5 minutes, annual = 1 hour
// 5. Simulate in unit tests with StoreKitTest framework:

import StoreKitTest

final class IAPTests: XCTestCase {
    var testSession: SKTestSession!

    override func setUp() async throws {
        testSession = try SKTestSession(configurationFileNamed: "Products") // .storekit file
        testSession.resetToDefaultState()
        testSession.disableDialogs = true // suppress system dialog
        testSession.clearTransactions()
    }

    func test_purchase_premiumMonthly_grantsEntitlement() async throws {
        let store = StoreService()
        await store.loadProducts()

        guard let product = store.product(for: .premiumMonthly) else {
            XCTFail("Product could not be loaded")
            return
        }

        try await store.purchase(product)
        let entitled = await store.isEntitled(to: .premiumMonthly)
        XCTAssertTrue(entitled)
    }
}
```

---

## ANTI-PATTERN LIST

```swift
// ❌ Not starting transaction listener — purchases get lost
// → must start inside StoreService init()

// ❌ Caching entitlement
@Published var isPremium = false // ❌ may be stale after app restart
// → fresh check with Transaction.currentEntitlements on every use

// ❌ Not calling Transaction.finish()
// → every verified transaction must be closed with finish()

// ❌ Processing an unverified transaction
case .unverified: grantAccess() // ❌ do not grant without JWS verification
// → ignore unverified

// ❌ Writing product IDs as string literals
let id = "com.nurever.premium.monthly" // ❌ risk of typos
// → use ProductID enum

// ❌ Showing the paywall at app launch
// → show after the user has seen value

// ❌ Calling Restore automatically
await store.restorePurchases() // ❌ on every launch — unnecessary API call
// → only when the user taps the "Restore" button
```

---

## TASK

$ARGUMENTS
