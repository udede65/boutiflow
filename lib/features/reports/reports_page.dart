import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/entities.dart';
import '../../core/services/plan_limits.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import '../../core/widgets/premium_gate.dart';
import '../../providers/booking_providers.dart';
import '../../services/providers.dart';
import '../../state/app_state.dart';
import '../finance/finance_calculations.dart';
import '../finance/payments_page.dart';
import '../../services/pdf_service.dart';
import '../../core/theme/picker_theme.dart';
import 'report_metrics.dart';
import 'widgets/monthly_net_chart.dart';
import 'widgets/occupancy_chart.dart';

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  FinanceReportPeriod _period = FinanceReportPeriod.month;
  DateTime? _customStart;
  DateTime? _customEnd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final appState = ref.watch(appStateProvider);
    final user = appState.user;

    if (user == null) {
      return const Scaffold(
        backgroundColor: NeoBrutalistTheme.cream,
        body: Center(child: CircularProgressIndicator.adaptive()),
      );
    }

    final hasPremiumReports = PlanLimits.hasAdvancedReports(user.plan);
    final currencySymbol = getCurrencySymbol(user.currency);
    final range = financeDateRangeForPeriod(
      _period,
      customStart: _customStart,
      customEnd: _customEnd,
    );

    final reportsAsync = ref.watch(reportsProvider(range));
    final bookingsAsync = ref.watch(bookingsProvider);
    final paymentsAsync = ref.watch(paymentsProvider);
    final expensesAsync = ref.watch(expensesProvider);
    final roomsAsync = ref.watch(roomsProvider);

    final isLoading = reportsAsync.isLoading ||
        bookingsAsync.isLoading ||
        paymentsAsync.isLoading ||
        expensesAsync.isLoading;
    final error = reportsAsync.error ??
        bookingsAsync.error ??
        paymentsAsync.error ??
        expensesAsync.error;

    final bookings = bookingsAsync.value ?? const <Booking>[];
    final payments = paymentsAsync.value ?? const <Payment>[];
    final allEntries = expensesAsync.value ?? const <Expense>[];
    final manualIncome = allEntries.where(isIncomeEntry).toList();
    final expenses =
        allEntries.where((entry) => !isIncomeEntry(entry)).toList();
    final now = DateTime.now();
    final filteredBookings = _bookingsInRange(bookings, range, now);
    final rooms = roomsAsync.value ?? const <Room>[];
    // Blocks (iCal "Not available") still occupy the room; expired holds don't.
    final occupancyRate = periodOccupancy(
      bookings
          .where((b) =>
              b.status != BookingStatus.cancelled &&
              !isExpiredHold(b.holdUntil, now))
          .map(ReportStay.fromBooking),
      totalRooms: rooms.length,
      start: range.start,
      endExclusive: range.endExclusive,
      roomIds: rooms.map((r) => r.id).toSet(),
    );
    final lastDay = DateTime(range.endExclusive.year, range.endExclusive.month,
        range.endExclusive.day - 1);
    final monthlyTrend = monthlyNet(payments, allEntries, now: lastDay);
    final filteredExpenses =
        expenses.where((e) => range.contains(e.date)).toList();
    final totals = calculateFinanceTotalsForRange(
      range: range,
      payments: payments,
      bookings: bookings,
      manualIncome: manualIncome,
      expenses: expenses,
    );
    final movements = recentFinanceMovements(
      payments,
      allEntries,
      bookings: bookings,
      bookingPaymentTitle: l10n.t('bookingIncome'),
    ).where((movement) => range.contains(movement.date)).take(5).toList();

    return Scaffold(
      backgroundColor: NeoBrutalistTheme.cream,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  _BackButton(onTap: () => context.go('/dashboard')),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      l10n.t('reports'),
                      style: NeoBrutalistTheme.headlineLarge,
                    ),
                  ),
                  if (hasPremiumReports && !isLoading && error == null)
                    Material(
                      color: NeoBrutalistTheme.yellow,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _showExportOptionsBottomSheet(
                          context,
                          range: range,
                          totals: totals,
                          report: reportsAsync.value,
                          bookings: filteredBookings,
                          allBookings: bookings,
                          expensesByCategory: expenseByCategory(filteredExpenses),
                        ),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            border: Border.all(color: NeoBrutalistTheme.black, width: 3),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.download_rounded, color: NeoBrutalistTheme.black),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: PremiumGate(
                message: l10n.t('upgradeToAccessReports'),
                child: Column(
                  children: [
                    _PeriodSelector(
                      period: _period,
                      hasPremiumReports: hasPremiumReports,
                      customLabel: _period == FinanceReportPeriod.custom
                          ? _formatRange(context, range)
                          : l10n.t('categoryCustom'),
                      onChanged: (period) => _setPeriod(period, hasPremiumReports),
                    ),
                    Expanded(
                      child: isLoading
                          ? const Center(child: CircularProgressIndicator.adaptive())
                          : error != null
                              ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Text(
                                      l10n.tf('errorWithMessage', {'error': error}),
                                      style: NeoBrutalistTheme.bodyLarge,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                )
                              : ListView(
                                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
                                  children: [
                                    Text(
                                      _formatRange(context, range),
                                      style: NeoBrutalistTheme.bodyMedium.copyWith(
                                        color: NeoBrutalistTheme.grey,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    _MetricGrid(
                                      totals: totals,
                                      bookingCount: filteredBookings.length,
                                      occupancyRate: occupancyRate,
                                      currencySymbol: currencySymbol,
                                      report: reportsAsync.value,
                                      hasPremiumReports: hasPremiumReports,
                                    ),
                                    const SizedBox(height: 18),
                                    _BasicReportCard(
                                      title: l10n.t('simpleFinanceSummary'),
                                      rows: [
                                        _ReportRowData(
                                          color: NeoBrutalistTheme.blue,
                                          label: l10n.t('bookingIncome'),
                                          value: totals.bookingIncome,
                                        ),
                                        _ReportRowData(
                                          color: NeoBrutalistTheme.cyan,
                                          label: l10n.t('manualIncome'),
                                          value: totals.manualIncome,
                                        ),
                                        _ReportRowData(
                                          color: NeoBrutalistTheme.red,
                                          label: l10n.t('expenses'),
                                          value: totals.totalExpenses,
                                        ),
                                      ],
                                      currencySymbol: currencySymbol,
                                    ),
                                    const SizedBox(height: 18),
                                    _ReportCard(
                                      title: l10n.t('rptMonthlyNetTrend'),
                                      child: MonthlyNetChart(
                                        data: monthlyTrend,
                                        locale: l10n.locale.languageCode,
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    _RecentMovementsCard(
                                      movements: movements,
                                      currencySymbol: currencySymbol,
                                    ),
                                    const SizedBox(height: 20),
                                    if (hasPremiumReports) ...[
                                      _PremiumReports(
                                        report: reportsAsync.value,
                                        bookings: filteredBookings,
                                        expenses: filteredExpenses,
                                        currencySymbol: currencySymbol,
                                        seriesEndDate: lastDay,
                                      ),
                                    ] else
                                      _PremiumReportsPreview(),
                                  ],
                                ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _setPeriod(
    FinanceReportPeriod period,
    bool hasPremiumReports,
  ) async {
    if (period != FinanceReportPeriod.custom) {
      setState(() => _period = period);
      return;
    }

    if (!hasPremiumReports) return;

    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year + 2, 12, 31),
      initialDateRange: DateTimeRange(
        start: _customStart ?? DateTime(now.year, now.month, 1),
        end: _customEnd ?? now,
      ),
      builder: buildBoutiFlowPicker,
    );
    if (picked == null) return;
    setState(() {
      _period = FinanceReportPeriod.custom;
      _customStart = picked.start;
      _customEnd = picked.end;
    });
  }

  Future<void> _exportReport(
    BuildContext context, {
    required FinanceDateRange range,
    required FinanceTotals totals,
    required ReportSummary? report,
    required List<Booking> bookings,
    required Map<String, double> expensesByCategory,
  }) async {
    final l10n = context.l10n;
    // RFC 4180: every field is escaped so names with commas, quotes or line
    // breaks cannot shift columns.
    final sb = StringBuffer();
    void row(List<Object?> fields) => sb.write('${csvRow(fields)}\r\n');

    row([l10n.t('reportSummary')]);
    row([l10n.t('date'), _formatRange(context, range)]);
    row([]);
    row([l10n.t('keyMetrics')]);
    row([l10n.t('totalBookings'), bookings.length]);
    row([l10n.t('income'), totals.totalIncome]);
    row([l10n.t('expenses'), totals.totalExpenses]);
    row([l10n.t('netProfit'), totals.netProfit]);
    row([]);
    row([l10n.t('bookingSources')]);
    for (final entry in _bookingSources(bookings).entries) {
      row([entry.key, entry.value]);
    }

    row([]);
    row([l10n.t('expenseBreakdown')]);
    for (final entry in expensesByCategory.entries) {
      row([entry.key, entry.value]);
    }

    if (report != null) {
      row([]);
      row([l10n.t('topGuests')]);
      row([l10n.t('name'), l10n.t('visits'), l10n.t('totalSpent')]);
      for (final guest in report.topGuests) {
        row([guest.name, guest.visitCount, guest.totalSpent]);
      }
    }

    try {
      final directory = await getTemporaryDirectory();
      final file = File(
        '${directory.path}/report_${DateTime.now().millisecondsSinceEpoch}.csv',
      );
      await file.writeAsString(sb.toString());

      if (context.mounted) {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path)],
            text: l10n.t('reportShareText'),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.tf('failedExportReport', {'error': e}))),
        );
      }
    }
  }

  void _showExportOptionsBottomSheet(
    BuildContext context, {
    required FinanceDateRange range,
    required FinanceTotals totals,
    required ReportSummary? report,
    required List<Booking> bookings,
    required List<Booking> allBookings,
    required Map<String, double> expensesByCategory,
  }) {
    final l10n = context.l10n;
    showModalBottomSheet(
      context: context,
      backgroundColor: NeoBrutalistTheme.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: NeoBrutalistTheme.black, width: 4),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.t('exportOptions'),
                  style: NeoBrutalistTheme.headlineMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: NeoBrutalistTheme.yellow,
                    foregroundColor: NeoBrutalistTheme.black,
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    _downloadPdfReport(
                      context,
                      range: range,
                      totals: totals,
                      report: report,
                      bookings: bookings,
                      allBookings: allBookings,
                      expensesByCategory: expensesByCategory,
                    );
                  },
                  icon: const Icon(Icons.picture_as_pdf_rounded),
                  label: Text(l10n.t('pdfReportOption')),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: NeoBrutalistTheme.white,
                    foregroundColor: NeoBrutalistTheme.black,
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    _exportReport(
                      context,
                      range: range,
                      totals: totals,
                      report: report,
                      bookings: bookings,
                      expensesByCategory: expensesByCategory,
                    );
                  },
                  icon: const Icon(Icons.grid_on_rounded),
                  label: Text(l10n.t('csvReportOption')),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _downloadPdfReport(
    BuildContext context, {
    required FinanceDateRange range,
    required FinanceTotals totals,
    required ReportSummary? report,
    required List<Booking> bookings,
    required List<Booking> allBookings,
    required Map<String, double> expensesByCategory,
  }) async {
    final l10n = context.l10n;
    final user = ref.read(appStateProvider).user;
    if (user == null || report == null) return;
    try {
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final upcoming = allBookings.where((b) =>
        b.checkIn.isAfter(todayStart) && b.status != BookingStatus.cancelled
      ).toList();

      final pdfService = PdfService();
      await pdfService.generateReportPdf(
        report,
        user,
        l10n,
        totals,
        range,
        expensesByCategory: expensesByCategory,
        upcomingBookings: upcoming,
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.tf('reportGenerationFailed', {'error': e}))),
        );
      }
    }
  }
}

