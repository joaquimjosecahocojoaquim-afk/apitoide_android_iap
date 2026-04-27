// Flutter plugin for the Aptoide Android Billing SDK.
// Exposes the four-step integration flow documented at
// https://docs.connect.aptoide.com/docs/android-billing-sdk

export 'src/models.dart';

import 'package:flutter/services.dart';
import 'src/models.dart';

/// Main entry-point for the Aptoide Android Billing SDK Flutter plugin.
///
/// All methods are static. Only one billing client instance is active at any
/// time; call [endConnection] before re-initializing if needed.
abstract final class AptoideIapAndroid {
  static const MethodChannel _channel =
      MethodChannel('aptoide_iap_android');

  static const EventChannel _purchasesUpdatedChannel =
      EventChannel('aptoide_iap_android/purchases_updated');

  static const EventChannel _billingStateChannel =
      EventChannel('aptoide_iap_android/billing_state');

  // -------------------------------------------------------------------------
  // Streams
  // -------------------------------------------------------------------------

  /// Emits a [PurchaseUpdateEvent] every time a purchase is initiated or
  /// updated (success **or** failure) via [launchBillingFlow].
  ///
  /// Subscribe to this stream **before** calling [initialize] so you never
  /// miss an event.
  static Stream<PurchaseUpdateEvent> get purchasesUpdatedStream =>
      _purchasesUpdatedChannel.receiveBroadcastStream().map(
            (event) => PurchaseUpdateEvent.fromMap(
                Map<Object?, Object?>.from(event as Map)),
          );

  /// Emits a [BillingStateEvent] whenever the billing service connects or
  /// disconnects.
  static Stream<BillingStateEvent> get billingStateStream =>
      _billingStateChannel.receiveBroadcastStream().map(
            (event) => BillingStateEvent.fromMap(
                Map<Object?, Object?>.from(event as Map)),
          );

  // -------------------------------------------------------------------------
  // Step 1 — Connection
  // -------------------------------------------------------------------------

  /// Initializes and connects the Aptoide Billing Client.
  ///
  /// [publicKey] is the RSA public key from your Aptoide Connect console.
  ///
  /// Returns a [BillingResult] with [BillingResponseCode.ok] on success.
  /// Throws a [PlatformException] on failure (e.g. Wallet app not available
  /// and WebView fallback also fails).
  ///
  /// Call this once per app session, ideally in `main()` or your root widget.
  /// After a successful connection, query pending purchases immediately:
  ///
  /// ```dart
  /// final result = await AptoideIapAndroid.initialize(publicKey: myKey);
  /// if (result.isOk) {
  ///   await checkPendingConsumables();
  ///   await checkActiveSubscriptions();
  /// }
  /// ```
  static Future<BillingResult> initialize({required String publicKey}) async {
    final map = await _channel.invokeMapMethod<Object?, Object?>(
      'initialize',
      {'publicKey': publicKey},
    );
    return BillingResult.fromMap(map!);
  }

  /// Disconnects the billing client and releases all resources.
  static Future<void> endConnection() =>
      _channel.invokeMethod<void>('endConnection');

  /// Returns `true` if the billing client is connected and ready.
  static Future<bool> get isReady async =>
      (await _channel.invokeMethod<bool>('isReady')) ?? false;

  // -------------------------------------------------------------------------
  // Step 2 — Query products
  // -------------------------------------------------------------------------

  /// Queries Aptoide Connect for the details of the given [productIds].
  ///
  /// [productType] must match the type of product registered in the console.
  ///
  /// **Important:** Use the returned [ProductDetails.oneTimePurchaseOfferDetails]
  /// or subscription pricing to display prices in your UI. This is required
  /// for app review approval.
  static Future<QueryProductDetailsResult> queryProductDetails({
    required List<String> productIds,
    required ProductType productType,
  }) async {
    final map = await _channel.invokeMapMethod<Object?, Object?>(
      'queryProductDetails',
      {
        'productIds': productIds,
        'productType': productType.toNative(),
      },
    );
    return QueryProductDetailsResult.fromMap(map!);
  }

