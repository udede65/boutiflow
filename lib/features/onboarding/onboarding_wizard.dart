import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/localization/app_localizations.dart';
import '../../state/app_state.dart';
import '../../services/providers.dart';
import '../../core/services/plan_limits.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import '../../core/services/ocr_scanner_service.dart';
import '../../core/models/entities.dart';
import '../paywall/paywall_provider.dart';
import '../../core/theme/picker_theme.dart';
import 'onboarding_preview.dart';

class OnboardingWizard extends ConsumerStatefulWidget {
  const OnboardingWizard({super.key});

  @override
  ConsumerState<OnboardingWizard> createState() => _OnboardingWizardState();
}

class _OnboardingWizardState extends ConsumerState<OnboardingWizard> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  bool _isRestoring = false;

  final _hotelNameController = TextEditingController();
  String _selectedCurrency = defaultCurrencyForCountry(
      WidgetsBinding.instance.platformDispatcher.locale.countryCode);
  String _checkInHour = '14:00';
  String _checkOutHour = '11:00';
  double _defaultRoomPrice = 100.0;
  int _roomCount = 1;
  bool _showHotelNameError = false;

  String _roomStepDescription(String lang, bool isPremium) {
    if (isPremium) {
      switch (lang) {
        case 'tr': return 'Premium üyesiniz! Başlangıç için dilediğiniz kadar oda ekleyebilirsiniz.';
        case 'de': return 'Sie sind ein Premium-Mitglied! Fügen Sie so viele Zimmer hinzu, wie Sie möchten.';
        case 'ru': return 'У вас Premium-подписка! Добавьте столько номеров, сколько хотите.';
        case 'fr': return 'Vous êtes membre Premium ! Ajoutez autant de chambres que vous le souhaitez.';
        case 'es': return '¡Eres miembro Premium! Añade tantas habitaciones como quieras.';
        case 'uk': return 'У вас підписка Premium! Додавайте скільки завгодно номерів.';
        default: return 'You are a Premium member! Add as many rooms as you like to get started.';
      }
    } else {
      switch (lang) {
        case 'tr': return 'Ücretsiz planla en fazla 2 oda ekleyebilirsiniz.';
        case 'de': return 'Mit dem kostenlosen Plan können Sie bis zu 2 Zimmer hinzufügen.';
        case 'ru': return 'В бесплатном тарифе можно добавить до 2 номеров.';
        case 'fr': return 'Avec le plan gratuit, vous pouvez ajouter jusqu\'à 2 chambres.';
        case 'es': return 'Con el plan gratuito, puedes añadir hasta 2 habitaciones.';
        case 'uk': return 'У безкоштовному плані можна додати до 2 номерів.';
        default: return 'You can add up to 2 rooms on the Free plan.';
      }
    }
  }

  String _restoreSuccessText(String langCode) {
    switch (langCode) {
      case 'tr': return 'Satın alımlar başarıyla geri yüklendi!';
      case 'de': return 'Käufe erfolgreich wiederhergestellt!';
      case 'ru': return 'Покупки успешно восстановлены!';
      case 'fr': return 'Achats restaurés avec succès!';
      case 'es': return '¡Compras restauradas con éxito!';
      case 'uk': return 'Покупки успішно відновлено!';
      default: return 'Purchases restored successfully!';
    }
  }

  String _restoreFailedText(String langCode, String error) {
    switch (langCode) {
      case 'tr': return 'Geri yükleme başarısız oldu: $error';
      case 'de': return 'Wiederherstellung fehlgeschlagen: $error';
      case 'ru': return 'Ошибка восстановления: $error';
      case 'fr': return 'Échec de la restauration: $error';
      case 'es': return 'Error al restaurar: $error';
      case 'uk': return 'Не вдалося відновити: $error';
      default: return 'Restore failed: $error';
    }
  }

  final List<Map<String, String>> _initialGuests = [];
  final _guestNameController = TextEditingController();
  final _guestPhoneController = TextEditingController();
  String? _guestIdentityNo;
  String? _guestEmail;
  DateTime? _guestBirthDate;
  String? _guestGender;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _hotelNameController.dispose();
    _guestNameController.dispose();
    _guestPhoneController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _nextPage() {
    // The business name is the only required field: it is printed on
    // invoices and inserted into guest messages ({{hotel_name}}).
    if (_currentPage == 0 && _hotelNameController.text.trim().isEmpty) {
      setState(() => _showHotelNameError = true);
      return;
    }
    if (_currentPage < 2) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      _finishOnboarding();
    }
  }

  void _previousPage() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _finishOnboarding() async {
    final l10n = context.l10n;
    try {
      // Get language from appState (already selected in intro)
      final appState = ref.read(appStateProvider);
      final languageCode = appState.selectedLocale ?? 'en';

      // Create hotel and user in local DB
      final service = ref.read(boutiFlowServiceProvider);

      // Register the local account. Social/Apple sign-in has no password, so
      // the app state generates a secure random internal one; use the real
      // account email when the cloud session provides it.
      final cloudEmail =
          ref.read(supabaseAuthServiceProvider).currentUser?.email;
      await ref.read(appStateProvider.notifier).registerSocialAccount(
            email: cloudEmail,
            hotelName: _hotelNameController.text.trim(),
            languageCode: languageCode,
          );

      // Update hotel profile with settings
      final user = ref.read(appStateProvider).user;
      if (user != null) {
        await service.updateHotelProfile(
          name: user.hotelName,
          languageCode: user.languageCode,
          currency: _selectedCurrency,
          checkInHour: _checkInHour,
          checkOutHour: _checkOutHour,
          defaultRoomPrice: _defaultRoomPrice,
        );

        // Create initial rooms
        for (int i = 1; i <= _roomCount; i++) {
          await service.createRoom(
            '${l10n.t('room')} $i',
            hotelId: user.hotelId,
            capacity: 2,
          );
        }

        // Create initial guests
        for (final g in _initialGuests) {
          final guestId = '${DateTime.now().millisecondsSinceEpoch}_${_initialGuests.indexOf(g)}';
          await service.createGuest(
            hotelId: user.hotelId,
            id: guestId,
            name: g['name']!,
            languageCode: languageCode,
            phone: (g['phone'] ?? '').isNotEmpty ? g['phone'] : null,
            identityNo: (g['identityNo'] ?? '').isNotEmpty ? g['identityNo'] : null,
            email: (g['email'] ?? '').isNotEmpty ? g['email'] : null,
            birthDate: (g['birthDate'] ?? '').isNotEmpty ? DateTime.tryParse(g['birthDate']!) : null,
            gender: (g['gender'] ?? '').isNotEmpty ? g['gender'] : null,
          );
        }

        // Sync to Supabase
        try {
          final cloudSync = ref.read(cloudSyncServiceProvider);
          final result = await cloudSync.syncNow(user.hotelId);
          if (mounted) {
            if (result.success) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    l10n.tf('cloudSyncSuccess', {'count': result.pushedCount}),
                  ),
                  backgroundColor: Colors.green,
                  duration: const Duration(seconds: 3),
                ),
              );
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    l10n.tf('cloudSyncError', {'error': result.error}),
                  ),
                  backgroundColor: Colors.orange,
                  duration: const Duration(seconds: 5),
                ),
              );
            }
          }
        } catch (syncError) {
          debugPrint('Cloud sync error: $syncError');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  l10n.tf('cloudSyncException', {'error': syncError}),
                ),
                backgroundColor: Colors.red,
                duration: const Duration(seconds: 5),
              ),
            );
          }
        }
      }

      // Short delay to show snackbar
      await Future.delayed(const Duration(milliseconds: 500));

      if (mounted) {
        context.go('/dashboard');
      }
    } catch (e) {
      debugPrint('[Onboarding] Account setup failed: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.t('uxAccountSetupFailed'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Stack(
      children: [
        GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: Scaffold(
            backgroundColor: NeoBrutalistTheme.cream,
            body: SafeArea(
              child: Column(
                children: [
                  // Progress indicator
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: List.generate(3, (index) {
                        return Expanded(
                          child: Container(
                            height: 8,
                            margin: EdgeInsets.only(right: index < 2 ? 8 : 0),
                            decoration: BoxDecoration(
                              color: index <= _currentPage
                                  ? NeoBrutalistTheme.blue
                                  : NeoBrutalistTheme.grey.withOpacity(0.3),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                  color: NeoBrutalistTheme.black, width: 2),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      physics: const NeverScrollableScrollPhysics(),
                      onPageChanged: (page) => setState(() => _currentPage = page),
                      children: [
                        _buildHotelStep(l10n),
                        _buildRoomStep(l10n),
                        _buildGuestStep(l10n),
                      ],
                    ),
                  ),
                  _buildBottomBar(l10n),
                ],
              ),
            ),
          ),
        ),
        if (_isRestoring)
          Positioned.fill(
            child: Container(
              color: NeoBrutalistTheme.black.withOpacity(0.3),
              child: const Center(
                child: CircularProgressIndicator(color: NeoBrutalistTheme.black),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildHotelStep(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: SingleChildScrollView(
        child: Column(
          children: [
            const OnboardingIcon(
              icon: Icons.hotel_rounded,
              color: NeoBrutalistTheme.orange,
            ),
            const SizedBox(height: 24),
            Text(l10n.upper('onboardingHotelInfoTitle'),
                style: NeoBrutalistTheme.headlineLarge),
            const SizedBox(height: 32),
            NeoCard(
              color: NeoBrutalistTheme.white,
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  TextField(
                    key: const Key('onboardingHotelName'),
                    controller: _hotelNameController,
                    style: NeoBrutalistTheme.bodyLarge,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) {
                      if (_showHotelNameError) {
                        setState(() => _showHotelNameError = false);
                      }
                    },
                    decoration: InputDecoration(
                      errorText:
                          _showHotelNameError ? l10n.t('nameRequired') : null,
                      labelText: l10n.t('hotelName'),
                      labelStyle: NeoBrutalistTheme.bodyMedium,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(
                            color: NeoBrutalistTheme.black, width: 2),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(
                            color: NeoBrutalistTheme.black, width: 2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: _selectedCurrency,
                    dropdownColor: NeoBrutalistTheme.white,
                    style: NeoBrutalistTheme.bodyLarge,
                    decoration: InputDecoration(
                      labelText: l10n.t('currency'),
                      labelStyle: NeoBrutalistTheme.bodyMedium,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(
                            color: NeoBrutalistTheme.black, width: 2),
                      ),
                    ),
                    menuMaxHeight: 360,
                    items: supportedCurrencies.map((option) {
                      return DropdownMenuItem(
                        value: option.code,
                        child: Text('${option.code} (${option.symbol})'),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedCurrency = val);
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: _checkInHour,
                          style: NeoBrutalistTheme.bodyLarge,
                          decoration: InputDecoration(
                            labelText: l10n.t('checkInLabel'),
                            labelStyle: NeoBrutalistTheme.bodyMedium,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: const BorderSide(
                                  color: NeoBrutalistTheme.black, width: 2),
                            ),
                          ),
                          onChanged: (val) =>
                              setState(() => _checkInHour = val),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextFormField(
                          initialValue: _checkOutHour,
                          style: NeoBrutalistTheme.bodyLarge,
                          decoration: InputDecoration(
                            labelText: l10n.t('checkOutLabel'),
                            labelStyle: NeoBrutalistTheme.bodyMedium,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: const BorderSide(
                                  color: NeoBrutalistTheme.black, width: 2),
                            ),
                          ),
                          onChanged: (val) =>
                              setState(() => _checkOutHour = val),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoomStep(AppLocalizations l10n) {
    final lang = l10n.locale.languageCode;
    final isPremium = ref.watch(isProProvider);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const OnboardingIcon(
            icon: Icons.bed_rounded,
            color: NeoBrutalistTheme.purple,
          ),
          const SizedBox(height: 24),
          Text(l10n.upper('onboardingRoomSettingsTitle'),
              style: NeoBrutalistTheme.headlineLarge),
          const SizedBox(height: 16),
          Text(
            _roomStepDescription(lang, isPremium),
            style: NeoBrutalistTheme.bodyLarge
                .copyWith(color: NeoBrutalistTheme.grey),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Minus Button
              GestureDetector(
                onTap: () {
                  if (_roomCount > 1) {
                    setState(() => _roomCount--);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: NeoBrutalistTheme.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: NeoBrutalistTheme.black, width: 2),
                    boxShadow: const [
                      BoxShadow(
                        color: NeoBrutalistTheme.black,
                        offset: Offset(2, 2),
                      )
                    ],
                  ),
                  child: const Icon(Icons.remove, color: NeoBrutalistTheme.black),
                ),
              ),
              const SizedBox(width: 24),
              // Room Count Display Card
              NeoCard(
                color: NeoBrutalistTheme.purple,
                padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
                child: Column(
                  children: [
                    Text(
                      '$_roomCount',
                      style: NeoBrutalistTheme.displayLarge
                          .copyWith(color: NeoBrutalistTheme.white),
                    ),
                    Text(
                      _roomCount > 1 
                          ? l10n.upper('rooms') 
                          : l10n.upper('room'),
                      style: NeoBrutalistTheme.labelLarge
                          .copyWith(color: NeoBrutalistTheme.white),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              // Plus Button
              GestureDetector(
                onTap: () {
                  if (isPremium) {
                    if (_roomCount < 50) {
                      setState(() => _roomCount++);
                    }
                  } else {
                    if (_roomCount < PlanLimits.freeMaxRooms) {
                      setState(() => _roomCount++);
                    } else {
                      context.push('/paywall');
                    }
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: NeoBrutalistTheme.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: NeoBrutalistTheme.black, width: 2),
                    boxShadow: const [
                      BoxShadow(
                        color: NeoBrutalistTheme.black,
                        offset: Offset(2, 2),
                      )
                    ],
                  ),
                  child: const Icon(Icons.add, color: NeoBrutalistTheme.black),
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),
          if (!isPremium) ...[
            GestureDetector(
              onTap: () => context.push('/paywall'),
              child: NeoCard(
                color: NeoBrutalistTheme.yellow,
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(Icons.star_rounded,
                        color: NeoBrutalistTheme.black),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.t('onboardingPremiumUnlimitedRooms'),
                        style: NeoBrutalistTheme.bodyMedium,
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded,
                        color: NeoBrutalistTheme.black, size: 16),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: () async {
                setState(() => _isRestoring = true);
                try {
                  final restored = await ref.read(paywallProvider.notifier).restorePurchases();
                  if (!mounted) return;
                  if (restored) {
                    await ref.read(appStateProvider.notifier).reconcilePremiumAccess();
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(_restoreSuccessText(lang)),
                        backgroundColor: Colors.green,
                      ),
                    );
                  } else {
                    final err = ref.read(paywallProvider).error ?? 'Unknown error';
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(_restoreFailedText(lang, err)),
                        backgroundColor: NeoBrutalistTheme.red,
                      ),
                    );
                  }
                } catch (ex) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(_restoreFailedText(lang, ex.toString())),
                      backgroundColor: NeoBrutalistTheme.red,
                    ),
                  );
                } finally {
                  if (mounted) setState(() => _isRestoring = false);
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
          ],
        ],
      ),
    );
  }

  Widget _buildBottomBar(AppLocalizations l10n) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (_currentPage > 0)
            GestureDetector(
              onTap: _previousPage,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: NeoBrutalistTheme.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: NeoBrutalistTheme.black, width: 2),
                ),
                child: Text(l10n.upper('onboardingBack'),
                    style: NeoBrutalistTheme.labelLarge),
              ),
            )
          else
            GestureDetector(
              onTap: () => context.go('/onboarding-intro'),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: NeoBrutalistTheme.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: NeoBrutalistTheme.black, width: 2),
                ),
                child: Text(l10n.upper('onboardingBack'),
                    style: NeoBrutalistTheme.labelLarge),
              ),
            ),
          GestureDetector(
            onTap: _currentPage == 2 ? _finishOnboarding : _nextPage,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
              decoration: NeoBrutalistTheme.cardDecoration(
                _currentPage == 2
                    ? NeoBrutalistTheme.green
                    : NeoBrutalistTheme.blue,
              ),
              child: Text(
                _currentPage == 2
                    ? l10n.upper('onboardingComplete')
                    : l10n.upper('onboardingNext'),
                style: NeoBrutalistTheme.labelLarge
                    .copyWith(color: NeoBrutalistTheme.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _firstGuestsSubtitle(String lang) {
    switch (lang) {
      case 'tr':
        return 'İlk misafirlerinizi ekleyin (İsteğe bağlı)';
      case 'de':
        return 'Fügen Sie Ihre ersten Gäste hinzu (Optional)';
      case 'ru':
        return 'Добавьте первых гостей (Необязательно)';
      case 'fr':
        return 'Ajoutez vos premiers invités (Facultatif)';
      case 'es':
        return 'Agregue sus primeros huéspedes (Opcional)';
      case 'uk':
        return 'Додайте перших гостей (необов’язково)';
      default:
        return 'Add your first guests (Optional)';
    }
  }

  String _guestListTitle(String lang) {
    switch (lang) {
      case 'tr':
        return 'Misafir Listesi';
      case 'de':
        return 'Gästeliste';
      case 'ru':
        return 'Список гостей';
      case 'fr':
        return 'Liste des invités';
      case 'es':
        return 'Lista de huéspedes';
      case 'uk':
        return 'Список гостей';
      default:
        return 'Guest List';
    }
  }

  String _noGuestsAdded(String lang) {
    switch (lang) {
      case 'tr':
        return 'Henüz misafir eklenmedi';
      case 'de':
        return 'Noch keine Gäste hinzugefügt';
      case 'ru':
        return 'Гости еще не добавлены';
      case 'fr':
        return 'Aucun invité ajouté pour le moment';
      case 'es':
        return 'Aún no se han agregado huéspedes';
      case 'uk':
        return 'Гостей ще не додано';
      default:
        return 'No guests added yet';
    }
  }

  Widget _buildGuestStep(AppLocalizations l10n) {
    final lang = l10n.locale.languageCode;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: SingleChildScrollView(
        child: Column(
          children: [
            const OnboardingIcon(
              icon: Icons.people_rounded,
              color: NeoBrutalistTheme.purple,
            ),
            const SizedBox(height: 24),
            Text(l10n.upper('guests'),
                style: NeoBrutalistTheme.headlineLarge),
            const SizedBox(height: 8),
            Text(
              _firstGuestsSubtitle(lang),
              style: NeoBrutalistTheme.bodyLarge
                  .copyWith(color: NeoBrutalistTheme.grey),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            NeoCard(
              color: NeoBrutalistTheme.white,
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: () async {
                      final scanResult = await OcrScannerService.scanIdCard(context);
                      if (context.mounted && scanResult != null) {
                        setState(() {
                          if (scanResult.name.isNotEmpty) {
                            _guestNameController.text = scanResult.name;
                          }
                          if (scanResult.phone != null) {
                            _guestPhoneController.text = scanResult.phone!;
                          }
                          if (scanResult.nationalId != null) {
                            _guestIdentityNo = scanResult.nationalId;
                          }
                          if (scanResult.email != null) {
                            _guestEmail = scanResult.email;
                          }
                          if (scanResult.birthDate != null) {
                            _guestBirthDate = scanResult.birthDate;
                          }
                          if (scanResult.gender != null) {
                            _guestGender = scanResult.gender;
                          }
                        });
                      }
                    },
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.purple),
                      child: Center(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.camera_alt_rounded, color: NeoBrutalistTheme.white),
                            const SizedBox(width: 8),
                            Text(
                              _ocrButtonText(l10n.locale.languageCode),
                              style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  TextField(
                    controller: _guestNameController,
                    style: NeoBrutalistTheme.bodyLarge,
                    decoration: InputDecoration(
                      labelText: l10n.t('name'),
                      labelStyle: NeoBrutalistTheme.bodyMedium,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(
                            color: NeoBrutalistTheme.black, width: 2),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(
                            color: NeoBrutalistTheme.black, width: 2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _guestPhoneController,
                    style: NeoBrutalistTheme.bodyLarge,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: l10n.t('phone'),
                      labelStyle: NeoBrutalistTheme.bodyMedium,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(
                            color: NeoBrutalistTheme.black, width: 2),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(
                            color: NeoBrutalistTheme.black, width: 2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Date of Birth DatePicker
                  GestureDetector(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _guestBirthDate ?? DateTime(2000),
                        firstDate: DateTime(1900),
                        lastDate: DateTime.now(),
                        builder: buildBoutiFlowPicker,
                      );
                      if (picked != null) {
                        setState(() {
                          _guestBirthDate = picked;
                        });
                      }
                    },
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: l10n.t('birthDate'),
                        labelStyle: NeoBrutalistTheme.bodyMedium,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                              color: NeoBrutalistTheme.black, width: 2),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(
                              color: NeoBrutalistTheme.black, width: 2),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _guestBirthDate == null
                                ? ''
                                : '${_guestBirthDate!.day.toString().padLeft(2, '0')}.${_guestBirthDate!.month.toString().padLeft(2, '0')}.${_guestBirthDate!.year}',
                            style: NeoBrutalistTheme.bodyLarge,
                          ),
                          const Icon(Icons.calendar_today_rounded, color: NeoBrutalistTheme.black),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Gender Dropdown
                  DropdownButtonFormField<String?>(
                    value: _guestGender,
                    dropdownColor: NeoBrutalistTheme.white,
                    style: NeoBrutalistTheme.bodyLarge,
                    decoration: InputDecoration(
                      labelText: l10n.t('gender'),
                      labelStyle: NeoBrutalistTheme.bodyMedium,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(
                            color: NeoBrutalistTheme.black, width: 2),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(
                            color: NeoBrutalistTheme.black, width: 2),
                      ),
                    ),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(l10n.t('selectGender')),
                      ),
                      DropdownMenuItem<String?>(
                        value: 'male',
                        child: Text(l10n.t('genderMale')),
                      ),
                      DropdownMenuItem<String?>(
                        value: 'female',
                        child: Text(l10n.t('genderFemale')),
                      ),
                      DropdownMenuItem<String?>(
                        value: 'other',
                        child: Text(l10n.t('genderOther')),
                      ),
                    ],
                    onChanged: (val) {
                      setState(() {
                        _guestGender = val;
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  GestureDetector(
                    onTap: () {
                      final name = _guestNameController.text.trim();
                      final phone = _guestPhoneController.text.trim();
                      if (name.isNotEmpty) {
                        setState(() {
                          _initialGuests.add({
                            'name': name,
                            'phone': phone,
                            'identityNo': _guestIdentityNo ?? '',
                            'email': _guestEmail ?? '',
                            'birthDate': _guestBirthDate != null ? _guestBirthDate!.toIso8601String() : '',
                            'gender': _guestGender ?? '',
                          });
                          _guestNameController.clear();
                          _guestPhoneController.clear();
                          _guestIdentityNo = null;
                          _guestEmail = null;
                          _guestBirthDate = null;
                          _guestGender = null;
                        });
                      }
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.purple),
                      child: Center(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.person_add_rounded, color: NeoBrutalistTheme.white, size: 20),
                            const SizedBox(width: 8),
                            Text(
                              l10n.upper('addGuest'),
                              style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.white),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              _guestListTitle(lang),
              style: NeoBrutalistTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (_initialGuests.isEmpty)
              NeoCard(
                color: NeoBrutalistTheme.white,
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: Text(
                    _noGuestsAdded(lang),
                    style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey),
                  ),
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _initialGuests.length,
                itemBuilder: (context, index) {
                  final guest = _initialGuests[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: NeoCard(
                      color: NeoBrutalistTheme.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.blue),
                            child: const Icon(Icons.person, color: NeoBrutalistTheme.white, size: 18),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(guest['name']!, style: NeoBrutalistTheme.titleMedium),
                                if (guest['phone']!.isNotEmpty)
                                  Text(guest['phone']!, style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey)),
                                if (guest['birthDate'] != null && guest['birthDate']!.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      '🍰 ${DateTime.parse(guest['birthDate']!).day.toString().padLeft(2, '0')}.${DateTime.parse(guest['birthDate']!).month.toString().padLeft(2, '0')}.${DateTime.parse(guest['birthDate']!).year}',
                                      style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey, fontSize: 12),
                                    ),
                                  ),
                                if (guest['gender'] != null && guest['gender']!.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      '👤 ${guest['gender'] == 'male' ? l10n.t('genderMale') : guest['gender'] == 'female' ? l10n.t('genderFemale') : l10n.t('genderOther')}',
                                      style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey, fontSize: 12),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, color: NeoBrutalistTheme.red),
                            onPressed: () {
                              setState(() {
                                _initialGuests.removeAt(index);
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            const SizedBox(height: 100),
          ],
        ),
      ),
    );
  }
}

String defaultCurrencyForLanguage(String languageCode) {
  switch (languageCode.toLowerCase()) {
    case 'tr':
      return 'TRY';
    case 'ru':
      return 'RUB';
    case 'uk':
      return 'UAH';
    default:
      return 'EUR';
  }
}

String _ocrButtonText(String lang) {
  switch (lang) {
    case 'tr':
      return 'Kimlik Tara (OCR)';
    case 'de':
      return 'Ausweis scannen (OCR)';
    case 'ru':
      return 'Сканировать ID (OCR)';
    case 'fr':
      return 'Scanner ID (OCR)';
    case 'es':
      return 'Escanear ID (OCR)';
    case 'uk':
      return 'Сканувати документ (OCR)';
    default:
      return 'Scan ID (OCR)';
  }
}
