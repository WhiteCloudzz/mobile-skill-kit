---
name: android-iap
description: Implement in-app purchases and subscriptions with Google Play Billing Library.
             Product queries, purchase flow, subscription management, purchase verification,
             BillingClient lifecycle, BillingRepository architecture.
             Use when adding a new product, designing a purchase flow, or debugging IAP errors.
argument-hint: "[what you want to do: subscription, one-time purchase, restore, etc.]"
---

# Google Play Billing Reference

## CORE PRINCIPLES

1. **Manage BillingClient connection** — reconnect on disconnect, queue purchase operations
2. **Verify purchases server-side** — only send `purchaseToken`, let the server determine product details
3. **Handle pending purchases** — do not ignore `PENDING` state
4. **Consume one-time products** — they cannot be repurchased without consuming
5. **Acknowledge subscriptions** — auto-refunded if not acknowledged within 3 days

---

## DEPENDENCIES

```kotlin
// build.gradle.kts (app)
dependencies {
    implementation("com.android.billingclient:billing-ktx:7.0.0")
}
```

---

## BILLING REPOSITORY

```kotlin
// data/billing/BillingRepository.kt
// open — tests can extend with FakeBillingRepository
// No @Inject constructor — provided by BillingModule
@Singleton
open class BillingRepository(
    @ApplicationContext private val context: Context
) {
    private val _billingState = MutableStateFlow<BillingState>(BillingState.Disconnected)
    open val billingState: StateFlow<BillingState> = _billingState.asStateFlow()

    private val _purchases = MutableStateFlow<List<Purchase>>(emptyList())
    open val purchases: StateFlow<List<Purchase>> = _purchases.asStateFlow()

    private var billingClient: BillingClient? = null

    fun connect() {
        reconnectAttempts = 0
        billingClient = BillingClient.newBuilder(context)
            .setListener { billingResult, purchases ->
                if (billingResult.responseCode == BillingClient.BillingResponseCode.OK) {
                    purchases?.let { processPurchases(it) }
                }
            }
            .enablePendingPurchases(
                PendingPurchasesParams.newBuilder().enableOneTimeProducts().build()
            )
            .build()

        billingClient?.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(result: BillingResult) {
                if (result.responseCode == BillingClient.BillingResponseCode.OK) {
                    _billingState.value = BillingState.Connected
                    queryPurchases()
                } else {
                    _billingState.value = BillingState.Error(result.debugMessage)
                }
            }

            override fun onBillingServiceDisconnected() {
                _billingState.value = BillingState.Disconnected
                // Retry with exponential backoff
                reconnectWithDelay()
            }
        })
    }

    fun disconnect() {
        billingClient?.endConnection()
        billingClient = null
    }

    private var reconnectAttempts = 0

    private fun reconnectWithDelay() {
        val delayMs = minOf(1000L shl reconnectAttempts, 30_000L) // 1s, 2s, 4s … max 30s
        reconnectAttempts++
        android.os.Handler(android.os.Looper.getMainLooper()).postDelayed(
            { connect() }, delayMs
        )
    }

    suspend fun queryProducts(productIds: List<String>): List<ProductDetails> {
        val client = billingClient ?: return emptyList()

        val params = QueryProductDetailsParams.newBuilder()
            .setProductList(
                productIds.map { id ->
                    QueryProductDetailsParams.Product.newBuilder()
                        .setProductId(id)
                        .setProductType(BillingClient.ProductType.SUBS)
                        .build()
                }
            )
            .build()

        val result = client.queryProductDetails(params)
        return if (result.billingResult.responseCode == BillingClient.BillingResponseCode.OK) {
            result.productDetailsList ?: emptyList()
        } else {
            emptyList()
        }
    }

    fun launchBillingFlow(activity: Activity, productDetails: ProductDetails): BillingResult {
        val client = billingClient ?: return BillingResult.newBuilder()
            .setResponseCode(BillingClient.BillingResponseCode.SERVICE_DISCONNECTED)
            .build()

        val offerToken = productDetails.subscriptionOfferDetails?.firstOrNull()?.offerToken

        val productDetailsParams = BillingFlowParams.ProductDetailsParams.newBuilder()
            .setProductDetails(productDetails)
            .apply { offerToken?.let { setOfferToken(it) } }
            .build()

        val params = BillingFlowParams.newBuilder()
            .setProductDetailsParamsList(listOf(productDetailsParams))
            .build()

        return client.launchBillingFlow(activity, params)
    }

    private fun queryPurchases() {
        billingClient?.queryPurchasesAsync(
            QueryPurchasesParams.newBuilder()
                .setProductType(BillingClient.ProductType.SUBS)
                .build()
        ) { result, purchases ->
            if (result.responseCode == BillingClient.BillingResponseCode.OK) {
                processPurchases(purchases)
            }
        }
    }

    private fun processPurchases(purchases: List<Purchase>) {
        val activePurchases = purchases.filter {
            it.purchaseState == Purchase.PurchaseState.PURCHASED
        }
        _purchases.value = activePurchases

        activePurchases.forEach { purchase ->
            if (!purchase.isAcknowledged) {
                acknowledgePurchase(purchase)
            }
        }
    }

    private fun acknowledgePurchase(purchase: Purchase) {
        val params = AcknowledgePurchaseParams.newBuilder()
            .setPurchaseToken(purchase.purchaseToken)
            .build()

        billingClient?.acknowledgePurchase(params) { result ->
            if (result.responseCode != BillingClient.BillingResponseCode.OK) {
                // Log error — acknowledge should also be done server-side
            }
        }
    }
}

sealed class BillingState {
    object Disconnected : BillingState()
    object Connected    : BillingState()
    data class Error(val message: String) : BillingState()
}
```

