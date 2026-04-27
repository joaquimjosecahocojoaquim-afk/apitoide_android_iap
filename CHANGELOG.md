## 0.1.0

Initial release of the Aptoide Android Billing SDK Flutter plugin.

### Features

- **Step 1 — Connection**: `initialize(publicKey:)`, `endConnection()`, `isReady`
- **Step 2 — Query products**: `queryProductDetails(productIds:, productType:)` for both `ProductType.inapp` and `ProductType.subs`
- **Step 3 — Purchase flow**: `launchBillingFlow(productId:, productType:, …)` with support for `obfuscatedAccountId`, `developerPayload`, and `freeTrial`
- **Step 4 — Process purchases**: `queryPurchases(productType:)`, `consumePurchase(purchaseToken:)`
- **Real-time streams**: `purchasesUpdatedStream` and `billingStateStream`
- **Feature detection**: `isFeatureSupported(FeatureType)` for `freeTrials` and `obfuscatedAccountId`
- Full Dart model classes: `BillingResult`, `ProductDetails`, `Purchase`, `QueryProductDetailsResult`, `QueryPurchasesResult`, `ConsumeResult`, `PurchaseUpdateEvent`, `BillingStateEvent`
