import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/services/ocr_scanner_service.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import 'data/models/guest_model.dart';
import 'guest_birth_date_picker.dart';
import 'presentation/providers/guest_providers.dart';
import '../../providers/booking_providers.dart';
import '../../core/models/entities.dart';

class GuestsPage extends ConsumerStatefulWidget {
  const GuestsPage({super.key});

  @override
  ConsumerState<GuestsPage> createState() => _GuestsPageState();
}

class _GuestsPageState extends ConsumerState<GuestsPage> {
  final _searchController = TextEditingController();
  String _searchQuery = '';

  String _flagForLanguage(String code) {
    switch (code) {
      case 'tr':
        return '🇹🇷';
      case 'de':
        return '🇩🇪';
      case 'ru':
        return '🇷🇺';
      case 'fr':
        return '🇫🇷';
      case 'es':
        return '🇪🇸';
      case 'uk':
        return '🇺🇦';
      default:
        return '🇬🇧';
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final guestsAsync = ref.watch(guestListProvider);
    final hasGuests = guestsAsync.value?.isNotEmpty ?? false;

    return Scaffold(
      backgroundColor: NeoBrutalistTheme.cream,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // === HEADER ===
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      l10n.t('guests'),
                      style: NeoBrutalistTheme.headlineLarge,
                    ),
                  ),
                  if (hasGuests)
                    IconButton(
                      tooltip: l10n.t('addGuest'),
                      style: IconButton.styleFrom(
                        backgroundColor: NeoBrutalistTheme.purple
                            .withValues(alpha: 0.12),
                        foregroundColor: NeoBrutalistTheme.purple,
                        minimumSize: const Size(44, 44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: () => _showAddGuestDialog(context),
                      icon: const Icon(Icons.add_rounded),
                    ),
                ],
              ),
            ),

