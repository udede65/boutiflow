import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/localization/store_text.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import '../../services/revenuecat_service.dart';
import '../settings/legal_page_links.dart';
import 'paywall_provider.dart';
import '../../core/services/posthog_service.dart';

class PaywallPage extends ConsumerStatefulWidget {
  const PaywallPage({super.key});

  @override
  ConsumerState<PaywallPage> createState() => _PaywallPageState();
}

class _PaywallPageState extends ConsumerState<PaywallPage> {
  bool _isLoading = false;
  Package? _selectedPackage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final locale = Localizations.maybeLocaleOf(context)?.languageCode;
      ref.read(paywallProvider.notifier).checkProStatus();
      ref.read(paywallProvider.notifier).loadProducts(locale: locale);
      PosthogService.instance.capture('paywall_viewed');
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final paywallState = ref.watch(paywallProvider);
    final isPremium = paywallState.isPro;
    final planPackages = planPackagesForPaywall(paywallState.products);
    final activeProduct = _selectedPackage ?? planPackages.defaultSelected;
    final isBusy = _isLoading || paywallState.isLoading;

    // If already premium, show success
    if (isPremium) {
      return Scaffold(
        backgroundColor: NeoBrutalistTheme.cream,
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 100,
                  height: 100,
                  decoration:
                      NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.green),
                  child: const Icon(Icons.check_rounded,
                      size: 50, color: NeoBrutalistTheme.white),
                ),
                const SizedBox(height: 24),
                Text(l10n.upper('paywallPremiumUser'),
                    style: NeoBrutalistTheme.headlineLarge),
                const SizedBox(height: 8),
                Text(
                  l10n.t('paywallAllUnlocked'),
                  style: NeoBrutalistTheme.bodyLarge
                      .copyWith(color: NeoBrutalistTheme.grey),
                ),
                const SizedBox(height: 32),
                NeoButton(
                  text: l10n.upper('continueAction'),
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/login');
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: NeoBrutalistTheme.cream,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              // Skip Button
              Align(
                alignment: Alignment.topRight,
                child: GestureDetector(
                  onTap: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/login');
                    }
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: NeoBrutalistTheme.white,
                      borderRadius: BorderRadius.circular(8),
                      border:
                          Border.all(color: NeoBrutalistTheme.black, width: 2),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.arrow_back_rounded, size: 16),
                        const SizedBox(width: 4),
                        Text(l10n.upper('paywallContinueFree'),
                            style: NeoBrutalistTheme.labelLarge),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),