  // -------------------------------------------------------------------------
  // Step 3 — Launch purchase
  // -------------------------------------------------------------------------

  /// Launches the Aptoide Billing purchase flow for [productId].
  ///
  /// The [productId] must have been returned from a prior [queryProductDetails]
  /// call in this session (the native side caches it). If not, the SDK will
  /// perform the query automatically.
  ///
  /// [obfuscatedAccountId] — opaque identifier linking the purchase to a user
  /// in your system. Required when [freeTrial] is `true`. It is NOT returned
  /// inside the [Purchase] object, but is available on [Purchase.obfuscatedAccountId]
  /// when retrieved via [queryPurchases].
  ///
  /// [developerPayload] — arbitrary string you can attach to the purchase for
  /// your own back-end verification logic.
  ///
  /// [freeTrial] — set to `true` to start a free-trial subscription flow.
  /// Requires [obfuscatedAccountId] and [FeatureType.freeTrials] support.
  /// If the user has already consumed their trial, billing falls back to a
  /// normal subscription automatically.
  ///
  /// Returns a [BillingResult] indicating whether the flow was launched.
  /// The actual purchase outcome arrives via [purchasesUpdatedStream].
  static Future<BillingResult> launchBillingFlow({
    required String productId,
    required ProductType productType,
    String? obfuscatedAccountId,
    String? developerPayload,
    bool freeTrial = false,
  }) async {
    final map = await _channel.invokeMapMethod<Object?, Object?>(
      'launchBillingFlow',
      {
        'productId': productId,
        'productType': productType.toNative(),
        'obfuscatedAccountId': ?obfuscatedAccountId,
        'developerPayload': ?developerPayload,
        'freeTrial': freeTrial,
      },
    );
    return BillingResult.fromMap(map!);
  }

  // -------------------------------------------------------------------------
  // Step 4 — Process / consume purchases
  // -------------------------------------------------------------------------

  /// Queries all current purchases of the given [productType].
  ///
  /// Call this on startup to handle purchases that were not fully processed
  /// in a previous session (e.g. app crash after payment but before delivery).
  ///
  /// For [ProductType.subs], the result includes both active and pending
  /// subscriptions. Remove subscriptions from the user that are absent from
  /// this list.
  static Future<QueryPurchasesResult> queryPurchases(
    ProductType productType,
  ) async {
    final map = await _channel.invokeMapMethod<Object?, Object?>(
      'queryPurchases',
      {'productType': productType.toNative()},
    );
    return QueryPurchasesResult.fromMap(map!);
  }

  /// Consumes the purchase identified by [purchaseToken].
  ///
  /// Must be called **after** validating the purchase server-side **and**
  /// delivering the item to the user.
  ///
  /// - For consumables: allows the user to buy the item again.
  /// - For subscriptions: makes the subscription active. Safe to call more
  ///   than once.
  ///
  /// Note: unconsumed purchases are automatically refunded after 48 hours.
  static Future<ConsumeResult> consumePurchase({
    required String purchaseToken,
  }) async {
    final map = await _channel.invokeMapMethod<Object?, Object?>(
      'consumePurchase',
      {'purchaseToken': purchaseToken},
    );
    return ConsumeResult.fromMap(map!);
  }

  // -------------------------------------------------------------------------
  // Utilities
  // -------------------------------------------------------------------------

  /// Returns `0` if [feature] is supported by the currently connected billing
  /// service, or a non-zero [BillingResponseCode] otherwise.
  static Future<int> isFeatureSupported(FeatureType feature) async =>
      (await _channel.invokeMethod<int>(
        'isFeatureSupported',
        {'feature': feature.toNative()},
      )) ??
      BillingResponseCode.error;
}
