import 'package:flutter/material.dart';
import 'package:drift/drift.dart' show innerJoin;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/entities.dart';
import '../../providers/booking_providers.dart';
import '../../services/providers.dart';
import '../../core/localization/app_localizations.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import '../../core/theme/app_theme.dart';
import '../../state/app_state.dart';
import 'finance_calculations.dart';
import '../bookings/services/payment_reminder.dart';
import 'finance_category_store.dart';
import '../../core/theme/picker_theme.dart';

final paymentsProvider = FutureProvider.autoDispose<List<Payment>>((ref) async {
  final user = ref.watch(appStateProvider).user;
  if (user == null) return const <Payment>[];
  final db = ref.watch(boutiFlowServiceProvider).db;
  final query = db.select(db.payments).join([
    innerJoin(db.bookings, db.bookings.id.equalsExp(db.payments.bookingId)),
  ])..where(db.bookings.hotelId.equals(user.hotelId));
  final rows = await query.get();
  return rows.map((row) {
    final payment = row.readTable(db.payments);
    return Payment(
      id: payment.id,
      bookingId: payment.bookingId,
      amount: payment.amount,
      date: payment.date,
      method: payment.method,
      type: payment.type,
      notes: payment.notes,
    );
  }).toList();
});

final expensesProvider = FutureProvider.autoDispose<List<Expense>>((ref) async {
  final user = ref.watch(appStateProvider).user;
  if (user == null) return const <Expense>[];
  return ref
      .watch(boutiFlowServiceProvider)
      .fetchFinanceTransactions(hotelId: user.hotelId);
});

final customExpenseCategoriesProvider =
    FutureProvider.autoDispose<List<FinanceCategory>>((ref) async {
  final user = ref.watch(appStateProvider).user;
  if (user == null) return const [];
  return FinanceCategoryStore.loadExpenseCategories(user.hotelId);
});

class PaymentsPage extends ConsumerWidget {
  const PaymentsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final currencySymbol =
        getCurrencySymbol(ref.watch(appStateProvider).user?.currency ?? 'EUR');