              // Logo
              Container(
                width: 100,
                height: 100,
                decoration:
                    NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.purple),
                child: const Icon(Icons.star_rounded,
                    size: 50, color: NeoBrutalistTheme.white),
              ),
              const SizedBox(height: 24),

              Text(l10n.upper('paywallPremiumTitle'),
                  style: NeoBrutalistTheme.displayMedium),
              const SizedBox(height: 8),
              Text(
                l10n.t('paywallUnlockSubtitle'),
                style: NeoBrutalistTheme.bodyLarge
                    .copyWith(color: NeoBrutalistTheme.grey),
              ),
              const SizedBox(height: 32),

              // Benefits
              _BenefitCard(
                icon: Icons.bed_rounded,
                color: NeoBrutalistTheme.blue,
                title: l10n.upper('benefitUnlimited'),
                subtitle: l10n.t('benefitUnlimitedSubtitle'),
              ),
              const SizedBox(height: 12),
              _BenefitCard(
                icon: Icons.cloud_rounded,
                color: NeoBrutalistTheme.green,
                title: l10n.upper('benefitCloudSyncTitle'),
                subtitle: l10n.t('benefitCloudSyncSubtitle'),
              ),
              const SizedBox(height: 12),
              _BenefitCard(
                icon: Icons.analytics_rounded,
                color: NeoBrutalistTheme.orange,
                title: l10n.upper('benefitAdvancedReportsTitle'),
                subtitle: l10n.t('benefitAdvancedReportsSubtitle'),
              ),
              const SizedBox(height: 12),
              _BenefitCard(
                icon: Icons.picture_as_pdf_rounded,
                color: NeoBrutalistTheme.red,
                title: l10n.upper('benefitPdfTitle'),
                subtitle: l10n.t('benefitPdfSubtitle'),
              ),
              const SizedBox(height: 32),

              // Package Selector Options
              if (paywallState.products.isNotEmpty) ...[
                if (planPackages.annual != null) ...[
                  _PackageOptionCard(
                    package: planPackages.annual!,
                    isSelected: activeProduct == planPackages.annual,
                    onTap: () => setState(() => _selectedPackage = planPackages.annual),
                  ),
                  const SizedBox(height: 12),
                ],
                if (planPackages.lifetime != null) ...[
                  _PackageOptionCard(
                    package: planPackages.lifetime!,
                    isSelected: activeProduct == planPackages.lifetime,
                    onTap: () => setState(() => _selectedPackage = planPackages.lifetime),
                  ),
                  const SizedBox(height: 12),
                ],
                if (planPackages.monthly != null) ...[
                  _PackageOptionCard(
                    package: planPackages.monthly!,
                    isSelected: activeProduct == planPackages.monthly,
                    onTap: () => setState(() => _selectedPackage = planPackages.monthly),
                  ),
                  const SizedBox(height: 12),
                ],
              ] else if (paywallState.isLoading) ...[
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: CircularProgressIndicator(color: NeoBrutalistTheme.black),
                  ),
                ),
              ] else ...[
                // Fallback / error or no products message
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    _localizedPaywallError(context, RevenueCatService.errorNoProducts),
                    textAlign: TextAlign.center,
                    style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.red),
                  ),
                ),
              ],
              const SizedBox(height: 24),

              // Purchase Button
              if (activeProduct != null) ...[
                SizedBox(
                  width: double.infinity,
                  child: NeoButton(
                    text: isBusy
                        ? l10n.upper('loading')
                        : (hasFreeTrialPackage(activeProduct)
                            ? l10n.tf('paywallStartTrial', {
                                'days': '${getTrialDaysPackage(activeProduct)}'
                              }).toUpperCase()
                            : l10n.upper('paywallBuyNow')),
                    color: hasFreeTrialPackage(activeProduct)
                        ? NeoBrutalistTheme.green
                        : NeoBrutalistTheme.purple,
                    onPressed: isBusy ? null : () => _purchase(context, ref, activeProduct),
                  ),
                ),
                if (hasFreeTrialPackage(activeProduct)) ...[
                  const SizedBox(height: 10),
                  Text(
                    l10n.t('paywallCancelAnytime'),
                    textAlign: TextAlign.center,
                    style: NeoBrutalistTheme.bodySmall.copyWith(
                      color: NeoBrutalistTheme.black,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 16),

              // Restore
              GestureDetector(
                onTap: () async {
                  if (isBusy) return;
                  setState(() => _isLoading = true);
                  final restored = await ref
                      .read(paywallProvider.notifier)
                      .restorePurchases();
                  final error = ref.read(paywallProvider).error;
                  setState(() => _isLoading = false);

                  if (!context.mounted) return;
                  if (!restored && error != null && error.isNotEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _localizedPaywallError(context, error),
                        ),
                        backgroundColor: NeoBrutalistTheme.red,
                      ),
                    );
                  }
                },
                child: Text(
                  l10n.t('paywallRestorePurchases'),
                  style: NeoBrutalistTheme.bodyMedium.copyWith(
                    color: NeoBrutalistTheme.grey,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              // Subscription details disclaimer
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: NeoBrutalistTheme.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: NeoBrutalistTheme.black, width: 2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.t('paywallSubInfoTitle'),
                      style: NeoBrutalistTheme.labelLarge
                          .copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      activeProduct != null && isLifetimePaywallPackage(activeProduct)
                          ? l10n.t('paywallLifetimeSubInfo')
                          : (activeProduct != null && hasFreeTrialPackage(activeProduct)
                              ? l10n.tf('paywallTrialSubInfo', {
                                  'days': '${getTrialDaysPackage(activeProduct)}',
                                  'price': activeProduct.storeProduct.priceString,
                                  'period': isAnnualPaywallPackage(activeProduct)
                                      ? l10n.t('paywallPerYear')
                                      : l10n.t('paywallPerMonth'),
                                })
                              : l10n.t('paywallSubInfoBody')),
                      style: NeoBrutalistTheme.bodySmall
                          .copyWith(color: NeoBrutalistTheme.grey),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              // EULA and Privacy Policy Links
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  GestureDetector(
                    onTap: () async {
                      // Apple's standard EULA applies to App Store purchases;
                      // on Google Play our own terms page is the agreement.
                      final uri = usesGooglePlayStoreText
                          ? buildLegalPageUri('terms.html',
                              Localizations.localeOf(context).languageCode)
                          : Uri.parse(
                              'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/');
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri,
                            mode: LaunchMode.externalApplication);
                      }
                    },
                    child: Text(
                      '${l10n.t('termsOfService')} (EULA)',
                      style: NeoBrutalistTheme.bodySmall.copyWith(
                        color: NeoBrutalistTheme.grey,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Text(
                    '•',
                    style: NeoBrutalistTheme.bodySmall
                        .copyWith(color: NeoBrutalistTheme.grey),
                  ),
                  const SizedBox(width: 16),
                  GestureDetector(
                    onTap: () async {
                      final languageCode =
                          Localizations.localeOf(context).languageCode;
                      final uri =
                          buildLegalPageUri('privacy.html', languageCode);
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri,
                            mode: LaunchMode.externalApplication);
                      }
                    },
                    child: Text(
                      l10n.t('privacyPolicy'),
                      style: NeoBrutalistTheme.bodySmall.copyWith(
                        color: NeoBrutalistTheme.grey,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _purchase(BuildContext context, WidgetRef ref, Package product) async {
    setState(() => _isLoading = true);

    try {
      final purchased = await ref
          .read(paywallProvider.notifier)
          .purchaseProduct(product);
      final error = ref.read(paywallProvider).error;

      if (!context.mounted) return;
      final l10n = context.l10n;

      if (purchased) {
        PosthogService.instance.capture('subscription_purchased', properties: {
          'product_id': product.storeProduct.identifier,
          'price_string': product.storeProduct.priceString,
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.t('paywallPurchaseSuccess')),
            backgroundColor: NeoBrutalistTheme.green,
          ),
        );
      } else if (error != null && error.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_localizedPaywallError(context, error)),
            backgroundColor: NeoBrutalistTheme.red,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        final l10n = context.l10n;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tf('errorWithMessage', {'error': e})),
            backgroundColor: NeoBrutalistTheme.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _localizedPaywallError(BuildContext context, String error) {
    const messages = {
      RevenueCatService.errorNotConfigured: {
        'en': 'Purchases are not configured yet.',
        'tr': 'Satın alma henüz yapılandırılmadı.',
        'de': 'Käufe sind noch nicht konfiguriert.',
        'ru': 'Покупки еще не настроены.',
        'fr': 'Les achats ne sont pas encore configurés.',
        'es': 'Las compras aún no están configuradas.',
        'uk': 'Покупки ще не налаштовано.',
      },
      RevenueCatService.errorNoProducts: {
        'en': 'No purchasable product found for this paywall.',
        'tr': 'Bu paywall için satın alınabilir ürün bulunamadı.',
        'de': 'Für diese Paywall wurde kein kaufbares Produkt gefunden.',
        'ru': 'Для этого пейвола не найдено доступных для покупки продуктов.',
        'fr': 'Aucun produit achetable trouvé pour ce paywall.',
        'es': 'No se encontró ningún producto comprable para este paywall.',
        'uk': 'Для цього екрана оплати не знайдено доступних продуктів.',
      },
      RevenueCatService.errorPurchasePending: {
        'en': 'Purchase is pending.',
        'tr': 'Satın alma işlemi beklemede.',
        'de': 'Der Kauf ist ausstehend.',
        'ru': 'Покупка ожидает подтверждения.',
        'fr': 'L’achat est en attente.',
        'es': 'La compra está pendiente.',
        'uk': 'Покупка очікує підтвердження.',
      },
      RevenueCatService.errorUnknownPurchaseState: {
        'en': 'Unknown purchase state.',
        'tr': 'Bilinmeyen satın alma durumu.',
        'de': 'Unbekannter Kaufstatus.',
        'ru': 'Неизвестное состояние покупки.',
        'fr': 'État d’achat inconnu.',
        'es': 'Estado de compra desconocido.',
        'uk': 'Невідомий стан покупки.',
      },
    };

    final language = Localizations.localeOf(context).languageCode;
    final localized = messages[error]?[language] ?? messages[error]?['en'];
    if (localized != null) return localized;

    final l10n = context.l10n;
    return l10n.tf('errorWithMessage', {'error': error});
  }
}

class _BenefitCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  const _BenefitCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return NeoCard(
      color: NeoBrutalistTheme.white,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: NeoBrutalistTheme.black, width: 2),
            ),
            child: Icon(icon, color: NeoBrutalistTheme.white, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: NeoBrutalistTheme.titleMedium),
                Text(
                  subtitle,
                  style: NeoBrutalistTheme.bodyMedium
                      .copyWith(color: NeoBrutalistTheme.grey),
                ),
              ],
            ),
          ),
          const Icon(Icons.check_circle, color: NeoBrutalistTheme.green),
        ],
      ),
    );
  }
}

