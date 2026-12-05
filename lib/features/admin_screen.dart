import 'package:flutter/material.dart';

import '../app/config.dart';
import '../core/premium_widgets.dart';
import '../l10n/strings.dart';
import '../services/notification_service.dart';
import '../services/update_service.dart';
import '../state/app_state.dart';

/// Outils réservés à l'administrateur (compte créateur Patreon).
/// Le serveur revérifie ce droit à chaque enregistrement.
class AdminScreen extends StatefulWidget {
  final AppState state;
  const AdminScreen({super.key, required this.state});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  late List<Map<String, dynamic>> _rows = _copy(widget.state.releaseScheduleRows);
  bool _dirty = false;
  bool _saving = false;

  static List<Map<String, dynamic>> _copy(List<Map<String, dynamic>> rows) => [
        for (final r in rows) {...r, 'eventIds': List<String>.from((r['eventIds'] as List).cast<String>())},
      ];

  String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  String _display(String iso) {
    final d = DateTime.parse(iso);
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  bool _released(String iso) {
    final d = DateTime.parse(iso);
    return !DateTime.now().isBefore(DateTime(d.year, d.month, d.day, 10));
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickDate(int index) async {
    final current = DateTime.parse(_rows[index]['releaseDate'] as String);
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2025),
      lastDate: DateTime(2030, 12, 31),
      helpText: tr('admin_pick_date'),
    );
    if (picked == null) return;
    setState(() {
      _rows[index]['releaseDate'] = _iso(picked);
      _dirty = true;
    });
  }

  void _releaseNow(int index) {
    final today = DateTime.now();
    setState(() {
      // Sortie à 10 h : avant 10 h, on avance à la veille pour un déblocage immédiat.
      final day = today.hour < 10 ? today.subtract(const Duration(days: 1)) : today;
      _rows[index]['releaseDate'] = _iso(day);
      _dirty = true;
    });
  }

  void _shiftFollowing(int index, int days) {
    setState(() {
      for (var i = index; i < _rows.length; i++) {
        final d = DateTime.parse(_rows[i]['releaseDate'] as String).add(Duration(days: days));
        _rows[i]['releaseDate'] = _iso(d);
      }
      _dirty = true;
    });
  }

