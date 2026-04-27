package com.aptoide.iap.android

import android.app.Activity
import android.content.Context
import android.os.Handler
import android.os.Looper
import com.aptoide.sdk.billing.AptoideBillingClient
import com.aptoide.sdk.billing.AptoideBillingClientStateListener
import com.aptoide.sdk.billing.BillingFlowParams
import com.aptoide.sdk.billing.BillingResponseCode
import com.aptoide.sdk.billing.BillingResult
import com.aptoide.sdk.billing.ConsumeParams
import com.aptoide.sdk.billing.ConsumeResponseListener
import com.aptoide.sdk.billing.FeatureType
import com.aptoide.sdk.billing.ProductDetails
import com.aptoide.sdk.billing.ProductType
import com.aptoide.sdk.billing.Purchase
import com.aptoide.sdk.billing.PurchasesUpdatedListener
import com.aptoide.sdk.billing.QueryProductDetailsParams
import com.aptoide.sdk.billing.QueryPurchasesParams
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result

class AptoideIapAndroidPlugin : FlutterPlugin, MethodCallHandler, ActivityAware {

    private lateinit var methodChannel: MethodChannel
    private lateinit var purchasesUpdatedChannel: EventChannel
    private lateinit var billingStateChannel: EventChannel

    private var context: Context? = null
    private var activity: Activity? = null
    private var billingClient: AptoideBillingClient? = null

    private var purchasesUpdatedSink: EventChannel.EventSink? = null
    private var billingStateSink: EventChannel.EventSink? = null

    /** Cache of ProductDetails keyed by productId, populated after queryProductDetails calls. */
    private val productDetailsCache = mutableMapOf<String, ProductDetails>()

    private val mainHandler = Handler(Looper.getMainLooper())

    // -------------------------------------------------------------------------
    // FlutterPlugin
    // -------------------------------------------------------------------------

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext

        methodChannel = MethodChannel(binding.binaryMessenger, "aptoide_iap_android")
        methodChannel.setMethodCallHandler(this)