    return Theme(
      data: AppTheme.light(),
      child: Scaffold(
        backgroundColor: NeoBrutalistTheme.cream,
        body: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              DefaultTabController(
                length: 3,
                child: Column(
                  children: [
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Material(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(14),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () {
                                      if (context.canPop()) {
                                        context.pop();
                                      } else {
                                        context.go('/dashboard');
                                      }
                                    },
                                    child: Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: Colors.black,
                                          width: 3,
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: const Icon(
                                        Icons.arrow_back,
                                        color: Colors.black,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    l10n.t('finance'),
                                    style: GoogleFonts.inter(
                                      fontSize: 28,
                                      fontWeight: FontWeight.bold,
                                      color: NeoBrutalistTheme.black,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Container(
                              height: 46,
                              decoration: BoxDecoration(
                                color: NeoBrutalistTheme.white,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: NeoBrutalistTheme.black,
                                  width: 3,
                                ),
                              ),
                              child: TabBar(
                                indicatorSize: TabBarIndicatorSize.tab,
                                indicator: BoxDecoration(
                                  color: NeoBrutalistTheme.yellow,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                labelColor: NeoBrutalistTheme.black,
                                unselectedLabelColor: NeoBrutalistTheme.grey,
                                labelStyle: GoogleFonts.inter(
                                    fontWeight: FontWeight.bold, fontSize: 14),
                                dividerColor: Colors.transparent,
                                tabs: [
                                  Tab(text: l10n.t('overview')),
                                  Tab(text: l10n.t('income')),
                                  Tab(text: l10n.t('expenses')),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _OverviewTab(currencySymbol: currencySymbol),
                          _IncomeTab(currencySymbol: currencySymbol),
                          _ExpensesTab(currencySymbol: currencySymbol),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _FinanceFAB(),
            ],
          ),
        ),
      ),
    );
  }
}

class _OutstandingPaymentsPage extends ConsumerWidget {
  const _OutstandingPaymentsPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final bookings = ref.watch(bookingsProvider);
    final payments = ref.watch(paymentsProvider);
    final currency = ref.watch(appStateProvider).user?.currency ?? 'EUR';

    Widget body;
    if (bookings.hasError || payments.hasError) {
      body = Center(
        child: Text(
          l10n.t('errorLoadingFinancialData'),
          style: NeoBrutalistTheme.bodyMedium,
          textAlign: TextAlign.center,
        ),
      );
    } else if (bookings.isLoading || payments.isLoading) {
      body = const Center(
        child: CircularProgressIndicator(color: NeoBrutalistTheme.black),
      );
    } else {
      final due = outstandingBookingBalances(
        bookings.requireValue,
        payments.requireValue,
      );
      final locale = l10n.locale.languageCode;
      final dates = DateFormat.yMMMd(locale);
      body = due.isEmpty
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: _FinanceEmptyState(
                  icon: Icons.check_circle_outline,
                  title: l10n.t('noOutstandingPayments'),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    formatBookingBalance(
                      due.fold(0.0, (total, entry) => total + entry.amount),
                      currency,
                      locale,
                    ),
                    style: NeoBrutalistTheme.headlineLarge,
                  ),
                ),
                for (final entry in due)
                  Card(
                    color: NeoBrutalistTheme.white,
                    child: ListTile(
                      textColor: NeoBrutalistTheme.black,
                      iconColor: NeoBrutalistTheme.black,
                      title: Text(entry.booking.guest.name),
                      subtitle: Text(
                        '${entry.booking.room.name} · ${dates.format(entry.booking.checkOut)}'
                        '\n${formatBookingBalance(entry.amount, currency, locale)}',
                      ),
                      isThreeLine: true,
                      onTap: () => context.push(
                        '/bookings/${Uri.encodeComponent(entry.booking.id)}',
                      ),
                      trailing: Builder(
                        builder: (context) => IconButton(
                          tooltip: l10n.t('sharePaymentReminder'),
                          icon: const Icon(
                            Icons.ios_share,
                            color: NeoBrutalistTheme.black,
                          ),
                          onPressed: () => sharePaymentReminder(
                            context, entry.booking, entry.amount, currency,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
    }

    return Scaffold(
      backgroundColor: NeoBrutalistTheme.cream,
      appBar: AppBar(
        backgroundColor: NeoBrutalistTheme.cream,
        foregroundColor: NeoBrutalistTheme.black,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: NeoBrutalistTheme.titleLarge,
        leading: Padding(
          padding: const EdgeInsets.all(6),
          child: Material(
            color: NeoBrutalistTheme.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
            ),
            clipBehavior: Clip.antiAlias,
            child: const BackButton(color: NeoBrutalistTheme.black),
          ),
        ),
        title: Text(l10n.t('outstandingPayments')),
      ),
      body: SafeArea(child: body),
    );
  }
}

class _OverviewTab extends ConsumerWidget {
  const _OverviewTab({required this.currencySymbol});

  final String currencySymbol;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final paymentsAsync = ref.watch(paymentsProvider);
    final bookingsAsync = ref.watch(bookingsProvider);
    final expensesAsync = ref.watch(expensesProvider);

    if (paymentsAsync.isLoading ||
        bookingsAsync.isLoading ||
        expensesAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (paymentsAsync.hasError ||
        bookingsAsync.hasError ||
        expensesAsync.hasError) {
      return Center(child: Text(l10n.t('errorLoadingFinancialData')));
    }

    final payments = paymentsAsync.value ?? [];
    final bookings = bookingsAsync.value ?? [];
    final allEntries = expensesAsync.value ?? [];
    final manualIncome = allEntries.where(isIncomeEntry).toList();
    final expenses =
        allEntries.where((entry) => !isIncomeEntry(entry)).toList();
    final totals = calculateFinanceTotals(
      payments: payments,
      bookings: bookings,
      manualIncome: manualIncome,
      expenses: expenses,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.pending_actions_outlined),
            title: Text(l10n.t('outstandingPayments')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const _OutstandingPaymentsPage(),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _SummaryCard(
          title: l10n.t('netProfit'),
          amount: totals.netProfit,
          currencySymbol: currencySymbol,
          icon: Icons.account_balance_wallet,
          color: totals.netProfit >= 0 ? Colors.blue : Colors.red,
          isMain: true,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _SummaryCard(
                title: l10n.t('income'),
                amount: totals.totalIncome,
                currencySymbol: currencySymbol,
                icon: Icons.arrow_downward,
                color: Colors.green,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _SummaryCard(
                title: l10n.t('expenses'),
                amount: totals.totalExpenses,
                currencySymbol: currencySymbol,
                icon: Icons.arrow_upward,
                color: Colors.red,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _BreakdownCard(
          bookingIncome: totals.bookingIncome,
          roomServiceIncome: totals.roomServiceIncome,
          manualIncome: totals.otherManualIncome,
          expenses: totals.totalExpenses,
          currencySymbol: currencySymbol,
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.amount,
    required this.currencySymbol,
    required this.icon,
    required this.color,
    this.isMain = false,
  });

  final String title;
  final double amount;
  final String currencySymbol;
  final IconData icon;
  final Color color;
  final bool isMain;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: NeoBrutalistTheme.cardDecoration(color),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(
                icon,
                color: NeoBrutalistTheme.white,
                size: isMain ? 32 : 26,
              ),
              if (isMain)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: NeoBrutalistTheme.white,
                    borderRadius: BorderRadius.circular(12),
                    border:
                        Border.all(color: NeoBrutalistTheme.black, width: 2),
                  ),
                  child: Text(
                    context.l10n.t('total'),
                    style: NeoBrutalistTheme.labelLarge.copyWith(fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: NeoBrutalistTheme.labelLarge.copyWith(
              color: NeoBrutalistTheme.white,
              fontSize: isMain ? 15 : 13,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            '${amount.toStringAsFixed(2)} $currencySymbol',
            style: NeoBrutalistTheme.headlineLarge.copyWith(
              color: NeoBrutalistTheme.white,
              fontSize: isMain ? 32 : 24,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({
    required this.bookingIncome,
    required this.roomServiceIncome,
    required this.manualIncome,
    required this.expenses,
    required this.currencySymbol,
  });

  final double bookingIncome;
  final double roomServiceIncome;
  final double manualIncome;
  final double expenses;
  final String currencySymbol;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.black, width: 3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.t('simpleFinanceSummary'),
            style: NeoBrutalistTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          _FinanceRow(
            color: Colors.blue,
            label: l10n.t('bookingIncome'),
            value: bookingIncome,
            currencySymbol: currencySymbol,
          ),
          _FinanceRow(
            color: Colors.cyan,
            label: l10n.t('roomServiceIncome'),
            value: roomServiceIncome,
            currencySymbol: currencySymbol,
          ),
          _FinanceRow(
            color: Colors.green,
            label: l10n.t('manualIncome'),
            value: manualIncome,
            currencySymbol: currencySymbol,
          ),
          _FinanceRow(
            color: Colors.red,
            label: l10n.t('expenses'),
            value: expenses,
            currencySymbol: currencySymbol,
          ),
        ],
      ),
    );
  }
}

class _FinanceRow extends StatelessWidget {
  const _FinanceRow({
    required this.color,
    required this.label,
    required this.value,
    required this.currencySymbol,
  });

  final Color color;
  final String label;
  final double value;
  final String currencySymbol;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(
              color: color,
              border: Border.all(color: Colors.black, width: 2),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: Text(
              label,
              style: NeoBrutalistTheme.bodyMedium.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 2,
            child: Text(
              _money(value, currencySymbol),
              textAlign: TextAlign.right,
              style: NeoBrutalistTheme.titleMedium.copyWith(fontSize: 15),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _FinanceFAB extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Positioned(
      bottom: 24,
      right: 16,
      child: FloatingActionButton.extended(
        onPressed: () async {
          final isIncome = await showModalBottomSheet<bool>(
            context: context,
            backgroundColor: NeoBrutalistTheme.cream,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              side: BorderSide(color: NeoBrutalistTheme.black, width: 3),
            ),
            builder: (context) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.attach_money, color: Colors.green),
                  title: Text(l10n.t('addManualIncome'), style: NeoBrutalistTheme.bodyLarge),
                  onTap: () => Navigator.pop(context, true),
                ),
                ListTile(
                  leading: const Icon(Icons.money_off, color: Colors.red),
                  title: Text(l10n.t('addExpense'), style: NeoBrutalistTheme.bodyLarge),
                  onTap: () => Navigator.pop(context, false),
                ),
              ],
            ),
          );
          if (!context.mounted || isIncome == null) return;
          if (isIncome) {
            _showIncomeDialog(context, ref);
          } else {
            _showQuickExpense(context);
          }
        },
        label: Text(l10n.t('addTransaction')),
        icon: const Icon(Icons.add),
        backgroundColor: const Color(0xFFFFC107),
        foregroundColor: Colors.black,
      ),
    );
  }

  Future<void> _showIncomeDialog(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final user = ref.read(appStateProvider).user;
    if (user == null) return;
    var description = '';
    var amountText = '';
    var saving = false;
    const categories = financeIncomeCategories;
    var category = categories.first.code;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: NeoBrutalistTheme.cream,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
          ),
          title: Text(
            l10n.t('addManualIncome'),
            style: NeoBrutalistTheme.titleLarge,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  enabled: !saving,
                  onChanged: (value) => description = value,
                  style: NeoBrutalistTheme.bodyLarge,
                  decoration: InputDecoration(
                    labelText: l10n.t('incomeDescription'),
                    labelStyle: NeoBrutalistTheme.bodyMedium,
                    filled: true,
                    fillColor: NeoBrutalistTheme.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: NeoBrutalistTheme.black, width: 2),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: NeoBrutalistTheme.black, width: 2),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: NeoBrutalistTheme.blue, width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  enabled: !saving,
                  onChanged: (value) => amountText = value,
                  style: NeoBrutalistTheme.bodyLarge,
                  decoration: InputDecoration(
                    labelText: l10n.t('amount'),
                    labelStyle: NeoBrutalistTheme.bodyMedium,
                    filled: true,
                    fillColor: NeoBrutalistTheme.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: NeoBrutalistTheme.black, width: 2),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: NeoBrutalistTheme.black, width: 2),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: NeoBrutalistTheme.blue, width: 2),
                    ),
                  ),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l10n.t('category'),
                    style: NeoBrutalistTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in categories)
                      ChoiceChip(
                        selected: category == item.code,
                        label: Text(
                          item.label ?? l10n.t(item.labelKey),
                          style: NeoBrutalistTheme.labelLarge,
                        ),
                        onSelected: saving ? null : (_) => setState(() => category = item.code),
                        selectedColor: NeoBrutalistTheme.yellow,
                        backgroundColor: NeoBrutalistTheme.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: const BorderSide(color: NeoBrutalistTheme.black, width: 1.5),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(context),
              child: Text(
                l10n.t('cancel'),
                style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.black),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: NeoBrutalistTheme.yellow,
                foregroundColor: NeoBrutalistTheme.black,
              ),
              onPressed: saving ? null : () async {
                if (saving) return;
                final desc = description.trim();
                final amount = double.tryParse(amountText.trim().replaceAll(',', '.'));
                if (desc.isEmpty || amount == null || !amount.isFinite || amount <= 0) return;
                setState(() => saving = true);
                try {
                  await ref.read(boutiFlowServiceProvider).createIncome(
                    hotelId: user.hotelId,
                    description: desc,
                    amount: amount,
                    date: DateTime.now(),
                    category: category,
                  );
                  if (!ref.context.mounted) return;
                  ref.invalidate(expensesProvider);
                  if (context.mounted) Navigator.pop(context);
                } catch (_) {
                  if (!context.mounted) return;
                  setState(() => saving = false);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.t('error'))),
                  );
                }
              },
              child: Text(l10n.t(saving ? 'loading' : 'save')),
            ),
          ],
        ),
      ),
    );
  }

}

