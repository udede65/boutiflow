import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roompilot_flutter/core/localization/app_localizations.dart';
import 'package:roompilot_flutter/core/models/entities.dart';
import 'package:roompilot_flutter/core/theme/app_theme.dart';
import 'package:roompilot_flutter/data/database.dart';
import 'package:roompilot_flutter/features/finance/payments_page.dart';
import 'package:roompilot_flutter/services/boutiflow_service.dart';
import 'package:roompilot_flutter/services/providers.dart';
import 'package:roompilot_flutter/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late BoutiFlowService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    service = BoutiFlowService(db);

    await db.into(db.hotels).insert(
          HotelsCompanion.insert(
            id: 'hotel_1',
            name: 'Bouti Hotel',
            currency: const Value('TRY'),
          ),
        );
    await db.into(db.rooms).insert(
          RoomsCompanion.insert(
            id: 'room_1',
            hotelId: 'hotel_1',
            name: 'Oda 1',
          ),
        );
    await db.into(db.guests).insert(
          GuestsCompanion.insert(
            id: 'guest_1',
            hotelId: 'hotel_1',
            name: 'Zeynep',
          ),
        );
    await db.into(db.bookings).insert(
          BookingsCompanion.insert(
            id: 'booking_1',
            hotelId: 'hotel_1',
            roomId: 'room_1',
            guestId: 'guest_1',
            checkIn: DateTime(2026, 5, 14),
            checkOut: DateTime(2026, 5, 17),
            priceTotal: const Value(7250),
          ),
        );
    await db.into(db.payments).insert(
          PaymentsCompanion.insert(
            id: 'payment_1',
            bookingId: 'booking_1',
            amount: 7250,
            date: DateTime(2026, 5, 15),
            method: const Value('cash'),
            type: const Value('payment'),
          ),
        );
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> openFinance(WidgetTester tester, {ThemeData? theme}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          boutiFlowServiceProvider.overrideWithValue(service),
          appStateProvider.overrideWith(_FinanceAppStateNotifier.new),
        ],
        child: MaterialApp(
          locale: const Locale('tr'),
          theme: theme ?? ThemeData.dark(),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const PaymentsPage(),
        ),
      ),
    );

    await tester.pumpAndSettle();
  }

  testWidgets('overview finance rows keep bounded readable text styles',
      (tester) async {
    await openFinance(tester);

    final label = tester.widget<Text>(find.text('Rezervasyon geliri').first);
    final amount = tester.widget<Text>(find.text('7250₺').first);

    expect(label.style?.fontSize, lessThanOrEqualTo(15));
    expect(label.style?.color, Colors.black);
    expect(amount.style?.fontSize, lessThanOrEqualTo(15));
    expect(tester.takeException(), isNull);
  });
  testWidgets('shows a readable empty balance screen and returns to finance',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await openFinance(tester);
    await tester.tap(find.text('Kalan ödemeler'));
    await tester.pumpAndSettle();

    final title = find.descendant(
      of: find.byType(AppBar),
      matching: find.text('Kalan ödemeler'),
    );
    expect(title, findsOneWidget);
    expect(tester.widget<AppBar>(find.byType(AppBar)).titleTextStyle?.color,
        Colors.black);
    expect(
      tester.widget<Text>(find.text('Kalan ödeme yok')).style?.color,
      Colors.black,
    );
    final back = find.byType(BackButton);
    expect(tester.widget<BackButton>(back).color, Colors.black);
    await tester.tap(back);
    await tester.pumpAndSettle();

    expect(find.byType(PaymentsPage), findsOneWidget);
    expect(find.text('Kalan ödeme yok'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a refund as a remaining payment with a share action',
      (tester) async {
    await db.into(db.payments).insert(
          PaymentsCompanion.insert(
            id: 'refund_1',
            bookingId: 'booking_1',
            amount: 250,
            date: DateTime(2026, 5, 16),
            type: const Value('refund'),
          ),
        );
    await openFinance(tester);
    await tester.tap(find.text('Kalan ödemeler'));
    await tester.pumpAndSettle();

    expect(find.text('Zeynep'), findsOneWidget);
    expect(find.byTooltip('Ödeme hatırlatması paylaş'), findsOneWidget);
    expect(find.textContaining('250,00'), findsWidgets);
    const channel = MethodChannel('dev.fluttercommunity.plus/share');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    MethodCall? shared;
    messenger.setMockMethodCallHandler(channel, (call) async {
      shared = call;
      return '';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.tap(find.byTooltip('Ödeme hatırlatması paylaş'));
    await tester.pumpAndSettle();
    expect(shared?.method, 'share');
    final text = shared?.arguments['text'] as String?;
    expect(text, contains('Zeynep'));
    expect(text, contains('250'));
    expect(text, contains('May'));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'manual income updates the active property totals and income list',
      (tester) async {
    await db.into(db.hotels).insert(
          HotelsCompanion.insert(id: 'other_hotel', name: 'Other Hotel'),
        );
    await service.createIncome(
      hotelId: 'other_hotel',
      description: 'Other property transaction',
      amount: 999,
      date: DateTime(2026, 5, 16),
      category: 'service',
    );
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await openFinance(tester);

    await tester.tap(find.text('İşlem Ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manuel Gelir Ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Gelir açıklaması'), 'Ek kahvaltı');
    await tester.enterText(find.widgetWithText(TextField, 'Tutar'), '120,50');
    await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
    await tester.pumpAndSettle();

    expect(find.text('7370.50 ₺'), findsWidgets);
    await tester.tap(find.text('Gelir').first);
    await tester.pumpAndSettle();
    expect(find.text('Ek kahvaltı'), findsOneWidget);
    expect(find.text('Other property transaction'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('walks through all finance screens with the app dark theme',
      (tester) async {
    await (db.update(db.payments)
          ..where((table) => table.id.equals('payment_1')))
        .write(const PaymentsCompanion(amount: Value(7000)));
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await openFinance(tester, theme: AppTheme.dark());
    expect(find.text('7000.00 ₺'), findsWidgets);

    await tester.tap(find.text('İşlem Ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manuel Gelir Ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Gelir açıklaması'),
      'Kahvaltı',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Tutar'), '120,50');
    await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
    await tester.pumpAndSettle();
    expect(find.text('7120.50 ₺'), findsWidgets);

    await tester.tap(find.text('Gelir').first);
    await tester.pumpAndSettle();
    expect(find.text('Kahvaltı'), findsOneWidget);

    await tester.tap(find.text('Giderler').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('GİDER EKLE'));
    await tester.pumpAndSettle();
    final amountField = find.widgetWithText(TextField, 'Tutar');
    final editor = find.descendant(
      of: amountField,
      matching: find.byType(EditableText),
    );
    expect(
      tester.widget<EditableText>(editor).style.color,
      AppTheme.light().textTheme.bodyLarge?.color,
    );
    await tester.enterText(amountField, '45,50');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
    await tester.pumpAndSettle();
    expect(find.text('İşlem kaydedildi'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('45.50₺'), findsWidgets);

    await tester.tap(find.text('Genel Bakış'));
    await tester.pumpAndSettle();
    expect(find.text('7075.00 ₺'), findsOneWidget);
    await tester.tap(find.text('Kalan ödemeler'));
    await tester.pumpAndSettle();
    expect(find.text('Zeynep'), findsOneWidget);
    expect(find.textContaining('250,00'), findsWidgets);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('7075.00 ₺'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('records a decimal expense with no note from the expenses tab',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await openFinance(tester);
    expect(tester.takeException(), isNull, reason: 'Finance overview');

    await tester.tap(find.text('Giderler').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'Expenses tab');
    await tester.tap(find.text('GİDER EKLE'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull, reason: 'Expense form');
    final save = find.widgetWithText(FilledButton, 'Kaydet');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(find.text('Bugün'), findsWidgets);
    await tester.enterText(find.widgetWithText(TextField, 'Tutar'), '45,50');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'Category list');
    await tester.tap(find.text('Temizlik').last);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull, reason: 'Selected category');
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.text('İşlem kaydedildi'), findsOneWidget);
    final expenses = await service.fetchExpenses(hotelId: 'hotel_1');
    expect(expenses, hasLength(1));
    expect(expenses.single.category, 'cleaning');
    expect(expenses.single.description, 'Temizlik');
    expect(expenses.single.amount, 45.5);
    expect(DateUtils.isSameDay(expenses.single.date, DateTime.now()), isTrue);

    await tester.tap(find.text('Genel Bakış'));
    await tester.pumpAndSettle();
    expect(find.text('7204.50 ₺'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FinanceAppStateNotifier extends AppStateNotifier {
  @override
  AppState build() {
    return const AppState(
      isAuthenticated: true,
      selectedLocale: 'tr',
      user: UserProfile(
        hotelId: 'hotel_1',
        email: 'test@boutiflow.app',
        displayName: 'Test',
        hotelName: 'Bouti Hotel',
        languageCode: 'tr',
        plan: PlanType.premium,
        currency: 'TRY',
      ),
    );
  }
}