---

## HILT MODULE

```kotlin
// di/BillingModule.kt
@Module
@InstallIn(SingletonComponent::class)
object BillingModule {

    @Provides
    @Singleton
    fun provideBillingRepository(
        @ApplicationContext context: Context
    ): BillingRepository = BillingRepository(context)
}
```

---

## PRODUCT DEFINITIONS

```kotlin
// domain/billing/Product.kt
enum class NureverProduct(val productId: String) {
    PREMIUM_MONTHLY("nurever_premium_monthly"),
    PREMIUM_YEARLY("nurever_premium_yearly");

    companion object {
        val all = values().map { it.productId }
    }
}
```

---

## VIEWMODEL

```kotlin
// ui/paywall/PaywallViewModel.kt
@HiltViewModel
class PaywallViewModel @Inject constructor(
    private val billingRepository: BillingRepository,
    private val userRepository: UserRepository
) : ViewModel() {

    private val _uiState = MutableStateFlow<PaywallUiState>(PaywallUiState.Loading)
    val uiState: StateFlow<PaywallUiState> = _uiState.asStateFlow()

    private val _events = MutableSharedFlow<PaywallEvent>()
    val events: SharedFlow<PaywallEvent> = _events.asSharedFlow()

    private var monthlyProduct: ProductDetails? = null
    private var yearlyProduct: ProductDetails? = null

    init {
        loadProducts()
        observePurchases()
    }

    private fun loadProducts() {
        viewModelScope.launch {
            // Load once billing connection is ready
            billingRepository.billingState
                .filter { it is BillingState.Connected }
                .take(1)
                .collect {
                    val products = billingRepository.queryProducts(NureverProduct.all)
                    monthlyProduct = products.find { it.productId == NureverProduct.PREMIUM_MONTHLY.productId }
                    yearlyProduct  = products.find { it.productId == NureverProduct.PREMIUM_YEARLY.productId }

                    if (products.isEmpty()) {
                        _uiState.value = PaywallUiState.Error("Could not load products")
                    } else {
                        _uiState.value = PaywallUiState.Success(
                            monthlyPrice = monthlyProduct?.formattedPrice() ?: "",
                            yearlyPrice  = yearlyProduct?.formattedPrice() ?: ""
                        )
                    }
                }
        }
    }

    private fun observePurchases() {
        viewModelScope.launch {
            billingRepository.purchases.collect { purchases ->
                if (purchases.isNotEmpty()) {
                    val token = purchases.first().purchaseToken
                    verifyWithServer(token)
                }
            }
        }
    }

    fun onMonthlySelected(activity: Activity) {
        val product = monthlyProduct ?: return
        billingRepository.launchBillingFlow(activity, product)
    }

    fun onYearlySelected(activity: Activity) {
        val product = yearlyProduct ?: return
        billingRepository.launchBillingFlow(activity, product)
    }

    fun onRestorePressed() {
        // Purchase query is automatic — just give user feedback
        viewModelScope.launch {
            val hasPurchase = billingRepository.purchases.value.isNotEmpty()
            if (hasPurchase) {
                _events.emit(PaywallEvent.RestoreSuccess)
            } else {
                _events.emit(PaywallEvent.RestoreNotFound)
            }
        }
    }

    private fun verifyWithServer(purchaseToken: String) {
        viewModelScope.launch {
            userRepository.verifyPurchase(purchaseToken)
                .onSuccess {
                    _events.emit(PaywallEvent.PurchaseSuccess)
                }
                .onFailure {
                    _events.emit(PaywallEvent.PurchaseFailed(it.message ?: ""))
                }
        }
    }
}

// Extension — price string
fun ProductDetails.formattedPrice(): String =
    subscriptionOfferDetails?.firstOrNull()
        ?.pricingPhases?.pricingPhaseList?.firstOrNull()
        ?.formattedPrice ?: ""

sealed class PaywallUiState {
    object Loading : PaywallUiState()
    data class Success(val monthlyPrice: String, val yearlyPrice: String) : PaywallUiState()
    data class Error(val message: String) : PaywallUiState()
}

sealed class PaywallEvent {
    object PurchaseSuccess  : PaywallEvent()
    data class PurchaseFailed(val message: String) : PaywallEvent()
    object RestoreSuccess   : PaywallEvent()
    object RestoreNotFound  : PaywallEvent()
}
```

