import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import '../../state/app_state.dart';
import '../../core/models/entities.dart';
import '../../core/services/plan_limits.dart';
import '../../services/revenuecat_service.dart';
import '../../services/providers.dart';

/// Paywall state holder
class PaywallState {
  final bool isPro;
  final bool isLoading;
  final List<PaywallProduct> products;
  final String? error;

  PaywallState({
    this.isPro = false,
    this.isLoading = false,
    this.products = const [],
    this.error,
  });

  PaywallState copyWith({
    bool? isPro,
    bool? isLoading,
    List<PaywallProduct>? products,
    String? error,
  }) {
    return PaywallState(
      isPro: isPro ?? this.isPro,
      isLoading: isLoading ?? this.isLoading,
      products: products ?? this.products,
      error: error,
    );
  }
}

class PaywallNotifier extends Notifier<PaywallState> {
  @override
  PaywallState build() {
    // Check initial state from user profile
    final user = ref.watch(appStateProvider).user;
    final isPro = user != null && PlanLimits.isPremium(user.plan);
    return PaywallState(isPro: isPro);
  }

  Future<void> loadProducts({String? locale}) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      final revenuecat = ref.read(revenuecatServiceProvider);
      final products = await revenuecat.getProducts(locale: locale);
      state = state.copyWith(isLoading: false, products: products);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<bool> purchaseProduct(PaywallProduct product) async {
    state = state.copyWith(isLoading: true);

    try {
      final user = ref.read(appStateProvider).user;
      final hotelId = user?.hotelId;
      final revenuecat = ref.read(revenuecatServiceProvider);

      if (hotelId != null) {
        await revenuecat.identify(hotelId);
        await ref
            .read(cloudSyncServiceProvider)
            .linkCurrentUserToHotel(hotelId);
      }

      final result = await revenuecat.purchase(product);

      if (result.success) {
        ref.read(appStateProvider.notifier).upgradePlan(PlanType.premium);
        if (hotelId != null) {
          await ref.read(cloudSyncServiceProvider).restoreFromCloud(hotelId);
        }
        state = state.copyWith(isLoading: false, isPro: true, error: null);
        return true;
      }

      if (result.cancelled) {
        state = state.copyWith(isLoading: false, error: null);
        return false;
      }

      state = state.copyWith(isLoading: false, error: result.error);
      return false;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<bool> purchaseDefaultProduct({String? locale}) async {
    if (state.products.isEmpty) {
      await loadProducts(locale: locale);
    }

    final product = planPackagesForPaywall(state.products).defaultSelected;
    if (product == null) {
      state = state.copyWith(
        isLoading: false,
        error: RevenueCatService.errorNoProducts,
      );
      return false;
    }

    return purchaseProduct(product);
  }

  Future<bool> restorePurchases() async {
    state = state.copyWith(isLoading: true);

    try {
      final user = ref.read(appStateProvider).user;
      final hotelId = user?.hotelId;
      final revenuecat = ref.read(revenuecatServiceProvider);

      if (hotelId != null) {
        await revenuecat.identify(hotelId);
      }

      final result = await revenuecat.restorePurchases();

      if (result.success && result.hasPro) {
        ref.read(appStateProvider.notifier).upgradePlan(PlanType.premium);
        if (hotelId != null) {
          await ref
              .read(cloudSyncServiceProvider)
              .linkCurrentUserToHotel(hotelId);
          await ref.read(cloudSyncServiceProvider).restoreFromCloud(hotelId);
        }
        state = state.copyWith(isLoading: false, isPro: true, error: null);
        return true;
      }

      state = state.copyWith(isLoading: false, error: result.error);
      return false;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
      return false;
    }
  }

  Future<void> checkProStatus() async {
    try {
      final hasPro =
          await ref.read(appStateProvider.notifier).reconcilePremiumAccess();
      if (hasPro == null) return;
      state = state.copyWith(isPro: hasPro, error: null);
    } catch (_) {
      // Keep local state when remote check fails.
    }
  }
}

final paywallProvider =
    NotifierProvider<PaywallNotifier, PaywallState>(PaywallNotifier.new);

/// Legacy support: simple bool provider for isPro checks
final isProProvider = Provider<bool>((ref) {
  final plan = ref.watch(appStateProvider).user?.plan ?? PlanType.free;
  return PlanLimits.isPremium(plan);
});

class PlanPackages {
  final Package? monthly;
  final Package? annual;
  final Package? lifetime;
  final Package? defaultSelected;

  PlanPackages({this.monthly, this.annual, this.lifetime, this.defaultSelected});
}

PlanPackages planPackagesForPaywall(List<Package> packages) {
  Package? monthly;
  Package? annual;
  Package? lifetime;
  for (final pkg in packages) {
    if (isMonthlyPaywallPackage(pkg)) {
      monthly = pkg;
    } else if (isAnnualPaywallPackage(pkg)) {
      annual = pkg;
    } else if (isLifetimePaywallPackage(pkg)) {
      lifetime = pkg;
    }
  }
  return PlanPackages(
    monthly: monthly,
    annual: annual,
    lifetime: lifetime,
    // Annual carries the free trial, so it leads; lifetime is opt-in.
    defaultSelected: annual ?? monthly ?? lifetime,
  );
}

bool isLifetimePaywallPackage(Package package) {
  final identifier = package.identifier.toLowerCase();
  final productId = package.storeProduct.identifier.toLowerCase();
  return package.packageType == PackageType.lifetime ||
      identifier.contains('lifetime') ||
      identifier.contains('forever') ||
      identifier.contains('onetime') ||
      identifier.contains('one_time') ||
      productId.contains('lifetime') ||
      productId.contains('forever') ||
      productId.contains('onetime') ||
      productId.contains('one_time');
}

bool isAnnualPaywallPackage(Package package) {
  final identifier = package.identifier.toLowerCase();
  final productId = package.storeProduct.identifier.toLowerCase();
  return package.packageType == PackageType.annual ||
      identifier.contains('annual') ||
      identifier.contains('yearly') ||
      productId.contains('annual') ||
      productId.contains('yearly');
}

bool isMonthlyPaywallPackage(Package package) {
  final identifier = package.identifier.toLowerCase();
  final productId = package.storeProduct.identifier.toLowerCase();
  return package.packageType == PackageType.monthly ||
      identifier.contains('monthly') ||
      productId.contains('monthly');
}

bool hasFreeTrialPackage(Package? package) {
  if (package == null) return false;
  final intro = package.storeProduct.introductoryPrice;
  return intro != null && intro.price == 0;
}

int getTrialDaysPackage(Package? package) {
  if (package == null) return 0;
  final intro = package.storeProduct.introductoryPrice;
  if (intro == null) return 0;
  if (intro.periodUnit == PeriodUnit.day) {
    return intro.periodNumberOfUnits;
  } else if (intro.periodUnit == PeriodUnit.week) {
    return intro.periodNumberOfUnits * 7;
  } else if (intro.periodUnit == PeriodUnit.month) {
    return intro.periodNumberOfUnits * 30;
  }
  return intro.periodNumberOfUnits > 0 ? intro.periodNumberOfUnits : 3;
}

