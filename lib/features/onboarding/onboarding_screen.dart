import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import 'onboarding_preview.dart';

/// Where the intro tour leads: account creation / sign-in, never the paywall.
const onboardingCompletionRoute = '/login';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _nextPage(int totalSlides) {
    if (_currentPage < totalSlides - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      _completeOnboarding();
    }
  }

  Future<void> _completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('has_seen_onboarding', true);

    if (!mounted) return;
    // Let people reach their own data first; the paywall is shown in context
    // (after the first booking or when a free-plan limit is reached).
    context.go(onboardingCompletionRoute);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final slides = buildOnboardingSlides(l10n);

    return Scaffold(
      backgroundColor: NeoBrutalistTheme.cream,
      body: SafeArea(
        child: Column(
          children: [
            // Top Bar with Back, Counter, and Skip
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Back Button
                  IconButton(
                    key: const Key('onboarding-language-back'),
                    icon: const Icon(Icons.arrow_back_rounded,
                        color: NeoBrutalistTheme.black),
                    onPressed: () => context.go('/language-selection'),
                  ),

                  // Counter (e.g. 1/11)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: NeoBrutalistTheme.white,
                      borderRadius: BorderRadius.circular(20),
                      border:
                          Border.all(color: NeoBrutalistTheme.black, width: 2),
                    ),
                    child: Text(
                      '${_currentPage + 1}/${slides.length}',
                      style: NeoBrutalistTheme.labelLarge,
                    ),
                  ),

                  Flexible(
                    child: TextButton(
                      onPressed: _completeOnboarding,
                      style: TextButton.styleFrom(
                        foregroundColor: NeoBrutalistTheme.black,
                        backgroundColor: NeoBrutalistTheme.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        side: const BorderSide(
                            color: NeoBrutalistTheme.black, width: 2),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      child: Text(
                        l10n.upper('onboardingSkip'),
                        textAlign: TextAlign.center,
                        style: NeoBrutalistTheme.labelLarge,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Pages
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: slides.length,
                onPageChanged: (index) => setState(() => _currentPage = index),
                itemBuilder: (context, index) {
                  final slide = slides[index];
                  return LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: ConstrainedBox(
                        constraints:
                            BoxConstraints(minHeight: constraints.maxHeight),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(height: 12),
                            OnboardingPreview(
                                kind: slide.preview, color: slide.color),
                            const SizedBox(height: 24),
                            Text(
                              slide.title,
                              style: NeoBrutalistTheme.headlineMedium,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              slide.subtitle,
                              style: NeoBrutalistTheme.bodyMedium,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // Indicators
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(slides.length, (index) {
                return Container(
                  width: _currentPage == index ? 24 : 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: _currentPage == index
                        ? slides[_currentPage].color
                        : NeoBrutalistTheme.grey.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(4),
                    border:
                        Border.all(color: NeoBrutalistTheme.black, width: 1.5),
                  ),
                );
              }),
            ),
            const SizedBox(height: 24),

            // Next Button
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  if (_currentPage > 0) ...[
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 16),
                          side: const BorderSide(
                              color: NeoBrutalistTheme.black, width: 2),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: () {
                          _pageController.previousPage(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeInOut,
                          );
                        },
                        child: Text(
                          l10n.upper('onboardingBack'),
                          textAlign: TextAlign.center,
                          style: NeoBrutalistTheme.labelLarge
                              .copyWith(color: NeoBrutalistTheme.black),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: NeoBrutalistTheme.yellow,
                        foregroundColor: NeoBrutalistTheme.black,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 14),
                        side: const BorderSide(
                            color: NeoBrutalistTheme.black, width: 2),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: () => _nextPage(slides.length),
                      child: Text(
                        _currentPage == slides.length - 1
                            ? l10n.upper('onboardingStart')
                            : l10n.upper('onboardingNext'),
                        style: NeoBrutalistTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OnboardingSlide {
  final OnboardingPreviewKind preview;
  final Color color;
  final String title;
  final String subtitle;

  const OnboardingSlide({
    required this.preview,
    required this.color,
    required this.title,
    required this.subtitle,
  });
}

List<OnboardingSlide> buildOnboardingSlides(AppLocalizations l10n) {
  final lang = l10n.locale.languageCode;

  final data = {
    'en': [
      {
        'title': 'HOTEL & PROPERTY',
        'subtitle': 'Manage all your rooms and caravan properties in one place'
      },
      {
        'title': 'BOOKINGS CALENDAR',
        'subtitle': 'Plan and schedule bookings visually on a grid timeline'
      },
      {
        'title': 'GUEST OCR SCANNER',
        'subtitle':
            'Scan guest passports and ID cards offline to auto-populate forms'
      },
      {
        'title': 'REPORTS & FINANCE',
        'subtitle':
            'Track daily revenue, log expenses, and generate clean PDF reports'
      },
    ],
    'tr': [
      {
        'title': 'OTEL & TESİS YÖNETİMİ',
        'subtitle':
            'Tüm odalarınızı ve kiralık karavanlarınızı tek ekrandan yönetin'
      },
      {
        'title': 'REZERVASYON TAKVİMİ',
        'subtitle':
            'Rezervasyonları takvim üzerinde kolayca planlayın ve çifte rezervasyonu önleyin'
      },
      {
        'title': 'GÜVENLİ KİMLİK TARAYICI (OCR)',
        'subtitle':
            'Kamera ile pasaport ve kimlik kartlarını internet olmadan tarayarak hızlıca kaydedin'
      },
      {
        'title': 'FİNANS & RAPORLAR',
        'subtitle':
            'Gelir ve giderlerinizi kaydedin, doluluk ve kâr durumunu PDF olarak raporlayın'
      },
    ],
    'de': [
      {
        'title': 'HOTELVERWALTUNG',
        'subtitle': 'Verwalten Sie alle Ihre Zimmer und Wohnmobile an einem Ort'
      },
      {
        'title': 'BUCHUNGSKALENDER',
        'subtitle': 'Planen Sie Buchungen visuell auf einem Zeitplan-Raster'
      },
      {
        'title': 'DOKUMENTEN-SCANNER (OCR)',
        'subtitle':
            'Scannen Sie Pässe und Ausweise offline, um Formulare automatisch auszufüllen'
      },
      {
        'title': 'FINANZEN & BERICHTE',
        'subtitle':
            'Erfassen Sie Einnahmen, Ausgaben und erstellen Sie saubere PDF-Berichte'
      },
    ],
    'ru': [
      {
        'title': 'УПРАВЛЕНИЕ ОТЕЛЕМ',
        'subtitle':
            'Управляйте всеми вашими номерами и караванами в одном месте'
      },
      {
        'title': 'КАЛЕНДАРЬ БРОНИРОВАНИЙ',
        'subtitle': 'Легко планируйте бронирования на интерактивной сетке'
      },
      {
        'title': 'OCR-СКАНЕР ДОКУМЕНТОВ',
        'subtitle':
            'Сканируйте паспорта и удостоверения личности в автономном режиме'
      },
      {
        'title': 'ОТЧЕТЫ И ФИНАНСЫ',
        'subtitle': 'Вносите доходы и расходы, генерируйте PDF-отчеты о прибыли'
      },
    ],
    'fr': [
      {
        'title': 'GESTION HÔTELIÈRE',
        'subtitle':
            'Gérez toutes vos chambres et véhicules de loisirs au même endroit'
      },
      {
        'title': 'CALENDRIER DES RÉSERVATIONS',
        'subtitle':
            'Planifiez vos séjours visuellement sur une grille interactive'
      },
      {
        'title': 'SCANNER DE DOCUMENTS (OCR)',
        'subtitle':
            'Scannez les passeports et cartes d\'identité hors ligne pour remplir les formulaires'
      },
      {
        'title': 'RAPPORTS & FINANCES',
        'subtitle':
            'Enregistrez recettes, dépenses et générez des rapports PDF clairs'
      },
    ],
    'es': [
      {
        'title': 'GESTIÓN DE ALOJAMIENTOS',
        'subtitle':
            'Gestiona todas tus habitaciones y caravanas en un solo lugar'
      },
      {
        'title': 'CALENDARIO DE RESERVAS',
        'subtitle':
            'Planifica estancias visualmente en un cronograma interactivo'
      },
      {
        'title': 'ESCÁNER DE ID (OCR)',
        'subtitle':
            'Escanea pasaportes y documentos de identidad de forma segura fuera de línea'
      },
      {
        'title': 'INFORMES & FINANZAS',
        'subtitle': 'Registra ingresos y gastos, y genera informes PDF limpios'
      },
    ],
    'uk': [
      {
        'title': 'ГОТЕЛЬ І САДИБА',
        'subtitle':
            'Керуйте всіма номерами та автобудинками в одному місці'
      },
      {
        'title': 'КАЛЕНДАР БРОНЮВАНЬ',
        'subtitle':
            'Плануйте бронювання на наочній сітці й уникайте накладок'
      },
      {
        'title': 'СКАНЕР ДОКУМЕНТІВ (OCR)',
        'subtitle':
            'Скануйте паспорти та ID-картки без інтернету, щоб швидко заповнювати дані гостей'
      },
      {
        'title': 'ФІНАНСИ ТА ЗВІТИ',
        'subtitle':
            'Записуйте доходи й витрати та створюйте зрозумілі PDF-звіти'
      },
    ],
  };

  final list = data[lang] ?? data['en']!;
  final colors = [
    NeoBrutalistTheme.blue,
    NeoBrutalistTheme.purple,
    NeoBrutalistTheme.orange,
    NeoBrutalistTheme.green,
  ];

  return List.generate(list.length, (index) {
    final item = list[index];
    return OnboardingSlide(
      preview: OnboardingPreviewKind.values[index],
      color: colors[index],
      title: item['title']!,
      subtitle: item['subtitle']!,
    );
  });
}