  Future<void> _publish() async {
    setState(() => _saving = true);
    try {
      final sorted = [..._rows]..sort((a, b) => (a['releaseDate'] as String).compareTo(b['releaseDate'] as String));
      await widget.state.publishSchedule(sorted);
      setState(() {
        _rows = _copy(widget.state.releaseScheduleRows);
        _dirty = false;
      });
      _snack(tr('admin_published'));
    } catch (e) {
      _snack(tr('admin_err_save', {'e': e.toString().replaceFirst('Exception: ', '')}));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _restoreOriginal() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('admin_restore')),
        content: Text(tr('admin_restore_body')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('admin_restore'))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _saving = true);
    try {
      await widget.state.publishSchedule(null);
      setState(() {
        _rows = _copy(widget.state.releaseScheduleRows);
        _dirty = false;
      });
      _snack(tr('admin_restored'));
    } catch (e) {
      _snack(tr('admin_err_save', {'e': e.toString().replaceFirst('Exception: ', '')}));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _checkUpdate() async {
    try {
      final info = await UpdateService.check(force: true);
      _snack(info == null
          ? tr('update_none', {'v': AppConfig.version})
          : tr('update_available_short', {'v': info.version}));
    } catch (e) {
      _snack(tr('update_err'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    if (!s.isAdmin) {
      return Scaffold(appBar: AppBar(title: Text(tr('admin_title'))), body: Center(child: Text(tr('admin_only'))));
    }
    final events = {for (final e in s.repo.events) e.id: e};
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(tr('admin_unsaved')),
            content: Text(tr('admin_unsaved_body')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('cancel'))),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('admin_leave'))),
            ],
          ),
        );
        if (leave == true && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(tr('admin_title'))),
        bottomNavigationBar: _dirty
            ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving ? null : () => setState(() { _rows = _copy(s.releaseScheduleRows); _dirty = false; }),
                        child: Text(tr('admin_discard')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: _saving ? null : _publish,
                        icon: _saving
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.cloud_upload_rounded),
                        label: Text(tr('admin_publish')),
                      ),
                    ),
                  ]),
                ),
              )
            : null,
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
          // ---------- Statut ----------
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.admin_panel_settings_rounded, color: premiumGoldDeep, size: 32),
              title: Text(s.patreon.accountName != null ? tr('connected_as', {'name': s.patreon.accountName!}) : tr('admin_title'),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(s.scheduleFromServer ? tr('admin_schedule_server') : tr('admin_schedule_bundled')),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            margin: EdgeInsets.zero,
            child: SwitchListTile(
              secondary: const Icon(Icons.visibility_rounded),
              title: Text(tr('admin_preview')),
              subtitle: Text(tr('admin_preview_sub')),
              value: s.adminPreview,
              onChanged: s.setAdminPreview,
            ),
          ),
          const SizedBox(height: 18),

          // ---------- Calendrier ----------
          Row(children: [
            Expanded(child: Text(tr('admin_schedule'), style: tt.titleLarge?.copyWith(color: cs.primary))),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'reload') {
                  s.refreshSchedule().then((_) {
                    if (!mounted) return;
                    setState(() { _rows = _copy(s.releaseScheduleRows); _dirty = false; });
                    _snack(tr('admin_reloaded'));
                  });
                }
                if (v == 'restore') _restoreOriginal();
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'reload', child: Text(tr('admin_reload'))),
                PopupMenuItem(value: 'restore', child: Text(tr('admin_restore'))),
              ],
            ),
          ]),
          Text(tr('admin_schedule_help'), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 10),
          for (var i = 0; i < _rows.length; i++)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ExpansionTile(
                leading: CircleAvatar(
                  radius: 16,
                  backgroundColor: _released(_rows[i]['releaseDate'] as String) ? cs.primary : cs.surfaceContainer,
                  child: Text('${i + 1}', style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800,
                      color: _released(_rows[i]['releaseDate'] as String) ? cs.onPrimary : cs.primary)),
                ),
                title: Text(_display(_rows[i]['releaseDate'] as String), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  '${_released(_rows[i]['releaseDate'] as String) ? tr('admin_released') : tr('admin_planned')} · '
                  '${tr('stat_events', {'n': (_rows[i]['eventIds'] as List).length})}',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: tr('admin_pick_date'),
                  icon: const Icon(Icons.edit_calendar_rounded),
                  onPressed: () => _pickDate(i),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                children: [
                  for (final id in (_rows[i]['eventIds'] as List).cast<String>())
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        Icon(Icons.article_outlined, size: 16, color: cs.primary),
                        const SizedBox(width: 8),
                        Expanded(child: Text(events[id]?.title ?? id, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      ]),
                    ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    ActionChip(avatar: const Icon(Icons.bolt_rounded, size: 16), label: Text(tr('admin_release_now')), onPressed: () => _releaseNow(i)),
                    ActionChip(avatar: const Icon(Icons.fast_forward_rounded, size: 16), label: Text(tr('admin_shift_plus')), onPressed: () => _shiftFollowing(i, 7)),
                    ActionChip(avatar: const Icon(Icons.fast_rewind_rounded, size: 16), label: Text(tr('admin_shift_minus')), onPressed: () => _shiftFollowing(i, -7)),
                  ]),
                ],
              ),
            ),
          const SizedBox(height: 18),

          // ---------- Outils ----------
          Text(tr('admin_tools'), style: tt.titleLarge?.copyWith(color: cs.primary)),
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.notifications_active_rounded),
                title: Text(tr('admin_test_notif')),
                subtitle: Text(tr('admin_test_notif_sub')),
                onTap: () async {
                  await NotificationService.requestPermission();
                  await NotificationService.showTest(tr('notif_release_title'), tr('notif_release_body', {'n': 5}));
                },
              ),
              ListTile(
                leading: const Icon(Icons.system_update_rounded),
                title: Text(tr('update_check')),
                subtitle: Text(tr('version', {'v': AppConfig.version})),
                onTap: _checkUpdate,
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
