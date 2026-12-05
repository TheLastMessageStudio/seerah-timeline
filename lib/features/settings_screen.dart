import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/config.dart';
import '../core/premium_widgets.dart';
import '../l10n/strings.dart';
import '../services/update_service.dart';
import 'update_dialog.dart';
import '../state/app_state.dart';
import 'nav.dart';

class SettingsScreen extends StatelessWidget {
  final AppState state;
  const SettingsScreen({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('settings'))),
      body: ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          final patreon = state.patreon;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
            // ---------- Soutien et compte ----------
            _Group(title: tr('set_support'), children: [
              ListTile(
                leading: Icon(state.isPremium ? Icons.verified_rounded : Icons.workspace_premium_outlined,
                    color: state.isPremium ? premiumGoldDeep : cs.primary),
                title: Text(state.isPremium ? tr('premium_active') : tr('free_version'),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(state.isPremium ? tr('tier_label', {'tier': patreon.tierName ?? 'Premium'}) : tr('unlock_rest')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openPaywall(context, state),
              ),
              if (patreon.connected)
                ListTile(
                  leading: const Icon(Icons.account_circle_outlined),
                  title: Text(patreon.accountName != null ? tr('connected_as', {'name': patreon.accountName!}) : tr('pw_linked_title'),
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(tr('set_account_sub')),
                  trailing: TextButton(onPressed: patreon.disconnect, child: Text(tr('pw_disconnect_short'))),
                ),
            ]),

            // ---------- Langue ----------
            _Group(title: tr('language'), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [
                      for (final l in Strings.supported) ButtonSegment(value: l, label: Text(Strings.names[l]!)),
                    ],
                    selected: {state.lang},
                    onSelectionChanged: (v) => state.setLang(v.first),
                  ),
                ),
              ),
            ]),

            // ---------- Apparence ----------
            _Group(title: tr('appearance'), children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: ThemeMode.system, label: Text(tr('theme_auto'))),
                      ButtonSegment(value: ThemeMode.light, label: Text(tr('theme_light'))),
                      ButtonSegment(value: ThemeMode.dark, label: Text(tr('theme_dark'))),
                    ],
                    selected: {state.themeMode},
                    onSelectionChanged: (v) => state.setThemeMode(v.first),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Row(children: [
                  Expanded(child: Text(tr('text_size'), style: tt.bodyMedium)),
                  Text('${(state.textScale * 100).round()} %', style: tt.labelLarge),
                ]),
              ),
              Slider(
                value: state.textScale,
                min: 0.85,
                max: 1.5,
                divisions: 13,
                label: '${(state.textScale * 100).round()} %',
                onChanged: state.setTextScale,
              ),
            ]),

            // ---------- Notifications et mises à jour ----------
            _Group(title: tr('set_notifications'), children: [
              if (!AppConfig.isWeb)
              SwitchListTile(
                secondary: const Icon(Icons.notifications_active_outlined),
                title: Text(tr('notif_setting')),
                subtitle: Text(tr('notif_setting_sub')),
                value: state.releaseNotifications,
                onChanged: state.setReleaseNotifications,
              ),
              if (AppConfig.noSelfUpdate)
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: Text(tr('version', {'v': AppConfig.version})),
                  subtitle: Text(tr(AppConfig.isWeb ? 'web_updates' : 'play_updates')),
                )
              else
              ListTile(
                leading: const Icon(Icons.system_update_rounded),
                title: Text(tr('update_check')),
                subtitle: Text(tr('version', {'v': AppConfig.version})),
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    final info = await UpdateService.check(force: true);
                    if (!context.mounted) return;
                    if (info == null) {
                      messenger.showSnackBar(SnackBar(content: Text(tr('update_none', {'v': AppConfig.version}))));
                    } else {
                      await showUpdateDialog(context, info);
                    }
                  } catch (_) {
                    messenger.showSnackBar(SnackBar(content: Text(tr('update_err'))));
                  }
                },
              ),
            ]),

            // ---------- Données ----------
            _Group(title: tr('data'), children: [
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(tr('reset_progress')),
                subtitle: Text(tr('reset_sub')),
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: Text(tr('reset_q')),
                      content: Text(tr('reset_body')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('cancel'))),
                        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('reset'))),
                      ],
                    ),
                  );
                  if (ok == true) state.resetProgress();
                },
              ),
            ]),

            // ---------- À propos ----------
            _Group(title: tr('set_about'), children: [
              ExpansionTile(
                leading: const Icon(Icons.rule_rounded),
                title: Text(tr('principles')),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                children: [Text(tr('principles_text'), style: tt.bodyMedium?.copyWith(height: 1.5))],
              ),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: Text(tr('privacy')),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => launchUrl(Uri.parse(AppConfig.privacyUrl), mode: LaunchMode.externalApplication),
              ),
            ]),

            if (kDebugMode)
              _Group(title: tr('set_debug'), children: [
                SwitchListTile(
                  secondary: const Icon(Icons.admin_panel_settings_outlined),
                  title: Text(tr('debug_admin')),
                  subtitle: Text(tr('debug_admin_sub')),
                  value: state.debugAdminPreview,
                  onChanged: state.setDebugAdminPreview,
                ),
                SwitchListTile(
                  title: Text(tr('debug_premium')),
                  subtitle: Text(tr('debug_only')),
                  value: state.debugPremium,
                  onChanged: state.setDebugPremium,
                ),
              ]),

            const SizedBox(height: 18),
            Center(child: Text('${tr('app_name')} · ${tr('version', {'v': AppConfig.version})}', style: tt.bodySmall)),
          ]);
        },
      ),
    );
  }
}

class _Group extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Group({required this.title, required this.children});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
          child: Text(title.toUpperCase(),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(letterSpacing: 1.2, fontWeight: FontWeight.w800, color: cs.secondary)),
        ),
        Card(margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias, child: Column(children: children)),
      ]),
    );
  }
}
