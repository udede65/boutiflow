import 'package:flutter/material.dart';
import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'dart:async';
import 'dart:math';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/localization/app_localizations.dart';
import '../../services/providers.dart';
import '../../services/boutiflow_service.dart';
import '../../core/models/entities.dart';
import '../../providers/booking_providers.dart';
import '../../services/pdf_service.dart';
import '../../services/notification_service.dart';
import '../../core/widgets/premium_gate.dart';
import '../../core/services/plan_limits.dart';
import '../../core/widgets/upgrade_prompt.dart';
import '../../state/app_state.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import '../paywall/paywall_provider.dart';
import '../paywall/paywall_triggers.dart';
import 'new_booking_gate.dart';
import 'services/invoice_contact.dart';
import '../guests/guest_form_screen.dart';
import '../../core/services/review_service.dart';
import '../../core/services/posthog_service.dart';
import 'data/models/room_model.dart';
import 'presentation/booking_message_sheet.dart';
import 'services/booking_message_parser.dart';
import 'services/payment_reminder.dart';
import '../finance/finance_calculations.dart';
import '../finance/payments_page.dart' show paymentsProvider;
import 'presentation/providers/room_providers.dart';
import '../../core/theme/picker_theme.dart';

class BookingFormScreen extends ConsumerStatefulWidget {
  const BookingFormScreen({
    super.key,
    this.bookingId,
    this.initialRoomId,
    this.initialDate,
    this.copyFrom,
  });

  final String? bookingId;
  final String? initialRoomId;
  final DateTime? initialDate;
  final Booking? copyFrom;

  @override
  ConsumerState<BookingFormScreen> createState() => _BookingFormScreenState();
}