class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({
    required this.period,
    required this.hasPremiumReports,
    required this.customLabel,
    required this.onChanged,
  });

  final FinanceReportPeriod period;
  final bool hasPremiumReports;
  final String customLabel;
  final ValueChanged<FinanceReportPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final options = [
      (FinanceReportPeriod.today, l10n.t('today'), Icons.today_rounded),
      (FinanceReportPeriod.week, l10n.t('weekShort'), Icons.view_week_rounded),
      (
        FinanceReportPeriod.month,
        l10n.t('monthShort'),
        Icons.calendar_month_rounded
      ),
      if (hasPremiumReports)
        (FinanceReportPeriod.custom, customLabel, Icons.date_range_rounded),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final option in options) ...[
            _PeriodChip(
              label: option.$2,
              icon: option.$3,
              selected: period == option.$1,
              onTap: () => onChanged(option.$1),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _PeriodChip extends StatelessWidget {
  const _PeriodChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? NeoBrutalistTheme.yellow : NeoBrutalistTheme.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: NeoBrutalistTheme.black, width: 3),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: NeoBrutalistTheme.labelLarge.copyWith(fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({
    required this.totals,
    required this.bookingCount,
    required this.occupancyRate,
    required this.currencySymbol,
    required this.report,
    required this.hasPremiumReports,
  });

  final FinanceTotals totals;
  final int bookingCount;
  final double occupancyRate;
  final String currencySymbol;
  final ReportSummary? report;
  final bool hasPremiumReports;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final metrics = <Widget>[
      _ReportMetricCard(
        label: l10n.t('netProfit'),
        value: _money(totals.netProfit, currencySymbol),
        icon: Icons.account_balance_wallet_rounded,
        color: totals.netProfit >= 0
            ? NeoBrutalistTheme.blue
            : NeoBrutalistTheme.red,
        wide: true,
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: _ReportMetricCard(
              label: l10n.t('income'),
              value: _money(totals.totalIncome, currencySymbol),
              icon: Icons.south_west_rounded,
              color: NeoBrutalistTheme.green,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _ReportMetricCard(
              label: l10n.t('expenses'),
              value: _money(totals.totalExpenses, currencySymbol),
              icon: Icons.north_east_rounded,
              color: NeoBrutalistTheme.red,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: _ReportMetricCard(
              label: l10n.t('totalBookings'),
              value: bookingCount.toString(),
              icon: Icons.book_online_rounded,
              color: NeoBrutalistTheme.purple,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _ReportMetricCard(
              label: l10n.t('rptOccupancyRate'),
              value: '%${occupancyRate.toStringAsFixed(1)}',
              icon: Icons.hotel_rounded,
              color: NeoBrutalistTheme.blue,
            ),
          ),
        ],
      ),
    ];

    if (hasPremiumReports && report != null) {
      metrics.addAll([
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _ReportMetricCard(
                label: l10n.t('adr'),
                value: _money(report!.adr, currencySymbol),
                icon: Icons.monetization_on_rounded,
                color: NeoBrutalistTheme.cyan,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ReportMetricCard(
                label: l10n.t('revPar'),
                value: _money(report!.revPar, currencySymbol),
                icon: Icons.show_chart_rounded,
                color: NeoBrutalistTheme.orange,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _ReportMetricCard(
                label: l10n.t('alos'),
                value: '${report!.averageLengthOfStay.toStringAsFixed(1)} ${l10n.t('days')}',
                icon: Icons.date_range_rounded,
                color: NeoBrutalistTheme.pink,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ReportMetricCard(
                label: l10n.t('repeatGuestRatio'),
                value: '%${report!.repeatGuestRatio.toStringAsFixed(1)}',
                icon: Icons.people_rounded,
                color: NeoBrutalistTheme.yellow,
              ),
            ),
          ],
        ),
      ]);
    }

    return Column(
      children: metrics,
    );
  }
}

class _ReportMetricCard extends StatelessWidget {
  const _ReportMetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.wide = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: wide ? double.infinity : null,
      padding: const EdgeInsets.all(16),
      decoration: NeoBrutalistTheme.cardDecoration(color),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: NeoBrutalistTheme.white, size: 26),
          const SizedBox(height: 18),
          Text(
            value,
            style: NeoBrutalistTheme.headlineLargeWhite,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: NeoBrutalistTheme.labelLarge.copyWith(
              color: NeoBrutalistTheme.white,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _BasicReportCard extends StatelessWidget {
  const _BasicReportCard({
    required this.title,
    required this.rows,
    required this.currencySymbol,
  });

  final String title;
  final List<_ReportRowData> rows;
  final String currencySymbol;

  @override
  Widget build(BuildContext context) {
    return _ReportCard(
      title: title,
      child: Column(
        children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Container(
                    width: 13,
                    height: 13,
                    decoration: BoxDecoration(
                      color: row.color,
                      borderRadius: BorderRadius.circular(4),
                      border:
                          Border.all(color: NeoBrutalistTheme.black, width: 2),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      row.label,
                      style: NeoBrutalistTheme.bodyMedium.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    _money(row.value, currencySymbol),
                    style: NeoBrutalistTheme.titleMedium,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RecentMovementsCard extends StatelessWidget {
  const _RecentMovementsCard({
    required this.movements,
    required this.currencySymbol,
  });

  final List<FinanceMovement> movements;
  final String currencySymbol;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _ReportCard(
      title: l10n.t('recentTransactions'),
      child: movements.isEmpty
          ? Text(
              l10n.t('noDataAvailable'),
              style: NeoBrutalistTheme.bodyMedium.copyWith(
                color: NeoBrutalistTheme.grey,
              ),
            )
          : Column(
              children: [
                for (final movement in movements)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: movement.isIncome
                          ? NeoBrutalistTheme.green
                          : NeoBrutalistTheme.red,
                      child: Icon(
                        movement.isIncome
                            ? Icons.south_west_rounded
                            : Icons.north_east_rounded,
                        color: NeoBrutalistTheme.white,
                      ),
                    ),
                    title: Text(
                      movement.title,
                      style: NeoBrutalistTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      DateFormat.yMMMd(l10n.locale.languageCode)
                          .format(movement.date),
                      style: NeoBrutalistTheme.bodyMedium.copyWith(
                        color: NeoBrutalistTheme.grey,
                      ),
                    ),
                    trailing: Text(
                      _money(movement.amount, currencySymbol),
                      style: NeoBrutalistTheme.titleMedium.copyWith(
                        color: movement.isIncome
                            ? NeoBrutalistTheme.green
                            : NeoBrutalistTheme.red,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _PremiumReports extends StatelessWidget {
  const _PremiumReports({
    required this.report,
    required this.bookings,
    required this.expenses,
    required this.currencySymbol,
    required this.seriesEndDate,
  });

  final ReportSummary? report;
  final List<Booking> bookings;
  final List<Expense> expenses;
  final String currencySymbol;

  /// Date of the last point of `report.occupancySeries`.
  final DateTime seriesEndDate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sourceTotals = report?.bookingSources ?? _bookingSources(bookings);
    final channelRevenue = report?.channelRevenue ?? _channelRevenue(bookings);
    final roomTypeRevenue = report?.revenueByRoomType ?? _revenueByRoomType(bookings, l10n);
    final expenseTotals = expenseByCategory(expenses);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(title: l10n.t('advancedReports'), premium: true),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            backgroundColor: NeoBrutalistTheme.white,
            foregroundColor: NeoBrutalistTheme.black,
          ),
          onPressed: () => context.push('/reports/analytics'),
          icon: const Icon(Icons.insights_rounded),
          label: Text(l10n.t('advancedAnalytics')),
        ),
        const SizedBox(height: 12),
        if (report != null) ...[
          _ReportCard(
            title: l10n.t('rptOccupancyLast7Days'),
            child: OccupancyChart(
              data: report!.occupancySeries,
              endDate: seriesEndDate,
              locale: l10n.locale.languageCode,
              labelColor: NeoBrutalistTheme.black,
              gridColor: NeoBrutalistTheme.grey.withValues(alpha: 0.2),
              emptyLabel: l10n.t('noDataAvailable'),
              emptyLabelColor: NeoBrutalistTheme.grey,
            ),
          ),
          const SizedBox(height: 14),
        ],
        _ChannelPerformanceCard(
          bookingSources: sourceTotals,
          channelRevenue: channelRevenue,
          currencySymbol: currencySymbol,
        ),
        const SizedBox(height: 14),
        _KeyValueCard(
          title: l10n.t('revenueByRoomType'),
          entries: roomTypeRevenue,
          valueFormatter: (value) => _money(value, currencySymbol),
        ),
        const SizedBox(height: 14),
        _KeyValueCard(
          title: l10n.t('expenseBreakdown'),
          entries: expenseTotals,
          valueFormatter: (value) => _money(value, currencySymbol),
        ),
        const SizedBox(height: 14),
        if (report != null) ...[
          _HousekeepingCard(statusCounts: report!.housekeepingStatusCounts),
          const SizedBox(height: 14),
          _RoomServiceCard(
            total: report!.roomServiceTotal,
            topSellingItems: report!.topSellingItems,
            currencySymbol: currencySymbol,
          ),
          const SizedBox(height: 14),
          _WhatsAppLogsCard(count: report!.messagesSentCount),
          const SizedBox(height: 14),
          if (report!.distanceTraveledTotal > 0 || report!.fuelLevelReturnDistribution.isNotEmpty) ...[
            _CaravanPerformanceCard(
              distanceTraveledTotal: report!.distanceTraveledTotal,
              fuelLevelReturnDistribution: report!.fuelLevelReturnDistribution,
            ),
            const SizedBox(height: 14),
          ],
        ],
        _TopGuestsCard(
          guests: report?.topGuests ?? const <Guest>[],
          currencySymbol: currencySymbol,
        ),
      ],
    );
  }
}

class _PremiumReportsPreview extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.purple),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.workspace_premium_rounded,
                  color: NeoBrutalistTheme.yellow),
              const SizedBox(width: 8),
              Text(
                l10n.t('premiumFinanceReports'),
                style: NeoBrutalistTheme.titleLargeWhite,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            l10n.t('premiumFinanceReportsHint'),
            style: NeoBrutalistTheme.bodyMedium.copyWith(
              color: NeoBrutalistTheme.white,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _LockedPill(label: l10n.t('categoryCustom')),
              _LockedPill(label: l10n.t('expenseBreakdown')),
              _LockedPill(label: l10n.t('bookingSources')),
              _LockedPill(label: l10n.t('exportCsv')),
            ],
          ),
        ],
      ),
    );
  }
}

class _LockedPill extends StatelessWidget {
  const _LockedPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: NeoBrutalistTheme.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: NeoBrutalistTheme.black, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lock_rounded, size: 14),
          const SizedBox(width: 5),
          Text(label,
              style: NeoBrutalistTheme.labelLarge.copyWith(fontSize: 12)),
        ],
      ),
    );
  }
}

