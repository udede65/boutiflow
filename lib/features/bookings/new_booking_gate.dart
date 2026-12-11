import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/entities.dart';
import '../../core/services/plan_limits.dart';
import '../../core/widgets/upgrade_prompt.dart';
import '../../providers/booking_providers.dart';
import '../../state/app_state.dart';

/// Whether a user on [plan] with [bookingCount] existing bookings may start a
/// new booking. Pure so it can be unit-tested.
bool canStartNewBooking(PlanType plan, int bookingCount) =>
    PlanLimits.canAddBooking(plan, bookingCount);

/// Whether a user on [plan] with [roomCount] rooms may add another room.
bool canStartNewRoom(PlanType plan, int roomCount) =>
    PlanLimits.canAddRoom(plan, roomCount);

/// Opens the new-booking form, or the paywall when the free booking limit is
/// already reached, so nobody fills in a whole form only to be blocked on save
/// (the save-time check in the form stays as a fallback).
Future<bool> openNewBookingForm(
  BuildContext context,
  WidgetRef ref, {
  Map<String, dynamic>? extra,
}) async {
  final plan = ref.read(appStateProvider).user?.plan ?? PlanType.free;
  if (!PlanLimits.isPremium(plan)) {
    int? count;
    try {
      count = (await ref.read(bookingsProvider.future)).length;
    } catch (_) {
      // If the count can't be read, let the form's save-time check decide.
    }
    if (!context.mounted) return false;
    if (count != null && !canStartNewBooking(plan, count)) {
      showBookingLimitReached(context);
      return false;
    }
  }
  if (!context.mounted) return false;
  context.push('/bookings/add', extra: extra);
  return true;
}

void showBookingLimitReached(BuildContext context) {
  final l10n = context.l10n;
  UpgradePrompt.show(
    context,
    feature: l10n.t('uxBookingLimitFeature'),
    message: l10n.tf(
      'freePlanBookingLimit',
      {'count': PlanLimits.freeMaxBookingsTotal},
    ),
  );
}

void showRoomLimitReached(BuildContext context) {
  final l10n = context.l10n;
  UpgradePrompt.show(
    context,
    feature: l10n.t('roomLimitFeature'),
    message: l10n.tf('freePlanRoomLimit', {'count': PlanLimits.freeMaxRooms}),
  );
}