Future<void> _showQuickExpense(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    useSafeArea: true,
    backgroundColor: NeoBrutalistTheme.cream,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      side: BorderSide(color: NeoBrutalistTheme.black, width: 2),
    ),
    builder: (_) => const _QuickExpenseSheet(),
  );
}

Future<FinanceCategory?> _showAddExpenseCategory(
  BuildContext context,
  WidgetRef ref,
) async {
  final l10n = context.l10n;
  final user = ref.read(appStateProvider).user;
  if (user == null) return null;
  final controller = TextEditingController();
  final label = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: NeoBrutalistTheme.cream,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
      ),
      title: Text(
        l10n.t('addExpenseCategory'),
        style: NeoBrutalistTheme.titleLarge,
      ),
      content: TextField(
        controller: controller,
        autofocus: true,
        style: NeoBrutalistTheme.bodyLarge,
        decoration: InputDecoration(
          labelText: l10n.t('customCategoryName'),
          labelStyle: NeoBrutalistTheme.bodyMedium,
          filled: true,
          fillColor: NeoBrutalistTheme.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(
              color: NeoBrutalistTheme.black,
              width: 2,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(
              color: NeoBrutalistTheme.black,
              width: 2,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(
              color: NeoBrutalistTheme.blue,
              width: 2,
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            l10n.t('cancel'),
            style: NeoBrutalistTheme.labelLarge.copyWith(
              color: NeoBrutalistTheme.black,
            ),
          ),
        ),
        GestureDetector(
          onTap: () => Navigator.pop(context, controller.text.trim()),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: NeoBrutalistTheme.buttonDecoration(
              NeoBrutalistTheme.yellow,
            ),
            child: Text(
              l10n.t('save'),
              style: NeoBrutalistTheme.labelLarge.copyWith(
                color: NeoBrutalistTheme.black,
              ),
            ),
          ),
        ),
      ],
    ),
  );
  controller.dispose();
  if (label == null || label.trim().isEmpty) return null;
  final category = await FinanceCategoryStore.addExpenseCategory(
    user.hotelId,
    label,
  );
  if (context.mounted) ref.invalidate(customExpenseCategoriesProvider);
  return category;
}