class _KeyValueCard extends StatelessWidget {
  const _KeyValueCard({
    required this.title,
    required this.entries,
    required this.valueFormatter,
  });

  final String title;
  final Map<String, double> entries;
  final String Function(double value) valueFormatter;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _ReportCard(
      title: title,
      child: entries.isEmpty
          ? Text(
              l10n.t('noDataAvailable'),
              style: NeoBrutalistTheme.bodyMedium.copyWith(
                color: NeoBrutalistTheme.grey,
              ),
            )
          : Column(
              children: [
                for (final entry in entries.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.key,
                            style: NeoBrutalistTheme.bodyMedium.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          valueFormatter(entry.value),
                          style: NeoBrutalistTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _TopGuestsCard extends StatelessWidget {
  const _TopGuestsCard({
    required this.guests,
    required this.currencySymbol,
  });

  final List<Guest> guests;
  final String currencySymbol;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _ReportCard(
      title: l10n.t('topGuests'),
      child: guests.isEmpty
          ? Text(
              l10n.t('noDataAvailable'),
              style: NeoBrutalistTheme.bodyMedium.copyWith(
                color: NeoBrutalistTheme.grey,
              ),
            )
          : Column(
              children: [
                for (final guest in guests)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: NeoBrutalistTheme.yellow,
                      child: Text(
                        guest.name.isEmpty ? '?' : guest.name[0].toUpperCase(),
                        style: NeoBrutalistTheme.titleMedium,
                      ),
                    ),
                    title:
                        Text(guest.name, style: NeoBrutalistTheme.titleMedium),
                    subtitle: Text(
                      '${guest.visitCount} ${l10n.t('visits')}',
                      style: NeoBrutalistTheme.bodyMedium.copyWith(
                        color: NeoBrutalistTheme.grey,
                      ),
                    ),
                    trailing: Text(
                      _money(guest.totalSpent, currencySymbol),
                      style: NeoBrutalistTheme.titleMedium,
                    ),
                  ),
              ],
            ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.premium = false});

  final String title;
  final bool premium;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(title, style: NeoBrutalistTheme.headlineMedium),
        if (premium) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: NeoBrutalistTheme.yellow,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: NeoBrutalistTheme.black, width: 2),
            ),
            child: Text(
              context.l10n.t('premium'),
              style: NeoBrutalistTheme.labelLarge.copyWith(fontSize: 11),
            ),
          ),
        ],
      ],
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.white),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: NeoBrutalistTheme.titleLarge),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _ReportRowData {
  const _ReportRowData({
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final double value;
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: NeoBrutalistTheme.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            border: Border.all(color: NeoBrutalistTheme.black, width: 3),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.arrow_back, color: NeoBrutalistTheme.black),
        ),
      ),
    );
  }
}

