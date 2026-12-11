import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/paywall/paywall_page.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/entities.dart';
import '../../core/services/plan_limits.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import '../../services/providers.dart';
import '../../state/app_state.dart';
import 'message_generation_screen.dart';

final templatesProvider = FutureProvider<List<MessageTemplate>>((ref) {
  final service = ref.watch(boutiFlowServiceProvider);
  return service.fetchTemplates();
});

final messageLogsProvider = FutureProvider<List<MessageLogEntry>>((ref) async {
  final service = ref.watch(boutiFlowServiceProvider);
  return service.fetchMessageLogs();
});

class MessagesPage extends ConsumerWidget {
  const MessagesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final templates = ref.watch(templatesProvider);
    final logs = ref.watch(messageLogsProvider);
    final l10n = context.l10n;
    final userPlan = ref.watch(appStateProvider).user?.plan ?? PlanType.free;

    return Scaffold(
      backgroundColor: NeoBrutalistTheme.cream,
      body: SafeArea(
        child: Column(
          children: [
            // === HEADER ===
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: NeoBrutalistTheme.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: NeoBrutalistTheme.black, width: 2),
                      ),
                      child: const Icon(Icons.arrow_back_rounded,
                          size: 20, color: NeoBrutalistTheme.black),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      l10n.t('generateMessage').toUpperCase(),
                      style: NeoBrutalistTheme.headlineLarge,
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      final templateCount = templates.value?.length ?? 0;

                      if (!PlanLimits.canAddTemplate(userPlan, templateCount)) {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const PaywallPage()),
                        );
                        return;
                      }

                      context.push('/messages/templates/add');
                    },
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration:
                          NeoBrutalistTheme.cardDecoration(NeoBrutalistTheme.green),
                      child: const Icon(Icons.add_rounded,
                          color: NeoBrutalistTheme.white, size: 24),
                    ),
                  ),
                ],
              ),
            ),

            // === CONTENT ===
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  templates.when(
                    data: (items) => Column(
                      children: items
                          .map(
                            (template) => Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: NeoCard(
                                color: NeoBrutalistTheme.white,
                                padding: const EdgeInsets.all(16),
                                onTap: () => _showTemplate(context, template),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            template.title,
                                            style:
                                                NeoBrutalistTheme.titleMedium,
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            template.body,
                                            style: NeoBrutalistTheme.bodyMedium
                                                .copyWith(
                                              color: NeoBrutalistTheme.grey,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.edit_rounded,
                                              size: 20,
                                              color: NeoBrutalistTheme.black),
                                          onPressed: () => context.push(
                                              '/messages/templates/${template.id}'),
                                        ),
                                        const Icon(
                                            Icons.arrow_forward_ios_rounded,
                                            size: 16,
                                            color: NeoBrutalistTheme.black),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    loading: () => const Center(
                        child: CircularProgressIndicator.adaptive()),
                    error: (error, stackTrace) => Center(
                      child: Text(error.toString(),
                          style: NeoBrutalistTheme.bodyMedium),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    l10n.t('messageLog').toUpperCase(),
                    style: NeoBrutalistTheme.headlineMedium,
                  ),
                  const SizedBox(height: 14),
                  logs.when(
                    data: (items) => Column(
                      children: items
                          .map(
                            (log) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: NeoCard(
                                color: NeoBrutalistTheme.white,
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: NeoBrutalistTheme.cyan
                                            .withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                            color: NeoBrutalistTheme.black,
                                            width: 2),
                                      ),
                                      child: const Icon(
                                          Icons.chat_bubble_outline_rounded,
                                          size: 20,
                                          color: NeoBrutalistTheme.black),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            log.receiver,
                                            style:
                                                NeoBrutalistTheme.titleMedium,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            log.preview,
                                            style: NeoBrutalistTheme.bodyMedium
                                                .copyWith(
                                              color: NeoBrutalistTheme.grey,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      '${log.sentAt.hour.toString().padLeft(2, '0')}:${log.sentAt.minute.toString().padLeft(2, '0')}',
                                      style: NeoBrutalistTheme.labelLarge
                                          .copyWith(
                                        color: NeoBrutalistTheme.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    loading: () => const Center(
                        child: CircularProgressIndicator.adaptive()),
                    error: (error, stackTrace) => Center(
                      child: Text(error.toString(),
                          style: NeoBrutalistTheme.bodyMedium),
                    ),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showTemplate(BuildContext context, MessageTemplate template) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => MessageGenerationScreen(template: template),
      ),
    );
  }
}