            // === SEARCH BAR ===
            if (hasGuests) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Container(
                  decoration: BoxDecoration(
                    color: NeoBrutalistTheme.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE4DED2)),
                  ),
                  child: TextField(
                    controller: _searchController,
                    style: NeoBrutalistTheme.bodyLarge,
                    decoration: InputDecoration(
                      hintText: l10n.t('searchGuests'),
                      hintStyle: NeoBrutalistTheme.bodyMedium
                          .copyWith(color: NeoBrutalistTheme.grey),
                      prefixIcon:
                          const Icon(Icons.search, color: NeoBrutalistTheme.grey),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear,
                                  color: NeoBrutalistTheme.grey),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                    ),
                    onChanged: (value) =>
                        setState(() => _searchQuery = value.toLowerCase()),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // === GUESTS LIST ===
            Expanded(
              child: guestsAsync.when(
                data: (guests) {
                  if (guests.isEmpty) {
                    return CustomScrollView(
                      slivers: [
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
                            child: Align(
                              alignment: const Alignment(0, -0.28),
                              child: _FirstGuestEmptyState(
                                onAdd: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                  _showAddGuestDialog(context);
                                },
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  }

                  // Filter guests by search query
                  final filteredGuests = _searchQuery.isEmpty
                      ? guests
                      : guests
                          .where((g) =>
                              g.fullName.toLowerCase().contains(_searchQuery) ||
                              (g.phone?.toLowerCase().contains(_searchQuery) ??
                                  false) ||
                              (g.email?.toLowerCase().contains(_searchQuery) ??
                                  false))
                          .toList();

                  if (filteredGuests.isEmpty) {
                    return ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        Text(
                          l10n.t('noSearchResults'),
                          style: NeoBrutalistTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.t('tryDifferentSearch'),
                          style: NeoBrutalistTheme.bodyMedium
                              .copyWith(color: NeoBrutalistTheme.grey),
                        ),
                      ],
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    itemCount: filteredGuests.length,
                    itemBuilder: (context, index) {
                      final guest = filteredGuests[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Dismissible(
                          key: Key(guest.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            decoration: BoxDecoration(
                              color: NeoBrutalistTheme.red,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Icon(Icons.delete_rounded,
                                color: NeoBrutalistTheme.white, size: 28),
                          ),
                          confirmDismiss: (direction) =>
                              _confirmDelete(context, guest),
                          onDismissed: (direction) {
                            ref
                                .read(guestControllerProvider.notifier)
                                .deleteGuest(guest.id);
                          },
                          child: _GuestCard(
                            guest: guest,
                            l10n: l10n,
                            onTap: () => _showGuestDetailsBottomSheet(context, guest),
                          ),
                        ),
                      );
                    },
                  );
                },
                loading: () => Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const CircularProgressIndicator(
                        color: NeoBrutalistTheme.black,
                        strokeWidth: 4,
                      ),
                      const SizedBox(height: 16),
                      Text(l10n.t('loading'),
                          style: NeoBrutalistTheme.titleMedium),
                    ],
                  ),
                ),
                error: (e, _) => Center(
                  child: NeoCard(
                    color: NeoBrutalistTheme.red,
                    child: Text(
                      l10n.tf('errorWithMessage', {'error': e}),
                      style: NeoBrutalistTheme.bodyLargeWhite,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirmDelete(BuildContext context, GuestModel guest) async {
    final l10n = context.l10n;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: NeoBrutalistTheme.cream,
            title: Text(l10n.t('deleteGuestTitle'),
                style: NeoBrutalistTheme.titleLarge),
            content: Text(
                l10n.tf('deleteGuestConfirmation', {'name': guest.fullName})),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.t('cancel')),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: NeoBrutalistTheme.red,
                  foregroundColor: NeoBrutalistTheme.white,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l10n.upper('delete')),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _showAddGuestDialog(BuildContext context) {
    final l10n = context.l10n;
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final nationalIdController = TextEditingController();
    String selectedLanguage = 'tr';
    DateTime? birthDate;
    String? gender;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: NeoBrutalistTheme.cream,
          title: Text(l10n.t('addGuest'), style: NeoBrutalistTheme.titleLarge),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Name field with OCR icon
                GestureDetector(
                  onTap: () async {
                    final scanResult = await OcrScannerService.scanIdCard(context);
                    if (context.mounted && scanResult != null) {
                      setDialogState(() {
                        if (scanResult.name.isNotEmpty) {
                          nameController.text = scanResult.name;
                        }
                        if (scanResult.phone != null) {
                          phoneController.text = scanResult.phone!;
                        }
                        if (scanResult.nationalId != null) {
                          nationalIdController.text = scanResult.nationalId!;
                        }
                        if (scanResult.birthDate != null) {
                          birthDate = scanResult.birthDate;
                        }
                        if (scanResult.gender != null) {
                          gender = scanResult.gender;
                        }
                      });
                    }
                  },
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                    decoration: NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.purple),
                    child: Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.camera_alt_rounded, color: NeoBrutalistTheme.white),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              _ocrButtonText(l10n.locale.languageCode),
                              textAlign: TextAlign.center,
                              style: NeoBrutalistTheme.labelLarge
                                  .copyWith(color: NeoBrutalistTheme.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                TextField(
                  controller: nameController,
                  style: NeoBrutalistTheme.bodyLarge,
                  decoration: InputDecoration(
                    labelText: '${l10n.t('name')} *',
                    labelStyle: NeoBrutalistTheme.bodyMedium,
                    filled: true,
                    fillColor: NeoBrutalistTheme.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                          color: NeoBrutalistTheme.black, width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: phoneController,
                  style: NeoBrutalistTheme.bodyLarge,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: l10n.t('phone'),
                    labelStyle: NeoBrutalistTheme.bodyMedium,
                    filled: true,
                    fillColor: NeoBrutalistTheme.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                          color: NeoBrutalistTheme.black, width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: nationalIdController,
                  style: NeoBrutalistTheme.bodyLarge,
                  decoration: InputDecoration(
                    labelText: l10n.t('nationalIdPassport'),
                    labelStyle: NeoBrutalistTheme.bodyMedium,
                    filled: true,
                    fillColor: NeoBrutalistTheme.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                          color: NeoBrutalistTheme.black, width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // Date of Birth DatePicker
                GestureDetector(
                  onTap: () async {
                    final picked = await showGuestBirthDatePicker(
                      context,
                      birthDate,
                    );
                    if (picked != null) {
                      setDialogState(() {
                        birthDate = picked;
                      });
                    }
                  },
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: l10n.t('birthDate'),
                      labelStyle: NeoBrutalistTheme.bodyMedium,
                      filled: true,
                      fillColor: NeoBrutalistTheme.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(
                            color: NeoBrutalistTheme.black, width: 2),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          birthDate == null
                              ? ''
                              : MaterialLocalizations.of(context)
                                  .formatCompactDate(birthDate!),
                          style: NeoBrutalistTheme.bodyLarge,
                        ),
                        const Icon(Icons.calendar_today_rounded, color: NeoBrutalistTheme.black, size: 20),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // Gender Selector Dropdown
                DropdownButtonFormField<String?>(
                  value: gender,
                  dropdownColor: NeoBrutalistTheme.white,
                  style: NeoBrutalistTheme.bodyLarge,
                  isExpanded: true,
                  icon: const Icon(Icons.arrow_drop_down_rounded, color: NeoBrutalistTheme.black, size: 28),
                  decoration: InputDecoration(
                    labelText: l10n.t('gender'),
                    labelStyle: NeoBrutalistTheme.bodyMedium,
                    filled: true,
                    fillColor: NeoBrutalistTheme.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                          color: NeoBrutalistTheme.black, width: 2),
                    ),
                  ),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(l10n.t('selectGender')),
                    ),
                    DropdownMenuItem<String?>(
                      value: 'male',
                      child: Text(l10n.t('genderMale')),
                    ),
                    DropdownMenuItem<String?>(
                      value: 'female',
                      child: Text(l10n.t('genderFemale')),
                    ),
                    DropdownMenuItem<String?>(
                      value: 'other',
                      child: Text(l10n.t('genderOther')),
                    ),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => gender = value),
                ),
                const SizedBox(height: 16),
                // Language dropdown
                DropdownButtonFormField<String>(
                  value: selectedLanguage,
                  dropdownColor: NeoBrutalistTheme.white,
                  style: NeoBrutalistTheme.bodyLarge,
                  isExpanded: true,
                  icon: const Icon(Icons.arrow_drop_down_rounded, color: NeoBrutalistTheme.black, size: 28),
                  decoration: InputDecoration(
                    labelText: l10n.t('language'),
                    labelStyle: NeoBrutalistTheme.bodyMedium,
                    filled: true,
                    fillColor: NeoBrutalistTheme.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                          color: NeoBrutalistTheme.black, width: 2),
                    ),
                  ),
                  items: supportedLanguageCodes.map((code) {
                    return DropdownMenuItem(
                      value: code,
                      child: Text(
                          '${_flagForLanguage(code)} ${AppLocalizations.languageLabel(code)}'),
                    );
                  }).toList(),
                  onChanged: (value) =>
                      setDialogState(() => selectedLanguage = value!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.t('cancel')),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: NeoBrutalistTheme.green,
                foregroundColor: NeoBrutalistTheme.white,
              ),
              onPressed: () async {
                final name = nameController.text.trim();
                if (name.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.t('nameRequired'))),
                  );
                  return;
                }

                await ref.read(guestControllerProvider.notifier).addGuest(
                      fullName: name,
                      phone: phoneController.text.trim().isEmpty
                          ? null
                          : phoneController.text.trim(),
                      nationalId: nationalIdController.text.trim().isEmpty
                          ? null
                          : nationalIdController.text.trim(),
                      languageCode: selectedLanguage,
                      birthDate: birthDate,
                      gender: gender,
                    );

                if (context.mounted) Navigator.pop(ctx);
              },
              child: Text(l10n.upper('save')),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditGuestDialog(BuildContext context, GuestModel guest) {
    final l10n = context.l10n;
    final nameController = TextEditingController(text: guest.fullName);
    final phoneController = TextEditingController(text: guest.phone ?? '');
    final nationalIdController =
        TextEditingController(text: guest.nationalId ?? '');
    String selectedLanguage = guest.languageCode;
    DateTime? birthDate = guest.birthDate;
    String? gender = guest.gender;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: NeoBrutalistTheme.cream,
          title: Text(l10n.t('editGuest'), style: NeoBrutalistTheme.titleLarge),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  style: NeoBrutalistTheme.bodyLarge,
                  decoration: InputDecoration(
                    labelText: '${l10n.t('name')} *',
                    labelStyle: NeoBrutalistTheme.bodyMedium,
                    filled: true,
                    fillColor: NeoBrutalistTheme.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                          color: NeoBrutalistTheme.black, width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: phoneController,
                  style: NeoBrutalistTheme.bodyLarge,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: l10n.t('phone'),
                    labelStyle: NeoBrutalistTheme.bodyMedium,
                    filled: true,
                    fillColor: NeoBrutalistTheme.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                          color: NeoBrutalistTheme.black, width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: nationalIdController,
                  style: NeoBrutalistTheme.bodyLarge,
                  decoration: InputDecoration(
                    labelText: l10n.t('nationalIdPassport'),
                    labelStyle: NeoBrutalistTheme.bodyMedium,
                    filled: true,
                    fillColor: NeoBrutalistTheme.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                          color: NeoBrutalistTheme.black, width: 2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // Date of Birth DatePicker
                GestureDetector(
                  onTap: () async {
                    final picked = await showGuestBirthDatePicker(
                      context,
                      birthDate,
                    );
                    if (picked != null) {
                      setDialogState(() {
                        birthDate = picked;
                      });
                    }
                  },
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: l10n.t('birthDate'),
                      labelStyle: NeoBrutalistTheme.bodyMedium,
                      filled: true,
                      fillColor: NeoBrutalistTheme.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(
                            color: NeoBrutalistTheme.black, width: 2),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          birthDate == null
                              ? ''
                              : MaterialLocalizations.of(context)
                                  .formatCompactDate(birthDate!),
                          style: NeoBrutalistTheme.bodyLarge,
                        ),
                        const Icon(Icons.calendar_today_rounded, color: NeoBrutalistTheme.black, size: 20),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // Gender Selector Dropdown
                DropdownButtonFormField<String?>(
                  value: gender,
                  dropdownColor: NeoBrutalistTheme.white,
                  style: NeoBrutalistTheme.bodyLarge,
                  isExpanded: true,
                  icon: const Icon(Icons.arrow_drop_down_rounded, color: NeoBrutalistTheme.black, size: 28),
                  decoration: InputDecoration(
                    labelText: l10n.t('gender'),
                    labelStyle: NeoBrutalistTheme.bodyMedium,
                    filled: true,
                    fillColor: NeoBrutalistTheme.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                          color: NeoBrutalistTheme.black, width: 2),
                    ),
                  ),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(l10n.t('selectGender')),
                    ),
                    DropdownMenuItem<String?>(
                      value: 'male',
                      child: Text(l10n.t('genderMale')),
                    ),
                    DropdownMenuItem<String?>(
                      value: 'female',
                      child: Text(l10n.t('genderFemale')),
                    ),
                    DropdownMenuItem<String?>(
                      value: 'other',
                      child: Text(l10n.t('genderOther')),
                    ),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => gender = value),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: selectedLanguage,
                  dropdownColor: NeoBrutalistTheme.white,
                  style: NeoBrutalistTheme.bodyLarge,
                  isExpanded: true,
                  icon: const Icon(Icons.arrow_drop_down_rounded, color: NeoBrutalistTheme.black, size: 28),
                  decoration: InputDecoration(
                    labelText: l10n.t('language'),
                    labelStyle: NeoBrutalistTheme.bodyMedium,
                    filled: true,
                    fillColor: NeoBrutalistTheme.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                          color: NeoBrutalistTheme.black, width: 2),
                    ),
                  ),
                  items: supportedLanguageCodes.map((code) {
                    return DropdownMenuItem(
                      value: code,
                      child: Text(
                          '${_flagForLanguage(code)} ${AppLocalizations.languageLabel(code)}'),
                    );
                  }).toList(),
                  onChanged: (value) =>
                      setDialogState(() => selectedLanguage = value!),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.t('cancel')),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: NeoBrutalistTheme.green,
                foregroundColor: NeoBrutalistTheme.white,
              ),
              onPressed: () async {
                final name = nameController.text.trim();
                if (name.isEmpty) return;

                final updatedGuest = guest.copyWith(
                  fullName: name,
                  phone: phoneController.text.trim().isEmpty
                      ? null
                      : phoneController.text.trim(),
                  nationalId: nationalIdController.text.trim().isEmpty
                      ? null
                      : nationalIdController.text.trim(),
                  languageCode: selectedLanguage,
                  birthDate: birthDate,
                  gender: gender,
                );

                await ref
                    .read(guestControllerProvider.notifier)
                    .updateGuest(updatedGuest);

                if (context.mounted) Navigator.pop(ctx);
              },
              child: Text(l10n.upper('update')),
            ),
          ],
        ),
      ),
    );
  }

  void _showGuestDetailsBottomSheet(BuildContext context, GuestModel guest) {
    showModalBottomSheet(
      context: context,
      backgroundColor: NeoBrutalistTheme.cream,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        side: BorderSide(color: NeoBrutalistTheme.black, width: 3),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (context, scrollController) {
            return _GuestDetailsContent(
              guest: guest,
              scrollController: scrollController,
              onEdit: () {
                Navigator.pop(context);
                _showEditGuestDialog(context, guest);
              },
              onDelete: () async {
                Navigator.pop(context);
                final confirm = await _confirmDelete(context, guest);
                if (confirm) {
                  ref.read(guestControllerProvider.notifier).deleteGuest(guest.id);
                }
              },
            );
          },
        );
      },
    );
  }
}