/// Real reservations arriving in the period: no cancellations, expired holds
/// or iCal blocks (same basis as `ReportSummary.totalBookings`).
List<Booking> _bookingsInRange(
  List<Booking> bookings,
  FinanceDateRange range,
  DateTime now,
) {
  return bookings
      .where(
        (booking) =>
            isReportableBooking(booking, now) &&
            range.contains(booking.checkIn),
      )
      .toList();
}

Map<String, int> _bookingSources(List<Booking> bookings) {
  final totals = <String, int>{};
  for (final booking in bookings) {
    totals[booking.source] = (totals[booking.source] ?? 0) + 1;
  }
  return totals;
}

Map<String, double> _channelRevenue(List<Booking> bookings) {
  final totals = <String, double>{};
  for (final booking in bookings) {
    totals[booking.source] = (totals[booking.source] ?? 0.0) + (booking.priceTotal ?? 0.0);
  }
  return totals;
}

Map<String, double> _revenueByRoomType(
  List<Booking> bookings,
  AppLocalizations l10n,
) {
  final totals = <String, double>{};
  for (final booking in bookings) {
    final name = booking.room.type?.name ?? l10n.t('unassignedRoomType');
    totals[name] = (totals[name] ?? 0) + (booking.priceTotal ?? 0);
  }
  return totals;
}