---

## PAYWALL SCREEN (Compose)

```kotlin
@Composable
fun PaywallScreen(
    onDismiss: () -> Unit,
    viewModel: PaywallViewModel = hiltViewModel()
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbarHostState = remember { SnackbarHostState() }
    val context = LocalContext.current

    LaunchedEffect(Unit) {
        viewModel.events.collect { event ->
            when (event) {
                PaywallEvent.PurchaseSuccess  -> onDismiss()
                PaywallEvent.RestoreSuccess   -> snackbarHostState.showSnackbar("Subscription restored")
                PaywallEvent.RestoreNotFound  -> snackbarHostState.showSnackbar("No active subscription found")
                is PaywallEvent.PurchaseFailed -> snackbarHostState.showSnackbar(event.message)
            }
        }
    }

    Scaffold(snackbarHost = { SnackbarHost(snackbarHostState) }) { padding ->
        when (val state = uiState) {
            is PaywallUiState.Loading -> CircularProgressIndicator(Modifier.fillMaxSize().wrapContentSize())
            is PaywallUiState.Error   -> Text(state.message, modifier = Modifier.padding(16.dp))
            is PaywallUiState.Success -> {
                PaywallContent(
                    monthlyPrice = state.monthlyPrice,
                    yearlyPrice  = state.yearlyPrice,
                    onMonthly    = { viewModel.onMonthlySelected(context as Activity) },
                    onYearly     = { viewModel.onYearlySelected(context as Activity) },
                    onRestore    = viewModel::onRestorePressed,
                    onDismiss    = onDismiss,
                    modifier     = Modifier.padding(padding)
                )
            }
        }
    }
}
```