class _QuickExpenseSheet extends ConsumerStatefulWidget {
  const _QuickExpenseSheet();

  @override
  ConsumerState<_QuickExpenseSheet> createState() => _QuickExpenseSheetState();
}

class _QuickExpenseSheetState extends ConsumerState<_QuickExpenseSheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  String _category = 'other';
  bool _saving = false;
  bool _saveFailed = false;

  double? get _validAmount {
    final value = double.tryParse(_amount.text.trim().replaceAll(',', '.'));
    return value != null && value.isFinite && value > 0 ? value : null;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      builder: buildBoutiFlowPicker,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: today,
    );
    if (date != null && mounted) setState(() => _date = date);
  }

  Future<void> _save(String hotelId, FinanceCategory category) async {
    final amount = _validAmount;
    if (_saving || amount == null) return;

    final note = _note.text.trim();
    final description = note.isEmpty
        ? category.label ?? context.l10n.t(category.labelKey)
        : note;
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    try {
      await ref
          .read(boutiFlowServiceProvider)
          .createExpense(
            hotelId: hotelId,
            description: description,
            amount: amount,
            date: _date,
            category: category.code,
          );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveFailed = true;
      });
      return;
    }
    if (!mounted) return;
    ref.invalidate(expensesProvider);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.t('transactionSaved'))));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final user = ref.watch(appStateProvider).user;
    final custom = ref.watch(customExpenseCategoriesProvider);
    final categories = [...financeExpenseCategories, ...?custom.value];
    final category = categories.firstWhere(
      (item) => item.code == _category,
      orElse: () => financeExpenseCategories.last,
    );
    final today = DateUtils.isSameDay(_date, DateTime.now());
    final enabled = !_saving && user != null && _validAmount != null;
    final dateLabel = today
        ? l10n.t('today')
        : MaterialLocalizations.of(context).formatMediumDate(_date);

    return PopScope(
      canPop: !_saving,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.t('addExpense'),
                      style: NeoBrutalistTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.t('cancel'),
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              TextField(
                controller: _amount,
                enabled: !_saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: l10n.t('amount'),
                  suffixText: getCurrencySymbol(user?.currency ?? 'EUR'),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey(category.code),
                      initialValue: category.code,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: l10n.t('category'),
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        for (final item in categories)
                          DropdownMenuItem(
                            value: item.code,
                            child: Text(
                              item.label ?? l10n.t(item.labelKey),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) =>
                                setState(() => _category = value ?? 'other'),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.t('addExpenseCategory'),
                    icon: const Icon(Icons.add),
                    onPressed: _saving || user == null
                        ? null
                        : () async {
                            final added = await _showAddExpenseCategory(
                              context,
                              ref,
                            );
                            if (added != null && mounted) {
                              setState(() => _category = added.code);
                            }
                          },
                  ),
                ],
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_today_outlined),
                title: Text(l10n.t('date')),
                trailing: Text(dateLabel),
                onTap: _saving ? null : _pickDate,
              ),
              TextField(
                controller: _note,
                enabled: !_saving,
                decoration: InputDecoration(
                  labelText: '${l10n.t('notes')} (${l10n.t('optional')})',
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_saveFailed)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    l10n.t('error'),
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: NeoBrutalistTheme.yellow,
                  foregroundColor: NeoBrutalistTheme.black,
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: enabled ? () => _save(user.hotelId, category) : null,
                child: _saving
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.t('save')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IncomeTab extends ConsumerWidget {
  const _IncomeTab({required this.currencySymbol});

  final String currencySymbol;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final paymentsAsync = ref.watch(paymentsProvider);
    final bookingsAsync = ref.watch(bookingsProvider);
    final expensesAsync = ref.watch(expensesProvider);
    final l10n = context.l10n;

    if (paymentsAsync.isLoading ||
        bookingsAsync.isLoading ||
        expensesAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (paymentsAsync.hasError ||
        bookingsAsync.hasError ||
        expensesAsync.hasError) {
      return Center(
        child: Text(
          l10n.tf('errorWithMessage', {
            'error': paymentsAsync.error ??
                bookingsAsync.error ??
                expensesAsync.error ??
                '',
          }),
        ),
      );
    }

    final incomeEntries =
        (expensesAsync.value ?? []).where(isIncomeEntry).toList();
    final movements = recentFinanceMovements(
      paymentsAsync.value ?? const [],
      incomeEntries,
      bookings: bookingsAsync.value ?? const [],
      incomeOnly: true,
    );

    if (movements.isEmpty) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 120),
        children: [
          const SizedBox(height: 120),
          _FinanceEmptyState(
            icon: Icons.account_balance_wallet_rounded,
            title: l10n.t('noIncomeRecorded'),
            actionLabel: l10n.t('addTransaction'),
          ),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      itemCount: movements.length,
      separatorBuilder: (_, __) => const Divider(),
      itemBuilder: (context, index) {
        final movement = movements[index];
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: Colors.green.withValues(alpha: 0.1),
            child: const Icon(Icons.add, color: Colors.green),
          ),
          title: Text(movement.title, style: NeoBrutalistTheme.titleMedium),
          subtitle: Text(
            '${_categoryLabel(l10n, movement.category)} - ${DateFormat.yMMMd(l10n.locale.languageCode).format(movement.date)}',
            style: NeoBrutalistTheme.bodyMedium.copyWith(
              color: NeoBrutalistTheme.grey,
            ),
          ),
          trailing: Text(
            _money(movement.amount, currencySymbol),
            style: NeoBrutalistTheme.titleMedium.copyWith(
              color: NeoBrutalistTheme.green,
            ),
          ),
        );
      },
    );
  }
}

