/// Response codes returned by the Aptoide Billing SDK.
/// A value of [ok] (0) indicates success; all others indicate an error.
abstract final class BillingResponseCode {
  static const int featureNotSupported = -2;
  static const int ok = 0;
  static const int userCanceled = 1;
  static const int serviceUnavailable = 2;
  static const int billingUnavailable = 3;
  static const int itemUnavailable = 4;
  static const int developerError = 5;
  static const int error = 6;
  static const int itemAlreadyOwned = 7;
  static const int itemNotOwned = 8;
  static const int tooManyRequests = 1429;
}

/// Identifies a product type.
enum ProductType {
  /// One-time consumable or non-consumable in-app purchase.
  inapp,

  /// Recurring subscription.
  subs;


  String toNative() => name; // 'inapp' | 'subs'

  static ProductType fromNative(String value) =>
      value == 'subs' ? ProductType.subs : ProductType.inapp;
}

/// Feature flags that can be queried with [AptoideIapAndroid.isFeatureSupported].
enum FeatureType {
  freeTrials('free_trials'),
  obfuscatedAccountId('obfuscated_account_id');

  const FeatureType(this._nativeKey);
  final String _nativeKey;
  String toNative() => _nativeKey;
}

// ---------------------------------------------------------------------------
// BillingResult
// ---------------------------------------------------------------------------

/// Result returned by most billing operations.
class BillingResult {
  /// One of the [BillingResponseCode] constants.
  final int responseCode;
  final String debugMessage;

  const BillingResult({required this.responseCode, required this.debugMessage});

  bool get isOk => responseCode == BillingResponseCode.ok;

  factory BillingResult.fromMap(Map<Object?, Object?> map) => BillingResult(
        responseCode: (map['responseCode'] as num).toInt(),
        debugMessage: (map['debugMessage'] as String?) ?? '',
      );

  @override
  String toString() =>
      'BillingResult(responseCode: $responseCode, debugMessage: $debugMessage)';
}

// ---------------------------------------------------------------------------
// ProductDetails
// ---------------------------------------------------------------------------

/// Pricing information for a one-time purchase.
class OneTimePurchaseOfferDetails {
  final String formattedPrice;
  final int priceAmountMicros;
  final String priceCurrencyCode;

  const OneTimePurchaseOfferDetails({
    required this.formattedPrice,
    required this.priceAmountMicros,
    required this.priceCurrencyCode,
  });

  factory OneTimePurchaseOfferDetails.fromMap(Map<Object?, Object?> map) =>
      OneTimePurchaseOfferDetails(
        formattedPrice: map['formattedPrice'] as String? ?? '',
        priceAmountMicros: (map['priceAmountMicros'] as num?)?.toInt() ?? 0,
        priceCurrencyCode: map['priceCurrencyCode'] as String? ?? '',
      );
}

/// A single pricing phase within a subscription offer.
class PricingPhase {
  final String formattedPrice;
  final int priceAmountMicros;
  final String priceCurrencyCode;
  final String billingPeriod;
  final int billingCycleCount;
  final int recurrenceMode;

  const PricingPhase({
    required this.formattedPrice,
    required this.priceAmountMicros,
    required this.priceCurrencyCode,
    required this.billingPeriod,
    required this.billingCycleCount,
    required this.recurrenceMode,
  });

  factory PricingPhase.fromMap(Map<Object?, Object?> map) => PricingPhase(
        formattedPrice: map['formattedPrice'] as String? ?? '',
        priceAmountMicros: (map['priceAmountMicros'] as num?)?.toInt() ?? 0,
        priceCurrencyCode: map['priceCurrencyCode'] as String? ?? '',
        billingPeriod: map['billingPeriod'] as String? ?? '',
        billingCycleCount: (map['billingCycleCount'] as num?)?.toInt() ?? 0,
        recurrenceMode: (map['recurrenceMode'] as num?)?.toInt() ?? 0,
      );
}

/// Pricing details for one offer within a subscription.
class SubscriptionOfferDetails {
  final String? offerId;
  final List<PricingPhase> pricingPhases;

  const SubscriptionOfferDetails({
    required this.offerId,
    required this.pricingPhases,
  });