---

## APP START — BILLING CONNECTION

```kotlin
// MainActivity.kt
@AndroidEntryPoint
class MainActivity : AppCompatActivity() {

    @Inject lateinit var billingRepository: BillingRepository

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // ...
        billingRepository.connect()
    }

    override fun onDestroy() {
        super.onDestroy()
        billingRepository.disconnect()
    }
}
```

---

## SERVER VERIFICATION

```kotlin
// data/repository/UserRepository.kt
suspend fun verifyPurchase(purchaseToken: String): Result<Unit> {
    return try {
        val request = VerifyPurchaseRequest(purchaseToken = purchaseToken)
        apiService.verifyPurchase(request)  // POST /purchases/verify
        Result.success(Unit)
    } catch (e: Exception) {
        Result.failure(e)
    }
}

// API — send only the token, product ID is determined server-side
data class VerifyPurchaseRequest(
    @SerializedName("purchase_token") val purchaseToken: String
)
```

---

## PREMIUM STATUS CHECK

```kotlin
// Is user premium — based on server-provided info
@HiltViewModel
class MainViewModel @Inject constructor(
    private val userRepository: UserRepository,
    private val billingRepository: BillingRepository
) : ViewModel() {

    val isPremium: StateFlow<Boolean> = combine(
        userRepository.currentUser,
        billingRepository.purchases
    ) { user, purchases ->
        user?.isPremium == true || purchases.isNotEmpty()
    }.stateIn(viewModelScope, SharingStarted.Eagerly, false)
}
```

---

## TESTING

```kotlin
class BillingRepositoryTest {
    // BillingClient is hard to mock — prefer integration tests
    // Use Fake BillingRepository

    class FakeBillingRepository : BillingRepository(mockk()) {
        private val _purchases = MutableStateFlow<List<Purchase>>(emptyList())
        override val purchases = _purchases.asStateFlow()

        fun simulatePurchase(purchase: Purchase) {
            _purchases.value = listOf(purchase)
        }
    }
}
```

---

## SUBSCRIPTION STATUS VERIFICATION

```kotlin
// Verify active subscription — check purchases StateFlow
class BillingRepository @Inject constructor(
    @ApplicationContext private val context: Context
) {
    // ... (existing BillingClient setup)

    // Active subscription check
    fun isSubscriptionActive(productId: String): Boolean {
        return purchases.value.any { purchase ->
            purchase.products.contains(productId) &&
            purchase.purchaseState == Purchase.PurchaseState.PURCHASED &&
            !purchase.isAcknowledged.not()  // acknowledged = valid
        }
    }

    // Subscription details from ProductDetails
    fun getSubscriptionOffer(
        productDetails: ProductDetails,
        offerToken: String? = null
    ): ProductDetails.SubscriptionOfferDetails? {
        return productDetails.subscriptionOfferDetails?.let { offers ->
            // Use specified offer or cheapest available
            offerToken?.let { token -> offers.find { it.offerToken == token } }
                ?: offers.minByOrNull { offer ->
                    offer.pricingPhases.pricingPhaseList
                        .lastOrNull()?.priceAmountMicros ?: Long.MAX_VALUE
                }
        }
    }

    // Build BillingFlowParams with offer token
    fun buildBillingParams(
        activity: Activity,
        productDetails: ProductDetails
    ): BillingFlowParams {
        val offer = getSubscriptionOffer(productDetails)
            ?: error("No subscription offer found for ${productDetails.productId}")

        val productDetailsParams = BillingFlowParams.ProductDetailsParams.newBuilder()
            .setProductDetails(productDetails)
            .setOfferToken(offer.offerToken)  // ✅ required for subscriptions
            .build()

        return BillingFlowParams.newBuilder()
            .setProductDetailsParamsList(listOf(productDetailsParams))
            .build()
    }
}
```