String _formatRange(BuildContext context, FinanceDateRange range) {
  final languageCode = context.l10n.locale.languageCode;
  final formatter = DateFormat.MMMd(languageCode);
  final inclusiveEnd = range.endExclusive.subtract(const Duration(days: 1));
  if (range.start == inclusiveEnd) return formatter.format(range.start);
  return '${formatter.format(range.start)} - ${formatter.format(inclusiveEnd)}';
}

String _money(double amount, String currencySymbol) {
  final clean = amount.truncateToDouble() == amount
      ? amount.toStringAsFixed(0)
      : amount.toStringAsFixed(2);
  return '$clean$currencySymbol';
}

class _HousekeepingCard extends StatelessWidget {
  const _HousekeepingCard({required this.statusCounts});
  final Map<String, int> statusCounts;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final clean = statusCounts['clean'] ?? 0;
    final dirty = statusCounts['dirty'] ?? 0;
    final maintenance = statusCounts['maintenance'] ?? 0;
    final total = clean + dirty + maintenance;

    final cleanPct = total > 0 ? clean / total : 0.0;
    final dirtyPct = total > 0 ? dirty / total : 0.0;
    final maintPct = total > 0 ? maintenance / total : 0.0;

    return _ReportCard(
      title: l10n.t('housekeepingStatus'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (total > 0) ...[
            Container(
              height: 24,
              decoration: BoxDecoration(
                border: Border.all(color: NeoBrutalistTheme.black, width: 3),
                borderRadius: BorderRadius.circular(8),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Row(
                  children: [
                    if (clean > 0)
                      Expanded(
                        flex: clean,
                        child: Container(color: NeoBrutalistTheme.green),
                      ),
                    if (dirty > 0)
                      Expanded(
                        flex: dirty,
                        child: Container(color: NeoBrutalistTheme.red),
                      ),
                    if (maintenance > 0)
                      Expanded(
                        flex: maintenance,
                        child: Container(color: NeoBrutalistTheme.grey),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          _buildStatusRow(l10n.t('clean'), clean, cleanPct, NeoBrutalistTheme.green),
          _buildStatusRow(l10n.t('dirty'), dirty, dirtyPct, NeoBrutalistTheme.red),
          _buildStatusRow(l10n.t('maintenance'), maintenance, maintPct, NeoBrutalistTheme.grey),
        ],
      ),
    );
  }

  Widget _buildStatusRow(String label, int count, double percentage, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: NeoBrutalistTheme.black, width: 1.5),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: NeoBrutalistTheme.bodyMedium.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          Text(
            '$count (%${(percentage * 100).toStringAsFixed(0)})',
            style: NeoBrutalistTheme.titleMedium,
          ),
        ],
      ),
    );
  }
}