class _PackageOptionCard extends StatelessWidget {
  final Package package;
  final bool isSelected;
  final VoidCallback onTap;

  const _PackageOptionCard({
    required this.package,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isLifetime = isLifetimePaywallPackage(package);
    final isAnnual = isAnnualPaywallPackage(package);
    final hasTrial = hasFreeTrialPackage(package);
    final trialDays = getTrialDaysPackage(package);

    final title = isLifetime
        ? l10n.t('paywallLifetime')
        : (isAnnual ? l10n.t('paywallYearlyPlan') : l10n.t('paywallMonthlyPlan'));

    final price = package.storeProduct.priceString;

    final period = isLifetime
        ? l10n.t('paywallOneTime')
        : (isAnnual ? l10n.t('paywallPerYear') : l10n.t('paywallPerMonth'));

    final subtitle = isLifetime
        ? l10n.t('paywallPayOnceOwnForever')
        : (hasTrial
            ? l10n.tf('paywallTrialSubtitle', {
                'days': '$trialDays',
                'price': price,
                'period': period,
              })
            : (isAnnual ? l10n.t('paywallSave33') : l10n.t('paywallFlexiblePlan')));

    return NeoCard(
      color: isSelected ? NeoBrutalistTheme.yellow : NeoBrutalistTheme.white,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          // Radio indicator
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: isSelected ? NeoBrutalistTheme.black : NeoBrutalistTheme.white,
              shape: BoxShape.circle,
              border: Border.all(color: NeoBrutalistTheme.black, width: 2),
            ),
            child: isSelected
                ? const Icon(Icons.check, color: NeoBrutalistTheme.yellow, size: 14)
                : null,
          ),
          const SizedBox(width: 16),
          // Details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(title.toUpperCase(), style: NeoBrutalistTheme.titleMedium),
                    if (isLifetime) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: NeoBrutalistTheme.purple,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: NeoBrutalistTheme.black, width: 1.5),
                        ),
                        child: Text(
                          l10n.upper('paywallPopular'),
                          style: NeoBrutalistTheme.labelSmall.copyWith(
                            color: NeoBrutalistTheme.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ] else ...[
                      if (hasTrial) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: NeoBrutalistTheme.green,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: NeoBrutalistTheme.black, width: 1.5),
                          ),
                          child: Text(
                            l10n.tf('paywallFreeTrialBadge', {'days': '$trialDays'}).toUpperCase(),
                            style: NeoBrutalistTheme.labelSmall.copyWith(
                              color: NeoBrutalistTheme.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                      if (isAnnual && !hasTrial) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: NeoBrutalistTheme.pink,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: NeoBrutalistTheme.black, width: 1.5),
                          ),
                          child: Text(
                            l10n.t('paywallBestValue').toUpperCase(),
                            style: NeoBrutalistTheme.labelSmall.copyWith(
                              color: NeoBrutalistTheme.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: NeoBrutalistTheme.bodySmall.copyWith(
                    color: isSelected ? NeoBrutalistTheme.black : NeoBrutalistTheme.grey,
                  ),
                ),
              ],
            ),
          ),
          // Price
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                price,
                style: NeoBrutalistTheme.titleMedium.copyWith(
                  color: NeoBrutalistTheme.purple,
                ),
              ),
              Text(
                period,
                style: NeoBrutalistTheme.bodySmall.copyWith(
                  color: NeoBrutalistTheme.grey,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
