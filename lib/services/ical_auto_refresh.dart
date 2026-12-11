import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/localization/app_localizations.dart';
import '../core/services/plan_limits.dart';
import '../providers/booking_providers.dart';
import '../state/app_state.dart';
import 'ical_import_service.dart';
import 'ical_room_import.dart';
import 'providers.dart';

class IcalAutoRefresh extends ConsumerStatefulWidget {
  const IcalAutoRefresh(
      {super.key, required this.child, required this.onConflict});

  final Widget child;
  final ValueChanged<String> onConflict;

  @override
  ConsumerState<IcalAutoRefresh> createState() => _IcalAutoRefreshState();
}

class _IcalAutoRefreshState extends ConsumerState<IcalAutoRefresh> {
  static const _interval = Duration(minutes: 30);
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _lifecycle =
        AppLifecycleListener(onResume: _start, onHide: _stop, onPause: _stop);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  void _start() {
    if (!mounted || _timer != null) return;
    _timer = Timer.periodic(_interval, (_) => _refresh());
    unawaited(_refresh());
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stop();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted || _timer == null || _refreshing) return;
    final state = ref.read(appStateProvider);
    final user = state.user;
    if (!state.isAuthenticated ||
        user == null ||
        !PlanLimits.hasIcalSync(user.plan)) return;
    final service = ref.read(boutiFlowServiceProvider);
    final l10n =
        AppLocalizations(Locale(state.selectedLocale ?? user.languageCode));
    final calendars = icalImportServiceProvider;

    bool sameProperty() =>
        mounted && ref.read(appStateProvider).user?.hotelId == user.hotelId;

    _refreshing = true;
    try {
      final links = await calendars.getAllIcalUrls();
      if (links.isEmpty) return;
      final rooms = await service.fetchRooms(user.hotelId);
      for (final room in rooms) {
        if (_timer == null || !sameProperty()) break;
        final url = links[room.id];
        if (url == null || !await calendars.isAutoRefreshEnabled(room.id))
          continue;
        try {
          final last = await calendars.getLastRefresh(room.id, url);
          if (last != null && DateTime.now().difference(last.at) < _interval)
            continue;
          if (_timer == null || !sameProperty()) break;
          final result = await calendars.runRoomRefresh(
              room.id,
              () => importRoomCalendar(
                    calendars: calendars,
                    service: service,
                    hotelId: user.hotelId,
                    room: room,
                    url: url,
                    languageCode: l10n.locale.languageCode,
                    fallbackGuest: l10n.t('externalGuest'),
                    guestNote: (source) =>
                        l10n.tf('importedFromIcalSource', {'source': source}),
                    saveLinkedUrl: false,
                  ));
          if (!sameProperty() || result == null) continue;
          if (_timer != null && result.conflicts > (last?.conflicts ?? 0)) {
            final count =
                l10n.tf('icalLastConflicts', {'count': result.conflicts});
            widget.onConflict('${room.name} · $count');
          }
          if (result.added == 0) continue;
          ref.invalidate(bookingsProvider);
          ref.invalidate(guestsProvider);
          ref.invalidate(dashboardProvider);
        } catch (_) {
          // A failed feed is retried on the next pass. Other feeds continue.
        }
      }
    } catch (_) {
      // Retry local read failures on the next pass.
    } finally {
      _refreshing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(appStateProvider.select((state) => state.user?.hotelId),
        (_, __) {
      if (_timer != null) unawaited(_refresh());
    });
    return widget.child;
  }
}