class _RoomServiceCard extends StatelessWidget {
  const _RoomServiceCard({
    required this.total,
    required this.topSellingItems,
    required this.currencySymbol,
  });
  final double total;
  final Map<String, int> topSellingItems;
  final String currencySymbol;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _ReportCard(
      title: l10n.t('roomServiceSales'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${l10n.t('total')}:',
                style: NeoBrutalistTheme.bodyLarge.copyWith(fontWeight: FontWeight.bold),
              ),
              Text(
                _money(total, currencySymbol),
                style: NeoBrutalistTheme.headlineMedium.copyWith(color: NeoBrutalistTheme.green),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            l10n.t('topSellingItemsTitle'),
            style: NeoBrutalistTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (topSellingItems.isEmpty)
            Text(
              l10n.t('noDataAvailable'),
              style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey),
            )
          else
            ...topSellingItems.entries.map((e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(e.key, style: NeoBrutalistTheme.bodyMedium),
                  Text(l10n.tf('rptItemsSold', {'count': e.value}), style: NeoBrutalistTheme.titleMedium),
                ],
              ),
            )),
        ],
      ),
    );
  }
}

class _ChannelPerformanceCard extends StatelessWidget {
  const _ChannelPerformanceCard({
    required this.bookingSources,
    required this.channelRevenue,
    required this.currencySymbol,
  });
  final Map<String, int> bookingSources;
  final Map<String, double> channelRevenue;
  final String currencySymbol;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final keys = {...bookingSources.keys, ...channelRevenue.keys}.toList();
    return _ReportCard(
      title: l10n.t('channelPerformance'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.t('rptRevenueStayBasis'),
            style: NeoBrutalistTheme.bodySmall
                .copyWith(color: NeoBrutalistTheme.grey),
          ),
          const SizedBox(height: 6),
          if (keys.isEmpty)
            Text(
              l10n.t('noDataAvailable'),
              style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey),
            )
          else
            ...keys.map((key) {
              final count = bookingSources[key] ?? 0;
              final revenue = channelRevenue[key] ?? 0.0;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            key.toUpperCase(),
                            style: NeoBrutalistTheme.titleMedium,
                          ),
                          Text(
                            l10n.tf('rptBookingsCount', {'count': count}),
                            style: NeoBrutalistTheme.bodySmall.copyWith(color: NeoBrutalistTheme.grey),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      _money(revenue, currencySymbol),
                      style: NeoBrutalistTheme.titleMedium,
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _WhatsAppLogsCard extends StatelessWidget {
  const _WhatsAppLogsCard({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.cyan),
      child: Row(
        children: [
          const Icon(Icons.message_rounded, color: NeoBrutalistTheme.white, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.t('whatsAppLogs'),
                  style: NeoBrutalistTheme.titleMedium.copyWith(color: NeoBrutalistTheme.white),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.t('messagesSentCount'),
                  style: NeoBrutalistTheme.bodySmall.copyWith(color: NeoBrutalistTheme.white.withValues(alpha: 0.8)),
                ),
              ],
            ),
          ),
          Text(
            count.toString(),
            style: NeoBrutalistTheme.headlineLargeWhite,
          ),
        ],
      ),
    );
  }
}