  factory SubscriptionOfferDetails.fromMap(Map<Object?, Object?> map) =>
      SubscriptionOfferDetails(
        offerId: map['offerId'] as String?,
        pricingPhases: (map['pricingPhases'] as List<Object?>?)
                ?.map((e) =>
                    PricingPhase.fromMap(e as Map<Object?, Object?>))
                .toList() ??
            [],
      );
}

/// Metadata about a product registered in Aptoide Connect.
///
/// Use [oneTimePurchaseOfferDetails] for [ProductType.inapp] products and
/// [subscriptionOfferDetails] for [ProductType.subs] products.
///
/// **Important:** Always display [oneTimePurchaseOfferDetails.formattedPrice] or
/// the subscription pricing to users — this is mandatory for app review.
class ProductDetails {
  final String productId;
  final ProductType productType;
  final String title;
  final String description;
  final OneTimePurchaseOfferDetails? oneTimePurchaseOfferDetails;
  final List<SubscriptionOfferDetails>? subscriptionOfferDetails;

  const ProductDetails({
    required this.productId,
    required this.productType,
    required this.title,
    required this.description,
    this.oneTimePurchaseOfferDetails,
    this.subscriptionOfferDetails,
  });

  factory ProductDetails.fromMap(Map<Object?, Object?> map) {
    final typeStr = map['productType'] as String? ?? 'inapp';

    OneTimePurchaseOfferDetails? oneTime;
    if (map['oneTimePurchaseOfferDetails'] != null) {
      oneTime = OneTimePurchaseOfferDetails.fromMap(
          map['oneTimePurchaseOfferDetails'] as Map<Object?, Object?>);
    }

    List<SubscriptionOfferDetails>? subOffers;
    if (map['subscriptionOfferDetails'] != null) {
      subOffers = (map['subscriptionOfferDetails'] as List<Object?>)
          .map((e) =>
              SubscriptionOfferDetails.fromMap(e as Map<Object?, Object?>))
          .toList();
    }

    return ProductDetails(
      productId: map['productId'] as String,
      productType: ProductType.fromNative(typeStr),
      title: map['title'] as String? ?? '',
      description: map['description'] as String? ?? '',
      oneTimePurchaseOfferDetails: oneTime,
      subscriptionOfferDetails: subOffers,
    );
  }
}

/// A product that could not be fetched, along with the failure code.
class UnfetchedProduct {
  final String productId;
  final int responseCode;

  const UnfetchedProduct({required this.productId, required this.responseCode});

  factory UnfetchedProduct.fromMap(Map<Object?, Object?> map) =>
      UnfetchedProduct(
        productId: map['productId'] as String,
        responseCode: (map['responseCode'] as num).toInt(),
      );
}

/// Result from [AptoideIapAndroid.queryProductDetails].
class QueryProductDetailsResult {
  final BillingResult billingResult;
  final List<ProductDetails> productDetailsList;
  final List<UnfetchedProduct> unfetchedProductList;

  const QueryProductDetailsResult({
    required this.billingResult,
    required this.productDetailsList,
    required this.unfetchedProductList,
  });

  factory QueryProductDetailsResult.fromMap(Map<Object?, Object?> map) =>
      QueryProductDetailsResult(
        billingResult: BillingResult.fromMap(
            map['billingResult'] as Map<Object?, Object?>),
        productDetailsList: (map['productDetailsList'] as List<Object?>)
            .map((e) => ProductDetails.fromMap(e as Map<Object?, Object?>))
            .toList(),
        unfetchedProductList: (map['unfetchedProductList'] as List<Object?>)
            .map((e) => UnfetchedProduct.fromMap(e as Map<Object?, Object?>))
            .toList(),
      );
}

// ---------------------------------------------------------------------------
// Purchase
// ---------------------------------------------------------------------------

/// State of a purchase.
abstract final class PurchaseState {
  static const int unspecified = 0;
  static const int purchased = 1;
  static const int pending = 2;
}

/// Represents a completed or pending purchase.
class Purchase {
  final String purchaseToken;
  final String? orderId;
  final String packageName;
  final List<String> products;
  final int purchaseTime;
  final int purchaseState;
  final String? developerPayload;
  final String? obfuscatedAccountId;
  final String? signature;
  final String? originalJson;

