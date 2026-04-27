import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aptoide_iap_android/aptoide_iap_android.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('aptoide_iap_android');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      switch (call.method) {
        case 'initialize':
          return {'responseCode': 0, 'debugMessage': 'OK'};
        case 'isReady':
          return true;
        case 'queryProductDetails':
          return {
            'billingResult': {'responseCode': 0, 'debugMessage': 'OK'},
            'productDetailsList': [
              {
                'productId': 'coins_100',
                'productType': 'inapp',
                'title': '100 Coins',
                'description': 'A pack of 100 coins',
                'oneTimePurchaseOfferDetails': {
                  'formattedPrice': '\$0.99',
                  'priceAmountMicros': 990000,
                  'priceCurrencyCode': 'USD',
                },
              }
            ],
            'unfetchedProductList': [],
          };
        case 'queryPurchases':
          return {
            'billingResult': {'responseCode': 0, 'debugMessage': 'OK'},
            'purchases': [],
          };
        case 'consumePurchase':
          return {
            'billingResult': {'responseCode': 0, 'debugMessage': 'OK'},
            'purchaseToken': call.arguments['purchaseToken'],
          };
        case 'isFeatureSupported':
          return 0;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('AptoideIapAndroid', () {
    test('initialize returns ok BillingResult', () async {
      final result =
          await AptoideIapAndroid.initialize(publicKey: 'test_key');
      expect(result.responseCode, BillingResponseCode.ok);
      expect(result.isOk, isTrue);
    });

    test('isReady returns true', () async {
      expect(await AptoideIapAndroid.isReady, isTrue);
    });

    test('queryProductDetails returns product list', () async {
      final result = await AptoideIapAndroid.queryProductDetails(
        productIds: ['coins_100'],
        productType: ProductType.inapp,
      );
      expect(result.billingResult.isOk, isTrue);
      expect(result.productDetailsList, hasLength(1));

      final pd = result.productDetailsList.first;
      expect(pd.productId, 'coins_100');
      expect(pd.productType, ProductType.inapp);
      expect(pd.oneTimePurchaseOfferDetails?.formattedPrice, '\$0.99');
      expect(pd.oneTimePurchaseOfferDetails?.priceAmountMicros, 990000);
    });

    test('queryPurchases returns empty list when no purchases', () async {
      final result = await AptoideIapAndroid.queryPurchases(ProductType.inapp);
      expect(result.billingResult.isOk, isTrue);
      expect(result.purchases, isEmpty);
    });

    test('consumePurchase returns token on success', () async {
      const token = 'mock_purchase_token_abc';
      final result =
          await AptoideIapAndroid.consumePurchase(purchaseToken: token);
      expect(result.billingResult.isOk, isTrue);
      expect(result.purchaseToken, token);
    });

    test('isFeatureSupported returns 0 (supported)', () async {
      final code =
          await AptoideIapAndroid.isFeatureSupported(FeatureType.freeTrials);
      expect(code, 0);
    });
  });

  group('BillingResult', () {
    test('isOk is true when responseCode is 0', () {
      const r = BillingResult(responseCode: 0, debugMessage: '');
      expect(r.isOk, isTrue);
    });

    test('isOk is false for non-zero responseCode', () {
      const r = BillingResult(responseCode: 1, debugMessage: 'User canceled');
      expect(r.isOk, isFalse);
    });
  });

  group('ProductType', () {
    test('toNative round-trips correctly', () {
      expect(ProductType.inapp.toNative(), 'inapp');
      expect(ProductType.subs.toNative(), 'subs');
      expect(ProductType.fromNative('inapp'), ProductType.inapp);
      expect(ProductType.fromNative('subs'), ProductType.subs);
    });
  });
}
