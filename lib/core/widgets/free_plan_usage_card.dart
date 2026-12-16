import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/booking_providers.dart';
import '../../state/app_state.dart';
import '../localization/app_localizations.dart';
import '../models/entities.dart';
import '../services/plan_limits.dart';
import '../theme/neo_brutalist_theme.dart';

/// "Y of 2 rooms left" (plus bookings left when bookings are capped) for free
/// users. Hidden for premium users and while counts are loading. Tapping opens
/// the paywall.
class FreePlanUsageCard extends ConsumerWidget {
  const FreePlanUsageCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(appStateProvider).user?.plan ?? PlanType.free;
    if (PlanLimits.isPremium(plan)) return const SizedBox.shrink();
    final bookings = ref.watch(bookingsProvider).asData?.value;
    final rooms = ref.watch(roomsProvider).asData?.value;
    if (bookings == null || rooms == null) return const SizedBox.shrink();

    final l10n = context.l10n;
    final bookingsLeft = PlanLimits.remainingBookings(plan, bookings.length);
    final roomsLeft = PlanLimits.remainingRooms(plan, rooms.length);
    final low = (!PlanLimits.freeHasUnlimitedBookings && bookingsLeft <= 2) ||
        roomsLeft == 0;

    return Semantics(
      button: true,
      child: InkWell(
        key: const Key('freePlanUsageCard'),
        onTap: () => context.push('/paywall'),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: low ? NeoBrutalistTheme.yellow : NeoBrutalistTheme.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: NeoBrutalistTheme.black, width: 2),
          ),
          child: Row(
            children: [
              const Icon(Icons.star_rounded,
                  size: 18, color: NeoBrutalistTheme.black),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${l10n.t('uxFreePlan')}: '
                  '${freePlanUsageLabel(l10n, plan, bookings.length, rooms.length)}',
                  style: NeoBrutalistTheme.bodyMedium
                      .copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                l10n.upper('upgrade'),
                style: NeoBrutalistTheme.labelLarge.copyWith(fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String freePlanUsageLabel(
  AppLocalizations l10n,
  PlanType plan,
  int bookingCount,
  int roomCount,
) {
  return [
    if (!PlanLimits.freeHasUnlimitedBookings)
      l10n.tf('uxBookingsLeft', {
        'left': PlanLimits.remainingBookings(plan, bookingCount),
        'max': PlanLimits.freeMaxBookingsTotal,
      }),
    l10n.tf('uxRoomsLeft', {
      'left': PlanLimits.remainingRooms(plan, roomCount),
      'max': PlanLimits.freeMaxRooms,
    }),
  ].join(' · ');
}