  const Purchase({
    required this.purchaseToken,
    this.orderId,
    required this.packageName,
    required this.products,
    required this.purchaseTime,
    required this.purchaseState,
    this.developerPayload,
    this.obfuscatedAccountId,
    this.signature,
    this.originalJson,
  });

  bool get isPurchased => purchaseState == PurchaseState.purchased;
  bool get isPending => purchaseState == PurchaseState.pending;

  factory Purchase.fromMap(Map<Object?, Object?> map) => Purchase(
        purchaseToken: map['purchaseToken'] as String,
        orderId: map['orderId'] as String?,
        packageName: map['packageName'] as String? ?? '',
        products: (map['products'] as List<Object?>?)
                ?.map((e) => e as String)
                .toList() ??
            [],
        purchaseTime: (map['purchaseTime'] as num?)?.toInt() ?? 0,
        purchaseState: (map['purchaseState'] as num?)?.toInt() ?? 0,
        developerPayload: map['developerPayload'] as String?,
        obfuscatedAccountId: map['obfuscatedAccountId'] as String?,
        signature: map['signature'] as String?,
        originalJson: map['originalJson'] as String?,
      );
}

/// Result from [AptoideIapAndroid.queryPurchases].
class QueryPurchasesResult {
  final BillingResult billingResult;
  final List<Purchase> purchases;

  const QueryPurchasesResult({
    required this.billingResult,
    required this.purchases,
  });

  factory QueryPurchasesResult.fromMap(Map<Object?, Object?> map) =>
      QueryPurchasesResult(
        billingResult: BillingResult.fromMap(
            map['billingResult'] as Map<Object?, Object?>),
        purchases: (map['purchases'] as List<Object?>)
            .map((e) => Purchase.fromMap(e as Map<Object?, Object?>))
            .toList(),
      );
}

/// Result from [AptoideIapAndroid.consumePurchase].
class ConsumeResult {
  final BillingResult billingResult;
  final String purchaseToken;

  const ConsumeResult({required this.billingResult, required this.purchaseToken});

  factory ConsumeResult.fromMap(Map<Object?, Object?> map) => ConsumeResult(
        billingResult: BillingResult.fromMap(
            map['billingResult'] as Map<Object?, Object?>),
        purchaseToken: map['purchaseToken'] as String,
      );
}

// ---------------------------------------------------------------------------
// Stream events
// ---------------------------------------------------------------------------

/// Event emitted on [AptoideIapAndroid.purchasesUpdatedStream] whenever the
/// billing SDK notifies of a new or updated purchase.
class PurchaseUpdateEvent {
  final BillingResult billingResult;
  final List<Purchase> purchases;

  const PurchaseUpdateEvent({
    required this.billingResult,
    required this.purchases,
  });

  factory PurchaseUpdateEvent.fromMap(Map<Object?, Object?> map) =>
      PurchaseUpdateEvent(
        billingResult: BillingResult.fromMap(
            map['billingResult'] as Map<Object?, Object?>),
        purchases: (map['purchases'] as List<Object?>)
            .map((e) => Purchase.fromMap(e as Map<Object?, Object?>))
            .toList(),
      );
}

/// Possible billing connection states.
enum BillingConnectionState { connected, disconnected }

/// Event emitted on [AptoideIapAndroid.billingStateStream] when the billing
/// client connects or disconnects.
class BillingStateEvent {
  final BillingConnectionState state;
  final BillingResult? billingResult;

  const BillingStateEvent({required this.state, this.billingResult});

  factory BillingStateEvent.fromMap(Map<Object?, Object?> map) {
    final stateStr = map['state'] as String;
    final state = stateStr == 'connected'
        ? BillingConnectionState.connected
        : BillingConnectionState.disconnected;

    BillingResult? billingResult;
    if (map['billingResult'] != null) {
      billingResult =
          BillingResult.fromMap(map['billingResult'] as Map<Object?, Object?>);
    }
    return BillingStateEvent(state: state, billingResult: billingResult);
  }
}