class _ExpensesTab extends ConsumerWidget {
  const _ExpensesTab({required this.currencySymbol});

  final String currencySymbol;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expensesAsync = ref.watch(expensesProvider);
    final customCategoriesAsync = ref.watch(customExpenseCategoriesProvider);
    final l10n = context.l10n;

    if (expensesAsync.isLoading || customCategoriesAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (expensesAsync.hasError || customCategoriesAsync.hasError) {
      return Center(
        child: Text(
          l10n.tf('errorWithMessage', {
            'error': expensesAsync.error ?? customCategoriesAsync.error ?? '',
          }),
        ),
      );
    }

    final expenses = (expensesAsync.value ?? [])
        .where((entry) => !isIncomeEntry(entry))
        .toList();
    final categories = [
      ...financeExpenseCategories,
      ...(customCategoriesAsync.value ?? const <FinanceCategory>[]),
    ];
    final breakdown = expenseByCategory(expenses);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      children: [
        NeoButton(
          text: l10n.t('addExpense'),
          icon: Icons.add,
          onPressed: () => _showQuickExpense(context),
        ),
        const SizedBox(height: 14),
        _ExpenseCategorySummary(
          categories: categories,
          totalsByCategory: breakdown,
          currencySymbol: currencySymbol,
        ),
        const SizedBox(height: 14),
        if (expenses.isEmpty)
          _FinanceEmptyState(
            icon: Icons.receipt_long_rounded,
            title: l10n.t('noExpensesRecorded'),
            actionLabel: l10n.t('addTransaction'),
          )
        else
          ...expenses.map(
            (expense) => Card(
              color: NeoBrutalistTheme.white,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: NeoBrutalistTheme.black, width: 2),
              ),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.red.withValues(alpha: 0.1),
                  child: const Icon(Icons.money_off, color: Colors.red),
                ),
                title: Text(
                  _money(expense.amount, currencySymbol),
                  style: NeoBrutalistTheme.titleMedium.copyWith(
                    color: NeoBrutalistTheme.red,
                  ),
                ),
                subtitle: Text(
                  '${expense.description} (${_categoryLabel(l10n, expense.category)})',
                  style: NeoBrutalistTheme.bodyMedium,
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete, size: 20, color: NeoBrutalistTheme.red),
                  onPressed: () async {
                    await ref
                        .read(boutiFlowServiceProvider)
                        .deleteExpense(expense.id);
                    ref.invalidate(expensesProvider);
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ExpenseCategorySummary extends ConsumerWidget {
  const _ExpenseCategorySummary({
    required this.categories,
    required this.totalsByCategory,
    required this.currencySymbol,
  });

  final List<FinanceCategory> categories;
  final Map<String, double> totalsByCategory;
  final String currencySymbol;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.black, width: 3),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  l10n.t('expenseCategories'),
                  style: NeoBrutalistTheme.titleLarge,
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => _showManageCategoriesDialog(context, ref),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: NeoBrutalistTheme.yellow,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: NeoBrutalistTheme.black, width: 2),
                    boxShadow: NeoBrutalistTheme.brutalistShadowSmall,
                  ),
                  child: Text(
                    l10n.t('manageCategories'),
                    style: NeoBrutalistTheme.labelSmall.copyWith(
                      color: NeoBrutalistTheme.black,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in categories)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: NeoBrutalistTheme.cream,
                    borderRadius: BorderRadius.circular(14),
                    border:
                        Border.all(color: NeoBrutalistTheme.black, width: 2),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_categoryIcon(category.code), size: 18, color: NeoBrutalistTheme.black),
                      const SizedBox(width: 6),
                      Text(
                        '${category.label ?? l10n.t(category.labelKey)} ${_money(totalsByCategory[category.code] ?? 0, currencySymbol)}',
                        style: NeoBrutalistTheme.labelLarge.copyWith(
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showManageCategoriesDialog(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final user = ref.read(appStateProvider).user;
    if (user == null) return;

    await showDialog<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return FutureBuilder<List<FinanceCategory>>(
              future: FinanceCategoryStore.loadExpenseCategories(user.hotelId),
              builder: (context, snapshot) {
                final customCats = snapshot.data ?? [];
                return AlertDialog(
                  backgroundColor: NeoBrutalistTheme.cream,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
                  ),
                  title: Text(
                    l10n.t('manageCategories'),
                    style: NeoBrutalistTheme.titleLarge,
                  ),
                  content: SizedBox(
                    width: double.maxFinite,
                    child: customCats.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24.0),
                            child: Text(
                              l10n.t('noCustomCategories'),
                              style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey),
                              textAlign: TextAlign.center,
                            ),
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            itemCount: customCats.length,
                            itemBuilder: (context, index) {
                              final cat = customCats[index];
                              final label = cat.label ?? '';
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(label, style: NeoBrutalistTheme.bodyLarge),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.edit, size: 20, color: Colors.blue),
                                      onPressed: () async {
                                        final newLabel = await _showRenameCategoryDialog(context, ref, label);
                                        if (newLabel != null && newLabel.isNotEmpty) {
                                          await FinanceCategoryStore.renameExpenseCategory(user.hotelId, label, newLabel);
                                          await ref.read(boutiFlowServiceProvider).renameExpenseCategory('custom:$label', 'custom:$newLabel');
                                          ref.invalidate(customExpenseCategoriesProvider);
                                          ref.invalidate(expensesProvider);
                                          setState(() {});
                                        }
                                      },
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete, size: 20, color: Colors.red),
                                      onPressed: () async {
                                        final confirm = await _showConfirmDeleteDialog(context, label);
                                        if (confirm == true) {
                                          await FinanceCategoryStore.deleteExpenseCategory(user.hotelId, label);
                                          await ref.read(boutiFlowServiceProvider).deleteExpenseCategory('custom:$label');
                                          ref.invalidate(customExpenseCategoriesProvider);
                                          ref.invalidate(expensesProvider);
                                          setState(() {});
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(
                        l10n.t('cancel'),
                        style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.black),
                      ),
                    ),
                    GestureDetector(
                      onTap: () async {
                        final added = await _showAddExpenseCategory(context, ref);
                        if (added != null) {
                          setState(() {});
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        decoration: NeoBrutalistTheme.buttonDecoration(NeoBrutalistTheme.yellow),
                        child: Text(
                          l10n.t('add'),
                          style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.black),
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Future<String?> _showRenameCategoryDialog(BuildContext context, WidgetRef ref, String oldLabel) async {
    final l10n = context.l10n;
    final controller = TextEditingController(text: oldLabel);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: NeoBrutalistTheme.cream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
        ),
        title: Text(
          l10n.t('renameCategory'),
          style: NeoBrutalistTheme.titleLarge,
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: NeoBrutalistTheme.bodyLarge,
          decoration: InputDecoration(
            labelText: l10n.t('customCategoryName'),
            labelStyle: NeoBrutalistTheme.bodyMedium,
            filled: true,
            fillColor: NeoBrutalistTheme.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: NeoBrutalistTheme.black, width: 2),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: NeoBrutalistTheme.black, width: 2),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: NeoBrutalistTheme.blue, width: 2),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              l10n.t('cancel'),
              style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.black),
            ),
          ),
          GestureDetector(
            onTap: () => Navigator.pop(context, controller.text.trim()),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: NeoBrutalistTheme.buttonDecoration(NeoBrutalistTheme.yellow),
              child: Text(
                l10n.t('save'),
                style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.black),
              ),
            ),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<bool?> _showConfirmDeleteDialog(BuildContext context, String label) async {
    final l10n = context.l10n;
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: NeoBrutalistTheme.cream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
        ),
        title: Text(
          l10n.t('deleteCategory'),
          style: NeoBrutalistTheme.titleLarge,
        ),
        content: Text(
          l10n.t('deleteCategoryConfirm'),
          style: NeoBrutalistTheme.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              l10n.t('cancel'),
              style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.black),
            ),
          ),
          GestureDetector(
            onTap: () => Navigator.pop(context, true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: NeoBrutalistTheme.buttonDecoration(NeoBrutalistTheme.red),
              child: Text(
                l10n.t('delete'),
                style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

}

class _FinanceEmptyState extends StatelessWidget {
  const _FinanceEmptyState({
    required this.icon,
    required this.title,
    this.actionLabel,
  });

  final IconData icon;
  final String title;
  final String? actionLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.white),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 66,
            height: 66,
            decoration:
                NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.yellow),
            child: Icon(icon, size: 32, color: NeoBrutalistTheme.black),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: NeoBrutalistTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          if (actionLabel case final label?) ...[
            const SizedBox(height: 6),
            Text(
              label,
              style: NeoBrutalistTheme.bodyMedium.copyWith(
                color: NeoBrutalistTheme.grey,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

String _money(double amount, String currencySymbol) {
  final clean = amount.truncateToDouble() == amount
      ? amount.toStringAsFixed(0)
      : amount.toStringAsFixed(2);
  return '$clean$currencySymbol';
}

String _categoryLabel(AppLocalizations l10n, String categoryCode) {
  final customLabel = customCategoryLabelFromCode(categoryCode);
  if (customLabel != null) return customLabel;
  return l10n.t(financeCategoryLabelKey(categoryCode));
}

IconData _categoryIcon(String categoryCode) {
  switch (normalizedFinanceCategory(categoryCode)) {
    case 'room':
      return Icons.king_bed_outlined;
    case 'service':
      return Icons.room_service_outlined;
    case 'food':
      return Icons.restaurant_outlined;
    case 'maintenance':
      return Icons.build_outlined;
    case 'cleaning':
      return Icons.cleaning_services_outlined;
    case 'supplies':
      return Icons.inventory_2_outlined;
    case 'utilities':
      return Icons.bolt_outlined;
    case 'salaries':
      return Icons.badge_outlined;
    case 'commission':
      return Icons.percent_outlined;
    default:
      return Icons.more_horiz;
  }
}
