import 'dart:io';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import '../core/models/entities.dart';
import '../core/localization/app_localizations.dart';
import '../features/finance/finance_calculations.dart';
import '../features/reports/report_metrics.dart' show fuelLevelLabel;

class PdfService {
  static Future<pw.Font> _loadFont({bool bold = false}) async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return bold ? pw.Font.helveticaBold() : pw.Font.helvetica();
    }
    try {
      return bold ? await PdfGoogleFonts.nunitoBold() : await PdfGoogleFonts.nunitoRegular();
    } catch (_) {
      return bold ? pw.Font.helveticaBold() : pw.Font.helvetica();
    }
  }

  // Premium Colors
  static final _primaryColor = PdfColor.fromHex('#4F46E5'); // Indigo
  static final _secondaryColor = PdfColor.fromHex('#0F172A'); // Deep Slate
  static final _textDarkColor = PdfColor.fromHex('#1E293B'); // Slate 800
  static final _textMutedColor = PdfColor.fromHex('#64748B'); // Slate 500
  static final _bgLightColor = PdfColor.fromHex('#F8FAFC'); // Slate 50
  static final _borderLightColor = PdfColor.fromHex('#E2E8F0'); // Slate 200
  static final _accentGreen = PdfColor.fromHex('#10B981'); // Emerald
  static final _accentRed = PdfColor.fromHex('#EF4444'); // Red
  static final _accentAmber = PdfColor.fromHex('#F59E0B'); // Amber

  static PdfColor _colorWithOpacity(PdfColor color, double opacity) {
    return PdfColor(color.red, color.green, color.blue, opacity);
  }

  Future<void> generateInvoice(
    Booking booking,
    UserProfile hotel,
    AppLocalizations l10n,
    List<RoomServiceOrder> orders, {
    List<Payment> payments = const [],
  }) async {
    final pdf = pw.Document();
    final font = await _loadFont();
    final fontBold = await _loadFont(bold: true);

    final currencySymbol = getPdfCurrencySymbol(hotel.currency);

    final double accommodationTotal = booking.priceTotal ?? 0.0;
    double roomServiceTotal = 0.0;
    for (final order in orders) {
      roomServiceTotal += order.price * order.quantity;
    }
    final tax = InvoiceTaxSummary.calculate(
      accommodationTotal: accommodationTotal,
      roomServiceTotal: roomServiceTotal,
      currency: hotel.currency,
    );
    final hotelEmail = printableHotelEmail(hotel.email);

    final data = <List<String>>[
      <String>[l10n.t('description'), l10n.t('amount')],
      <String>[
        '${l10n.t('accommodation')} (${booking.room.name})\n${DateFormat.yMMMd(l10n.locale.languageCode).format(booking.checkIn)} - ${DateFormat.yMMMd(l10n.locale.languageCode).format(booking.checkOut)}',
        '$currencySymbol${accommodationTotal.toStringAsFixed(2)}'
      ],
    ];

    for (final order in orders) {
      final orderTotal = order.price * order.quantity;
      data.add(<String>[
        '${order.itemName} x${order.quantity} (${l10n.t('roomService')})',
        '$currencySymbol${orderTotal.toStringAsFixed(2)}'
      ]);
    }

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Premium Header
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        hotel.hotelName.toUpperCase(),
                        style: pw.TextStyle(font: fontBold, fontSize: 20, color: _secondaryColor, letterSpacing: 1.0),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        l10n.t('invoice').toUpperCase(),
                        style: pw.TextStyle(font: fontBold, fontSize: 12, color: _primaryColor, letterSpacing: 0.5),
                      ),
                    ],
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                    decoration: pw.BoxDecoration(
                      color: _primaryColor,
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                    ),
                    child: pw.Text(
                      'BoutiFlow',
                      style: pw.TextStyle(font: fontBold, fontSize: 11, color: PdfColors.white),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Divider(thickness: 1, color: _borderLightColor),
              pw.SizedBox(height: 15),

              // Hotel & Invoice Info
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          l10n.t('hotelAddress'),
                          style: pw.TextStyle(font: fontBold, fontSize: 9, color: _textMutedColor, letterSpacing: 0.5),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(hotel.hotelName, style: pw.TextStyle(font: fontBold, fontSize: 11, color: _textDarkColor)),
                        if (hotelEmail != null)
                          pw.Text(hotelEmail, style: pw.TextStyle(font: font, fontSize: 10, color: _textDarkColor)),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 20),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      _buildInfoRow('${l10n.t('invoiceDate')}', DateFormat.yMMMd(l10n.locale.languageCode).format(DateTime.now()), fontBold, font, _textDarkColor, _textMutedColor),
                      _buildInfoRow('${l10n.t('bookingId')}', booking.id.length > 8 ? booking.id.substring(0, 8) : booking.id, fontBold, font, _textDarkColor, _textMutedColor),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 20),

              // Billing Info
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  color: _bgLightColor,
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                  border: pw.Border.all(color: _borderLightColor, width: 1),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      '${l10n.t('billTo').toUpperCase()}:',
                      style: pw.TextStyle(font: fontBold, fontSize: 9, color: _textMutedColor, letterSpacing: 0.5),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      booking.guest.name,
                      style: pw.TextStyle(font: fontBold, fontSize: 12, color: _textDarkColor),
                    ),
                    if (booking.guest.email != null) ...[
                      pw.SizedBox(height: 2),
                      pw.Text(
                        booking.guest.email!,
                        style: pw.TextStyle(font: font, fontSize: 10, color: _textMutedColor),
                      ),
                    ],
                    if (booking.guest.phone != null) ...[
                      pw.SizedBox(height: 2),
                      pw.Text(
                        booking.guest.phone!,
                        style: pw.TextStyle(font: font, fontSize: 10, color: _textMutedColor),
                      ),
                    ],
                  ],
                ),
              ),
              pw.SizedBox(height: 20),

              // Items Table
              pw.Table.fromTextArray(
                context: context,
                border: pw.TableBorder(
                  horizontalInside: pw.BorderSide(color: _borderLightColor, width: 0.5),
                  bottom: pw.BorderSide(color: _borderLightColor, width: 1),
                ),
                headerStyle: pw.TextStyle(font: fontBold, fontSize: 9.5, color: PdfColors.white),
                headerDecoration: pw.BoxDecoration(
                  color: _primaryColor,
                  borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
                ),
                cellStyle: pw.TextStyle(font: font, fontSize: 9, color: _textDarkColor),
                oddRowDecoration: pw.BoxDecoration(
                  color: _bgLightColor,
                ),
                cellPadding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerRight,
                },
                data: data,
              ),
              pw.SizedBox(height: 15),

              // Tax & VAT Breakdown
              pw.Container(
                alignment: pw.Alignment.centerRight,
                child: pw.SizedBox(
                  width: 250,
                  child: pw.Container(
                    padding: const pw.EdgeInsets.all(10),
                    decoration: pw.BoxDecoration(
                      color: _bgLightColor,
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                      border: pw.Border.all(color: _borderLightColor, width: 1),
                    ),
                    child: pw.Column(
                      children: [
                        // The KDV breakdown (10% accommodation, 20% room
                        // service) only applies to Turkish (TRY) businesses;
                        // other countries get plain totals.
                        if (tax.showTurkishVat) ...[
                          _buildInvoiceSummaryRow(l10n.t('taxBase'), '$currencySymbol${tax.totalBase.toStringAsFixed(2)}', font, _textMutedColor, _textDarkColor),
                          pw.SizedBox(height: 4),
                          _buildInvoiceSummaryRow('${l10n.t('vatRate')} %10 (${l10n.t('accommodation')})', '$currencySymbol${tax.accommodationVat.toStringAsFixed(2)}', font, _textMutedColor, _textDarkColor),
                          if (roomServiceTotal > 0) ...[
                            pw.SizedBox(height: 4),
                            _buildInvoiceSummaryRow('${l10n.t('vatRate')} %20 (${l10n.t('roomService')})', '$currencySymbol${tax.roomServiceVat.toStringAsFixed(2)}', font, _textMutedColor, _textDarkColor),
                          ],
                          pw.SizedBox(height: 4),
                          _buildInvoiceSummaryRow(l10n.t('vatAmount'), '$currencySymbol${tax.totalVat.toStringAsFixed(2)}', font, _textMutedColor, _textDarkColor),
                        ] else ...[
                          _buildInvoiceSummaryRow(l10n.t('accommodation'), '$currencySymbol${accommodationTotal.toStringAsFixed(2)}', font, _textMutedColor, _textDarkColor),
                          if (roomServiceTotal > 0) ...[
                            pw.SizedBox(height: 4),
                            _buildInvoiceSummaryRow(l10n.t('roomService'), '$currencySymbol${roomServiceTotal.toStringAsFixed(2)}', font, _textMutedColor, _textDarkColor),
                          ],
                        ],
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(vertical: 6),
                          child: pw.Divider(color: _borderLightColor, thickness: 1),
                        ),
                        _buildInvoiceSummaryRow(l10n.t('total'), '$currencySymbol${tax.grandTotal.toStringAsFixed(2)}', fontBold, _textDarkColor, _textDarkColor, isBold: true),
                      ],
                    ),
                  ),
                ),
              ),
              pw.SizedBox(height: 20),

              // Caravan Details Panel (if applicable)
              if (booking.room.isCaravan) ...[
                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: _bgLightColor,
                    border: pw.Border.all(color: _borderLightColor, width: 1),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        l10n.t('caravanDetails').toUpperCase(),
                        style: pw.TextStyle(font: fontBold, fontSize: 9, color: _primaryColor, letterSpacing: 0.5),
                      ),
                      pw.SizedBox(height: 8),
                      pw.GridView(
                        crossAxisCount: 3,
                        childAspectRatio: 0.25,
                        children: [
                          _buildCaravanInfoCell(l10n.t('licensePlate'), booking.room.licensePlate ?? '-', font, _textMutedColor, _textDarkColor),
                          _buildCaravanInfoCell(l10n.t('odometerStart'), booking.odometerStart?.toStringAsFixed(0) ?? '-', font, _textMutedColor, _textDarkColor),
                          _buildCaravanInfoCell(l10n.t('odometerEnd'), booking.odometerEnd?.toStringAsFixed(0) ?? '-', font, _textMutedColor, _textDarkColor),
                          _buildCaravanInfoCell(l10n.t('fuelLevel'), booking.fuelLevel == null ? '-' : fuelLevelLabel(booking.fuelLevel!, l10n), font, _textMutedColor, _textDarkColor),
                          _buildCaravanInfoCell(l10n.t('fuelLevelReturn'), booking.fuelLevelReturn == null ? '-' : fuelLevelLabel(booking.fuelLevelReturn!, l10n), font, _textMutedColor, _textDarkColor),
                          _buildCaravanInfoCell(l10n.t('depositAmount'), booking.depositAmount != null ? '$currencySymbol${booking.depositAmount!.toStringAsFixed(2)}' : '-', font, _textMutedColor, _textDarkColor),
                        ],
                      ),
                      if (booking.deliveryLocation != null || booking.returnLocation != null) ...[
                        pw.SizedBox(height: 8),
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Expanded(
                              child: _buildCaravanInfoCell(l10n.t('deliveryLocation'), booking.deliveryLocation ?? '-', font, _textMutedColor, _textDarkColor),
                            ),
                            pw.Expanded(
                              child: _buildCaravanInfoCell(l10n.t('returnLocation'), booking.returnLocation ?? '-', font, _textMutedColor, _textDarkColor),
                            ),
                            pw.Spacer(),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                pw.SizedBox(height: 20),
              ],

              // Payments Table (Breakdown of transactions)
              if (payments.isNotEmpty) ...[
                pw.Text(
                  '${l10n.t('paymentsBreakdown')}:',
                  style: pw.TextStyle(font: fontBold, fontSize: 10, color: _secondaryColor),
                ),
                pw.SizedBox(height: 6),
                pw.Table.fromTextArray(
                  context: context,
                  border: pw.TableBorder(
                    horizontalInside: pw.BorderSide(color: _borderLightColor, width: 0.5),
                    bottom: pw.BorderSide(color: _borderLightColor, width: 1),
                  ),
                  headerStyle: pw.TextStyle(font: fontBold, fontSize: 9, color: PdfColors.white),
                  headerDecoration: pw.BoxDecoration(
                    color: _secondaryColor,
                    borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
                  ),
                  cellStyle: pw.TextStyle(font: font, fontSize: 8.5, color: _textDarkColor),
                  oddRowDecoration: pw.BoxDecoration(
                    color: _bgLightColor,
                  ),
                  cellPadding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 10),
                  cellAlignments: {
                    0: pw.Alignment.centerLeft,
                    1: pw.Alignment.centerLeft,
                    2: pw.Alignment.centerRight,
                  },
                  data: <List<String>>[
                    <String>[l10n.t('date'), l10n.t('paymentOption'), l10n.t('amount')],
                    ...payments.map((p) => [
                      DateFormat.yMMMd(l10n.locale.languageCode).format(p.date),
                      _translateMethod(p.method, l10n),
                      '$currencySymbol${p.amount.toStringAsFixed(2)}',
                    ]),
                  ],
                ),
                pw.SizedBox(height: 20),
              ],

              pw.Spacer(),
              pw.Divider(color: _borderLightColor),
              pw.SizedBox(height: 8),
              pw.Center(
                child: pw.Text(
                  l10n.t('thankYou'),
                  style: pw.TextStyle(font: font, fontSize: 10, color: _textMutedColor, fontStyle: pw.FontStyle.italic),
                ),
              ),
            ],
          );
        },
      ),
    );

    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      await pdf.save();
      return;
    }
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: 'Invoice_${booking.id}.pdf',
    );
  }

  Future<void> generateConfirmation(Booking booking, UserProfile hotel, AppLocalizations l10n) async {
    final pdf = pw.Document();
    final font = await _loadFont();
    final fontBold = await _loadFont(bold: true);

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Premium Header
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        hotel.hotelName.toUpperCase(),
                        style: pw.TextStyle(font: fontBold, fontSize: 20, color: _secondaryColor, letterSpacing: 1.0),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        l10n.t('bookingConfirmation').toUpperCase(),
                        style: pw.TextStyle(font: fontBold, fontSize: 12, color: _primaryColor, letterSpacing: 0.5),
                      ),
                    ],
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                    decoration: pw.BoxDecoration(
                      color: _primaryColor,
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                    ),
                    child: pw.Text(
                      'BoutiFlow',
                      style: pw.TextStyle(font: fontBold, fontSize: 11, color: PdfColors.white),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Divider(thickness: 1, color: _borderLightColor),
              pw.SizedBox(height: 20),

              pw.Text(
                '${l10n.t('dear')} ${booking.guest.name},',
                style: pw.TextStyle(font: fontBold, fontSize: 15, color: _textDarkColor),
              ),
              pw.SizedBox(height: 10),
              pw.Text(
                l10n.t('confirmationMessage'),
                style: pw.TextStyle(font: font, fontSize: 10.5, color: _textDarkColor),
              ),
              pw.SizedBox(height: 25),

              // Booking details table
              pw.Table.fromTextArray(
                context: context,
                border: pw.TableBorder(
                  horizontalInside: pw.BorderSide(color: _borderLightColor, width: 0.5),
                  bottom: pw.BorderSide(color: _borderLightColor, width: 1),
                ),
                headerStyle: pw.TextStyle(font: fontBold, fontSize: 9.5, color: PdfColors.white),
                headerDecoration: pw.BoxDecoration(
                  color: _primaryColor,
                  borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
                ),
                cellStyle: pw.TextStyle(font: font, fontSize: 9.5, color: _textDarkColor),
                oddRowDecoration: pw.BoxDecoration(
                  color: _bgLightColor,
                ),
                cellPadding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerRight,
                },
                data: <List<String>>[
                  <String>[l10n.t('detail'), l10n.t('value')],
                  <String>[l10n.t('checkIn'), DateFormat.yMMMd(l10n.locale.languageCode).format(booking.checkIn)],
                  <String>[l10n.t('checkOut'), DateFormat.yMMMd(l10n.locale.languageCode).format(booking.checkOut)],
                  <String>[l10n.t('room'), booking.room.name],
                  <String>[l10n.t('guests'), booking.room.capacity.toString()],
                  <String>[l10n.t('totalPrice'), '${getPdfCurrencySymbol(hotel.currency)}${(booking.priceTotal ?? 0.0).toStringAsFixed(2)}'],
                ],
              ),
              pw.SizedBox(height: 35),

              // Address Box
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  color: _bgLightColor,
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                  border: pw.Border.all(color: _borderLightColor, width: 1),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      l10n.t('hotelAddress').toUpperCase(),
                      style: pw.TextStyle(font: fontBold, fontSize: 8.5, color: _textMutedColor, letterSpacing: 0.5),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      hotel.hotelName,
                      style: pw.TextStyle(font: fontBold, fontSize: 11, color: _textDarkColor),
                    ),
                    if (printableHotelEmail(hotel.email) != null)
                      pw.Text(
                        printableHotelEmail(hotel.email)!,
                        style: pw.TextStyle(font: font, fontSize: 10, color: _textMutedColor),
                      ),
                  ],
                ),
              ),

              pw.Spacer(),
              pw.Divider(color: _borderLightColor),
              pw.SizedBox(height: 8),
              pw.Center(
                child: pw.Text(
                  l10n.t('seeYouSoon'),
                  style: pw.TextStyle(font: font, fontSize: 10.5, color: _textMutedColor, fontStyle: pw.FontStyle.italic),
                ),
              ),
            ],
          );
        },
      ),
    );

    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      await pdf.save();
      return;
    }
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: 'Confirmation_${booking.id}.pdf',
    );
  }

  Future<void> generateReportPdf(
    ReportSummary report,
    UserProfile hotel,
    AppLocalizations l10n,
    FinanceTotals totals,
    FinanceDateRange range, {
    Map<String, double> expensesByCategory = const {},
    List<Booking> upcomingBookings = const [],
  }) async {
    final pdf = pw.Document();
    final font = await _loadFont();
    final fontBold = await _loadFont(bold: true);
    final currencySymbol = getPdfCurrencySymbol(hotel.currency);
    final rangeText = _formatPdfRange(l10n, range);

    // Standard header for pages
    pw.Widget buildPageHeader(String title) {
      return pw.Column(
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    hotel.hotelName.toUpperCase(),
                    style: pw.TextStyle(font: fontBold, fontSize: 10, color: _textMutedColor, letterSpacing: 0.5),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    title,
                    style: pw.TextStyle(font: fontBold, fontSize: 18, color: _secondaryColor),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 8),
                    decoration: pw.BoxDecoration(
                      color: _colorWithOpacity(_primaryColor, 0.1),
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                    ),
                    child: pw.Text(
                      'BoutiFlow Premium',
                      style: pw.TextStyle(font: fontBold, fontSize: 8, color: _primaryColor),
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    rangeText,
                    style: pw.TextStyle(font: font, fontSize: 8.5, color: _textMutedColor),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Divider(thickness: 1, color: _borderLightColor),
          pw.SizedBox(height: 15),
        ],
      );
    }

    // Standard footer for pages
    pw.Widget buildPageFooter(int pageNumber, int totalPages) {
      return pw.Column(
        children: [
          pw.Divider(thickness: 1, color: _borderLightColor),
          pw.SizedBox(height: 6),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'BoutiFlow © ${DateTime.now().year}',
                style: pw.TextStyle(font: font, fontSize: 8, color: _textMutedColor),
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(vertical: 2, horizontal: 6),
                decoration: pw.BoxDecoration(
                  color: _bgLightColor,
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
                  border: pw.Border.all(color: _borderLightColor, width: 0.5),
                ),
                child: pw.Text(
                  '$pageNumber / $totalPages',
                  style: pw.TextStyle(font: fontBold, fontSize: 8, color: _textDarkColor),
                ),
              ),
            ],
          ),
        ],
      );
    }

    // Page 1: Executive Summary
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          final double avgOccupancy = report.occupancySeries.isNotEmpty
              ? report.occupancySeries.reduce((a, b) => a + b) / report.occupancySeries.length
              : 0.0;

          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              buildPageHeader(l10n.t('reportSummary')),
              pw.SizedBox(height: 10),
              pw.Text(l10n.t('keyMetrics'), style: pw.TextStyle(font: fontBold, fontSize: 13, color: _secondaryColor)),
              pw.SizedBox(height: 12),

              // KPI Grid
              pw.GridView(
                crossAxisCount: 2,
                childAspectRatio: 0.35,
                children: [
                  _buildKpiPdfBlock(
                    label: l10n.t('netProfit'),
                    value: '$currencySymbol${totals.netProfit.toStringAsFixed(2)}',
                    fontBold: fontBold,
                    font: font,
                    accentColor: totals.netProfit >= 0 ? _accentGreen : _accentRed,
                  ),
                  _buildKpiPdfBlock(
                    label: l10n.t('income'),
                    value: '$currencySymbol${totals.totalIncome.toStringAsFixed(2)}',
                    fontBold: fontBold,
                    font: font,
                    accentColor: _accentGreen,
                  ),
                  _buildKpiPdfBlock(
                    label: l10n.t('expenses'),
                    value: '$currencySymbol${totals.totalExpenses.toStringAsFixed(2)}',
                    fontBold: fontBold,
                    font: font,
                    accentColor: _accentRed,
                  ),
                  _buildKpiPdfBlock(
                    label: l10n.t('totalBookings'),
                    value: report.totalBookings.toString(),
                    fontBold: fontBold,
                    font: font,
                    accentColor: _primaryColor,
                  ),
                  _buildKpiPdfBlock(
                    label: l10n.t('adr'),
                    value: '$currencySymbol${report.adr.toStringAsFixed(2)}',
                    fontBold: fontBold,
                    font: font,
                    accentColor: _accentAmber,
                  ),
                  _buildKpiPdfBlock(
                    label: l10n.t('revPar'),
                    value: '$currencySymbol${report.revPar.toStringAsFixed(2)}',
                    fontBold: fontBold,
                    font: font,
                    accentColor: _primaryColor,
                  ),
                  _buildKpiPdfBlock(
                    label: l10n.t('alos'),
                    value: '${report.averageLengthOfStay.toStringAsFixed(1)} ${l10n.t('days')}',
                    fontBold: fontBold,
                    font: font,
                    accentColor: _primaryColor,
                  ),
                  _buildKpiPdfBlock(
                    label: l10n.t('repeatGuestRatio'),
                    value: '%${report.repeatGuestRatio.toStringAsFixed(1)}',
                    fontBold: fontBold,
                    font: font,
                    accentColor: _accentAmber,
                  ),
                ],
              ),
              pw.SizedBox(height: 20),

              // Occupancy Trend Box
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  color: _bgLightColor,
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                  border: pw.Border.all(color: _borderLightColor, width: 1),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      l10n.t('rptOccupancyLast7Days'),
                      style: pw.TextStyle(font: fontBold, fontSize: 10, color: _secondaryColor),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        for (int idx = 0; idx < report.occupancySeries.length; idx++)
                          pw.Column(
                            children: [
                              pw.Text(
                                '%${report.occupancySeries[idx].toStringAsFixed(0)}',
                                style: pw.TextStyle(font: fontBold, fontSize: 9.5, color: _primaryColor),
                              ),
                              pw.SizedBox(height: 4),
                              pw.Container(
                                width: 20,
                                height: 4,
                                decoration: pw.BoxDecoration(
                                  color: _colorWithOpacity(_primaryColor, (idx + 1) / 7),
                                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(2)),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    pw.SizedBox(height: 8),
                    pw.Text(
                      l10n.tf('rptAvgOccupancyLast7Days', {'value': avgOccupancy.toStringAsFixed(1)}),
                      style: pw.TextStyle(font: font, fontSize: 9, color: _textMutedColor),
                    ),
                  ],
                ),
              ),

              pw.Spacer(),
              buildPageFooter(1, 6),
            ],
          );
        },
      ),
    );

    // Page 2: Revenue per channel & Expenses
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          final channelData = <List<String>>[
            <String>[l10n.t('bookingSource'), l10n.t('totalBookings'), l10n.t('amount')],
            // Union of channels: a channel with bookings but no revenue in the
            // period (or vice versa) must still be listed.
            ...{...report.bookingSources.keys, ...report.channelRevenue.keys}.map((key) => [
              key.toUpperCase(),
              (report.bookingSources[key] ?? 0).toString(),
              '$currencySymbol${(report.channelRevenue[key] ?? 0.0).toStringAsFixed(2)}',
            ]),
          ];

          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              buildPageHeader(l10n.t('channelPerformance')),
              pw.Text(l10n.t('bookingSources'), style: pw.TextStyle(font: fontBold, fontSize: 13, color: _secondaryColor)),
              pw.SizedBox(height: 8),
              pw.Table.fromTextArray(
                context: context,
                border: pw.TableBorder(
                  horizontalInside: pw.BorderSide(color: _borderLightColor, width: 0.5),
                  bottom: pw.BorderSide(color: _borderLightColor, width: 1),
                ),
                headerStyle: pw.TextStyle(font: fontBold, fontSize: 9, color: PdfColors.white),
                headerDecoration: pw.BoxDecoration(
                  color: _primaryColor,
                  borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
                ),
                cellStyle: pw.TextStyle(font: font, fontSize: 8.5, color: _textDarkColor),
                oddRowDecoration: pw.BoxDecoration(
                  color: _bgLightColor,
                ),
                cellPadding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 10),
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerRight,
                  2: pw.Alignment.centerRight,
                },
                data: channelData,
              ),
              pw.SizedBox(height: 25),

              pw.Text(l10n.t('expenseBreakdown'), style: pw.TextStyle(font: fontBold, fontSize: 13, color: _secondaryColor)),
              pw.SizedBox(height: 8),
              if (totals.totalExpenses > 0)
                pw.Table.fromTextArray(
                  context: context,
                  border: pw.TableBorder(
                    horizontalInside: pw.BorderSide(color: _borderLightColor, width: 0.5),
                    bottom: pw.BorderSide(color: _borderLightColor, width: 1),
                  ),
                  headerStyle: pw.TextStyle(font: fontBold, fontSize: 9, color: PdfColors.white),
                  headerDecoration: pw.BoxDecoration(
                    color: _secondaryColor,
                    borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
                  ),
                  cellStyle: pw.TextStyle(font: font, fontSize: 8.5, color: _textDarkColor),
                  oddRowDecoration: pw.BoxDecoration(
                    color: _bgLightColor,
                  ),
                  cellPadding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 10),
                  cellAlignments: {
                    0: pw.Alignment.centerLeft,
                    1: pw.Alignment.centerRight,
                  },
                  data: <List<String>>[
                    <String>[l10n.t('description'), l10n.t('amount')],
                    ...expensesByCategory.isNotEmpty
                        ? expensesByCategory.entries.map((e) => [e.key, '$currencySymbol${e.value.toStringAsFixed(2)}'])
                        : [[l10n.t('expenses'), '$currencySymbol${totals.totalExpenses.toStringAsFixed(2)}']],
                  ],
                )
              else
                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: _bgLightColor,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                    border: pw.Border.all(color: _borderLightColor, width: 1),
                  ),
                  child: pw.Text(l10n.t('noDataAvailable'), style: pw.TextStyle(font: font, fontSize: 9.5, color: _textMutedColor)),
                ),

              pw.Spacer(),
              buildPageFooter(2, 6),
            ],
          );
        },
      ),
    );

    // Page 3: Housekeeping & Room Service
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          final housekeepingData = <List<String>>[
            <String>[l10n.t('status'), l10n.t('amount')],
            ...report.housekeepingStatusCounts.entries.map((e) => [
              l10n.t(e.key) != e.key ? l10n.t(e.key) : e.key,
              e.value.toString(),
            ]),
          ];

          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              buildPageHeader(l10n.t('housekeepingStatus')),
              pw.Text(l10n.t('housekeepingStatus'), style: pw.TextStyle(font: fontBold, fontSize: 13, color: _secondaryColor)),
              pw.SizedBox(height: 8),
              pw.Table.fromTextArray(
                context: context,
                border: pw.TableBorder(
                  horizontalInside: pw.BorderSide(color: _borderLightColor, width: 0.5),
                  bottom: pw.BorderSide(color: _borderLightColor, width: 1),
                ),
                headerStyle: pw.TextStyle(font: fontBold, fontSize: 9, color: PdfColors.white),
                headerDecoration: pw.BoxDecoration(
                  color: _primaryColor,
                  borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
                ),
                cellStyle: pw.TextStyle(font: font, fontSize: 8.5, color: _textDarkColor),
                oddRowDecoration: pw.BoxDecoration(
                  color: _bgLightColor,
                ),
                cellPadding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 10),
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerRight,
                },
                data: housekeepingData,
              ),
              pw.SizedBox(height: 25),

              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(l10n.t('roomServiceSales'), style: pw.TextStyle(font: fontBold, fontSize: 13, color: _secondaryColor)),
                  pw.Text('${l10n.t('total')}: $currencySymbol${report.roomServiceTotal.toStringAsFixed(2)}', style: pw.TextStyle(font: fontBold, fontSize: 10.5, color: _primaryColor)),
                ],
              ),
              pw.SizedBox(height: 8),
              if (report.topSellingItems.isNotEmpty)
                pw.Table.fromTextArray(
                  context: context,
                  border: pw.TableBorder(
                    horizontalInside: pw.BorderSide(color: _borderLightColor, width: 0.5),
                    bottom: pw.BorderSide(color: _borderLightColor, width: 1),
                  ),
                  headerStyle: pw.TextStyle(font: fontBold, fontSize: 9, color: PdfColors.white),
                  headerDecoration: pw.BoxDecoration(
                    color: _secondaryColor,
                    borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
                  ),
                  cellStyle: pw.TextStyle(font: font, fontSize: 8.5, color: _textDarkColor),
                  oddRowDecoration: pw.BoxDecoration(
                    color: _bgLightColor,
                  ),
                  cellPadding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 10),
                  cellAlignments: {
                    0: pw.Alignment.centerLeft,
                    1: pw.Alignment.centerRight,
                  },
                  data: [
                    [l10n.t('topSellingItemsTitle'), l10n.t('quantity')],
                    ...report.topSellingItems.entries.map((e) => [e.key, e.value.toString()]),
                  ],
                )
              else
                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: _bgLightColor,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                    border: pw.Border.all(color: _borderLightColor, width: 1),
                  ),
                  child: pw.Text(l10n.t('noDataAvailable'), style: pw.TextStyle(font: font, fontSize: 9.5, color: _textMutedColor)),
                ),

              pw.Spacer(),
              buildPageFooter(3, 6),
            ],
          );
        },
      ),
    );

    // Page 4: Caravan details
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              buildPageHeader(l10n.t('caravanPerformance')),
              pw.Text(l10n.t('caravanPerformance'), style: pw.TextStyle(font: fontBold, fontSize: 13, color: _secondaryColor)),
              pw.SizedBox(height: 12),

              _buildKpiPdfBlock(
                label: l10n.t('distanceTraveled'),
                value: '${report.distanceTraveledTotal.toStringAsFixed(1)} km',
                fontBold: fontBold,
                font: font,
                accentColor: _primaryColor,
              ),
              pw.SizedBox(height: 20),

              pw.Text(l10n.t('fuelReturnDistribution'), style: pw.TextStyle(font: fontBold, fontSize: 11.5, color: _secondaryColor)),
              pw.SizedBox(height: 8),
              if (report.fuelLevelReturnDistribution.isNotEmpty)
                pw.Table.fromTextArray(
                  context: context,
                  border: pw.TableBorder(
                    horizontalInside: pw.BorderSide(color: _borderLightColor, width: 0.5),
                    bottom: pw.BorderSide(color: _borderLightColor, width: 1),
                  ),
                  headerStyle: pw.TextStyle(font: fontBold, fontSize: 9, color: PdfColors.white),
                  headerDecoration: pw.BoxDecoration(
                    color: _secondaryColor,
                    borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
                  ),
                  cellStyle: pw.TextStyle(font: font, fontSize: 8.5, color: _textDarkColor),
                  oddRowDecoration: pw.BoxDecoration(
                    color: _bgLightColor,
                  ),
                  cellPadding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 10),
                  cellAlignments: {
                    0: pw.Alignment.centerLeft,
                    1: pw.Alignment.centerRight,
                  },
                  data: [
                    [l10n.t('fuelLevelReturn'), l10n.t('totalBookings')],
                    ...report.fuelLevelReturnDistribution.entries.map((e) => [
                      _translateFuel(e.key, l10n),
                      e.value.toString(),
                    ]),
                  ],
                )
              else
                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: _bgLightColor,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                    border: pw.Border.all(color: _borderLightColor, width: 1),
                  ),
                  child: pw.Text(l10n.t('noDataAvailable'), style: pw.TextStyle(font: font, fontSize: 9.5, color: _textMutedColor)),
                ),

              pw.Spacer(),
              buildPageFooter(4, 6),
            ],
          );
        },
      ),
    );

    // Page 5: Guest CRM & Messages
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          final topGuestsData = <List<String>>[
            <String>[l10n.t('name'), l10n.t('visits'), l10n.t('totalSpent')],
            ...report.topGuests.map((g) => [
              g.name,
              g.visitCount.toString(),
              '$currencySymbol${g.totalSpent.toStringAsFixed(2)}',
            ]),
          ];

          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              buildPageHeader(l10n.t('topGuests')),
              pw.Text(l10n.t('topGuests'), style: pw.TextStyle(font: fontBold, fontSize: 13, color: _secondaryColor)),
              pw.SizedBox(height: 8),
              if (report.topGuests.isNotEmpty)
                pw.Table.fromTextArray(
                  context: context,
                  border: pw.TableBorder(
                    horizontalInside: pw.BorderSide(color: _borderLightColor, width: 0.5),
                    bottom: pw.BorderSide(color: _borderLightColor, width: 1),
                  ),
                  headerStyle: pw.TextStyle(font: fontBold, fontSize: 9, color: PdfColors.white),
                  headerDecoration: pw.BoxDecoration(
                    color: _primaryColor,
                    borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
                  ),
                  cellStyle: pw.TextStyle(font: font, fontSize: 8.5, color: _textDarkColor),
                  oddRowDecoration: pw.BoxDecoration(
                    color: _bgLightColor,
                  ),
                  cellPadding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 10),
                  cellAlignments: {
                    0: pw.Alignment.centerLeft,
                    1: pw.Alignment.centerRight,
                    2: pw.Alignment.centerRight,
                  },
                  data: topGuestsData,
                )
              else
                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: _bgLightColor,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                    border: pw.Border.all(color: _borderLightColor, width: 1),
                  ),
                  child: pw.Text(l10n.t('noDataAvailable'), style: pw.TextStyle(font: font, fontSize: 9.5, color: _textMutedColor)),
                ),

              pw.SizedBox(height: 25),
              pw.Text(l10n.t('whatsAppLogs'), style: pw.TextStyle(font: fontBold, fontSize: 13, color: _secondaryColor)),
              pw.SizedBox(height: 12),
              _buildKpiPdfBlock(
                label: l10n.t('messagesSentCount'),
                value: report.messagesSentCount.toString(),
                fontBold: fontBold,
                font: font,
                accentColor: _primaryColor,
              ),

              pw.Spacer(),
              buildPageFooter(5, 6),
            ],
          );
        },
      ),
    );

    // Page 6: Upcoming Bookings
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          final sortedUpcoming = List<Booking>.from(upcomingBookings)
            ..sort((a, b) => a.checkIn.compareTo(b.checkIn));
          final upcomingToShow = sortedUpcoming.take(12).toList();

          final upcomingData = <List<String>>[
            <String>[
              l10n.t('checkIn'),
              l10n.t('guest'),
              l10n.t('room'),
              l10n.t('status'),
              l10n.t('amount'),
            ],
            ...upcomingToShow.map((b) => [
              DateFormat.yMMMd(l10n.locale.languageCode).format(b.checkIn),
              b.guest.name,
              b.room.name,
              _translateStatus(b.status, l10n),
              '$currencySymbol${(b.priceTotal ?? 0.0).toStringAsFixed(2)}',
            ]),
          ];

          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              buildPageHeader(l10n.t('upcomingBookings')),
              pw.Text(l10n.t('upcomingBookings'), style: pw.TextStyle(font: fontBold, fontSize: 13, color: _secondaryColor)),
              pw.SizedBox(height: 8),
              if (upcomingToShow.isNotEmpty)
                pw.Table.fromTextArray(
                  context: context,
                  border: pw.TableBorder(
                    horizontalInside: pw.BorderSide(color: _borderLightColor, width: 0.5),
                    bottom: pw.BorderSide(color: _borderLightColor, width: 1),
                  ),
                  headerStyle: pw.TextStyle(font: fontBold, fontSize: 9, color: PdfColors.white),
                  headerDecoration: pw.BoxDecoration(
                    color: _primaryColor,
                    borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
                  ),
                  cellStyle: pw.TextStyle(font: font, fontSize: 8.5, color: _textDarkColor),
                  oddRowDecoration: pw.BoxDecoration(
                    color: _bgLightColor,
                  ),
                  cellPadding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 10),
                  cellAlignments: {
                    0: pw.Alignment.centerLeft,
                    1: pw.Alignment.centerLeft,
                    2: pw.Alignment.centerLeft,
                    3: pw.Alignment.centerLeft,
                    4: pw.Alignment.centerRight,
                  },
                  data: upcomingData,
                )
              else
                pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: _bgLightColor,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                    border: pw.Border.all(color: _borderLightColor, width: 1),
                  ),
                  child: pw.Text(l10n.t('noUpcomingBookings'), style: pw.TextStyle(font: font, fontSize: 9.5, color: _textMutedColor)),
                ),

              pw.Spacer(),
              buildPageFooter(6, 6),
            ],
          );
        },
      ),
    );

    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      await pdf.save();
      return;
    }
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: 'Report_${hotel.hotelName}_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
  }

  static pw.Widget _buildInfoRow(String label, String value, pw.Font fontBold, pw.Font font, PdfColor darkColor, PdfColor mutedColor) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.Text('$label: ', style: pw.TextStyle(font: font, fontSize: 10, color: mutedColor)),
          pw.Text(value, style: pw.TextStyle(font: fontBold, fontSize: 10, color: darkColor)),
        ],
      ),
    );
  }

  static pw.Widget _buildInvoiceSummaryRow(
    String label,
    String value,
    pw.Font font,
    PdfColor labelColor,
    PdfColor valueColor, {
    bool isBold = false,
  }) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label, style: pw.TextStyle(font: font, fontSize: isBold ? 11 : 9.5, color: labelColor)),
        pw.Text(value, style: pw.TextStyle(font: font, fontSize: isBold ? 11 : 9.5, color: valueColor)),
      ],
    );
  }

  static pw.Widget _buildCaravanInfoCell(
    String label,
    String value,
    pw.Font font,
    PdfColor labelColor,
    PdfColor valueColor,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      mainAxisAlignment: pw.MainAxisAlignment.center,
      children: [
        pw.Text(label, style: pw.TextStyle(font: font, fontSize: 8, color: labelColor)),
        pw.SizedBox(height: 2),
        pw.Text(value, style: pw.TextStyle(font: font, fontSize: 9.5, color: valueColor, fontWeight: pw.FontWeight.bold)),
      ],
    );
  }

  static pw.Widget _buildKpiPdfBlock({
    required String label,
    required String value,
    required pw.Font fontBold,
    required pw.Font font,
    PdfColor? accentColor,
  }) {
    final accent = accentColor ?? _primaryColor;

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      margin: const pw.EdgeInsets.only(bottom: 10),
      decoration: pw.BoxDecoration(
        color: _bgLightColor,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
        border: pw.Border.all(color: _borderLightColor, width: 1),
      ),
      child: pw.Row(
        children: [
          pw.Container(
            width: 4,
            height: 32,
            decoration: pw.BoxDecoration(
              color: accent,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(2)),
            ),
          ),
          pw.SizedBox(width: 10),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                pw.Text(
                  label,
                  style: pw.TextStyle(font: font, fontSize: 8.5, color: _textMutedColor),
                  maxLines: 1,
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  value,
                  style: pw.TextStyle(font: fontBold, fontSize: 13, color: _textDarkColor),
                  maxLines: 1,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _translateFuel(String level, AppLocalizations l10n) =>
      fuelLevelLabel(level, l10n);

  static String _translateStatus(BookingStatus status, AppLocalizations l10n) {
    return l10n.t(status.name) != status.name ? l10n.t(status.name) : status.name;
  }

  static String _translateMethod(String method, AppLocalizations l10n) {
    switch (method) {
      case 'cash':
        return l10n.t('cash');
      case 'card':
        return l10n.t('card');
      case 'transfer':
        return l10n.t('transfer');
      default:
        return method;
    }
  }

  static String _formatPdfRange(AppLocalizations l10n, FinanceDateRange range) {
    final languageCode = l10n.locale.languageCode;
    final formatter = DateFormat.MMMd(languageCode);
    final inclusiveEnd = range.endExclusive.subtract(const Duration(days: 1));
    if (range.start == inclusiveEnd) return formatter.format(range.start);
    return '${formatter.format(range.start)} - ${formatter.format(inclusiveEnd)}';
  }
}

String formatPdfAmount(double amount, String currency, {int? decimalDigits}) {
  final cleanCurrency = currency == '₺' ? 'TL' : currency;
  String formattedAmount;
  if (decimalDigits != null) {
    formattedAmount = amount.toStringAsFixed(decimalDigits);
  } else {
    if (amount == amount.toInt()) {
      formattedAmount = amount.toInt().toString();
    } else {
      formattedAmount = amount.toString();
    }
  }
  return '$formattedAmount $cleanCurrency';
}

/// The account email, unless it is a placeholder or a private relay address
/// that must never be printed on guest-facing documents.
String? printableHotelEmail(String? email) {
  final value = email?.trim() ?? '';
  if (value.isEmpty) return null;
  final lower = value.toLowerCase();
  if (lower.endsWith('@boutiflow.local') ||
      lower.endsWith('privaterelay.appleid.com') ||
      lower == 'hotel@example.com') {
    return null;
  }
  return value;
}

/// Invoice totals. Turkish KDV (10% accommodation, 20% room service) is only
/// broken out for TRY businesses; everywhere else prices are shown as totals.
class InvoiceTaxSummary {
  const InvoiceTaxSummary({
    required this.showTurkishVat,
    required this.accommodationTotal,
    required this.roomServiceTotal,
    required this.accommodationVat,
    required this.roomServiceVat,
  });

  factory InvoiceTaxSummary.calculate({
    required double accommodationTotal,
    required double roomServiceTotal,
    required String currency,
  }) {
    final turkish = usesTurkishVat(currency);
    return InvoiceTaxSummary(
      showTurkishVat: turkish,
      accommodationTotal: accommodationTotal,
      roomServiceTotal: roomServiceTotal,
      accommodationVat:
          turkish ? accommodationTotal - accommodationTotal / 1.10 : 0,
      roomServiceVat: turkish ? roomServiceTotal - roomServiceTotal / 1.20 : 0,
    );
  }

  static bool usesTurkishVat(String currency) =>
      currency.trim().toUpperCase() == 'TRY';

  final bool showTurkishVat;
  final double accommodationTotal;
  final double roomServiceTotal;
  final double accommodationVat;
  final double roomServiceVat;

  double get grandTotal => accommodationTotal + roomServiceTotal;
  double get totalVat => accommodationVat + roomServiceVat;
  double get totalBase => grandTotal - totalVat;
}
