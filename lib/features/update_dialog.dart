import 'package:flutter/material.dart';

import '../app/config.dart';
import '../l10n/strings.dart';
import '../services/update_service.dart';

/// Fenêtre « Nouvelle version disponible ».
Future<void> showUpdateDialog(BuildContext context, UpdateInfo info) {
  final notes = info.notes.trim();
  return showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.system_update_rounded, size: 36),
      title: Text(tr('update_title', {'v': info.version})),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('update_body', {'current': AppConfig.version})),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(tr('update_notes'), style: Theme.of(c).textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(notes.length > 600 ? '${notes.substring(0, 600)}…' : notes, style: Theme.of(c).textTheme.bodySmall),
          ],
        ]),
      ),
      actions: [
        TextButton(
          onPressed: () {
            UpdateService.dismiss(info.version);
            Navigator.pop(c);
          },
          child: Text(tr('update_later')),
        ),
        FilledButton.icon(
          onPressed: () {
            Navigator.pop(c);
            UpdateService.download(info);
          },
          icon: const Icon(Icons.download_rounded),
          label: Text(tr('update_download')),
        ),
      ],
    ),
  );
}
