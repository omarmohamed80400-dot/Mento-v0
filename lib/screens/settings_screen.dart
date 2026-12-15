import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/focus_controller.dart';
import '../controllers/settings_controller.dart';
import '../l10n/app_strings.dart';
import '../models/focus_math.dart';
import '../services/auth_service.dart';
import '../services/cloud_context.dart';
import '../theme/app_theme.dart';
import '../widgets/allowed_apps_sheet.dart';
import '../widgets/common.dart';
import '../widgets/duration_picker_sheet.dart';
import '../widgets/setting_tiles.dart';
import 'shield_screen.dart';

/// Settings: account + lock-guarded sign out, instant language and theme
/// switching, focus defaults, permission shortcuts, sync status and about.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _signingOut = false;

  static const List<int> _breakPresets = <int>[1, 3, 5, 10, 15, 20, 30];

  Future<void> _changeDefaultFocus() async {
    final settings = context.read<SettingsController>();
    final focus = context.read<FocusController>();
    final s = context.strings;
    final picked = await showFocusDurationSheet(
      context,
      initialMinutes: settings.defaultFocusMinutes,
      title: s.t('settings.defaultFocus'),
    );
    if (picked == null || !mounted) return;
    await settings.setDefaultFocusMinutes(picked);
    if (!mounted) return;
    focus.applyDefaults(
      focusMinutes: settings.defaultFocusMinutes,
      breakMinutes: settings.defaultBreakMinutes,
      focusLockEnabled: settings.focusLockEnabled,
    );
    if (!mounted) return;
    showMentoSnack(context, s.t('settings.defaultsUpdated'), success: true);
  }

  Future<void> _changeDefaultBreak() async {
    final settings = context.read<SettingsController>();
    final focus = context.read<FocusController>();
    final s = context.strings;
    final picked = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) {
        final p = sheetContext.palette;
        final theme = Theme.of(sheetContext);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                s.t('settings.defaultBreak'),
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final minutes in _breakPresets)
                    MentoChoiceChip(
                      label: s.t(
                        'focus.breakMinutes',
                        args: <String, Object>{'minutes': minutes},
                      ),
                      selected: settings.defaultBreakMinutes == minutes,
                      onTap: () => Navigator.of(sheetContext).pop(minutes),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                s.t('settings.defaultsDesc'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: p.textSecondary,
                ),
              ),
            ],
          ),
        );
      },
    );
    if (picked == null || !mounted) return;
    await settings.setDefaultBreakMinutes(picked);
    if (!mounted) return;
    focus.applyDefaults(
      focusMinutes: settings.defaultFocusMinutes,
      breakMinutes: settings.defaultBreakMinutes,
      focusLockEnabled: settings.focusLockEnabled,
    );
    if (!mounted) return;
    showMentoSnack(context, s.t('settings.defaultsUpdated'), success: true);
  }

  Future<void> _signOut() async {
    if (_signingOut) return;
    final s = context.strings;
    final focus = context.read<FocusController>();
    final auth = context.read<AuthService>();

    // Sign-out is blocked while a Detox Focus Lock session is running.
    if (focus.isSessionActive) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          final p = dialogContext.palette;
          return AlertDialog(
            icon: Icon(Icons.shield_rounded, color: p.amber, size: 30),
            title: Text(s.t('auth.signOutBlockedTitle')),
            content: Text(s.t('auth.signOutBlockedBody')),
            actions: <Widget>[
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(s.t('common.ok')),
              ),
            ],
          );
        },
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          icon: Icon(
            Icons.logout_rounded,
            color: dialogContext.palette.textSecondary,
            size: 28,
          ),
          title: Text(s.t('auth.signOutTitle')),
          content: Text(
            s.t(
              auth.isOffline ? 'auth.signOutBodyOffline' : 'auth.signOutBody',
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(s.t('common.cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(s.t('auth.signOut')),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    setState(() => _signingOut = true);
    await auth.signOut();
    if (!mounted) return;
    // The AuthGate swaps to the login screen once the auth state changes.
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    final settings = context.watch<SettingsController>();
    final auth = context.watch<AuthService>();
    final cloud = context.watch<CloudContext>();
    final focus = context.watch<FocusController>();
    final user = auth.user;
    final displayName = (user?.displayName?.trim().isNotEmpty ?? false)
        ? user!.displayName!.trim()
        : s.t('auth.displayNameDefault');

    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('settings.title')),
        centerTitle: false,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        child: ContentWidth(
          maxWidth: 560,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // ---- Account ------------------------------------------------
              _SectionLabel(text: s.t('settings.account')),
              MentoCard(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 46,
                          height: 46,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: <Color>[
                                AppColors.electricCyan,
                                AppColors.royalBlue,
                              ],
                            ),
                          ),
                          child: Text(
                            _initialOf(displayName),
                            textDirection: TextDirection.ltr,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 19,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Builder(
                                builder: (_) {
                                  final hasEmail = user?.email.isNotEmpty == true;
                                  final subtitle = hasEmail
                                      ? user!.email
                                      : auth.isOffline
                                          ? s.t('settings.offlineLocal')
                                          : s.t('settings.signedInAs');
                                  return Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    // Email addresses are always LTR; the
                                    // offline/local captions follow the UI
                                    // language (so Arabic reads RTL).
                                    textDirection: hasEmail
                                        ? TextDirection.ltr
                                        : null,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: p.textSecondary,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        if (auth.isOffline)
                          MentoPill(
                            label: s.t('settings.offlineMode'),
                            icon: Icons.offline_bolt_outlined,
                            color: p.cyan,
                            dense: true,
                          )
                        else
                          MentoPill(
                            label: auth.isEmailVerified
                                ? s.t('settings.verified')
                                : s.t('settings.unverified'),
                            icon: auth.isEmailVerified
                                ? Icons.verified_rounded
                                : Icons.mark_email_unread_outlined,
                            color: auth.isEmailVerified ? p.emerald : p.amber,
                            dense: true,
                          ),
                        MentoPill(
                          label: _syncLabel(s, cloud.phase),
                          icon: _syncIcon(cloud.phase),
                          color: _syncColor(cloud.phase, p),
                          dense: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _signingOut ? null : _signOut,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: focus.isSessionActive
                            ? p.textMuted
                            : p.crimson,
                        side: BorderSide(
                          color: focus.isSessionActive
                              ? p.border
                              : p.crimson.withValues(alpha: 0.5),
                        ),
                      ),
                      icon: Icon(
                        focus.isSessionActive
                            ? Icons.lock_outline_rounded
                            : Icons.logout_rounded,
                        size: 18,
                      ),
                      label: Text(
                        focus.isSessionActive
                            ? s.t('auth.signOutBlockedShort')
                            : s.t('auth.signOut'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // ---- Language + appearance ---------------------------------
              _SectionLabel(text: s.t('settings.general')),
              MentoCard(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(Icons.translate_rounded, size: 19, color: p.cyan),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s.t('settings.language'),
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.t('settings.languageDesc'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _SelectableTile(
                            label: '${s.t('settings.englishNative')} · English',
                            selected: settings.languageCode == 'en',
                            onTap: () => _setLanguage(settings, 'en'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _SelectableTile(
                            label: '${s.t('settings.arabicNative')} · العربية',
                            selected: settings.languageCode == 'ar',
                            onTap: () => _setLanguage(settings, 'ar'),
                          ),
                        ),
                      ],
                    ),
                    Divider(height: 26, color: p.border),
                    Row(
                      children: <Widget>[
                        Icon(Icons.contrast_rounded, size: 19, color: p.cyan),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s.t('settings.theme'),
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _SelectableTile(
                            label: s.t('settings.themeDark'),
                            icon: Icons.dark_mode_outlined,
                            selected: settings.settings.themeMode == 'dark',
                            onTap: () => settings.setThemeMode('dark'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SelectableTile(
                            label: s.t('settings.themeLight'),
                            icon: Icons.light_mode_outlined,
                            selected: settings.settings.themeMode == 'light',
                            onTap: () => settings.setThemeMode('light'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SelectableTile(
                            label: s.t('settings.themeSystem'),
                            icon: Icons.brightness_auto_outlined,
                            selected: settings.settings.themeMode == 'system',
                            onTap: () => settings.setThemeMode('system'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // ---- Focus defaults ----------------------------------------
              _SectionLabel(text: s.t('settings.defaults')),
              MentoCard(
                padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
                child: Column(
                  children: <Widget>[
                    SettingsRow(
                      icon: Icons.hourglass_top_rounded,
                      title: s.t('settings.defaultFocus'),
                      trailing: _ValueChevron(
                        value: FocusMath.shortLabel(
                          settings.defaultFocusMinutes,
                        ),
                      ),
                      onTap: _changeDefaultFocus,
                    ),
                    Divider(height: 1, color: p.border.withValues(alpha: 0.6)),
                    SettingsRow(
                      icon: Icons.free_breakfast_outlined,
                      iconColor: p.amber,
                      title: s.t('settings.defaultBreak'),
                      trailing: _ValueChevron(
                        value: s.t(
                          'focus.breakMinutes',
                          args: <String, Object>{
                            'minutes': settings.defaultBreakMinutes,
                          },
                        ),
                      ),
                      onTap: _changeDefaultBreak,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // ---- Detox & permissions -----------------------------------
              _SectionLabel(text: s.t('settings.detox')),
              MentoCard(
                padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
                child: Column(
                  children: <Widget>[
                    SettingsRow(
                      icon: Icons.verified_user_outlined,
                      title: s.t('settings.permissions'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ShieldScreen(),
                        ),
                      ),
                    ),
                    Divider(height: 1, color: p.border.withValues(alpha: 0.6)),
                    SettingsRow(
                      icon: Icons.apps_rounded,
                      iconColor: p.emerald,
                      title: s.t('settings.allowedApps'),
                      // Allowed apps can only be changed before locking.
                      subtitle: focus.isSessionActive
                          ? s.t('lock.appsLockedShort')
                          : s.t('shield.allowedAppsSubtitle'),
                      trailing: focus.isSessionActive
                          ? Icon(
                              Icons.lock_outline_rounded,
                              size: 18,
                              color: p.textMuted,
                            )
                          : null,
                      onTap: focus.isSessionActive
                          ? null
                          : () => showAllowedAppsSheet(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // ---- Cloud sync --------------------------------------------
              _SectionLabel(text: s.t('settings.cloud')),
              MentoCard(
                padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                child: Row(
                  children: <Widget>[
                    MentoIconBadge(
                      icon: _syncIcon(cloud.phase),
                      color: _syncColor(cloud.phase, p),
                      size: 40,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            _syncLabel(s, cloud.phase),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontSize: 14.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            cloud.canSync
                                ? s.t('settings.synced')
                                : s.t('settings.syncLocalOnly'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (cloud.canSync)
                      TextButton(
                        onPressed: cloud.phase == SyncPhase.syncing
                            ? null
                            : () => cloud.flush(),
                        child: Text(s.t('settings.syncNow')),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // ---- About --------------------------------------------------
              _SectionLabel(text: s.t('settings.about')),
              MentoCard(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      s.t('settings.brandLine'),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.t('settings.aboutBody'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: p.textSecondary,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      s.t('settings.privacyNote'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: p.textMuted,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _setLanguage(SettingsController settings, String code) async {
    if (settings.languageCode == code) return;
    await settings.setLanguage(code);
    if (!mounted) return;
    showMentoSnack(context, context.strings.t('settings.languageChanged'), success: true);
  }

  static String _initialOf(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'M';
    return trimmed.characters.first.toUpperCase();
  }

  static String _syncLabel(AppStrings s, SyncPhase phase) {
    switch (phase) {
      case SyncPhase.synced:
        return s.t('settings.synced');
      case SyncPhase.syncing:
        return s.t('settings.syncing');
      case SyncPhase.pending:
        return s.t('settings.syncPending');
      case SyncPhase.localOnly:
        return s.t('settings.syncLocalOnly');
    }
  }

  static IconData _syncIcon(SyncPhase phase) {
    switch (phase) {
      case SyncPhase.synced:
        return Icons.cloud_done_outlined;
      case SyncPhase.syncing:
        return Icons.cloud_sync_rounded;
      case SyncPhase.pending:
        return Icons.cloud_upload_outlined;
      case SyncPhase.localOnly:
        return Icons.cloud_off_outlined;
    }
  }

  static Color _syncColor(SyncPhase phase, MentoPalette p) {
    switch (phase) {
      case SyncPhase.synced:
        return p.emerald;
      case SyncPhase.syncing:
      case SyncPhase.pending:
        return p.amber;
      case SyncPhase.localOnly:
        return p.textSecondary;
    }
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: p.textMuted,
              letterSpacing: 1.3,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _SelectableTile extends StatelessWidget {
  const _SelectableTile({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final fg = selected ? Colors.white : p.textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? p.primary : p.cardHigh,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? p.primaryBright : p.border,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (icon != null) ...<Widget>[
                  Icon(icon, size: 18, color: fg),
                  const SizedBox(height: 4),
                ],
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: fg,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    ),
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

class _ValueChevron extends StatelessWidget {
  const _ValueChevron({required this.value});

  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Text(
      value,
      textDirection: TextDirection.ltr,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: p.cyan,
            fontWeight: FontWeight.w700,
          ),
    );
  }
}