class _BookingFormScreenState extends ConsumerState<BookingFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late DateTime _checkIn;
  late DateTime _checkOut;
  String? _selectedGuestId;
  String? _selectedRoomId;
  final _priceController = TextEditingController();
  bool _messageApplied = false;
  String? _suggestedGuestName;
  String? _suggestedGuestPhone;
  bool _isLoading = false;
  bool _isInit = true;
  bool _isHourly = false;

  late BookingStatus _status; // Add status variable
  late String _source; // Add source variable

  List<Payment> _payments = [];
  DateTime? _holdUntil;
  DateTime? _paymentDueAt;
  Booking? _loadedBooking;

  String _paymentOption = 'later'; // 'later', 'full', 'partial'
  String _paymentMethod = 'cash';  // 'cash', 'card', 'transfer'
  final _paidAmountController = TextEditingController();

  // Caravan specific controllers
  final _odometerStartController = TextEditingController();
  final _odometerEndController = TextEditingController();
  final _depositAmountController = TextEditingController();
  final _deliveryLocationController = TextEditingController();
  final _returnLocationController = TextEditingController();
  String? _fuelLevel = 'fuelFull';
  // Unset until the caravan return is actually recorded.
  String? _fuelLevelReturn;

  @override
  void initState() {
    super.initState();
    _checkIn = widget.initialDate ?? DateTime.now();
    _checkOut = _checkIn.add(const Duration(days: 1));
    _selectedRoomId = widget.initialRoomId;
    _status = BookingStatus.reserved; // Default
    _source = 'direct'; // Default source
    final template = widget.copyFrom;
    if (template != null) {
      _selectedRoomId = template.room.id;
      _selectedGuestId = template.guest.id;
      _priceController.text = template.priceTotal?.toString() ?? '';
      _source = template.source;
      _isHourly = template.isHourly;
      if (_isHourly) {
        _checkOut = _checkIn.add(template.checkOut.difference(template.checkIn));
      } else {
        final nights = DateTime.utc(template.checkOut.year, template.checkOut.month, template.checkOut.day)
            .difference(DateTime.utc(template.checkIn.year, template.checkIn.month, template.checkIn.day))
            .inDays;
        _checkOut = DateTime(_checkIn.year, _checkIn.month, _checkIn.day + max(1, nights));
      }
    }
    _priceController.addListener(_onPriceChanged);
  }

  void _onPriceChanged() {
    if (_paymentOption == 'full') {
      setState(() {});
    }
  }

  String _uuid() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0F) | 0x40;
    bytes[8] = (bytes[8] & 0x3F) | 0x80;
    String hex(int n) => n.toRadixString(16).padLeft(2, '0');
    return '${hex(bytes[0])}${hex(bytes[1])}${hex(bytes[2])}${hex(bytes[3])}-'
        '${hex(bytes[4])}${hex(bytes[5])}-'
        '${hex(bytes[6])}${hex(bytes[7])}-'
        '${hex(bytes[8])}${hex(bytes[9])}-'
        '${hex(bytes[10])}${hex(bytes[11])}${hex(bytes[12])}${hex(bytes[13])}${hex(bytes[14])}${hex(bytes[15])}';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isInit && widget.bookingId != null) {
      _loadBooking();
      _loadPayments();
      _isInit = false;
    }
  }

  Future<void> _loadBooking() async {
    // In a real app, fetch single booking. For now, finding in list.
    final bookings = await ref.read(bookingsProvider.future);
    try {
      final booking = bookings.firstWhere((b) => b.id == widget.bookingId);
      if (!mounted) return;
      setState(() {
        _loadedBooking = booking;
        _holdUntil = booking.holdUntil;
        _paymentDueAt = booking.paymentDueAt;
        _checkIn = booking.checkIn;
        _checkOut = booking.checkOut;
        _selectedGuestId = booking.guest.id;
        _selectedRoomId = booking.room.id;
        _priceController.text = booking.priceTotal?.toString() ?? '';
        _status = booking.status; // Load status
        _source = booking.source; // Load source
        _isHourly = booking.isHourly; // Load isHourly

        // Load caravan details
        _odometerStartController.text = booking.odometerStart?.toStringAsFixed(0) ?? '';
        _odometerEndController.text = booking.odometerEnd?.toStringAsFixed(0) ?? '';
        _depositAmountController.text = booking.depositAmount?.toStringAsFixed(0) ?? '';
        _deliveryLocationController.text = booking.deliveryLocation ?? '';
        _returnLocationController.text = booking.returnLocation ?? '';
        _fuelLevel = booking.fuelLevel ?? 'fuelFull';
        _fuelLevelReturn = booking.fuelLevelReturn;
      });
    } catch (_) {
      // Booking not found
    }
  }

  Future<void> _loadPayments() async {
    if (widget.bookingId == null) return;
    final payments = await ref
        .read(boutiFlowServiceProvider)
        .fetchPayments(widget.bookingId!);
    if (!mounted) return;
    ref.invalidate(paymentsProvider);
    setState(() {
      _payments = payments;
    });
  }

  InputDecoration _neoInputDecoration(String label) {
    return InputDecoration(
      labelText: label,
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
        borderSide: const BorderSide(color: NeoBrutalistTheme.blue, width: 3),
      ),
    );
  }

  @override
  void dispose() {
    _priceController.removeListener(_onPriceChanged);
    _priceController.dispose();
    _paidAmountController.dispose();
    _odometerStartController.dispose();
    _odometerEndController.dispose();
    _depositAmountController.dispose();
    _deliveryLocationController.dispose();
    _returnLocationController.dispose();
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context, bool isCheckIn) async {
    final picked = await showDatePicker(
      context: context,
      builder: buildBoutiFlowPicker,
      initialDate: isCheckIn ? _checkIn : _checkOut,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        if (isCheckIn) {
          _checkIn = picked;
          if (_checkOut.isBefore(_checkIn)) {
            _checkOut = _checkIn.add(const Duration(days: 1));
          }
        } else {
          _checkOut = picked;
        }
      });
    }
  }

  Future<void> _selectSingleDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      builder: buildBoutiFlowPicker,
      initialDate: _checkIn,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        _checkIn = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _checkIn.hour,
          _checkIn.minute,
        );
        _checkOut = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _checkOut.hour,
          _checkOut.minute,
        );
      });
    }
  }

  Future<void> _selectTime(BuildContext context, bool isCheckIn) async {
    final l10n = context.l10n;
    DateTime tempTime = isCheckIn ? _checkIn : _checkOut;

    await showModalBottomSheet(
      context: context,
      backgroundColor: NeoBrutalistTheme.cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        side: BorderSide(color: NeoBrutalistTheme.black, width: 3),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isCheckIn ? l10n.upper('checkInTime') : l10n.upper('checkOutTime'),
                  style: NeoBrutalistTheme.headlineMedium,
                ),
                const SizedBox(height: 16),
                Container(
                  height: 180,
                  decoration: BoxDecoration(
                    color: NeoBrutalistTheme.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: NeoBrutalistTheme.black, width: 2),
                  ),
                  child: CupertinoTheme(
                    data: const CupertinoThemeData(
                      textTheme: CupertinoTextThemeData(
                        dateTimePickerTextStyle: TextStyle(
                          color: NeoBrutalistTheme.black,
                          fontSize: 20,
                        ),
                      ),
                    ),
                    child: CupertinoDatePicker(
                      mode: CupertinoDatePickerMode.time,
                      use24hFormat: true,
                      initialDateTime: tempTime,
                      onDateTimeChanged: (dateTime) {
                        tempTime = dateTime;
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                GestureDetector(
                  onTap: () {
                    setState(() {
                      if (isCheckIn) {
                        _checkIn = DateTime(
                          _checkIn.year,
                          _checkIn.month,
                          _checkIn.day,
                          tempTime.hour,
                          tempTime.minute,
                        );
                        if (_checkOut.isBefore(_checkIn) || _checkOut.isAtSameMomentAs(_checkIn)) {
                          _checkOut = _checkIn.add(const Duration(hours: 2));
                        }
                      } else {
                        _checkOut = DateTime(
                          _checkOut.year,
                          _checkOut.month,
                          _checkOut.day,
                          tempTime.hour,
                          tempTime.minute,
                        );
                      }
                    });
                    Navigator.pop(context);
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: NeoBrutalistTheme.yellow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: NeoBrutalistTheme.black, width: 3),
                      boxShadow: NeoBrutalistTheme.brutalistShadowSmall,
                    ),
                    child: Center(
                      child: Text(
                        l10n.upper('save'),
                        style: NeoBrutalistTheme.titleMedium,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showAddRoomDialog(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    
    // Check Plan Limits
    final userPlan = ref.read(appStateProvider).user?.plan ?? PlanType.free;
    final roomsAsync = ref.read(roomsProvider);
    final roomCount = roomsAsync.value?.length ?? 0;

    if (!PlanLimits.canAddRoom(userPlan, roomCount)) {
      UpgradePrompt.show(
        context,
        feature: l10n.t('roomLimitFeature'),
        message: l10n.tf('freePlanRoomLimit', {
          'count': PlanLimits.freeMaxRooms,
        }),
      );
      return;
    }

    final nameController = TextEditingController();
    final capacityController = TextEditingController(text: '2');

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: NeoBrutalistTheme.cream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
        ),
        title: Text(l10n.upper('addRoom'), style: NeoBrutalistTheme.titleLarge),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              style: NeoBrutalistTheme.bodyLarge,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.t('roomName'),
                hintText: l10n.t('roomNameExample'),
                labelStyle: NeoBrutalistTheme.bodyMedium,
                filled: true,
                fillColor: NeoBrutalistTheme.white,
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
              controller: capacityController,
              style: NeoBrutalistTheme.bodyLarge,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l10n.t('capacity'),
                labelStyle: NeoBrutalistTheme.bodyMedium,
                filled: true,
                fillColor: NeoBrutalistTheme.white,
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
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.upper('cancel'),
                style: NeoBrutalistTheme.labelLarge
                    .copyWith(color: NeoBrutalistTheme.grey)),
          ),
          GestureDetector(
            onTap: () => Navigator.pop(ctx, true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration:
                  NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.green),
              child: Text(l10n.upper('save'),
                  style: NeoBrutalistTheme.labelLarge
                      .copyWith(color: NeoBrutalistTheme.white)),
            ),
          ),
        ],
      ),
    );

    if (result == true && nameController.text.isNotEmpty) {
      final hotelId = ref.read(appStateProvider).user?.hotelId ?? '';
      await ref.read(boutiFlowServiceProvider).createRoom(
            nameController.text,
            hotelId: hotelId,
            capacity: int.tryParse(capacityController.text) ?? 2,
          );
      ref.invalidate(roomsProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tf('roomAdded', {'name': nameController.text})),
          ),
        );
      }
    }
  }

  Future<void> _pickDeadline(bool hold) async {
    final now = DateTime.now();
    final previous = hold ? _holdUntil : _paymentDueAt;
    final first = DateUtils.dateOnly(now);
    final last = DateTime(now.year + 3, now.month, now.day);
    final date = await showDatePicker(
      context: context,
      builder: buildBoutiFlowPicker,
      firstDate: first,
      lastDate: last,
      initialDate: previous != null && !previous.isBefore(first) && !previous.isAfter(last)
          ? previous
          : now,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      builder: buildBoutiFlowPicker,
      initialTime: TimeOfDay.fromDateTime(previous ?? now.add(const Duration(hours: 1))),
    );
    if (time == null || !mounted) return;
    final deadline = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (!deadline.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.t('deadlineFuture'))),
      );
      return;
    }
    await notificationServiceProvider.requestPermissions();
    if (!mounted) return;
    setState(() {
      if (hold) {
        _holdUntil = deadline;
      } else {
        _paymentDueAt = deadline;
      }
    });
  }

  Widget _deadlineField(bool hold) {
    final l10n = context.l10n;
    final date = hold ? _holdUntil : _paymentDueAt;
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(hold ? Icons.hourglass_bottom : Icons.notifications_outlined, color: Colors.black87),
        title: Text(l10n.t(hold ? 'bookingHoldUntil' : 'bookingPaymentDue'), style: NeoBrutalistTheme.bodyMedium),
        subtitle: date == null ? null : Text(
          DateFormat.yMMMd(l10n.locale.languageCode).add_jm().format(date),
          style: NeoBrutalistTheme.bodyMedium,
        ),
        onTap: () => _pickDeadline(hold),
        trailing: date == null ? null : IconButton(
          tooltip: l10n.t(hold ? 'confirmHold' : 'removePaymentDeadline'),
          icon: Icon(hold ? Icons.check : Icons.clear, color: Colors.black87),
          onPressed: () => setState(() {
            if (hold) {
              _holdUntil = null;
            } else {
              _paymentDueAt = null;
            }
          }),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    if (_formKey.currentState!.validate() &&
        _selectedGuestId != null &&
        _selectedRoomId != null) {
      setState(() => _isLoading = true);
      try {
        final service = ref.read(boutiFlowServiceProvider);
        final price = double.tryParse(_priceController.text);
        final bookings = await ref.read(bookingsProvider.future);

        if (!mounted) return;
        if (_holdUntil != null && _status == BookingStatus.reserved &&
            (_loadedBooking?.holdUntil != _holdUntil) &&
            !_holdUntil!.isAfter(DateTime.now())) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.t('deadlineFuture'))),
          );
          return;
        }

        // 1. Time range check (check-out must be after check-in)
        if (_checkOut.isBefore(_checkIn) || _checkOut.isAtSameMomentAs(_checkIn)) {
          setState(() => _isLoading = false);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(l10n.t('invalidTimeRange')),
                backgroundColor: NeoBrutalistTheme.red,
              ),
            );
          }
          return;
        }

        if (widget.bookingId != null) {
          // Update
          // We need to reconstruct the booking object.
          // Ideally we should fetch the original to keep other fields like status.
          // For simplicity, we'll create a new object with updated fields.
          // BUT wait, we need the original object to pass to updateBooking or at least its ID.
          // The service updateBooking takes a Booking entity.

          // Let's fetch the original first to be safe
          final original = bookings.firstWhere((b) => b.id == widget.bookingId);

          final updated = original.copyWith(
            room: Room(
                id: _selectedRoomId!,
                name: '',
                capacity: 0,
                status: RoomStatus.clean), // ID is what matters for update
            guest: Guest(
                id: _selectedGuestId!,
                name: '',
                languageCode: ''), // ID matters
            checkIn: _checkIn,
            checkOut: _checkOut,
            priceTotal: price ?? 0,
            status: _status, // Update status
            source: _source, // Update source
            isHourly: _isHourly, // Update isHourly
            holdUntil: _holdUntil,
            paymentDueAt: _paymentDueAt,
            clearHold: _holdUntil == null || _status != BookingStatus.reserved,
            clearPaymentDue: _paymentDueAt == null,
            odometerStart: double.tryParse(_odometerStartController.text),
            odometerEnd: double.tryParse(_odometerEndController.text),
            fuelLevel: _fuelLevel,
            fuelLevelReturn: _fuelLevelReturn,
            depositAmount: double.tryParse(_depositAmountController.text),
            deliveryLocation: _deliveryLocationController.text.trim(),
            returnLocation: _returnLocationController.text.trim(),
          );

          await service.updateBooking(updated);

          if (_status == BookingStatus.checkedOut) {
            await ref.read(roomControllerProvider.notifier).updateCleaningStatus(
                  _selectedRoomId!,
                  CleaningStatus.dirty,
                );
          }

          if (mounted) {
            if (_status == BookingStatus.checkedOut && original.status != BookingStatus.checkedOut) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    l10n.tf('checkOutSuccessMessage', {'room': original.room.name}),
                  ),
                ),
              );
            } else if (_status == BookingStatus.checkedIn && original.status != BookingStatus.checkedIn) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.t('checkedIn'))),
              );
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(l10n.t('bookingUpdated'))),
              );
            }
          }
        } else {
          // Create - Check booking limit first
          final user = ref.read(appStateProvider).user;
          final userPlan = user?.plan ?? PlanType.free;
          final totalBookings = bookings.length;

          // Fallback: the limit is normally enforced before the form opens
          // (see openNewBookingForm).
          if (!PlanLimits.canAddBooking(userPlan, totalBookings)) {
            setState(() => _isLoading = false);
            if (mounted) showBookingLimitReached(context);
            return;
          }

          final hotelId = ref.read(appStateProvider).user?.hotelId ?? '';
          final generatedBookingId = _uuid();
          final paymentStatusVal = _paymentOption == 'full' ? 'paid' : (_paymentOption == 'partial' ? 'partial' : 'unpaid');

          await service.createBooking(
            id: generatedBookingId,
            hotelId: hotelId,
            roomId: _selectedRoomId!,
            guestId: _selectedGuestId!,
            checkIn: _checkIn,
            checkOut: _checkOut,
            price: price,
            source: _source,
            paymentStatus: paymentStatusVal,
            isHourly: _isHourly, // Create with isHourly
            holdUntil: _holdUntil,
            paymentDueAt: _paymentDueAt,
            odometerStart: double.tryParse(_odometerStartController.text),
            odometerEnd: double.tryParse(_odometerEndController.text),
            fuelLevel: _fuelLevel,
            fuelLevelReturn: _fuelLevelReturn,
            depositAmount: double.tryParse(_depositAmountController.text),
            deliveryLocation: _deliveryLocationController.text.trim(),
            returnLocation: _returnLocationController.text.trim(),
          );

          final paymentAmount = switch (_paymentOption) {
            'full' => price ?? 0.0,
            'partial' => double.tryParse(_paidAmountController.text) ?? 0.0,
            _ => 0.0,
          };
          if (paymentAmount > 0) {
            await service.createPayment(
              bookingId: generatedBookingId,
              amount: paymentAmount,
              date: DateTime.now(),
              method: _paymentMethod,
              type: 'payment',
            );
          }

          // Notify ReviewService and PostHog
          ReviewService.instance.notifyBookingSaved();
          PosthogService.instance.capture('booking_created', properties: {
            'entry_method': _messageApplied ? 'message' : widget.copyFrom == null ? 'manual' : 'copy',
            'had_no_bookings': totalBookings == 0,
          });

          final isFirstBooking = totalBookings == 0;
          final isPro = ref.read(isProProvider);
          // Offer the paywall once, right after the free user's first booking.
          final showPaywall = await PaywallTriggers.consumeFirstBookingPaywall(
            isPremium: isPro,
            isFirstBooking: isFirstBooking,
          );
          if (mounted) {
            final router = isFirstBooking ? GoRouter.maybeOf(context) : null;
            if (showPaywall && router != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                router.push('/paywall');
              });
            }
            final date = DateUtils.dateOnly(_checkIn);
            final balance = max(0.0, (price ?? 0.0) - max(0.0, paymentAmount));
            final currency = getCurrencySymbol(user?.currency ?? 'EUR');
            final formattedBalance = NumberFormat.decimalPatternDigits(
              locale: l10n.locale.languageCode,
              decimalDigits: balance == balance.truncateToDouble() ? 0 : 2,
            ).format(balance);
            final message = l10n.t('bookingCreated');
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  isFirstBooking && price != null
                      ? '$message\n${l10n.t('remaining')}: $formattedBalance $currency'
                      : message,
                ),
                action: router != null
                    ? SnackBarAction(
                        label: l10n.t('calendar'),
                        onPressed: () => router.go('/calendar', extra: date),
                      )
                    : null,
              ),
            );
          }
        }

        if (mounted) {
          context.pop();
          // Refresh bookings
          ref.invalidate(paymentsProvider);
          ref.invalidate(bookingsProvider);
          ref.invalidate(dashboardProvider);
          ref.invalidate(roomListProvider);
        }
      } catch (e) {
        if (mounted) {
          String message = e.toString();
          if (e is BookingValidationException) {
            if (e.type == BookingValidationErrorType.invalidDateRange) {
              message = l10n.t('bookingInvalidDateRange');
            } else if (e.type == BookingValidationErrorType.roomConflict) {
              final b = e.conflictingBooking;
              if (b != null) {
                final df = DateFormat('dd.MM.yyyy');
                final dates = '${df.format(b.checkIn)} - ${df.format(b.checkOut)}';
                message = l10n.tf('bookingRoomConflict', {
                  'room': b.room.name,
                  'dates': dates,
                  'guest': b.guest.name,
                });
              } else {
                message = l10n.t('bookingRoomConflict');
              }
            } else if (e.type == BookingValidationErrorType.guestConflict) {
              final b = e.conflictingBooking;
              if (b != null) {
                final df = DateFormat('dd.MM.yyyy');
                final dates = '${df.format(b.checkIn)} - ${df.format(b.checkOut)}';
                message = l10n.tf('bookingGuestConflict', {
                  'room': b.room.name,
                  'dates': dates,
                  'guest': b.guest.name,
                });
              } else {
                message = l10n.t('bookingGuestConflict');
              }
            }
          } else {
            message = l10n.tf('errorWithMessage', {'error': e});
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: NeoBrutalistTheme.red,
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    } else if (_selectedGuestId == null || _selectedRoomId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.t('selectGuestRoom'))),
      );
    }
  }

  Future<void> _delete() async {
    if (widget.bookingId == null) return;
    final l10n = context.l10n;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.t('deleteBookingTitle')),
        content: Text(l10n.t('deleteBookingConfirmation')),
        actions: [
          TextButton(
            onPressed: () => context.pop(false),
            child: Text(l10n.t('cancel')),
          ),
          TextButton(
            onPressed: () => context.pop(true),
            child: Text(
              l10n.t('delete'),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() => _isLoading = true);
      try {
        await ref
            .read(boutiFlowServiceProvider)
            .deleteBooking(widget.bookingId!);
        if (mounted) {
          context.pop();
          ref.invalidate(paymentsProvider);
          ref.invalidate(bookingsProvider);
          ref.invalidate(dashboardProvider);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.tf('errorWithMessage', {'error': e}))),
          );
        }
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleCheckIn() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _status = BookingStatus.checkedIn;
    });

    await _submit();
  }

  Future<void> _handleCheckOutFlow() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final l10n = context.l10n;
    final currencySymbol = getCurrencySymbol(ref.read(appStateProvider).user?.currency ?? 'EUR');
    final total = double.tryParse(_priceController.text) ?? 0.0;
    final paid = bookingIncomeTotal(_payments);
    final balance = max(0.0, total - paid);

    final roomsAsync = ref.read(roomsProvider);
    final selectedRoom = roomsAsync.value == null
        ? null
        : roomsAsync.value!.firstWhereOrNull((r) => r.id == _selectedRoomId);
    final isCaravan = selectedRoom?.isCaravan ?? false;

    if (isCaravan) {
      final startKm = double.tryParse(_odometerStartController.text) ?? 0.0;
      final checkOdometerController = TextEditingController(text: _odometerEndController.text);
      String tempFuelReturn = _fuelLevelReturn ?? 'fuelFull';
      
      final returnCheckConfirmed = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            backgroundColor: NeoBrutalistTheme.cream,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
            ),
            title: Text(
              l10n.upper('caravanReturnCheck'),
              style: NeoBrutalistTheme.titleLarge,
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${l10n.t('odometerStart')}: ${startKm.toStringAsFixed(0)} KM',
                    style: NeoBrutalistTheme.bodyLarge.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: checkOdometerController,
                    style: NeoBrutalistTheme.bodyLarge,
                    keyboardType: TextInputType.number,
                    decoration: _neoInputDecoration(l10n.t('odometerEnd')),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l10n.t('fuelLevelReturn'),
                    style: NeoBrutalistTheme.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildFuelChipDialog(l10n, 'fuelEmpty', l10n.t('fuelEmpty'), tempFuelReturn, (val) {
                        setDialogState(() {
                          tempFuelReturn = val;
                        });
                      }),
                      _buildFuelChipDialog(l10n, 'fuelQuarter', l10n.t('fuelQuarter'), tempFuelReturn, (val) {
                        setDialogState(() {
                          tempFuelReturn = val;
                        });
                      }),
                      _buildFuelChipDialog(l10n, 'fuelHalf', l10n.t('fuelHalf'), tempFuelReturn, (val) {
                        setDialogState(() {
                          tempFuelReturn = val;
                        });
                      }),
                      _buildFuelChipDialog(l10n, 'fuelFull', l10n.t('fuelFull'), tempFuelReturn, (val) {
                        setDialogState(() {
                          tempFuelReturn = val;
                        });
                      }),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(
                  l10n.upper('cancel'),
                  style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.grey),
                ),
              ),
              GestureDetector(
                onTap: () {
                  final endKm = double.tryParse(checkOdometerController.text) ?? 0.0;
                  if (endKm < startKm) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          l10n.t('uxOdometerEndBeforeStart'),
                        ),
                        backgroundColor: NeoBrutalistTheme.red,
                      ),
                    );
                    return;
                  }
                  
                  _odometerEndController.text = checkOdometerController.text;
                  _fuelLevelReturn = tempFuelReturn;
                  Navigator.pop(ctx, true);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  decoration: NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.blue),
                  child: Text(
                    l10n.upper('confirm'),
                    style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.white),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      
      if (returnCheckConfirmed != true) {
        return;
      }
    }

    if (balance > 0) {
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: NeoBrutalistTheme.cream,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
          ),
          title: Text(
            l10n.upper('checkOutPaymentTitle'),
            style: NeoBrutalistTheme.titleLarge,
          ),
          content: Text(
            l10n.tf('checkOutRemainingBalanceAlert', {
                  'balance': balance.toStringAsFixed(0),
                  'currency': currencySymbol,
                }),
            style: NeoBrutalistTheme.bodyLarge,
          ),
          actions: [
            Column(
              children: [
                _buildDialogAction(
                  ctx,
                  label: l10n.t('collectCashAndCheckOut'),
                  color: NeoBrutalistTheme.green,
                  onTap: () => _completeCheckOut(balance, 'cash'),
                ),
                const SizedBox(height: 8),
                _buildDialogAction(
                  ctx,
                  label: l10n.t('collectCardAndCheckOut'),
                  color: NeoBrutalistTheme.blue,
                  onTap: () => _completeCheckOut(balance, 'card'),
                ),
                const SizedBox(height: 8),
                _buildDialogAction(
                  ctx,
                  label: l10n.t('collectTransferAndCheckOut'),
                  color: NeoBrutalistTheme.purple,
                  onTap: () => _completeCheckOut(balance, 'transfer'),
                ),
                const SizedBox(height: 8),
                _buildDialogAction(
                  ctx,
                  label: l10n.t('checkOutWithoutPayment'),
                  color: NeoBrutalistTheme.grey,
                  onTap: () => _completeCheckOut(0.0, 'none'),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    l10n.upper('cancel'),
                    style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.black),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    } else {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: NeoBrutalistTheme.cream,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
          ),
          title: Text(
            l10n.upper('checkOutTitle'),
            style: NeoBrutalistTheme.titleLarge,
          ),
          content: Text(
            l10n.t('checkOutConfirmDescription'),
            style: NeoBrutalistTheme.bodyLarge,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                l10n.upper('cancel'),
                style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.grey),
              ),
            ),
            GestureDetector(
              onTap: () => Navigator.pop(ctx, true),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration: NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.red),
                child: Text(
                  l10n.upper('checkOut'),
                  style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.white),
                ),
              ),
            ),
          ],
        ),
      );

      if (confirm == true) {
        await _completeCheckOut(0.0, 'none');
      }
    }
  }

  Widget _buildDialogAction(
    BuildContext ctx, {
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        Navigator.pop(ctx);
        onTap();
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: NeoBrutalistTheme.buttonDecoration(color),
        child: Center(
          child: Text(
            label.toUpperCase(),
            style: NeoBrutalistTheme.labelLarge.copyWith(
              color: color == NeoBrutalistTheme.grey ? NeoBrutalistTheme.black : NeoBrutalistTheme.white,
              fontSize: 12,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _completeCheckOut(double paymentAmount, String paymentMethod) async {
    setState(() => _isLoading = true);
    try {
      final service = ref.read(boutiFlowServiceProvider);

      if (paymentAmount > 0 && paymentMethod != 'none') {
        await service.createPayment(
          bookingId: widget.bookingId!,
          amount: paymentAmount,
          date: DateTime.now(),
          method: paymentMethod,
          type: 'payment',
        );
      }

      setState(() {
        _status = BookingStatus.checkedOut;
      });

      await _submit();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: NeoBrutalistTheme.red),
        );
      }
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _prepareFromMessage() async {
    final currency = ref.read(appStateProvider).user?.currency ?? 'EUR';
    final draft = await showModalBottomSheet<BookingMessageDraft>(
      context: context, isScrollControlled: true, useSafeArea: true,
      builder: (_) => BookingMessageSheet(currency: currency),
    );
    if (!mounted || draft == null) return;
    final guests = ref.read(futureGuestsProvider).value ?? <Guest>[];
    final matches = guests.where((g) => g.name.trim().toLowerCase() == draft.guestName?.trim().toLowerCase()).toList();
    setState(() {
      _messageApplied = true;
      if (draft.guestName != null) {
        _selectedGuestId = matches.length == 1 ? matches.single.id : null;
        _suggestedGuestName = matches.length == 1 ? null : draft.guestName;
      }
      _suggestedGuestPhone = draft.phone;
      if (draft.guestName == null && draft.phone != null) {
        // No name, but a phone number: match an existing guest by phone or
        // offer to create one pre-filled with the number.
        final digits = draft.phone!.replaceAll(RegExp(r'\D'), '');
        final byPhone = guests.where((g) {
          final p = (g.phone ?? '').replaceAll(RegExp(r'\D'), '');
          return p.isNotEmpty && digits.isNotEmpty &&
              (p.endsWith(digits.substring(max(0, digits.length - 10))));
        }).toList();
        if (byPhone.length == 1) {
          _selectedGuestId = byPhone.single.id;
        } else {
          _suggestedGuestName = '';
        }
      }
      if (draft.checkIn != null && draft.checkOut != null) {
        _checkIn = draft.checkIn!;
        _checkOut = draft.checkOut!;
        _isHourly = false;
      }
      if (draft.total != null && draft.currency == currency.toUpperCase()) {
        _priceController.text = draft.total!.toStringAsFixed(2);
      }
    });
    PosthogService.instance.capture('booking_message_applied', properties: {
      'has_dates': draft.checkIn != null,
      'has_total': draft.total != null && draft.currency == currency.toUpperCase(),
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.t('messageBookingImported'))));
  }

  Future<void> _addSuggestedGuest() async {
    final id = await Navigator.push<String>(context, MaterialPageRoute(
      builder: (_) => GuestFormScreen(
        initialName: _suggestedGuestName,
        initialPhone: _suggestedGuestPhone,
      ),
    ));
    ref.invalidate(futureGuestsProvider);
    if (!mounted || id == null) return;
    await ref.read(futureGuestsProvider.future);
    if (mounted) setState(() { _selectedGuestId = id; _suggestedGuestName = null; _suggestedGuestPhone = null; });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final currencySymbol =
        getCurrencySymbol(ref.watch(appStateProvider).user?.currency ?? 'EUR');
    final guestsAsync = ref.watch(futureGuestsProvider);
    final roomsAsync = ref.watch(roomsProvider); // Use the shared provider
    final selectedRoom = roomsAsync.value == null
        ? null
        : roomsAsync.value!.firstWhereOrNull((r) => r.id == _selectedRoomId);
    final isCaravan = selectedRoom?.isCaravan ?? false;

    return Scaffold(
      backgroundColor: NeoBrutalistTheme.cream,
      appBar: AppBar(
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: NeoBrutalistTheme.cream,
          systemNavigationBarIconBrightness: Brightness.dark,
        ),
        backgroundColor: NeoBrutalistTheme.cream,
        foregroundColor: NeoBrutalistTheme.black,
        iconTheme: const IconThemeData(color: NeoBrutalistTheme.black),
        leading: Navigator.canPop(context)
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded, color: NeoBrutalistTheme.black),
                onPressed: () => Navigator.maybePop(context),
              )
            : null,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          widget.bookingId != null
              ? l10n.upper('editBookingTitle')
              : l10n.upper('newBooking'),
          style: NeoBrutalistTheme.titleLarge,
        ),
        actions: [
          if (widget.bookingId != null) ...[
            if (_loadedBooking != null)
              IconButton(
                icon: const Icon(Icons.copy_outlined),
                tooltip: l10n.t('copyBooking'),
                onPressed: _isLoading ? null : () => openNewBookingForm(context, ref, extra: {'copyFrom': _loadedBooking}),
              ),
            IconButton(
              icon: const Icon(Icons.picture_as_pdf),
              tooltip: l10n.t('exportPdf'),
              onPressed: () => _showPdfOptions(context, l10n),
            ),
            IconButton(
              icon: const Icon(Icons.delete),
              onPressed: _isLoading ? null : _delete,
            ),
          ],
        ],
      ),
      // No banner here: this is a data-entry screen.
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (widget.bookingId == null) ...[
              OutlinedButton.icon(
                key: const Key('prepareBookingMessage'),
                onPressed: _isLoading ? null : _prepareFromMessage,
                icon: const Icon(Icons.content_paste_go),
                label: Text(l10n.t('messageBookingTitle')),
              ),
              if (_suggestedGuestName != null) Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${l10n.t('messageBookingGuest')}: ${[
                    _suggestedGuestName!,
                    if (_suggestedGuestPhone != null) _suggestedGuestPhone!,
                  ].where((part) => part.trim().isNotEmpty).join(' · ')}'),
                  TextButton.icon(onPressed: _addSuggestedGuest,
                    icon: const Icon(Icons.person_add), label: Text(l10n.t('addGuest'))),
                ]),
              ),
              const SizedBox(height: 12),
            ],
            // === QUICK ACTIONS / STATUS UPDATE SECTION ===
            if (widget.bookingId != null && _holdUntil == null && (_status == BookingStatus.reserved || _status == BookingStatus.checkedIn)) ...[
              NeoCard(
                color: _status == BookingStatus.reserved ? NeoBrutalistTheme.blue : NeoBrutalistTheme.orange,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.upper('quickActions'),
                      style: NeoBrutalistTheme.titleMedium.copyWith(
                        color: _status == BookingStatus.reserved ? NeoBrutalistTheme.white : NeoBrutalistTheme.black,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_status == BookingStatus.reserved)
                      GestureDetector(
                        onTap: _handleCheckIn,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: NeoBrutalistTheme.buttonDecoration(NeoBrutalistTheme.green),
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.login_rounded, color: NeoBrutalistTheme.white),
                                const SizedBox(width: 8),
                                Text(
                                  l10n.upper('checkIn'),
                                  style: NeoBrutalistTheme.titleMedium.copyWith(color: NeoBrutalistTheme.white),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (_status == BookingStatus.checkedIn)
                      GestureDetector(
                        onTap: _handleCheckOutFlow,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: NeoBrutalistTheme.buttonDecoration(NeoBrutalistTheme.red),
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.logout_rounded, color: NeoBrutalistTheme.white),
                                const SizedBox(width: 8),
                                Text(
                                  l10n.upper('checkOut'),
                                  style: NeoBrutalistTheme.titleMedium.copyWith(color: NeoBrutalistTheme.white),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            // === GUEST & ROOM SECTION ===
              NeoCard(
                color: NeoBrutalistTheme.white,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.upper('guestAndRoom'),
                        style: NeoBrutalistTheme.labelLarge),
                    const SizedBox(height: 12),

                    // Guest Selector
                    guestsAsync.when(
                      data: (guests) => Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _selectedGuestId,
                              style: NeoBrutalistTheme.bodyLarge,
                              decoration: _neoInputDecoration(l10n.t('guest')),
                              dropdownColor: NeoBrutalistTheme.white,
                              focusColor: Colors.transparent,
                              items: guests.map((g) {
                                return DropdownMenuItem(
                                    value: g.id, child: Text(g.name));
                              }).toList(),
                              onChanged: (val) =>
                                  setState(() => _selectedGuestId = val),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => const GuestFormScreen(),
                                ),
                              );
                              ref.invalidate(futureGuestsProvider);
                            },
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: NeoBrutalistTheme.cardDecoration(
                                  NeoBrutalistTheme.purple),
                              child: const Icon(Icons.person_add_rounded,
                                  color: NeoBrutalistTheme.white, size: 20),
                            ),
                          ),
                        ],
                      ),
                      loading: () => const LinearProgressIndicator(
                          color: NeoBrutalistTheme.blue),
                      error: (e, s) =>
                          Text(l10n.tf('errorWithMessage', {'error': e})),
                    ),
                    const SizedBox(height: 16),

                    // Room Selector
                    roomsAsync.when(
                      data: (rooms) => Row(
                        children: [
                          Expanded(
                            child: rooms.isEmpty
                                ? Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: NeoBrutalistTheme.white,
                                      border: Border.all(
                                          color: NeoBrutalistTheme.black,
                                          width: 2),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(l10n.t('noRooms'),
                                        style: NeoBrutalistTheme.bodyMedium),
                                  )
                                : DropdownButtonFormField<String>(
                                    value: _selectedRoomId,
                                    style: NeoBrutalistTheme.bodyLarge,
                                    decoration:
                                        _neoInputDecoration(l10n.t('room')),
                                    dropdownColor: NeoBrutalistTheme.white,
                                    focusColor: Colors.transparent,
                                    items: rooms.map((r) {
                                      return DropdownMenuItem(
                                          value: r.id, child: Text(r.name));
                                    }).toList(),
                                    onChanged: (val) =>
                                        setState(() => _selectedRoomId = val),
                                  ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => _showAddRoomDialog(context, ref),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: NeoBrutalistTheme.cardDecoration(
                                  NeoBrutalistTheme.orange),
                              child: const Icon(Icons.add_home_rounded,
                                  color: NeoBrutalistTheme.white, size: 20),
                            ),
                          ),
                        ],
                      ),
                      loading: () => const LinearProgressIndicator(
                          color: NeoBrutalistTheme.blue),
                      error: (e, s) =>
                          Text(l10n.tf('errorWithMessage', {'error': e})),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // === DATE SECTION ===
              NeoCard(
                color: NeoBrutalistTheme.white,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          l10n.t('dates').toUpperCase(),
                          style: NeoBrutalistTheme.labelLarge,
                        ),
                        Row(
                          children: [
                            Text(
                              l10n.t('hourlyBooking'),
                              style: NeoBrutalistTheme.bodyMedium,
                            ),
                            const SizedBox(width: 8),
                            Switch(
                              value: _isHourly,
                              activeColor: NeoBrutalistTheme.blue,
                              onChanged: (val) {
                                setState(() {
                                  _isHourly = val;
                                  if (_isHourly) {
                                    final now = DateTime.now();
                                    _checkIn = DateTime(now.year, now.month, now.day, 15, 0);
                                    _checkOut = DateTime(now.year, now.month, now.day, 17, 0);
                                  } else {
                                    final now = DateTime.now();
                                    _checkIn = DateTime(now.year, now.month, now.day);
                                    _checkOut = _checkIn.add(const Duration(days: 1));
                                  }
                                });
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                    const Divider(color: NeoBrutalistTheme.black, thickness: 1.5),
                    const SizedBox(height: 12),
                    if (_isHourly) ...[
                      GestureDetector(
                        onTap: () => _selectSingleDate(context),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: NeoBrutalistTheme.yellow,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: NeoBrutalistTheme.black, width: 2),
                          ),
                          child: Column(
                            children: [
                              const Icon(Icons.calendar_month_rounded,
                                  color: NeoBrutalistTheme.black),
                              const SizedBox(height: 4),
                              Text(l10n.upper('date'),
                                  style: NeoBrutalistTheme.labelLarge
                                      .copyWith(
                                          color: NeoBrutalistTheme.black,
                                          fontSize: 10)),
                              Text(
                                DateFormat('dd MMMM yyyy', l10n.locale.languageCode).format(_checkIn),
                                style: NeoBrutalistTheme.titleMedium
                                    .copyWith(
                                        color: NeoBrutalistTheme.black),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => _selectTime(context, true),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: NeoBrutalistTheme.blue,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: NeoBrutalistTheme.black, width: 2),
                                ),
                                child: Column(
                                  children: [
                                    const Icon(Icons.access_time_rounded,
                                        color: NeoBrutalistTheme.white),
                                    const SizedBox(height: 4),
                                    Text(l10n.upper('checkInTime'),
                                        style: NeoBrutalistTheme.labelLarge
                                            .copyWith(
                                                color: NeoBrutalistTheme.white,
                                                fontSize: 10)),
                                    Text(
                                      DateFormat.Hm(l10n.locale.languageCode).format(_checkIn),
                                      style: NeoBrutalistTheme.titleMedium
                                          .copyWith(
                                              color: NeoBrutalistTheme.white),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => _selectTime(context, false),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: NeoBrutalistTheme.red,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: NeoBrutalistTheme.black, width: 2),
                                ),
                                child: Column(
                                  children: [
                                    const Icon(Icons.access_time_rounded,
                                        color: NeoBrutalistTheme.white),
                                    const SizedBox(height: 4),
                                    Text(l10n.upper('checkOutTime'),
                                        style: NeoBrutalistTheme.labelLarge
                                            .copyWith(
                                                color: NeoBrutalistTheme.white,
                                                fontSize: 10)),
                                    Text(
                                      DateFormat.Hm(l10n.locale.languageCode).format(_checkOut),
                                      style: NeoBrutalistTheme.titleMedium
                                          .copyWith(
                                              color: NeoBrutalistTheme.white),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => _selectDate(context, true),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: NeoBrutalistTheme.blue,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: NeoBrutalistTheme.black, width: 2),
                                ),
                                child: Column(
                                  children: [
                                    const Icon(Icons.login_rounded,
                                        color: NeoBrutalistTheme.white),
                                    const SizedBox(height: 4),
                                    Text(l10n.upper('checkIn'),
                                        style: NeoBrutalistTheme.labelLarge
                                            .copyWith(
                                                color: NeoBrutalistTheme.white,
                                                fontSize: 10)),
                                    Text(
                                      DateFormat('dd MMM').format(_checkIn),
                                      style: NeoBrutalistTheme.titleMedium
                                          .copyWith(
                                              color: NeoBrutalistTheme.white),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => _selectDate(context, false),
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: NeoBrutalistTheme.red,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                      color: NeoBrutalistTheme.black, width: 2),
                                ),
                                child: Column(
                                  children: [
                                    const Icon(Icons.logout_rounded,
                                        color: NeoBrutalistTheme.white),
                                    const SizedBox(height: 4),
                                    Text(l10n.upper('checkOut'),
                                        style: NeoBrutalistTheme.labelLarge
                                            .copyWith(
                                                color: NeoBrutalistTheme.white,
                                                fontSize: 10)),
                                    Text(
                                      DateFormat('dd MMM').format(_checkOut),
                                      style: NeoBrutalistTheme.titleMedium
                                          .copyWith(
                                              color: NeoBrutalistTheme.white),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (isCaravan) ...[
                NeoCard(
                  color: NeoBrutalistTheme.white,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.upper('caravanDetails'),
                        style: NeoBrutalistTheme.labelLarge,
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _deliveryLocationController,
                        style: NeoBrutalistTheme.bodyLarge,
                        decoration: _neoInputDecoration(l10n.t('deliveryLocation')),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _returnLocationController,
                        style: NeoBrutalistTheme.bodyLarge,
                        decoration: _neoInputDecoration(l10n.t('returnLocation')),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _depositAmountController,
                              style: NeoBrutalistTheme.bodyLarge,
                              keyboardType: TextInputType.number,
                              decoration: _neoInputDecoration('${l10n.t('depositAmount')} ($currencySymbol)'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _odometerStartController,
                              style: NeoBrutalistTheme.bodyLarge,
                              keyboardType: TextInputType.number,
                              decoration: _neoInputDecoration(l10n.t('odometerStart')),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l10n.t('fuelLevel'),
                        style: NeoBrutalistTheme.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildFuelChip(context, l10n, 'fuelEmpty', l10n.t('fuelEmpty'), true),
                          _buildFuelChip(context, l10n, 'fuelQuarter', l10n.t('fuelQuarter'), true),
                          _buildFuelChip(context, l10n, 'fuelHalf', l10n.t('fuelHalf'), true),
                          _buildFuelChip(context, l10n, 'fuelFull', l10n.t('fuelFull'), true),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // === DETAILS SECTION ===
              NeoCard(
                color: NeoBrutalistTheme.white,
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.upper('details'),
                        style: NeoBrutalistTheme.labelLarge),
                    const SizedBox(height: 12),

                    // Status (only for edit)
                    if (widget.bookingId != null) ...[
                      DropdownButtonFormField<BookingStatus>(
                        value: _status,
                        style: NeoBrutalistTheme.bodyLarge,
                        decoration: _neoInputDecoration(l10n.t('status')),
                        dropdownColor: NeoBrutalistTheme.white,
                        focusColor: Colors.transparent,
                        items: BookingStatus.values.map((s) {
                          return DropdownMenuItem(
                              value: s, child: Text(_statusLabel(s, l10n)));
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) setState(() => _status = val);
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (_status == BookingStatus.reserved) ...[
                      _deadlineField(true),
                      if (_holdUntil != null)
                        Text(l10n.t('holdKeepsDates'), style: NeoBrutalistTheme.bodyMedium),
                    ],
                    if (_status != BookingStatus.cancelled) _deadlineField(false),
                    const SizedBox(height: 12),

                    // Source
                    DropdownButtonFormField<String>(
                      value: _source,
                      style: NeoBrutalistTheme.bodyLarge,
                      decoration: _neoInputDecoration(l10n.t('bookingSource')),
                      dropdownColor: NeoBrutalistTheme.white,
                      focusColor: Colors.transparent,
                      items: [
                        DropdownMenuItem(
                            value: 'direct',
                            child: Text(l10n.t('sourceDirect'))),
                        DropdownMenuItem(
                            value: 'airbnb',
                            child: Text(l10n.t('sourceAirbnb'))),
                        DropdownMenuItem(
                            value: 'booking_com',
                            child: Text(l10n.t('sourceBookingCom'))),
                        DropdownMenuItem(
                            value: 'expedia',
                            child: Text(l10n.t('sourceExpedia'))),
                        DropdownMenuItem(
                            value: 'other', child: Text(l10n.t('sourceOther'))),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _source = val);
                      },
                    ),
                    const SizedBox(height: 16),

                    // Price
                    TextFormField(
                      controller: _priceController,
                      style: NeoBrutalistTheme.bodyLarge,
                      decoration: _neoInputDecoration(l10n.t('totalPrice')),
                      keyboardType: TextInputType.number,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // === PAYMENT OPTIONS SECTION (only for create mode) ===
              if (widget.bookingId == null) ...[
                NeoCard(
                  color: NeoBrutalistTheme.white,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.upper('paymentOption'),
                          style: NeoBrutalistTheme.labelLarge),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        value: _paymentOption,
                        style: NeoBrutalistTheme.bodyLarge,
                        decoration: _neoInputDecoration(l10n.t('paymentOption')),
                        dropdownColor: NeoBrutalistTheme.white,
                        focusColor: Colors.transparent,
                        items: [
                          DropdownMenuItem(
                              value: 'later',
                              child: Text(l10n.t('payLater'))),
                          DropdownMenuItem(
                              value: 'full',
                              child: Text(l10n.t('payFull'))),
                          DropdownMenuItem(
                              value: 'partial',
                              child: Text(l10n.t('payPartial'))),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() {
                              _paymentOption = val;
                              if (val == 'full') {
                                _paidAmountController.clear();
                              }
                            });
                          }
                        },
                      ),
                      if (_paymentOption != 'later') ...[
                        const SizedBox(height: 16),
                        Text(l10n.t('paymentMethodLabel'),
                            style: NeoBrutalistTheme.labelLarge),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _PaymentMethodChip(
                              label: l10n.t('cash'),
                              icon: Icons.money_rounded,
                              isSelected: _paymentMethod == 'cash',
                              color: NeoBrutalistTheme.green,
                              onTap: () {
                                FocusScope.of(context).unfocus();
                                setState(() => _paymentMethod = 'cash');
                              },
                            ),
                            _PaymentMethodChip(
                              label: l10n.t('card'),
                              icon: Icons.credit_card_rounded,
                              isSelected: _paymentMethod == 'card',
                              color: NeoBrutalistTheme.blue,
                              onTap: () {
                                FocusScope.of(context).unfocus();
                                setState(() => _paymentMethod = 'card');
                              },
                            ),
                            _PaymentMethodChip(
                              label: l10n.t('bankTransfer'),
                              icon: Icons.account_balance_rounded,
                              isSelected: _paymentMethod == 'transfer',
                              color: NeoBrutalistTheme.purple,
                              onTap: () {
                                FocusScope.of(context).unfocus();
                                setState(() => _paymentMethod = 'transfer');
                              },
                            ),
                          ],
                        ),
                        if (_paymentOption == 'full') ...[
                          const SizedBox(height: 12),
                          Builder(
                            builder: (context) {
                              final total = double.tryParse(_priceController.text) ?? 0.0;
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: NeoBrutalistTheme.yellow.withOpacity(0.15),
                                  border: Border.all(color: NeoBrutalistTheme.black, width: 1.5),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      l10n.locale.languageCode == 'tr' ? 'Tahsil Edilecek Tutar:' : 'Amount to Charge:',
                                      style: NeoBrutalistTheme.bodyMedium,
                                    ),
                                    Text(
                                      '${total.toStringAsFixed(0)} $currencySymbol',
                                      style: NeoBrutalistTheme.titleMedium,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                        if (_paymentOption == 'partial') ...[
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _paidAmountController,
                            style: NeoBrutalistTheme.bodyLarge,
                            decoration: _neoInputDecoration(l10n.t('paidAmount')).copyWith(
                              prefixText: '$currencySymbol ',
                            ),
                            keyboardType: TextInputType.number,
                            validator: (val) {
                              if (_paymentOption == 'partial') {
                                if (val == null || val.trim().isEmpty) {
                                  return l10n.t('uxPaymentAmountRequired');
                                }
                                final amt = double.tryParse(val);
                                if (amt == null || amt <= 0) {
                                  return l10n.t('uxPaymentAmountInvalid');
                                }
                                final totalVal = double.tryParse(_priceController.text) ?? 0.0;
                                if (amt > totalVal) {
                                  return l10n.t('uxPaymentExceedsTotal');
                                }
                              }
                              return null;
                            },
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // === PAYMENTS SECTION (only for edit) ===
              if (widget.bookingId != null) ...[
                NeoCard(
                  color: NeoBrutalistTheme.white,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(l10n.upper('payments'),
                              style: NeoBrutalistTheme.labelLarge),
                          GestureDetector(
                            onTap: _showAddPaymentDialog,
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: NeoBrutalistTheme.cardDecoration(
                                  NeoBrutalistTheme.green),
                              child: const Icon(Icons.add_card_rounded,
                                  color: NeoBrutalistTheme.white, size: 18),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_payments.isEmpty)
                        Text(l10n.t('noPaymentsYet'),
                            style: NeoBrutalistTheme.bodyMedium
                                .copyWith(color: NeoBrutalistTheme.grey))
                      else
                        ..._payments.map((p) => Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: NeoBrutalistTheme.cream,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: NeoBrutalistTheme.black, width: 1),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                          '${p.amount.toStringAsFixed(0)} $currencySymbol',
                                          style: NeoBrutalistTheme.titleMedium),
                                      Row(
                                        children: [
                                          Icon(
                                            _paymentMethodIcon(p.method),
                                            size: 14,
                                            color:
                                                _paymentMethodColor(p.method),
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            '${_paymentMethodLabel(p.method, l10n)} • ${DateFormat.yMMMd(l10n.locale.languageCode).format(p.date)}',
                                            style: NeoBrutalistTheme.bodyMedium
                                                .copyWith(
                                                    color:
                                                        NeoBrutalistTheme.grey),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  GestureDetector(
                                    onTap: () => _deletePayment(p.id),
                                    child: const Icon(Icons.delete_rounded,
                                        color: NeoBrutalistTheme.red, size: 20),
                                  ),
                                ],
                              ),
                            )),
                      const SizedBox(height: 8),
                      // Balance Summary
                      Builder(
                        builder: (context) {
                          final total =
                              double.tryParse(_priceController.text) ?? 0.0;
                          final paid =
                              bookingIncomeTotal(_payments);
                          final balance = max(0.0, total - paid);
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: balance > 0
                                  ? NeoBrutalistTheme.red
                                  : NeoBrutalistTheme.green,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                  color: NeoBrutalistTheme.black, width: 2),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                    '${l10n.t('paid')}: ${paid.toStringAsFixed(2)} $currencySymbol',
                                    style: NeoBrutalistTheme.bodyMedium
                                        .copyWith(
                                            color: NeoBrutalistTheme.white)),
                                Text(
                                  '${l10n.t('remaining')}: ${balance.toStringAsFixed(2)} $currencySymbol',
                                  style: NeoBrutalistTheme.titleMedium
                                      .copyWith(color: NeoBrutalistTheme.white),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      Builder(
                        builder: (anchor) => TextButton.icon(
                          icon: const Icon(Icons.ios_share),
                          label: Text(l10n.t('sharePaymentReminder')),
                          onPressed: () => _shareSavedPaymentReminder(anchor),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // === SAVE BUTTON ===
              GestureDetector(
                onTap: _isLoading ? null : _submit,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: NeoBrutalistTheme.cardDecoration(
                    _isLoading
                        ? NeoBrutalistTheme.grey
                        : NeoBrutalistTheme.green,
                  ),
                  child: Center(
                    child: _isLoading
                        ? const CircularProgressIndicator(
                            color: NeoBrutalistTheme.white)
                        : Text(
                            widget.bookingId != null
                                ? l10n.upper('update')
                                : l10n.upper('createBooking'),
                            style: NeoBrutalistTheme.titleMedium
                                .copyWith(color: NeoBrutalistTheme.white),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 100),
            ],
          ),
        ),
      );
  }

  String _statusLabel(BookingStatus status, AppLocalizations l10n) {
    if (status.name == 'reserved') return l10n.t('reserved');
    if (status.name == 'checkedIn') return l10n.t('checkedIn');
    if (status.name == 'checkedOut') return l10n.t('checkedOut');
    if (status.name == 'cancelled') return l10n.t('cancelled');
    return l10n.t('reserved');
  }

  String _paymentMethodLabel(String method, AppLocalizations l10n) {
    switch (method) {
      case 'cash':
        return l10n.t('cash');
      case 'card':
        return l10n.t('card');
      case 'transfer':
        return l10n.t('bankTransfer');
      default:
        return method;
    }
  }

  IconData _paymentMethodIcon(String method) {
    switch (method) {
      case 'cash':
        return Icons.money_rounded;
      case 'card':
        return Icons.credit_card_rounded;
      case 'transfer':
        return Icons.account_balance_rounded;
      default:
        return Icons.payments_rounded;
    }
  }

  Color _paymentMethodColor(String method) {
    switch (method) {
      case 'cash':
        return NeoBrutalistTheme.green;
      case 'card':
        return NeoBrutalistTheme.blue;
      case 'transfer':
        return NeoBrutalistTheme.purple;
      default:
        return NeoBrutalistTheme.grey;
    }
  }

  Future<void> _shareSavedPaymentReminder(BuildContext anchor) async {
    final user = ref.read(appStateProvider).user;
    if (user == null) return;
    try {
      final service = ref.read(boutiFlowServiceProvider);
      final bookings = await service.fetchBookings(user.hotelId);
      final booking = bookings.firstWhereOrNull((item) => item.id == widget.bookingId);
      if (booking == null || !anchor.mounted) return;
      final payments = await service.fetchPayments(booking.id);
      if (!anchor.mounted) return;
      final balance = outstandingBookingBalance(booking, payments);
      if (balance > 0) {
        await sharePaymentReminder(anchor, booking, balance, user.currency);
      } else {
        ScaffoldMessenger.of(anchor).showSnackBar(
          SnackBar(content: Text(anchor.l10n.t('noOutstandingPayments'))),
        );
      }
    } catch (_) {
      if (anchor.mounted) {
        ScaffoldMessenger.of(anchor).showSnackBar(
          SnackBar(content: Text(anchor.l10n.t('errorLoadingFinancialData'))),
        );
      }
    }
  }

  Future<void> _showAddPaymentDialog() async {
    final l10n = context.l10n;
    final amountController = TextEditingController();
    String selectedMethod = 'cash';
    final currencySymbol =
        getCurrencySymbol(ref.read(appStateProvider).user?.currency ?? 'EUR');

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: NeoBrutalistTheme.cream,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
          ),
          title: Text(l10n.upper('paymentAddTitle'),
              style: NeoBrutalistTheme.titleLarge),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: amountController,
                style: NeoBrutalistTheme.bodyLarge,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: l10n.t('amount'),
                  labelStyle: NeoBrutalistTheme.bodyMedium,
                  prefixText: '$currencySymbol ',
                  filled: true,
                  fillColor: NeoBrutalistTheme.white,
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
              Text(l10n.t('paymentMethodLabel'),
                  style: NeoBrutalistTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _PaymentMethodChip(
                    label: l10n.t('cash'),
                    icon: Icons.money_rounded,
                    isSelected: selectedMethod == 'cash',
                    color: NeoBrutalistTheme.green,
                    onTap: () {
                      FocusScope.of(context).unfocus();
                      setDialogState(() => selectedMethod = 'cash');
                    },
                  ),
                  _PaymentMethodChip(
                    label: l10n.t('card'),
                    icon: Icons.credit_card_rounded,
                    isSelected: selectedMethod == 'card',
                    color: NeoBrutalistTheme.blue,
                    onTap: () {
                      FocusScope.of(context).unfocus();
                      setDialogState(() => selectedMethod = 'card');
                    },
                  ),
                  _PaymentMethodChip(
                    label: l10n.t('bankTransfer'),
                    icon: Icons.account_balance_rounded,
                    isSelected: selectedMethod == 'transfer',
                    color: NeoBrutalistTheme.purple,
                    onTap: () {
                      FocusScope.of(context).unfocus();
                      setDialogState(() => selectedMethod = 'transfer');
                    },
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.upper('cancel'),
                  style: NeoBrutalistTheme.labelLarge
                      .copyWith(color: NeoBrutalistTheme.grey)),
            ),
            GestureDetector(
              onTap: () async {
                final amount = double.tryParse(amountController.text);
                if (amount != null && widget.bookingId != null) {
                  await ref.read(boutiFlowServiceProvider).createPayment(
                        bookingId: widget.bookingId!,
                        amount: amount,
                        date: DateTime.now(),
                        method: selectedMethod,
                        type: 'payment',
                      );

                  if (mounted) {
                    Navigator.pop(ctx);
                    _loadPayments();
                  }
                }
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                decoration:
                    NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.green),
                child: Text(l10n.upper('add'),
                    style: NeoBrutalistTheme.labelLarge
                        .copyWith(color: NeoBrutalistTheme.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deletePayment(String id) async {
    await ref.read(boutiFlowServiceProvider).deletePayment(id);
    _loadPayments();
  }

  void _showPdfOptions(BuildContext context, AppLocalizations l10n) {
    showModalBottomSheet(
      context: context,
      builder: (context) => PremiumGate(
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.receipt),
                title: Text(l10n.t('invoice')),
                onTap: () async {
                  context.pop();
                  await _generatePdf(true, l10n);
                },
              ),
              ListTile(
                leading: const Icon(Icons.confirmation_number),
                title: Text(l10n.t('bookingConfirmation')),
                onTap: () async {
                  context.pop();
                  await _generatePdf(false, l10n);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _generatePdf(bool isInvoice, AppLocalizations l10n) async {
    setState(() => _isLoading = true);
    try {
      final bookings = await ref.read(bookingsProvider.future);
      final booking = bookings.firstWhere((b) => b.id == widget.bookingId);
      // Need hotel profile for PDF
      // Assuming we can get it from a provider or service.
      // For now, let's create a dummy one or fetch if available.
      // Ideally, we should have a userProvider.
      // Let's fetch via service for now.
      // Wait, we don't have a direct fetchUser method exposed easily here without auth provider.
      // Let's assume a default profile if not found or fetch from settings provider if exists.

      // Quick fix: Fetch user from service (we need to add fetchUser to service or use existing)
      // The service has `currentUser` getter if we implemented it? No.
      // Let's use a hardcoded one for now or try to fetch.
      // Actually, `boutiFlowServiceProvider` has `db`. We can query users.
      final db = ref.read(boutiFlowServiceProvider).db;
      final userRow = await db.select(db.users).getSingleOrNull();

      final hotelProfile = UserProfile(
        hotelId: userRow?.hotelId ?? '',
        // Never print placeholder/social-login addresses on an invoice.
        email: invoiceContactEmail([
          userRow?.email,
          ref.read(appStateProvider).user?.email,
        ]),
        displayName: 'Owner',
        hotelName: (await db.select(db.hotels).getSingleOrNull())?.name ??
            l10n.t('appName'),
        languageCode: 'en',
        plan: PlanType.free, // Doesn't matter here
        currency:
            (await db.select(db.hotels).getSingleOrNull())?.currency ?? 'EUR',
      );

      final pdfService = PdfService();
      if (isInvoice) {
        final rsOrdersRaw = await (db.select(db.roomServiceOrders)
              ..where((t) =>
                  t.roomId.equals(booking.room.id) &
                  t.createdAt.isBiggerOrEqualValue(booking.checkIn) &
                  t.createdAt.isSmallerOrEqualValue(booking.checkOut) &
                  t.status.equals('delivered')))
            .get();

        final rsOrders = rsOrdersRaw.map((o) => RoomServiceOrder(
          id: o.id,
          hotelId: o.hotelId,
          roomId: o.roomId,
          itemName: o.itemName,
          quantity: o.quantity,
          price: o.price,
          notes: o.notes,
          status: RoomServiceStatus.delivered,
          createdAt: o.createdAt,
        )).toList();

        final paymentsRaw = await (db.select(db.payments)
              ..where((t) => t.bookingId.equals(booking.id)))
            .get();

        final payments = paymentsRaw.map((p) => Payment(
          id: p.id,
          bookingId: p.bookingId,
          amount: p.amount,
          date: p.date,
          method: p.method,
          type: p.type,
          notes: p.notes,
          updatedAt: p.updatedAt,
        )).toList();

        await pdfService.generateInvoice(booking, hotelProfile, l10n, rsOrders, payments: payments);
      } else {
        await pdfService.generateConfirmation(booking, hotelProfile, l10n);
      }

      // Notify ReviewService
      ReviewService.instance.notifyPdfExported();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.tf('errorGeneratingPdf', {'error': e}))),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _buildFuelChip(BuildContext context, AppLocalizations l10n, String value, String label, bool isDelivery) {
    final selectedValue = isDelivery ? _fuelLevel : _fuelLevelReturn;
    final isSelected = selectedValue == value;
    final color = isSelected ? NeoBrutalistTheme.blue : NeoBrutalistTheme.white;
    final textColor = isSelected ? NeoBrutalistTheme.white : NeoBrutalistTheme.black;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            if (isDelivery) {
              _fuelLevel = value;
            } else {
              _fuelLevelReturn = value;
            }
          });
        },
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: NeoBrutalistTheme.black, width: 2),
            boxShadow: isSelected
                ? []
                : const [
                    BoxShadow(
                      color: NeoBrutalistTheme.black,
                      offset: Offset(2, 2),
                      blurRadius: 0,
                    ),
                  ],
          ),
          child: Center(
            child: Text(
              label,
              style: NeoBrutalistTheme.labelLarge.copyWith(color: textColor, fontSize: 12),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFuelChipDialog(AppLocalizations l10n, String value, String label, String selectedValue, ValueChanged<String> onTap) {
    final isSelected = selectedValue == value;
    final color = isSelected ? NeoBrutalistTheme.blue : NeoBrutalistTheme.white;
    final textColor = isSelected ? NeoBrutalistTheme.white : NeoBrutalistTheme.black;

    return Expanded(
      child: GestureDetector(
        onTap: () => onTap(value),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: NeoBrutalistTheme.black, width: 2),
            boxShadow: isSelected
                ? []
                : const [
                    BoxShadow(
                      color: NeoBrutalistTheme.black,
                      offset: Offset(2, 2),
                      blurRadius: 0,
                    ),
                  ],
          ),
          child: Center(
            child: Text(
              label,
              style: NeoBrutalistTheme.labelLarge.copyWith(color: textColor, fontSize: 10),
            ),
          ),
        ),
      ),
    );
  }
}

final futureGuestsProvider = guestsProvider;

class _PaymentMethodChip extends StatelessWidget {
  const _PaymentMethodChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 96,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Ink(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: isSelected ? color : NeoBrutalistTheme.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: NeoBrutalistTheme.black,
                width: isSelected ? 3 : 2,
              ),
              boxShadow:
                  isSelected ? NeoBrutalistTheme.brutalistShadowSmall : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon,
                    color: isSelected ? NeoBrutalistTheme.white : color,
                    size: 20),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: NeoBrutalistTheme.labelLarge.copyWith(
                    fontSize: 10,
                    color: isSelected
                        ? NeoBrutalistTheme.white
                        : NeoBrutalistTheme.black,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
