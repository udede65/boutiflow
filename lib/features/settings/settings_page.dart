import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:typed_data';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/localization/store_text.dart';
import '../../core/models/entities.dart';
import '../../state/app_state.dart';
import '../../services/providers.dart';
import '../../services/backup_service.dart';
import 'settings_dialogs.dart';
import 'settings_cloud_backup_upsell.dart';
import 'settings_cloud_restore_button.dart';
import '../../providers/booking_providers.dart';
import '../../core/services/plan_limits.dart';
import '../../core/widgets/upgrade_prompt.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import '../../services/notification_preferences.dart';
import '../../services/notification_service.dart';
import '../../core/services/ocr_preferences.dart';
import 'legal_page_links.dart';
import '../../core/services/review_service.dart';
import '../paywall/paywall_page.dart';
import 'room_types_page.dart';
import '../bookings/presentation/providers/room_providers.dart';
import '../bookings/presentation/providers/booking_providers.dart';
import '../../providers/repository_providers.dart';
import '../../providers/database_provider.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final appState = ref.watch(appStateProvider);
    final user = appState.user;

    if (user == null) {
      return const SizedBox.shrink();
    }

    final isPremium = PlanLimits.isPremium(user.plan);
    final lang = user.languageCode;

    String getSectionHeader(String lang, bool isPremium) {
      switch (lang) {
        case 'tr':
          return 'Üyelik Planı';
        case 'de':
          return 'Mitgliedschaft';
        case 'ru':
          return 'Тарифный план';
        case 'fr':
          return 'Abonnement';
        case 'es':
          return 'Plan de suscripción';
        case 'uk':
          return 'Тарифний план';
        default:
          return 'Membership Plan';
      }
    }

    String getUpgradeTitle(String lang, bool isPremium) {
      if (isPremium) {
        switch (lang) {
          case 'tr':
            return 'Premium Plan';
          case 'de':
            return 'Premium Plan';
          case 'ru':
            return 'Премиум тариф';
          case 'fr':
            return 'Plan Premium';
          case 'es':
            return 'Plan Premium';
          case 'uk':
            return 'План Premium';
          default:
            return 'Premium Plan';
        }
      } else {
        switch (lang) {
          case 'tr':
            return 'Ücretsiz Plan';
          case 'de':
            return 'Kostenloser Plan';
          case 'ru':
            return 'Бесплатный тариф';
          case 'fr':
            return 'Plan Gratuit';
          case 'es':
            return 'Plan Gratuito';
          case 'uk':
            return 'Безкоштовний план';
          default:
            return 'Free Plan';
        }
      }
    }

    String getUpgradeSubtitle(String lang, bool isPremium) {
      if (isPremium) {
        switch (lang) {
          case 'tr':
            return 'Tüm özellikler kilitsiz. Premium üyelik aktif!';
          case 'de':
            return 'Alle Funktionen freigeschaltet. Premium-Mitgliedschaft aktiv!';
          case 'ru':
            return 'Все функции разблокированы. Премиум active!';
          case 'fr':
            return 'Toutes les fonctionnalités débloquées. Abonnement Premium actif !';
          case 'es':
            return '¡Todas las funciones desbloqueadas. Suscripción Premium activa!';
          case 'uk':
            return 'Усі функції розблоковано. Підписка Premium активна!';
          default:
            return 'All features unlocked. Premium membership active!';
        }
      } else {
        switch (lang) {
          case 'tr':
            return 'Sınırsız oda, geniş takvim ve bulut yedekleme için yükseltin.';
          case 'de':
            return 'Upgrade auf Premium für unbegrenzte Zimmer, großen Kalender und Cloud-Backup.';
          case 'ru':
            return 'Перейдите на Premium для безлимитных комнат, большого календаря и резервного копирования.';
          case 'fr':
            return 'Passez à Premium pour des chambres illimitées, calendrier complet et sauvegarde cloud.';
          case 'es':
            return 'Mejore a Premium para habitaciones ilimitadas, calendario completo y copia de seguridad en la nube.';
          case 'uk':
            return 'Перейдіть на Premium: необмежена кількість номерів, розширений календар і хмарна резервна копія.';
          default:
            return 'Upgrade to Premium for unlimited rooms, wide calendar and cloud backup.';
        }
      }
    }

    String getUpgradeButtonText(String lang, bool isPremium) {
      if (isPremium) {
        switch (lang) {
          case 'tr':
            return 'Aktif';
          case 'de':
            return 'Aktiv';
          case 'ru':
            return 'Активен';
          case 'fr':
            return 'Actif';
          case 'es':
            return 'Activo';
          case 'uk':
            return 'Активний';
          default:
            return 'Active';
        }
      } else {
        switch (lang) {
          case 'tr':
            return 'Yükselt';
          case 'de':
            return 'Upgrade';
          case 'ru':
            return 'Перейти';
          case 'fr':
            return 'Passer';
          case 'es':
            return 'Mejorar';
          case 'uk':
            return 'Перейти';
          default:
            return 'Upgrade';
        }
      }
    }

    Future<void> saveAndSyncLogo(Uint8List bytes, String fileName) async {
      // 1. Save locally first
      final directory = await getApplicationDocumentsDirectory();
      final localPath =
          '${directory.path}/hotel_logo_${DateTime.now().millisecondsSinceEpoch}_$fileName';
      await File(localPath).writeAsBytes(bytes);

      // Write to local DB immediately so UI updates instantly
      final service = ref.read(boutiFlowServiceProvider);
      await service.updateHotelLogo(user.hotelId, localPath);

      // Update local state in AppState notifier
      final updatedUser = user.copyWith(logoUrl: localPath);
      ref.read(appStateProvider.notifier).updateUserProfile(updatedUser);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.t('secLogoUpdated'))),
        );
      }

      // 2. Upload to Supabase Storage in the background
      try {
        final syncService = ref.read(cloudSyncServiceProvider);
        final publicUrl =
            await syncService.uploadHotelLogo(user.hotelId, bytes, fileName);
        if (publicUrl != null) {
          // Update database with remote URL for synchronization
          await service.updateHotelLogo(user.hotelId, publicUrl);

          // Update Supabase hotels table with the remote URL
          await syncService.pushHotel(
              user.hotelId, user.hotelName, user.currency);

          // Update local state with network URL
          final finalUser = user.copyWith(logoUrl: publicUrl);
          ref.read(appStateProvider.notifier).updateUserProfile(finalUser);
        }
      } catch (e) {
        debugPrint('Supabase upload background error: $e');
      }
    }

    Future<void> pickAndUploadLogo() async {
      try {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.image,
          allowMultiple: false,
        );

        if (result == null || result.files.isEmpty) return;

        final file = result.files.first;
        final bytes = file.bytes;
        final name = file.name;

        if (bytes == null) {
          if (file.path != null) {
            final fileObj = File(file.path!);
            final pickedBytes = await fileObj.readAsBytes();
            await saveAndSyncLogo(pickedBytes, name);
          }
        } else {
          await saveAndSyncLogo(bytes, name);
        }
      } catch (e) {
        debugPrint('Logo picking error: $e');
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.t('secLogoUpdateFailed'))),
          );
        }
      }
    }

    final roomsAsync = ref.watch(roomsProvider);

    // Neo-Brutalist colors
    const textPrimary = NeoBrutalistTheme.black;
    const textSecondary = NeoBrutalistTheme.grey;
    const textMuted = NeoBrutalistTheme.grey;
    final borderColor = NeoBrutalistTheme.black.withValues(alpha: 0.1);
    const primary = NeoBrutalistTheme.blue;

    return Scaffold(
      backgroundColor: NeoBrutalistTheme.cream,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Text(
                    l10n.upper('settings'),
                    style: NeoBrutalistTheme.headlineLarge,
                  ),
                ],
              ),
            ),

            // Content
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                children: [
                  _BusinessProfileCard(
                    user: user,
                    l10n: l10n,
                    onEditProfile: () => context.push('/settings/hotel-info'),
                    onLanguage: () => _showLanguagePicker(context, ref, user),
                    onRoomTypes: () => context.push('/settings/room-types'),
                    onSources: () => context.push('/settings/booking-channels'),
                    onEditLogo: pickAndUploadLogo,
                  ),

                  const SizedBox(height: 20),
                  // Room Management Section
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _SectionHeader(title: l10n.t('roomManagement')),
                      IconButton(
                        icon: Icon(Icons.add_circle_rounded, color: primary),
                        onPressed: () {
                          final userPlan = user.plan;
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

                          _showRoomDialog(context, ref, null);
                        },
                        tooltip: l10n.t('addRoom'),
                      ),
                    ],
                  ),
                  roomsAsync.when(
                    data: (rooms) => NeoCard(
                      color: NeoBrutalistTheme.white,
                      padding: EdgeInsets.zero,
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: rooms.length,
                        separatorBuilder: (_, __) =>
                            Divider(height: 1, color: borderColor),
                        itemBuilder: (context, index) {
                          final room = rooms[index];
                          return ListTile(
                            title: Text(room.name,
                                style: GoogleFonts.inter(
                                    fontWeight: FontWeight.w600,
                                    color: textPrimary)),
                            subtitle: Text(
                                '${l10n.t('capacity')}: ${room.capacity}',
                                style: GoogleFonts.inter(color: textSecondary)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon:
                                      Icon(Icons.edit_rounded, color: primary),
                                  onPressed: () =>
                                      _showRoomDialog(context, ref, room),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_rounded,
                                      color: Colors.red),
                                  onPressed: () =>
                                      _confirmDeleteRoom(context, ref, room),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    loading: () => Center(
                        child: CircularProgressIndicator(color: primary)),
                    error: (e, s) => Text(
                      l10n.tf('errorWithMessage', {'error': e}),
                      style: TextStyle(color: textPrimary),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Preferences Section
                  _SettingsSection(
                    title: l10n.t('preferences'),
                    children: [
                      SwitchListTile(
                        secondary: Icon(Icons.notifications_active_rounded,
                            color: textSecondary),
                        title: Text(l10n.t('backupReminders'),
                            style: GoogleFonts.inter(color: textPrimary)),
                        subtitle: Text(l10n.t('backupRemindersSubtitle'),
                            style: GoogleFonts.inter(color: textMuted)),
                        value: appState.backupReminders,
                        activeThumbColor: primary,
                        onChanged: (val) async {
                          if (val) {
                            await notificationServiceProvider
                                .requestPermissions();
                          }
                          ref
                              .read(appStateProvider.notifier)
                              .toggleBackupReminders(val);
                          await NotificationPreferences
                              .setBackupRemindersEnabled(val);
                        },
                      ),
                      SwitchListTile(
                        secondary: Icon(Icons.document_scanner_rounded,
                            color: textSecondary),
                        title: Text(l10n.t('ocrConsentTitle'),
                            style: GoogleFonts.inter(color: textPrimary)),
                        subtitle: Text(l10n.t('ocrConsentSubtitle'),
                            style: GoogleFonts.inter(color: textMuted)),
                        value: ref.watch(ocrConsentProvider),
                        activeThumbColor: primary,
                        onChanged: (val) async {
                          await ref
                              .read(ocrConsentProvider.notifier)
                              .toggle(val);
                        },
                      ),
                      ListTile(
                        leading:
                            Icon(Icons.backup_rounded, color: textSecondary),
                        title: Text(l10n.t('backupData'),
                            style: GoogleFonts.inter(color: textPrimary)),
                        subtitle: Text(l10n.t('backupDataSubtitle'),
                            style: GoogleFonts.inter(color: textMuted)),
                        onTap: () async {
                          final hotelId = user.hotelId;
                          if (hotelId.isEmpty) return;
                          final backupService = ref.read(backupServiceProvider);
                          await backupService.exportData(hotelId);
                          await NotificationPreferences.markBackupCompleted();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l10n.t('dataExported'))),
                            );
                          }
                        },
                      ),
                      ListTile(
                        leading: Icon(Icons.file_upload_rounded,
                            color: textSecondary),
                        title: Text(l10n.t('restoreData'),
                            style: GoogleFonts.inter(color: textPrimary)),
                        subtitle: Text(l10n.t('restoreDataSubtitle'),
                            style: GoogleFonts.inter(color: textMuted)),
                        onTap: () => _restoreLocalBackup(context, ref, user),
                      ),

                      // Cloud Backup (Premium)
                      if (!isPremium)
                        SettingsCloudBackupUpsell(
                          onUpgrade: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const PaywallPage(),
                            ),
                          ),
                        )
                      else
                        Consumer(
                          builder: (context, ref, child) {
                            return FutureBuilder<DateTime?>(
                              future: ref
                                  .read(cloudSyncServiceProvider)
                                  .getLastSyncTime(),
                              builder: (context, snapshot) {
                                final lastSync = snapshot.data;
                                final lastSyncLabel = lastSync != null
                                    ? l10n.tf(
                                        'lastSynced',
                                        {
                                          'date': DateFormat(
                                            'yyyy-MM-dd HH:mm',
                                          ).format(lastSync.toLocal()),
                                        },
                                      )
                                    : l10n.t('neverSynced');
                                return ListTile(
                                  leading: const Icon(Icons.cloud_sync_rounded,
                                      color: Colors.blue),
                                  title: Text(l10n.t('cloudBackup'),
                                      style: GoogleFonts.inter(
                                          color: textPrimary)),
                                  subtitle: Text(
                                    lastSyncLabel,
                                    style: GoogleFonts.inter(color: textMuted),
                                  ),
                                  trailing: ElevatedButton(
                                    onPressed: () async {
                                      if (!PlanLimits.isPremium(user.plan)) {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => const PaywallPage(),
                                          ),
                                        );
                                        return;
                                      }
                                      final hotelId = user.hotelId;
                                      if (hotelId.isEmpty) return;

                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                            content: Text(l10n.t('syncing'))),
                                      );

                                      final result = await ref
                                          .read(cloudSyncServiceProvider)
                                          .syncNow(hotelId);
                                      if (result.success) {
                                        await NotificationPreferences
                                            .markBackupCompleted();
                                      }

                                      if (context.mounted) {
                                        if (result.success) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                l10n.tf(
                                                  'syncCompleted',
                                                  {
                                                    'pushed':
                                                        result.pushedCount,
                                                    'pulled':
                                                        result.pulledCount,
                                                  },
                                                ),
                                              ),
                                            ),
                                          );
                                        } else {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                l10n.tf(
                                                  'syncFailed',
                                                  {'error': result.error},
                                                ),
                                              ),
                                            ),
                                          );
                                        }
                                        (context as Element).markNeedsBuild();
                                      }
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.blue,
                                      foregroundColor: Colors.white,
                                    ),
                                    child: Text(l10n.t('syncNow'),
                                        style: GoogleFonts.inter()),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      // Restore Data Button
                      NeoCard(
                        color: NeoBrutalistTheme.white,
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          leading: const Icon(Icons.cloud_download_rounded,
                              color: Colors.green),
                          title: Text(l10n.t('restoreFromCloud'),
                              style: GoogleFonts.inter(color: textPrimary)),
                          subtitle: Text(l10n.t('restoreFromCloudSubtitle'),
                              style: GoogleFonts.inter(color: textMuted)),
                          trailing: SettingsCloudRestoreButton(
                            isPremium: isPremium,
                            onPressed: () async {
                              if (!PlanLimits.isPremium(user.plan)) {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const PaywallPage(),
                                  ),
                                );
                                return;
                              }
                              final cloudSync =
                                  ref.read(cloudSyncServiceProvider);

                              // First find the hotelId from cloud
                              final hotelId =
                                  await cloudSync.findHotelIdFromCloud();

                              if (hotelId == null) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text(l10n.t('noCloudData'))),
                                  );
                                }
                                return;
                              }

                              // Restore data
                              final result =
                                  await cloudSync.restoreFromCloud(hotelId);

                              if (context.mounted) {
                                if (result.success) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        l10n.tf(
                                          'restoreSuccess',
                                          {'count': result.restoredCount},
                                        ),
                                      ),
                                    ),
                                  );
                                  // Refresh all providers
                                  ref.invalidate(roomsProvider);
                                  ref.invalidate(guestsProvider);
                                  ref.invalidate(bookingsProvider);
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        l10n.tf(
                                          'restoreFailed',
                                          {'error': result.error},
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // Upgrade Section
                  _SectionHeader(title: getSectionHeader(lang, isPremium)),
                  NeoCard(
                    color: isPremium
                        ? NeoBrutalistTheme.green
                        : NeoBrutalistTheme.purple,
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      onTap: () {
                        context.push('/paywall');
                      },
                      contentPadding: const EdgeInsets.all(16),
                      leading: Icon(
                        isPremium
                            ? Icons.check_circle_rounded
                            : Icons.stars_rounded,
                        color:
                            isPremium ? NeoBrutalistTheme.white : Colors.amber,
                        size: 32,
                      ),
                      title: Text(
                        getUpgradeTitle(lang, isPremium),
                        style: GoogleFonts.inter(
                            fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                      subtitle: Text(
                        getUpgradeSubtitle(lang, isPremium),
                        style: GoogleFonts.inter(color: Colors.white70),
                      ),
                      trailing: FilledButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const PaywallPage(),
                            ),
                          );
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: isPremium
                              ? NeoBrutalistTheme.white
                              : const Color(0xFFFFC107),
                          foregroundColor: isPremium
                              ? NeoBrutalistTheme.black
                              : const Color(0xFF1A202C),
                        ),
                        child: Text(
                          getUpgradeButtonText(lang, isPremium),
                          style: GoogleFonts.inter(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Legal & Support Section
                  _SettingsSection(
                    title: l10n.t('legalSupport'),
                    children: [
                      ListTile(
                        leading: const Icon(Icons.star_rounded,
                            color: Colors.amber, size: 28),
                        title: Text(
                          googlePlayRateTitle(lang) ??
                          switch (lang) {
                            'tr' => 'Bizi App Store\'da Değerlendirin',
                            'de' => 'BoutiFlow im App Store bewerten',
                            'fr' => 'Évaluer BoutiFlow sur l\'App Store',
                            'es' => 'Calificar BoutiFlow en App Store',
                            'ru' => 'Оценить BoutiFlow в App Store',
                            'uk' => 'Оцінити BoutiFlow в App Store',
                            'it' => 'Valuta BoutiFlow su App Store',
                            'ar' => 'قيم BoutiFlow على متجر التطبيقات',
                            _ => 'Rate BoutiFlow on App Store',
                          },
                          style: GoogleFonts.inter(
                            color: textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          switch (lang) {
                            'tr' => '5 yıldızla bize destek olun',
                            'de' => 'Unterstützen Sie uns mit 5 Sternen',
                            'fr' => 'Soutenez-nous avec 5 étoiles',
                            'es' => 'Apóyanos con 5 estrellas',
                            'ru' => 'Поддержите нас 5 звездами',
                            'uk' => 'Підтримайте нас оцінкою 5 зірок',
                            'it' => 'Supportaci con 5 stelle',
                            'ar' => 'ادعمنا بـ 5 نجوم',
                            _ => 'Support us with 5 stars',
                          },
                          style: GoogleFonts.inter(color: textMuted),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded,
                            color: Colors.amber),
                        onTap: () => ReviewService.instance.openAppStoreReview(),
                      ),
                      ListTile(
                        leading: Icon(Icons.privacy_tip_rounded,
                            color: textSecondary),
                        title: Text(l10n.t('privacyPolicy'),
                            style: GoogleFonts.inter(color: textPrimary)),
                        subtitle: Text(l10n.t('privacyPolicySub'),
                            style: GoogleFonts.inter(color: textMuted)),
                        trailing:
                            Icon(Icons.open_in_new_rounded, color: textMuted),
                        onTap: () => _openWebPage(context, 'privacy.html'),
                      ),
                      ListTile(
                        leading: Icon(Icons.description_rounded,
                            color: textSecondary),
                        title: Text(l10n.t('termsOfService'),
                            style: GoogleFonts.inter(color: textPrimary)),
                        subtitle: Text(l10n.t('termsOfServiceSub'),
                            style: GoogleFonts.inter(color: textMuted)),
                        trailing:
                            Icon(Icons.open_in_new_rounded, color: textMuted),
                        onTap: () => _openWebPage(context, 'terms.html'),
                      ),
                      ListTile(
                        leading: Icon(Icons.help_outline_rounded,
                            color: textSecondary),
                        title: Text(l10n.t('helpSupport'),
                            style: GoogleFonts.inter(color: textPrimary)),
                        subtitle: Text(l10n.t('helpSupportSub'),
                            style: GoogleFonts.inter(color: textMuted)),
                        trailing:
                            Icon(Icons.open_in_new_rounded, color: textMuted),
                        onTap: () => _openWebPage(context, 'support.html'),
                      ),
                      ListTile(
                        key: const Key('settings-delete-account'),
                        leading: const Icon(Icons.delete_forever_rounded,
                            color: Colors.redAccent),
                        title: Text(l10n.t('secDeleteAccountTitle'),
                            style: GoogleFonts.inter(color: Colors.redAccent)),
                        subtitle: Text(l10n.t('secDeleteAccountSubtitle'),
                            style: GoogleFonts.inter(color: textMuted)),
                        trailing: const Icon(Icons.chevron_right_rounded,
                            color: Colors.redAccent),
                        onTap: () =>
                            _confirmAccountDeletionRequest(context, ref, user),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    onPressed: () {
                      ref.read(appStateProvider.notifier).signOut();
                    },
                    icon: const Icon(Icons.logout_rounded,
                        color: Colors.redAccent),
                    label: Text(l10n.t('logout'),
                        style: GoogleFonts.inter(color: Colors.redAccent)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                      side: const BorderSide(color: Colors.redAccent),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    key: const Key('settings-reset-device-data'),
                    onPressed: () => _confirmResetDeviceData(context, ref),
                    icon: const Icon(Icons.delete_sweep_rounded,
                        color: Colors.redAccent),
                    label: Text(
                      l10n.t('secResetDeviceTitle'),
                      style: GoogleFonts.inter(color: Colors.redAccent),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                      side: const BorderSide(color: Colors.redAccent),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Local-only reset: wipes this device's business data. The cloud backup,
  /// the users row and the login account are intentionally left untouched.
  Future<void> _confirmResetDeviceData(
      BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final confirmed = await showTypedConfirmationDialog(
      context,
      title: l10n.t('secResetDeviceTitle'),
      body: l10n.t('secResetDeviceBody'),
      confirmWord: l10n.t('secResetDeviceConfirmWord'),
      confirmLabel: l10n.t('secResetDeviceConfirmButton'),
    );

    if (!confirmed || !context.mounted) return;

    try {
      final hotelId =
          ref.read(appStateProvider).user?.hotelId ?? 'default-hotel';
      await ref.read(boutiFlowServiceProvider).wipeAllData(hotelId);

      ref.invalidate(bookingsProvider);
      ref.invalidate(roomsProvider);
      ref.invalidate(guestsProvider);
      ref.invalidate(dashboardProvider);
      ref.invalidate(roomServiceOrdersProvider);
      ref.invalidate(roomTypesProvider);
      ref.invalidate(reportsProvider);
      ref.invalidate(roomListProvider);
      ref.invalidate(bookingListProvider);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.t('secResetDeviceDone'))),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tf('errorWithMessage', {'error': e})),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Future<void> _restoreLocalBackup(
    BuildContext context,
    WidgetRef ref,
    UserProfile user,
  ) async {
    final l10n = context.l10n;
    final hotelId = user.hotelId;
    if (hotelId.isEmpty) return;

    final result = await ref
        .read(backupServiceProvider)
        .importData(hotelId, plan: user.plan);
    final message = backupImportMessage(l10n, result);
    if (result.status == BackupImportStatus.imported) {
      ref.invalidate(bookingsProvider);
      ref.invalidate(roomsProvider);
      ref.invalidate(guestsProvider);
      ref.invalidate(dashboardProvider);
      ref.invalidate(roomTypesProvider);
      ref.invalidate(roomListProvider);
      ref.invalidate(bookingListProvider);
    }
    if (message == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: result.status == BackupImportStatus.imported
            ? null
            : Colors.redAccent,
      ),
    );
  }

  void _openWebPage(BuildContext context, String page) async {
    final url = buildLegalPageUri(page, context.l10n.locale.languageCode);
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _confirmAccountDeletionRequest(
    BuildContext context,
    WidgetRef ref,
    UserProfile user,
  ) async {
    final l10n = context.l10n;
    final confirmed = await showTypedConfirmationDialog(
      context,
      title: l10n.t('secDeleteAccountTitle'),
      body: l10n.t('secDeleteAccountBody'),
      confirmWord: l10n.t('secDeleteConfirmWord'),
      confirmLabel: l10n.t('secDeleteAccountConfirmButton'),
    );

    if (!confirmed || !context.mounted) return;

    // Show loading indicator
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => const PopScope(
        canPop: false,
        child: Center(
          child: CircularProgressIndicator(color: NeoBrutalistTheme.black),
        ),
      ),
    );

    try {
      // 1. Delete cloud backup + login account. Throws if the account could
      //    not be deleted, in which case local data is left intact.
      final syncService = ref.read(cloudSyncServiceProvider);
      await syncService.wipeRemoteData(user.hotelId);

      // 2. Wipe local database tables completely
      final db = ref.read(databaseProvider);
      await db.transaction(() async {
        await db.delete(db.payments).go();
        await db.delete(db.guestDocuments).go();
        await db.delete(db.messagesLog).go();
        await db.delete(db.bookings).go();
        await db.delete(db.roomServiceOrders).go();
        await db.delete(db.rooms).go();
        await db.delete(db.guests).go();
        await db.delete(db.roomTypes).go();
        await db.delete(db.expenses).go();
        await db.delete(db.messageTemplates).go();
        await db.delete(db.users).go();
        await db.delete(db.hotels).go();
      });

      // Close loading indicator
      if (context.mounted) {
        Navigator.pop(context);
      }

      // 3. Sign out and logout from RevenueCat
      await ref.read(appStateProvider.notifier).signOut();

      // Show success message and redirect
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.t('secDeleteAccountDone')),
            backgroundColor: Colors.green,
          ),
        );
        context.go('/login');
      }
    } catch (e) {
      // Close loading indicator
      if (context.mounted) {
        Navigator.pop(context);
      }
      debugPrint('Account deletion error: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.t('secDeleteAccountFailed')),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  void _showLanguagePicker(
      BuildContext context, WidgetRef ref, UserProfile user) {
    final l10n = context.l10n;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final sheetHeight = MediaQuery.of(sheetContext).size.height * 0.72;
        return SafeArea(
          top: false,
          child: Container(
            height: sheetHeight,
            clipBehavior: Clip.antiAlias,
            decoration: const BoxDecoration(
              color: NeoBrutalistTheme.cream,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              border: Border(
                top: BorderSide(color: NeoBrutalistTheme.black, width: 3),
                left: BorderSide(color: NeoBrutalistTheme.black, width: 3),
                right: BorderSide(color: NeoBrutalistTheme.black, width: 3),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 48,
                      height: 5,
                      decoration: BoxDecoration(
                        color: NeoBrutalistTheme.grey,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l10n.upper('language'),
                    style: NeoBrutalistTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.t('supportedLanguagesSubtitle'),
                    style: NeoBrutalistTheme.bodyMedium.copyWith(
                      color: NeoBrutalistTheme.grey,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      itemCount: supportedLanguageCodes.length,
                      itemBuilder: (context, index) {
                        final code = supportedLanguageCodes[index];
                        final isSelected = code == user.languageCode;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: GestureDetector(
                            onTap: () async {
                              Navigator.pop(sheetContext);
                              await _applyLanguage(context, ref, user, code);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? NeoBrutalistTheme.blue
                                    : NeoBrutalistTheme.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: NeoBrutalistTheme.black,
                                  width: 2,
                                ),
                                boxShadow: isSelected
                                    ? NeoBrutalistTheme.brutalistShadowSmall
                                    : null,
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    AppLocalizations.languageLabel(code),
                                    style:
                                        NeoBrutalistTheme.titleMedium.copyWith(
                                      color: isSelected
                                          ? NeoBrutalistTheme.white
                                          : NeoBrutalistTheme.black,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (isSelected)
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      color: NeoBrutalistTheme.white,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _applyLanguage(
    BuildContext context,
    WidgetRef ref,
    UserProfile user,
    String code,
  ) async {
    ref.read(appStateProvider.notifier).changeLanguage(code);
    await ref.read(boutiFlowServiceProvider).updateHotelProfile(
          name: user.hotelName,
          languageCode: code,
          currency: user.currency,
        );
  }

  void _showRoomDialog(BuildContext context, WidgetRef ref, Room? room) {
    final l10n = context.l10n;
    final nameController = TextEditingController(text: room?.name ?? '');
    final capacityController =
        TextEditingController(text: room?.capacity.toString() ?? '2');
    final licensePlateController =
        TextEditingController(text: room?.licensePlate ?? '');
    String? selectedTypeId = room?.type?.id;
    bool isCaravan = room?.isCaravan ?? false;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => Consumer(
          builder: (context, ref, child) {
            final roomTypesAsync = ref.watch(roomTypesProvider);

            return AlertDialog(
              backgroundColor: NeoBrutalistTheme.cream,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side:
                    const BorderSide(color: NeoBrutalistTheme.black, width: 3),
              ),
              title: Text(
                room == null
                    ? l10n.upper('roomAddTitle')
                    : l10n.upper('roomEditTitle'),
                style: NeoBrutalistTheme.titleLarge,
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      style: NeoBrutalistTheme.bodyLarge,
                      decoration: InputDecoration(
                        labelText: l10n.t('roomName'),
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
                    roomTypesAsync.when(
                      data: (types) {
                        if (selectedTypeId != null &&
                            !types.any((t) => t.id == selectedTypeId)) {
                          selectedTypeId = null;
                        }

                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: selectedTypeId,
                                hint: Text(
                                  l10n.t('roomType'),
                                  style: NeoBrutalistTheme.bodyMedium.copyWith(
                                    color: NeoBrutalistTheme.grey,
                                  ),
                                ),
                                dropdownColor: NeoBrutalistTheme.white,
                                style: NeoBrutalistTheme.bodyLarge,
                                decoration: InputDecoration(
                                  labelText: l10n.t('roomType'),
                                  labelStyle: NeoBrutalistTheme.bodyMedium,
                                  filled: true,
                                  fillColor: NeoBrutalistTheme.white,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: const BorderSide(
                                        color: NeoBrutalistTheme.black,
                                        width: 2),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: const BorderSide(
                                        color: NeoBrutalistTheme.black,
                                        width: 2),
                                  ),
                                ),
                                items: types
                                    .map<DropdownMenuItem<String>>(
                                        (t) => DropdownMenuItem(
                                              value: t.id,
                                              child: Text(t.name),
                                            ))
                                    .toList(),
                                onChanged: (val) {
                                  setState(() {
                                    selectedTypeId = val;
                                  });
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            GestureDetector(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => RoomTypesPage(),
                                  ),
                                );
                              },
                              child: Container(
                                height: 52,
                                width: 52,
                                decoration: BoxDecoration(
                                  color: NeoBrutalistTheme.yellow,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: NeoBrutalistTheme.black,
                                    width: 2,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: NeoBrutalistTheme.black,
                                      offset: Offset(2, 2),
                                      blurRadius: 0,
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.settings_suggest_rounded,
                                  color: NeoBrutalistTheme.black,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                      loading: () => const LinearProgressIndicator(
                          color: NeoBrutalistTheme.blue),
                      error: (_, __) => const SizedBox.shrink(),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: capacityController,
                      style: NeoBrutalistTheme.bodyLarge,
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
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 16),
                    SwitchListTile(
                      activeThumbColor: NeoBrutalistTheme.blue,
                      title: Text(
                        l10n.t('isCaravan'),
                        style: NeoBrutalistTheme.bodyLarge,
                      ),
                      value: isCaravan,
                      onChanged: (val) {
                        setState(() {
                          isCaravan = val;
                        });
                      },
                    ),
                    if (isCaravan) ...[
                      const SizedBox(height: 16),
                      TextField(
                        controller: licensePlateController,
                        style: NeoBrutalistTheme.bodyLarge,
                        decoration: InputDecoration(
                          labelText: l10n.t('licensePlate'),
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
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    l10n.upper('cancel'),
                    style: NeoBrutalistTheme.labelLarge.copyWith(
                      color: NeoBrutalistTheme.grey,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () async {
                    final name = nameController.text.trim();
                    final capacity = int.tryParse(capacityController.text) ?? 2;

                    if (name.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.t('nameRequired')),
                        ),
                      );
                      return;
                    }

                    if (selectedTypeId == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l10n.t('selectRoomType')),
                        ),
                      );
                      return;
                    }

                    try {
                      if (room == null) {
                        final hotelId =
                            ref.read(appStateProvider).user?.hotelId ?? '';
                        await ref.read(boutiFlowServiceProvider).createRoom(
                              name,
                              hotelId: hotelId,
                              capacity: capacity,
                              roomTypeId: selectedTypeId,
                              isCaravan: isCaravan,
                              licensePlate: isCaravan
                                  ? licensePlateController.text.trim()
                                  : null,
                            );
                      } else {
                        await ref
                            .read(boutiFlowServiceProvider)
                            .updateRoom(room.copyWith(
                              name: name,
                              capacity: capacity,
                              type: RoomType(
                                  id: selectedTypeId!, name: '', price: 0),
                              isCaravan: isCaravan,
                              licensePlate: isCaravan
                                  ? licensePlateController.text.trim()
                                  : null,
                            ));
                      }
                      ref.invalidate(roomsProvider);
                      if (context.mounted) Navigator.pop(context);
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              l10n.tf('errorWithMessage', {'error': e}),
                            ),
                          ),
                        );
                      }
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 10),
                    decoration: NeoBrutalistTheme.cardDecoration(
                        NeoBrutalistTheme.green),
                    child: Text(
                      l10n.upper('save'),
                      style: NeoBrutalistTheme.labelLarge.copyWith(
                        color: NeoBrutalistTheme.white,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _confirmDeleteRoom(BuildContext context, WidgetRef ref, Room room) {
    final l10n = context.l10n;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: NeoBrutalistTheme.cream,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: NeoBrutalistTheme.black, width: 3),
        ),
        title: Text(l10n.upper('deleteRoomTitle'),
            style: NeoBrutalistTheme.titleLarge),
        content: Text(
          l10n.t('deleteRoomConfirmation'),
          style: NeoBrutalistTheme.bodyLarge,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              l10n.upper('cancel'),
              style: NeoBrutalistTheme.labelLarge.copyWith(
                color: NeoBrutalistTheme.grey,
              ),
            ),
          ),
          GestureDetector(
            onTap: () async {
              await ref.read(roomRepositoryProvider).deleteRoom(room.id);
              ref.invalidate(roomsProvider);
              ref.invalidate(roomListProvider);
              if (context.mounted) Navigator.pop(context);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration:
                  NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.red),
              child: Text(
                l10n.upper('delete'),
                style: NeoBrutalistTheme.labelLarge.copyWith(
                  color: NeoBrutalistTheme.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BusinessProfileCard extends StatelessWidget {
  const _BusinessProfileCard({
    required this.user,
    required this.l10n,
    required this.onEditProfile,
    required this.onLanguage,
    required this.onRoomTypes,
    required this.onSources,
    required this.onEditLogo,
  });

  final UserProfile user;
  final AppLocalizations l10n;
  final VoidCallback onEditProfile;
  final VoidCallback onLanguage;
  final VoidCallback onRoomTypes;
  final VoidCallback onSources;
  final VoidCallback onEditLogo;

  static Widget _buildLogo(String? logoUrl) {
    if (logoUrl == null || logoUrl.isEmpty) {
      return Image.asset(
        'assets/app_icon.png',
        fit: BoxFit.cover,
      );
    }
    if (logoUrl.startsWith('http')) {
      return Image.network(
        logoUrl,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => Image.asset(
          'assets/app_icon.png',
          fit: BoxFit.cover,
        ),
      );
    }
    final file = File(logoUrl);
    if (file.existsSync()) {
      return Image.file(
        file,
        fit: BoxFit.cover,
      );
    }
    return Image.asset(
      'assets/app_icon.png',
      fit: BoxFit.cover,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isPremium = PlanLimits.isPremium(user.plan);

    return NeoCard(
      color: NeoBrutalistTheme.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: onEditLogo,
                child: Container(
                  width: 70,
                  height: 70,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: NeoBrutalistTheme.black,
                      width: 3,
                    ),
                    boxShadow: NeoBrutalistTheme.brutalistShadowSmall,
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: _buildLogo(user.logoUrl),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: NeoBrutalistTheme.blue,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.camera_alt_rounded,
                            size: 12,
                            color: NeoBrutalistTheme.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.upper('hotelProfile'),
                      style: NeoBrutalistTheme.labelLarge.copyWith(
                        color: NeoBrutalistTheme.grey,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user.hotelName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: NeoBrutalistTheme.headlineMedium,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _ProfilePill(
                          icon: Icons.workspace_premium_rounded,
                          label: isPremium
                              ? l10n.t('premium')
                              : l10n.t('freePlan'),
                          color: isPremium
                              ? NeoBrutalistTheme.yellow
                              : NeoBrutalistTheme.cream,
                        ),
                        _ProfilePill(
                          icon: Icons.payments_rounded,
                          label:
                              '${user.currency} ${getCurrencySymbol(user.currency)}',
                          color: NeoBrutalistTheme.cream,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onEditProfile,
                icon: const Icon(Icons.edit_rounded),
                style: IconButton.styleFrom(
                  backgroundColor: NeoBrutalistTheme.blue,
                  foregroundColor: NeoBrutalistTheme.white,
                  side: const BorderSide(
                    color: NeoBrutalistTheme.black,
                    width: 2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _ProfileAction(
                  icon: Icons.language_rounded,
                  label: AppLocalizations.languageLabel(user.languageCode),
                  onTap: onLanguage,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ProfileAction(
                  icon: Icons.category_rounded,
                  label: l10n.t('roomTypes'),
                  onTap: onRoomTypes,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _ProfileAction(
            icon: Icons.source_rounded,
            label: l10n.t('bookingSources'),
            onTap: onSources,
            wide: true,
          ),
        ],
      ),
    );
  }
}

class _ProfilePill extends StatelessWidget {
  const _ProfilePill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: NeoBrutalistTheme.black, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: NeoBrutalistTheme.black),
          const SizedBox(width: 5),
          Text(label, style: NeoBrutalistTheme.labelLarge),
        ],
      ),
    );
  }
}

class _ProfileAction extends StatelessWidget {
  const _ProfileAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.wide = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: NeoBrutalistTheme.cream,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: wide ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: NeoBrutalistTheme.black, width: 2),
          ),
          child: Row(
            mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: NeoBrutalistTheme.black),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: NeoBrutalistTheme.labelLarge,
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0, left: 4.0, top: 8.0),
      child: Text(
        l10n.upperText(title),
        style: NeoBrutalistTheme.labelLarge.copyWith(
          color: NeoBrutalistTheme.grey,
          letterSpacing: 1.0,
        ),
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SettingsSection({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(title: title),
        Container(
          decoration: NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.white),
          child: Material(
            color: Colors.transparent,
            child: Column(
              children: children,
            ),
          ),
        ),
      ],
    );
  }
}

bool shouldShowSettingsUpgradePrompt(PlanType plan) {
  return plan == PlanType.free;
}