class _CaravanPerformanceCard extends StatelessWidget {
  const _CaravanPerformanceCard({
    required this.distanceTraveledTotal,
    required this.fuelLevelReturnDistribution,
  });
  final double distanceTraveledTotal;
  final Map<String, int> fuelLevelReturnDistribution;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _ReportCard(
      title: l10n.t('caravanPerformance'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${l10n.t('distanceTraveled')}:',
                style: NeoBrutalistTheme.bodyLarge.copyWith(fontWeight: FontWeight.bold),
              ),
              Text(
                '${distanceTraveledTotal.toStringAsFixed(1)} km',
                style: NeoBrutalistTheme.titleLarge.copyWith(color: NeoBrutalistTheme.blue),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            l10n.t('fuelReturnDistribution'),
            style: NeoBrutalistTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (fuelLevelReturnDistribution.isEmpty)
            Text(
              l10n.t('noDataAvailable'),
              style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey),
            )
          else
            ...fuelLevelReturnDistribution.entries.map((e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(_translateFuel(e.key, l10n), style: NeoBrutalistTheme.bodyMedium),
                  Text(l10n.tf('rptBookingsCount', {'count': e.value}), style: NeoBrutalistTheme.titleMedium),
                ],
              ),
            )),
        ],
      ),
    );
  }

  String _translateFuel(String level, AppLocalizations l10n) =>
      fuelLevelLabel(level, l10n);
}