---

## ONE-TIME PRODUCT CONSUMPTION

```kotlin
// Consumable products (e.g., coins, boosts) must be consumed to be repurchased
class BillingRepository {

    // Consume a one-time purchase
    private suspend fun consumePurchase(purchase: Purchase) {
        val params = ConsumeParams.newBuilder()
            .setPurchaseToken(purchase.purchaseToken)
            .build()

        val result = billingClient.consumePurchase(params)
        if (result.billingResult.responseCode != BillingClient.BillingResponseCode.OK) {
            Timber.e("Consume failed: ${result.billingResult.debugMessage}")
        }
    }

    // In processPurchases — distinguish consumable vs non-consumable
    private suspend fun processPurchase(purchase: Purchase) {
        when {
            purchase.products.contains(COINS_PRODUCT_ID) -> {
                // Consumable — consume then grant
                consumePurchase(purchase)
                grantCoins()
            }
            purchase.products.contains(PREMIUM_PRODUCT_ID) -> {
                // Non-consumable subscription — only acknowledge
                if (!purchase.isAcknowledged) acknowledgePurchase(purchase)
                grantPremium()
            }
        }
    }

    private suspend fun acknowledgePurchase(purchase: Purchase) {
        val params = AcknowledgePurchaseParams.newBuilder()
            .setPurchaseToken(purchase.purchaseToken)
            .build()
        billingClient.acknowledgePurchase(params)
    }
}
```

---

## BILLING RESPONSE CODE HANDLING

```kotlin
// Handle all relevant BillingResponseCode values
fun handleBillingResult(result: BillingResult): BillingError? = when (result.responseCode) {
    BillingClient.BillingResponseCode.OK -> null  // success
    BillingClient.BillingResponseCode.USER_CANCELED -> BillingError.UserCancelled
    BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> BillingError.AlreadyOwned
    BillingClient.BillingResponseCode.BILLING_UNAVAILABLE -> BillingError.BillingUnavailable
    BillingClient.BillingResponseCode.ITEM_UNAVAILABLE -> BillingError.ProductUnavailable
    BillingClient.BillingResponseCode.NETWORK_ERROR -> BillingError.NetworkError
    BillingClient.BillingResponseCode.SERVICE_DISCONNECTED -> {
        // Reconnect and retry
        reconnectWithRetry()
        BillingError.ServiceDisconnected
    }
    else -> BillingError.Unknown(result.debugMessage)
}

sealed class BillingError {
    object UserCancelled : BillingError()
    object AlreadyOwned : BillingError()
    object BillingUnavailable : BillingError()
    object ProductUnavailable : BillingError()
    object NetworkError : BillingError()
    object ServiceDisconnected : BillingError()
    class Unknown(val message: String) : BillingError()
}
```

---

## ANTI-PATTERN LIST

```kotlin
// ❌ Hold BillingClient in Activity — memory leak
class MyActivity : AppCompatActivity() {
    private val billingClient = BillingClient.newBuilder(this)... // ❌
}
// → Use Repository with ApplicationContext

// ❌ Verify purchase only on client side
if (purchase.purchaseState == Purchase.PurchaseState.PURCHASED) {
    unlockPremium() // ❌ can be manipulated
}
// → Verify purchaseToken server-side

// ❌ Grant premium without acknowledging
// → Play automatically refunds if not acknowledged within 3 days

// ❌ Ignore PENDING state
if (purchase.purchaseState == Purchase.PurchaseState.PURCHASED) // skips PENDING
// → Show PENDING state as "processing" in UI

// ❌ Hardcode ProductId everywhere
billingClient.queryProductDetails("nurever_premium_monthly") // ❌ strings scattered
// → Use NureverProduct enum

// ❌ Call launchBillingFlow from ViewModel without Activity
// → Pass Activity reference from fragment/activity
```

---

## TASK

$ARGUMENTS