class _FirstGuestEmptyState extends StatelessWidget {
  const _FirstGuestEmptyState({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 344),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: SizedBox(
              width: 148,
              height: 148,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 102,
                    height: 102,
                    decoration: BoxDecoration(
                      color: NeoBrutalistTheme.yellow,
                      border: Border.all(color: NeoBrutalistTheme.black, width: 2.5),
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: NeoBrutalistTheme.brutalistShadowSmall,
                    ),
                    child: const Icon(
                      Icons.group_rounded,
                      color: NeoBrutalistTheme.black,
                      size: 48,
                    ),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 12,
                    child: Container(
                      width: 43,
                      height: 43,
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: NeoBrutalistTheme.white,
                        border: Border.all(color: NeoBrutalistTheme.black, width: 2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: const Image(
                          image: AssetImage('assets/app_icon.png'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text(
            l10n.t('addFirstGuest'),
            textAlign: TextAlign.center,
            style: NeoBrutalistTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.t('firstGuestDescription'),
            textAlign: TextAlign.center,
            style: NeoBrutalistTheme.bodyMedium.copyWith(
              color: const Color(0xFF575165),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 22),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: NeoBrutalistTheme.yellow,
              foregroundColor: NeoBrutalistTheme.black,
              minimumSize: const Size(208, 50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: Color(0xFFC79925)),
              ),
            ),
            onPressed: onAdd,
            icon: const Icon(Icons.person_add_rounded, size: 18),
            label: Text(
              l10n.t('addGuest'),
              style: NeoBrutalistTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}

class _GuestCard extends StatelessWidget {
  const _GuestCard({
    required this.guest,
    required this.l10n,
    required this.onTap,
  });

  final GuestModel guest;
  final AppLocalizations l10n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = guest.fullName.trim();
    final phone = guest.phone?.trim() ?? '';
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: Color(0xFFE4DED2)),
    );
    return Material(
      color: NeoBrutalistTheme.white,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: NeoBrutalistTheme.purple.withValues(alpha: 0.12),
                child: Text(
                  name.isEmpty ? '?' : l10n.upperText(name.characters.first),
                  style: NeoBrutalistTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      guest.fullName,
                      style: NeoBrutalistTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (phone.isNotEmpty)
                      Text(
                        phone,
                        style: NeoBrutalistTheme.bodyMedium
                            .copyWith(color: NeoBrutalistTheme.grey),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              if (guest.isBlacklisted)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    color: NeoBrutalistTheme.red,
                    size: 18,
                  ),
                ),
              if (phone.isNotEmpty)
                IconButton(
                  tooltip: l10n.t('whatsapp'),
                  onPressed: () => _openWhatsApp(phone),
                  icon: const Icon(
                    Icons.chat_outlined,
                    color: NeoBrutalistTheme.grey,
                    size: 19,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openWhatsApp(String phone) async {
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final url = Uri.parse('https://wa.me/$cleanPhone');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }
}

class _GuestDetailsContent extends ConsumerWidget {
  final GuestModel guest;
  final ScrollController scrollController;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _GuestDetailsContent({
    required this.guest,
    required this.scrollController,
    required this.onEdit,
    required this.onDelete,
  });

  String _getFlagEmoji(String langCode) {
    switch (langCode) {
      case 'tr':
        return '🇹🇷';
      case 'en':
        return '🇬🇧';
      case 'de':
        return '🇩🇪';
      case 'ru':
        return '🇷🇺';
      case 'fr':
        return '🇫🇷';
      case 'es':
        return '🇪🇸';
      case 'uk':
        return '🇺🇦';
      default:
        return '🌍';
    }
  }

  String _historyLabel(String languageCode) {
    switch (languageCode) {
      case 'tr':
        return 'Rezervasyon Geçmişi';
      case 'de':
        return 'Buchungsverlauf';
      case 'ru':
        return 'История бронирований';
      case 'fr':
        return 'Historique des réservations';
      case 'es':
        return 'Historial de reservas';
      case 'uk':
        return 'Історія бронювань';
      default:
        return 'Booking History';
    }
  }

  String _noHistoryLabel(String languageCode) {
    switch (languageCode) {
      case 'tr':
        return 'Kayıtlı rezervasyon bulunmuyor.';
      case 'de':
        return 'Keine Buchungen vorhanden.';
      case 'ru':
        return 'Нет записей о бронировании.';
      case 'fr':
        return 'Aucune réservation enregistrée.';
      case 'es':
        return 'No hay reservas registradas.';
      case 'uk':
        return 'Бронювань ще немає.';
      default:
        return 'No bookings recorded.';
    }
  }

  String _dateLabel(String languageCode) {
    switch (languageCode) {
      case 'tr':
        return 'Tarih';
      case 'de':
        return 'Datum';
      case 'ru':
        return 'Дата';
      case 'fr':
        return 'Date';
      case 'es':
        return 'Fecha';
      case 'uk':
        return 'Дата';
      default:
        return 'Date';
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final bookingsAsync = ref.watch(bookingsProvider);

    final colors = [
      NeoBrutalistTheme.blue,
      NeoBrutalistTheme.red,
      NeoBrutalistTheme.green,
      NeoBrutalistTheme.purple,
      NeoBrutalistTheme.orange,
    ];
    final avatarColor = colors[guest.fullName.hashCode.abs() % colors.length];

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: Container(
            width: 40,
            height: 5,
            decoration: BoxDecoration(
              color: NeoBrutalistTheme.black.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        const SizedBox(height: 16),

        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: avatarColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: NeoBrutalistTheme.black, width: 3),
                    boxShadow: NeoBrutalistTheme.brutalistShadowSmall,
                  ),
                  child: Center(
                    child: Text(
                      guest.fullName.isNotEmpty ? guest.fullName[0].toUpperCase() : '?',
                      style: NeoBrutalistTheme.displayMedium.copyWith(
                        color: NeoBrutalistTheme.white,
                        fontSize: 32,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: NeoBrutalistTheme.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: NeoBrutalistTheme.black, width: 1.5),
                    ),
                    child: Text(
                      _getFlagEmoji(guest.languageCode),
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 16),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          guest.fullName,
                          style: NeoBrutalistTheme.headlineMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (guest.isBlacklisted)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: NeoBrutalistTheme.red,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: NeoBrutalistTheme.black, width: 1.5),
                          ),
                          child: const Text(
                            '⚠️ Blacklist',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (guest.phone != null && guest.phone!.isNotEmpty)
                    Row(
                      children: [
                        const Icon(Icons.phone, size: 16, color: NeoBrutalistTheme.grey),
                        const SizedBox(width: 6),
                        Text(
                          guest.phone!,
                          style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey),
                        ),
                      ],
                    ),
                  if (guest.nationalId != null && guest.nationalId!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        children: [
                          const Icon(Icons.badge, size: 16, color: NeoBrutalistTheme.grey),
                          const SizedBox(width: 6),
                          Text(
                            guest.nationalId!,
                            style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey),
                          ),
                        ],
                      ),
                    ),
                  if (guest.email != null && guest.email!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        children: [
                          const Icon(Icons.email, size: 16, color: NeoBrutalistTheme.grey),
                          const SizedBox(width: 6),
                          Text(
                            guest.email!,
                            style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey),
                          ),
                        ],
                      ),
                    ),
                  if (guest.birthDate != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        children: [
                          const Icon(Icons.cake, size: 16, color: NeoBrutalistTheme.grey),
                          const SizedBox(width: 6),
                          Text(
                            '${guest.birthDate!.day.toString().padLeft(2, '0')}.${guest.birthDate!.month.toString().padLeft(2, '0')}.${guest.birthDate!.year}',
                            style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey),
                          ),
                        ],
                      ),
                    ),
                  if (guest.gender != null && guest.gender!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        children: [
                          const Icon(Icons.wc, size: 16, color: NeoBrutalistTheme.grey),
                          const SizedBox(width: 6),
                          Text(
                            guest.gender == 'male'
                                ? l10n.t('genderMale')
                                : guest.gender == 'female'
                                    ? l10n.t('genderFemale')
                                    : l10n.t('genderOther'),
                            style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        if (guest.notes != null && guest.notes!.trim().isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: NeoBrutalistTheme.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: NeoBrutalistTheme.black, width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.t('notes'),
                  style: NeoBrutalistTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  guest.notes!,
                  style: NeoBrutalistTheme.bodyMedium,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],

        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: onEdit,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: NeoBrutalistTheme.buttonDecoration(NeoBrutalistTheme.yellow),
                  child: Center(
                    child: Text(
                      l10n.t('edit').toUpperCase(),
                      style: NeoBrutalistTheme.labelLarge,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                onTap: onDelete,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: NeoBrutalistTheme.buttonDecoration(NeoBrutalistTheme.red),
                  child: Center(
                    child: Text(
                      l10n.t('delete').toUpperCase(),
                      style: NeoBrutalistTheme.labelLarge.copyWith(color: NeoBrutalistTheme.white),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),

        Text(
          _historyLabel(l10n.locale.languageCode),
          style: NeoBrutalistTheme.titleLarge,
        ),
        const SizedBox(height: 12),

        bookingsAsync.when(
          data: (bookings) {
            final guestBookings = bookings.where((b) => b.guest.id == guest.id).toList();

            if (guestBookings.isEmpty) {
              return Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: NeoBrutalistTheme.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: NeoBrutalistTheme.black, width: 2),
                ),
                child: Center(
                  child: Text(
                    _noHistoryLabel(l10n.locale.languageCode),
                    style: NeoBrutalistTheme.bodyMedium.copyWith(color: NeoBrutalistTheme.grey),
                  ),
                ),
              );
            }

            return ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: guestBookings.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final booking = guestBookings[index];
                final checkInStr = DateFormat.yMMMd(l10n.locale.languageCode).format(booking.checkIn);
                final checkOutStr = DateFormat.yMMMd(l10n.locale.languageCode).format(booking.checkOut);

                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: NeoBrutalistTheme.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: NeoBrutalistTheme.black, width: 2),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            booking.room.name,
                            style: NeoBrutalistTheme.titleMedium,
                          ),
                          _BookingStatusBadge(status: booking.status, l10n: l10n),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${_dateLabel(l10n.locale.languageCode)}: $checkInStr - $checkOutStr',
                        style: NeoBrutalistTheme.bodyMedium,
                      ),
                      if (booking.priceTotal != null && booking.priceTotal! > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '${l10n.t('amount')}: ${booking.priceTotal!.toStringAsFixed(2)}',
                            style: NeoBrutalistTheme.bodyMedium.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          },
          loading: () => const Center(
            child: CircularProgressIndicator(color: NeoBrutalistTheme.black),
          ),
          error: (err, _) => Text(l10n.t('uxLoadFailed')),
        ),
      ],
    );
  }
}

