import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/theme/neo_brutalist_theme.dart';

enum OnboardingPreviewKind { property, calendar, guests, finance }

class OnboardingPreview extends StatelessWidget {
  const OnboardingPreview({super.key, required this.kind, required this.color});

  final OnboardingPreviewKind kind;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (icon, label, content) = switch (kind) {
      OnboardingPreviewKind.property => (
          Icons.space_dashboard_rounded,
          'bookings',
          Column(
            children: [
              _PreviewRow(Icons.login_rounded, l10n.t('todayCheckIn'),
                  NeoBrutalistTheme.blue),
              const SizedBox(height: 8),
              _PreviewRow(Icons.logout_rounded, l10n.t('todayCheckOut'),
                  NeoBrutalistTheme.orange),
            ],
          ),
        ),
      OnboardingPreviewKind.calendar => (
          Icons.calendar_month_rounded,
          'calendar',
          const _CalendarPreview(),
        ),
      OnboardingPreviewKind.guests => (
          Icons.group_rounded,
          'guests',
          _PreviewRow(Icons.badge_outlined, l10n.t('nationalIdPassport'),
              NeoBrutalistTheme.purple,
              trailing: Icons.document_scanner_outlined),
        ),
      OnboardingPreviewKind.finance => (
          Icons.bar_chart_rounded,
          'reports',
          Column(
            children: [
              _PreviewRow(Icons.south_west_rounded, l10n.t('income'),
                  NeoBrutalistTheme.green),
              const SizedBox(height: 8),
              _PreviewRow(Icons.north_east_rounded, l10n.t('expenses'),
                  NeoBrutalistTheme.red),
            ],
          ),
        ),
    };

    return ExcludeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: NeoCard(
          color: NeoBrutalistTheme.white,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  OnboardingIcon(icon: icon, color: color, size: 36),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(l10n.t(label),
                        style: NeoBrutalistTheme.titleMedium),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              content,
            ],
          ),
        ),
      ),
    );
  }
}

class OnboardingIcon extends StatelessWidget {
  const OnboardingIcon({
    super.key,
    required this.icon,
    required this.color,
    this.size = 72,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size > 40 ? 14 : 9),
        border: Border.all(color: NeoBrutalistTheme.black, width: 2),
        boxShadow: NeoBrutalistTheme.brutalistShadowSmall,
      ),
      child: Icon(icon, color: NeoBrutalistTheme.black, size: size * 0.54),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow(this.icon, this.label, this.color, {this.trailing});

  final IconData icon;
  final String label;
  final Color color;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 42),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: NeoBrutalistTheme.cream,
        border: Border.all(color: NeoBrutalistTheme.black, width: 1.5),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Icon(icon, size: 16, color: NeoBrutalistTheme.black),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: NeoBrutalistTheme.bodySmall)),
          if (trailing != null) ...[
            const SizedBox(width: 6),
            Icon(trailing, size: 18, color: NeoBrutalistTheme.black),
          ],
        ],
      ),
    );
  }
}

class _CalendarPreview extends StatelessWidget {
  const _CalendarPreview();

  @override
  Widget build(BuildContext context) {
    const days = [
      [
        NeoBrutalistTheme.yellow,
        NeoBrutalistTheme.yellow,
        NeoBrutalistTheme.cream,
        NeoBrutalistTheme.cream,
      ],
      [
        NeoBrutalistTheme.cream,
        NeoBrutalistTheme.green,
        NeoBrutalistTheme.green,
        NeoBrutalistTheme.cream,
      ],
    ];
    return Table(
      border: TableBorder.all(color: NeoBrutalistTheme.black, width: 1.5),
      children: [
        TableRow(
          children: [
            for (var day = 12; day <= 15; day++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Text(
                  MaterialLocalizations.of(context).formatDecimal(day),
                  textAlign: TextAlign.center,
                  style: NeoBrutalistTheme.bodySmall,
                ),
              ),
          ],
        ),
        for (final row in days)
          TableRow(
            children: [
              for (final color in row)
                SizedBox(height: 24, child: ColoredBox(color: color)),
            ],
          ),
      ],
    );
  }
}
