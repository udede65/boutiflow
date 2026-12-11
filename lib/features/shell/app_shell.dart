import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/theme/neo_brutalist_theme.dart';

class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _icons = [
    Icons.grid_view_rounded,
    Icons.calendar_month_rounded,
    Icons.group_rounded,
    Icons.settings_rounded,
  ];

  static const _labelKeys = ['home', 'calendar', 'guests', 'settings'];

  static const _colors = [
    NeoBrutalistTheme.blue,
    NeoBrutalistTheme.orange,
    NeoBrutalistTheme.purple,
    NeoBrutalistTheme.green,
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final selectedIndex = navigationShell.currentIndex;
    final guestsSelected = selectedIndex == 2;

    return Scaffold(
      backgroundColor: NeoBrutalistTheme.cream,
      extendBody: false,
      body: navigationShell,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: EdgeInsets.only(
                left: 16,
                right: 16,
                bottom: 12,
                top: 4,
              ),
              decoration: BoxDecoration(
                color: NeoBrutalistTheme.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: NeoBrutalistTheme.black,
                  width: guestsSelected ? 1 : NeoBrutalistTheme.borderWidth,
                ),
                boxShadow: guestsSelected
                    ? const []
                    : const [
                        BoxShadow(
                          color: NeoBrutalistTheme.black,
                          offset: Offset(4, 4),
                          blurRadius: 0,
                        ),
                      ],
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: List.generate(_icons.length, (i) {
                    final isSelected = i == selectedIndex;
                    final itemColor = _colors[i];
                    final softSelection = isSelected && guestsSelected;
                    final selectedForeground = softSelection
                        ? NeoBrutalistTheme.black
                        : NeoBrutalistTheme.white;
                    final label = l10n.upper(_labelKeys[i]);
                    final labelStyle = NeoBrutalistTheme.labelLarge.copyWith(
                      color: selectedForeground,
                      fontSize: 11,
                    );
                    final selectedLabel = Text(
                      label,
                      style: labelStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    );

                    final item = GestureDetector(
                      onTap: () => navigationShell.goBranch(
                        i,
                        initialLocation: i == selectedIndex,
                      ),
                      behavior: HitTestBehavior.opaque,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: EdgeInsets.symmetric(
                          horizontal: isSelected ? 16 : 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? itemColor.withValues(
                                  alpha: softSelection ? 0.14 : 1)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          border: isSelected && !softSelection
                              ? Border.all(
                                  color: NeoBrutalistTheme.black, width: 2)
                              : null,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _icons[i],
                              size: 24,
                              color: isSelected
                                  ? selectedForeground
                                  : NeoBrutalistTheme.grey,
                            ),
                            if (isSelected) ...[
                              const SizedBox(width: 8),
                              if (softSelection)
                                Flexible(child: selectedLabel)
                              else
                                selectedLabel,
                            ],
                          ],
                        ),
                      ),
                    );
                    return softSelection ? Flexible(child: item) : item;
                  }),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