class _BookingStatusBadge extends StatelessWidget {
  final BookingStatus status;
  final AppLocalizations l10n;

  const _BookingStatusBadge({required this.status, required this.l10n});

  @override
  Widget build(BuildContext context) {
    Color bg;
    String text;

    switch (status) {
      case BookingStatus.reserved:
        bg = NeoBrutalistTheme.yellow;
        text = l10n.t('reserved');
        break;
      case BookingStatus.checkedIn:
        bg = NeoBrutalistTheme.green;
        text = l10n.t('checkedIn');
        break;
      case BookingStatus.checkedOut:
        bg = NeoBrutalistTheme.blue;
        text = l10n.t('checkedOut');
        break;
      case BookingStatus.cancelled:
        bg = NeoBrutalistTheme.red;
        text = l10n.t('cancelled');
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: NeoBrutalistTheme.black, width: 1.5),
      ),
      child: Text(
        text,
        style: NeoBrutalistTheme.labelSmall.copyWith(
          color: status == BookingStatus.cancelled ? Colors.white : Colors.black,
          fontSize: 10,
        ),
      ),
    );
  }
}

String _ocrButtonText(String lang) {
  switch (lang) {
    case 'tr':
      return 'Kimlik Tara (OCR)';
    case 'de':
      return 'Ausweis scannen (OCR)';
    case 'ru':
      return 'Сканировать ID (OCR)';
    case 'fr':
      return 'Scanner ID (OCR)';
    case 'es':
      return 'Escanear ID (OCR)';
    case 'uk':
      return 'Сканувати документ (OCR)';
    default:
      return 'Scan ID (OCR)';
  }
}
