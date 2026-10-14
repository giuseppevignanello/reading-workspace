import 'dart:io';

import 'package:purchases_flutter/purchases_flutter.dart';

/// Called only from explicit subscription actions, never anonymous startup.
class StoreBilling {
  static const iosKey = String.fromEnvironment('REVENUECAT_IOS_PUBLIC_KEY');
  static const androidKey = String.fromEnvironment(
    'REVENUECAT_ANDROID_PUBLIC_KEY',
  );
  Future<void> connect(int userId) async {
    final key = Platform.isIOS ? iosKey : androidKey;
    if (key.isEmpty) {
      throw StateError(
        'App Store subscriptions are not configured for this build.',
      );
    }
    final id = 'reading-user-$userId';
    if (await Purchases.isConfigured) {
      await Purchases.logIn(id);
    } else {
      await Purchases.configure(PurchasesConfiguration(key)..appUserID = id);
    }
  }

  Future<List<Package>> offers(int userId) async {
    await connect(userId);
    return (await Purchases.getOfferings()).current?.availablePackages ?? [];
  }

  Future<void> purchase(Package package) async {
    await Purchases.purchase(PurchaseParams.package(package));
  }

  Future<void> restore(int userId) async {
    await connect(userId);
    await Purchases.restorePurchases();
  }

  Future<String?> managementUrl(int userId) async {
    await connect(userId);
    return (await Purchases.getCustomerInfo()).managementURL;
  }
}
