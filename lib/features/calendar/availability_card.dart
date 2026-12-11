import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/theme/neo_brutalist_theme.dart';
import '../../core/widgets/share_text.dart';

Future<void> showAvailabilityCard(
  BuildContext context, {
  required String room,
  required String dates,
  required String message,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) =>
        _AvailabilityDialog(room: room, dates: dates, message: message),
  );
}

class _AvailabilityDialog extends StatefulWidget {
  const _AvailabilityDialog(
      {required this.room, required this.dates, required this.message});

  final String room;
  final String dates;
  final String message;

  @override
  State<_AvailabilityDialog> createState() => _AvailabilityDialogState();
}

class _AvailabilityDialogState extends State<_AvailabilityDialog> {
  final _card = GlobalKey();
  bool _sharing = false;

  Future<void> _shareImage(BuildContext buttonContext) async {
    setState(() => _sharing = true);
    try {
      final boundary =
          _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 4);
      final ByteData? data;
      try {
        data = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      if (!buttonContext.mounted) return;
      if (data == null) throw StateError('Could not encode availability card');
      final button = buttonContext.findRenderObject()! as RenderBox;
      await SharePlus.instance.share(ShareParams(
        files: [
          XFile.fromData(
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
              mimeType: 'image/png')
        ],
        fileNameOverrides: ['BoutiFlow-availability.png'],
        sharePositionOrigin: button.localToGlobal(Offset.zero) & button.size,
      ));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.t('shareFailed'))),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.t('shareAvailability')),
      content: RepaintBoundary(
        key: _card,
        child: ColoredBox(
          color: NeoBrutalistTheme.cream,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: NeoCard(
              color: NeoBrutalistTheme.yellow,
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.t('availabilityCardTitle'),
                      style: NeoBrutalistTheme.labelLarge),
                  const SizedBox(height: 12),
                  Text(widget.room,
                      style: NeoBrutalistTheme.titleLarge,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 8),
                  Text(widget.dates, style: NeoBrutalistTheme.bodyMedium),
                  const SizedBox(height: 20),
                  Text('BoutiFlow', style: NeoBrutalistTheme.labelLarge),
                ],
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed:
                _sharing ? null : () => shareText(context, widget.message),
            child: Text(l10n.t('shareAvailabilityText'))),
        Builder(
            builder: (button) => FilledButton(
                  onPressed: _sharing ? null : () => _shareImage(button),
                  child: Text(l10n.t('shareAvailabilityImage')),
                )),
      ],
    );
  }
}