        purchasesUpdatedChannel =
            EventChannel(binding.binaryMessenger, "aptoide_iap_android/purchases_updated")
        purchasesUpdatedChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                purchasesUpdatedSink = events
            }
            override fun onCancel(arguments: Any?) {
                purchasesUpdatedSink = null
            }
        })

        billingStateChannel =
            EventChannel(binding.binaryMessenger, "aptoide_iap_android/billing_state")
        billingStateChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                billingStateSink = events
            }
            override fun onCancel(arguments: Any?) {
                billingStateSink = null
            }
        })
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel.setMethodCallHandler(null)
        billingClient?.endConnection()
        billingClient = null
        context = null
    }

    // -------------------------------------------------------------------------
    // MethodCallHandler
    // -------------------------------------------------------------------------

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "initialize" -> handleInitialize(call, result)
            "endConnection" -> handleEndConnection(result)
            "isReady" -> result.success(billingClient?.isReady ?: false)
            "queryProductDetails" -> handleQueryProductDetails(call, result)
            "launchBillingFlow" -> handleLaunchBillingFlow(call, result)
            "queryPurchases" -> handleQueryPurchases(call, result)
            "consumePurchase" -> handleConsumePurchase(call, result)
            "isFeatureSupported" -> handleIsFeatureSupported(call, result)
            else -> result.notImplemented()
        }
    }

    // -------------------------------------------------------------------------
    // Handlers
    // -------------------------------------------------------------------------

    private fun handleInitialize(call: MethodCall, result: Result) {
        val ctx = context ?: run {
            result.error("NO_CONTEXT", "Plugin context not available", null)
            return
        }
        val publicKey = call.argument<String>("publicKey") ?: run {
            result.error("INVALID_ARGUMENT", "publicKey is required", null)
            return
        }

        val purchasesUpdatedListener = PurchasesUpdatedListener { billingResult, purchases ->
            val payload = mapOf(
                "billingResult" to billingResultToMap(billingResult),
                "purchases" to purchases.map { purchaseToMap(it) }
            )
            mainHandler.post { purchasesUpdatedSink?.success(payload) }
        }

        billingClient = AptoideBillingClient.newBuilder(ctx)
            .setListener(purchasesUpdatedListener)
            .setPublicKey(publicKey)
            .build()

        billingClient!!.startConnection(object : AptoideBillingClientStateListener {
            private var resultConsumed = false

            override fun onBillingSetupFinished(billingResult: BillingResult) {
                val statePayload = mapOf(
                    "state" to "connected",
                    "billingResult" to billingResultToMap(billingResult)
                )
                mainHandler.post { billingStateSink?.success(statePayload) }

                if (!resultConsumed) {
                    resultConsumed = true
                    mainHandler.post {
                        if (billingResult.responseCode == BillingResponseCode.OK) {
                            result.success(billingResultToMap(billingResult))
                        } else {
                            result.error(
                                "BILLING_SETUP_FAILED",
                                "Billing setup failed: ${billingResult.debugMessage}",
                                billingResultToMap(billingResult)
                            )
                        }
                    }
                }
            }

            override fun onBillingServiceDisconnected() {
                val statePayload = mapOf("state" to "disconnected")
                mainHandler.post { billingStateSink?.success(statePayload) }
            }
        })
    }

    private fun handleEndConnection(result: Result) {
        billingClient?.endConnection()
        billingClient = null
        productDetailsCache.clear()
        result.success(null)
    }

    private fun handleQueryProductDetails(call: MethodCall, result: Result) {
        val client = billingClient ?: run {
            result.error("NOT_INITIALIZED", "Call initialize() first", null)
            return
        }
        val productIds = call.argument<List<String>>("productIds") ?: run {
            result.error("INVALID_ARGUMENT", "productIds is required", null)
            return
        }
        val productTypeStr = call.argument<String>("productType") ?: run {
            result.error("INVALID_ARGUMENT", "productType is required", null)
            return
        }
        val productType = strToProductType(productTypeStr)

        val productList = productIds.map { id ->
            QueryProductDetailsParams.Product.newBuilder()
                .setProductId(id)
                .setProductType(productType)
                .build()
        }
        val params = QueryProductDetailsParams.newBuilder()
            .setProductList(productList)
            .build()

        client.queryProductDetailsAsync(params) { billingResult, productDetailsResult ->
            mainHandler.post {
                if (billingResult.responseCode == BillingResponseCode.OK) {
                    productDetailsResult.productDetailsList.forEach { pd ->
                        productDetailsCache[pd.productId] = pd
                    }
                    result.success(
                        mapOf(
                            "billingResult" to billingResultToMap(billingResult),
                            "productDetailsList" to productDetailsResult.productDetailsList.map {
                                productDetailsToMap(it)
                            },
                            "unfetchedProductList" to productDetailsResult.unfetchedProductList.map {
                                mapOf(
                                    "productId" to it.productId,
                                    "responseCode" to it.responseCode
                                )
                            }
                        )
                    )
                } else {
                    result.error(
                        "QUERY_PRODUCT_DETAILS_FAILED",
                        billingResult.debugMessage,
                        billingResultToMap(billingResult)
                    )
                }
            }
        }
    }

    private fun handleLaunchBillingFlow(call: MethodCall, result: Result) {
        val client = billingClient ?: run {
            result.error("NOT_INITIALIZED", "Call initialize() first", null)
            return
        }
        val act = activity ?: run {
            result.error("NO_ACTIVITY", "No Activity attached to plugin", null)
            return
        }
        if (!client.isReady) {
            result.error("NOT_READY", "Billing service is not ready yet", null)
            return
        }

        val productId = call.argument<String>("productId") ?: run {
            result.error("INVALID_ARGUMENT", "productId is required", null)
            return
        }
        val productTypeStr = call.argument<String>("productType") ?: "inapp"
        val obfuscatedAccountId = call.argument<String>("obfuscatedAccountId")
        val developerPayload = call.argument<String>("developerPayload")
        val freeTrial = call.argument<Boolean>("freeTrial") ?: false

        fun launchWithProductDetails(productDetails: ProductDetails) {
            val productDetailsParams = BillingFlowParams.ProductDetailsParams.newBuilder()
                .setProductDetails(productDetails)
                .build()

            val paramsBuilder = BillingFlowParams.newBuilder()
                .setProductDetailsParamsList(listOf(productDetailsParams))
                .setFreeTrial(freeTrial)

            obfuscatedAccountId?.let { paramsBuilder.setObfuscatedAccountId(it) }
            developerPayload?.let { paramsBuilder.setDeveloperPayload(it) }

            val billingFlowParams = paramsBuilder.build()

            Thread {
                val billingResult = client.launchBillingFlow(act, billingFlowParams)
                mainHandler.post {
                    if (billingResult.responseCode == BillingResponseCode.OK) {
                        result.success(billingResultToMap(billingResult))
                    } else {
                        result.error(
                            "LAUNCH_BILLING_FLOW_FAILED",
                            billingResult.debugMessage,
                            billingResultToMap(billingResult)
                        )
                    }
                }
            }.start()
        }

        val cached = productDetailsCache[productId]
        if (cached != null) {
            launchWithProductDetails(cached)
            return
        }

        // Not cached — re-query before launching
        val productType = strToProductType(productTypeStr)
        val queryParams = QueryProductDetailsParams.newBuilder()
            .setProductList(
                listOf(
                    QueryProductDetailsParams.Product.newBuilder()
                        .setProductId(productId)
                        .setProductType(productType)
                        .build()
                )
            )
            .build()

        client.queryProductDetailsAsync(queryParams) { billingResult, productDetailsResult ->
            mainHandler.post {
                if (billingResult.responseCode != BillingResponseCode.OK ||
                    productDetailsResult.productDetailsList.isEmpty()
                ) {
                    result.error(
                        "PRODUCT_NOT_FOUND",
                        "Could not find product '$productId': ${billingResult.debugMessage}",
                        billingResultToMap(billingResult)
                    )
                    return@post
                }
                val pd = productDetailsResult.productDetailsList[0]
                productDetailsCache[pd.productId] = pd
                launchWithProductDetails(pd)
            }
        }
    }

    private fun handleQueryPurchases(call: MethodCall, result: Result) {
        val client = billingClient ?: run {
            result.error("NOT_INITIALIZED", "Call initialize() first", null)
            return
        }
        val productTypeStr = call.argument<String>("productType") ?: run {
            result.error("INVALID_ARGUMENT", "productType is required", null)
            return
        }
        val params = QueryPurchasesParams.newBuilder()
            .setProductType(strToProductType(productTypeStr))
            .build()

        client.queryPurchasesAsync(params) { billingResult, purchases ->
            mainHandler.post {
                if (billingResult.responseCode == BillingResponseCode.OK) {
                    result.success(
                        mapOf(
                            "billingResult" to billingResultToMap(billingResult),
                            "purchases" to purchases.map { purchaseToMap(it) }
                        )
                    )
                } else {
                    result.error(
                        "QUERY_PURCHASES_FAILED",
                        billingResult.debugMessage,
                        billingResultToMap(billingResult)
                    )
                }
            }
        }
    }

    private fun handleConsumePurchase(call: MethodCall, result: Result) {
        val client = billingClient ?: run {
            result.error("NOT_INITIALIZED", "Call initialize() first", null)
            return
        }
        val purchaseToken = call.argument<String>("purchaseToken") ?: run {
            result.error("INVALID_ARGUMENT", "purchaseToken is required", null)
            return
        }
        val params = ConsumeParams.newBuilder()
            .setPurchaseToken(purchaseToken)
            .build()

        client.consumeAsync(
            params,
            ConsumeResponseListener { billingResult, token ->
                mainHandler.post {
                    if (billingResult.responseCode == BillingResponseCode.OK) {
                        result.success(
                            mapOf(
                                "billingResult" to billingResultToMap(billingResult),
                                "purchaseToken" to token
                            )
                        )
                    } else {
                        result.error(
                            "CONSUME_FAILED",
                            billingResult.debugMessage,
                            billingResultToMap(billingResult)
                        )
                    }
                }
            }
        )
    }

    private fun handleIsFeatureSupported(call: MethodCall, result: Result) {
        val client = billingClient ?: run {
            result.error("NOT_INITIALIZED", "Call initialize() first", null)
            return
        }
        val feature = call.argument<String>("feature") ?: run {
            result.error("INVALID_ARGUMENT", "feature is required", null)
            return
        }
        val featureType = when (feature) {
            "subscriptions" -> FeatureType.SUBSCRIPTIONS
            "free_trials" -> FeatureType.FREE_TRIALS
            "obfuscated_account_id" -> FeatureType.OBFUSCATED_ACCOUNT_ID
            else -> {
                result.error("UNKNOWN_FEATURE", "Unknown feature: $feature", null)
                return
            }
        }
        // isFeatureSupported returns BillingResult; expose only responseCode to Dart
        result.success(client.isFeatureSupported(featureType).responseCode)
    }

    // -------------------------------------------------------------------------
    // ActivityAware
    // -------------------------------------------------------------------------

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    // -------------------------------------------------------------------------
    // Mapping helpers
    // -------------------------------------------------------------------------

    private fun strToProductType(type: String): String =
        if (type == "subs") ProductType.SUBS else ProductType.INAPP

    private fun billingResultToMap(billingResult: BillingResult): Map<String, Any?> = mapOf(
        "responseCode" to billingResult.responseCode,
        "debugMessage" to billingResult.debugMessage
    )

    private fun purchaseToMap(purchase: Purchase): Map<String, Any?> = mapOf(
        "purchaseToken" to purchase.purchaseToken,
        "orderId" to purchase.orderId,
        "packageName" to purchase.packageName,
        "products" to purchase.products,
        "purchaseTime" to purchase.purchaseTime,
        "purchaseState" to purchase.purchaseState,
        "developerPayload" to purchase.developerPayload,
        "obfuscatedAccountId" to purchase.accountIdentifiers?.obfuscatedAccountId,
        "signature" to purchase.signature,
        "originalJson" to purchase.originalJson
    )

    private fun productDetailsToMap(productDetails: ProductDetails): Map<String, Any?> {
        val map = mutableMapOf<String, Any?>(
            "productId" to productDetails.productId,
            "productType" to if (productDetails.productType == ProductType.SUBS) "subs" else "inapp",
            "title" to productDetails.title,
            "description" to productDetails.description
        )

        productDetails.oneTimePurchaseOfferDetails?.let { oneTime ->
            map["oneTimePurchaseOfferDetails"] = mapOf(
                "formattedPrice" to oneTime.formattedPrice,
                "priceAmountMicros" to oneTime.priceAmountMicros,
                "priceCurrencyCode" to oneTime.priceCurrencyCode
            )
        }

        productDetails.subscriptionOfferDetails?.let { offers ->
            map["subscriptionOfferDetails"] = offers.map { offer ->
                mapOf(
                    "offerId" to offer.offerId,
                    "pricingPhases" to offer.pricingPhases.pricingPhaseList.map { phase ->
                        mapOf(
                            "formattedPrice" to phase.formattedPrice,
                            "priceAmountMicros" to phase.priceAmountMicros,
                            "priceCurrencyCode" to phase.priceCurrencyCode,
                            "billingPeriod" to phase.billingPeriod,
                            "billingCycleCount" to phase.billingCycleCount,
                            "recurrenceMode" to phase.recurrenceMode
                        )
                    }
                )
            }
        }

        return map
    }
}
