import 'package:flutter/material.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/services/posthog_service.dart';
import '../services/booking_message_parser.dart';

class BookingMessageSheet extends StatefulWidget {
  const BookingMessageSheet({super.key, required this.currency});
  final String currency;
  @override
  State<BookingMessageSheet> createState() => _BookingMessageSheetState();
}

class _BookingMessageSheetState extends State<BookingMessageSheet> {
  final _controller = TextEditingController();
  BookingMessageDraft? _draft;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final draft = _draft;
    final moneyMatches = draft?.currency == widget.currency.toUpperCase();
    final canApply = draft != null &&
        (draft.guestName != null ||
            draft.checkIn != null ||
            draft.phone != null ||
            (draft.total != null && moneyMatches));
    String date(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    return SafeArea(
        child: Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
          child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.t('messageBookingTitle'),
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Text(l10n.t('messageBookingPrivacy')),
          const SizedBox(height: 12),
          TextField(
              key: const Key('bookingMessageInput'),
              controller: _controller,
              minLines: 3,
              maxLines: 6,
              maxLength: 4000,
              decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  labelText: l10n.t('messageBookingPaste'),
                  hintText: l10n.t('messageBookingExample')),
              onChanged: (_) => setState(() => _draft = null)),
          const SizedBox(height: 8),
          OutlinedButton(
              onPressed: () {
                setState(() =>
                    _draft = BookingMessageParser.parse(_controller.text));
                PosthogService.instance
                    .capture('booking_message_reviewed', properties: {
                  'has_dates': _draft!.checkIn != null,
                  'has_total': _draft!.total != null,
                });
              },
              child: Text(l10n.t('messageBookingReview'))),
          if (draft != null) ...[
            const SizedBox(height: 12),
            if (draft.guestName != null)
              Text('${l10n.t('guest')}: ${draft.guestName}'),
            if (draft.phone != null)
              Text('${l10n.t('phone')}: ${draft.phone}'),
            if (draft.checkIn != null)
              Text('${l10n.t('checkIn')}: ${date(draft.checkIn!)}'),
            if (draft.checkOut != null)
              Text('${l10n.t('checkOut')}: ${date(draft.checkOut!)}'),
            if (draft.total != null)
              Text(
                  '${l10n.t('totalPrice')}: ${draft.total!.toStringAsFixed(2)} ${draft.currency}'),
            if (draft.reviewDates)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(l10n.t('messageBookingDates'))),
            if (draft.total != null && !moneyMatches)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(l10n.t('messageBookingCurrency'))),
            const SizedBox(height: 8),
            Text(l10n.t('messageBookingManual')),
            const SizedBox(height: 12),
            FilledButton(
                key: const Key('applyBookingMessage'),
                onPressed:
                    canApply ? () => Navigator.pop(context, draft) : null,
                child: Text(l10n.t('messageBookingApply'))),
          ],
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l10n.t('cancel'))),
        ],
      )),
    ));
  }
}
