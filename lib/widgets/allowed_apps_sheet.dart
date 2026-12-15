import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../controllers/focus_controller.dart';
import '../controllers/shield_controller.dart';
import '../l10n/app_strings.dart';
import '../models/installed_app.dart';
import '../theme/app_theme.dart';
import 'common.dart';

/// Opens the Allowed Apps picker. Returns true when the selection was saved.
///
/// The picker is only available before locking: while a focus session is
/// running the whitelist is frozen and this returns null with a notice.
Future<bool?> showAllowedAppsSheet(BuildContext context) {
  final s = context.strings;
  if (context.read<FocusController>().isSessionActive) {
    showMentoSnack(context, s.t('lock.appsLockedSheet'));
    return Future<bool?>.value(null);
  }
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _AllowedAppsSheet(),
  );
}

class _AllowedAppsSheet extends StatefulWidget {
  const _AllowedAppsSheet();

  @override
  State<_AllowedAppsSheet> createState() => _AllowedAppsSheetState();
}

class _AllowedAppsSheetState extends State<_AllowedAppsSheet> {
  final TextEditingController _search = TextEditingController();
  late Set<String> _selected;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final controller = context.read<ShieldController>();
    _selected = controller.allowedPackages.toSet();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      controller.loadInstalledApps();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final controller = context.read<ShieldController>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final s = context.strings;
    try {
      await controller.saveAllowedPackages(_selected.toList());
      if (!mounted) return;
      navigator.pop(true);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(s.t('lock.allowedSaved')),
            duration: const Duration(seconds: 2),
          ),
        );
    } on AllowedAppsLockedException {
      if (!mounted) return;
      setState(() => _saving = false);
      showMentoSnack(context, s.t('lock.appsLockedSheet'));
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showMentoSnack(context, s.t('auth.genericError'), error: true);
    }
  }

  List<InstalledApp> _filtered(List<InstalledApp> apps) {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return apps;
    return apps
        .where(
          (app) =>
              app.name.toLowerCase().contains(query) ||
              app.packageName.toLowerCase().contains(query),
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    final controller = context.watch<ShieldController>();
    final apps = _filtered(controller.installedApps);
    final screenHeight = MediaQuery.sizeOf(context).height;

    return SizedBox(
      height: screenHeight * 0.86,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 10),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        s.t('lock.allowedApps'),
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        s.t('lock.allowedAppsSubtitle'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _selected = <String>{};
                    });
                  },
                  child: Text(s.t('common.cancel')),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: s.t('lock.searchApps'),
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: s.t('common.close'),
                        onPressed: () {
                          _search.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: <Widget>[
                MentoPill(
                  label: s.t('lock.appsSelected', args: <String, Object>{
                    'count': _selected.length,
                  }),
                  icon: Icons.verified_user_outlined,
                  color: p.cyan,
                  dense: true,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.t('lock.quickDialerNote'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: p.textMuted,
                      fontSize: 11.5,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _buildBody(context, controller, apps, s),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_rounded, size: 20),
                label: Text(s.t('lock.saveAllowed')),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ShieldController controller,
    List<InstalledApp> apps,
    AppStrings s,
  ) {
    final p = context.palette;
    final theme = Theme.of(context);

    if (controller.appsLoading && controller.installedApps.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const CircularProgressIndicator(strokeWidth: 2.6),
            const SizedBox(height: 14),
            Text(
              s.t('lock.loadingApps'),
              style: theme.textTheme.bodySmall?.copyWith(color: p.textSecondary),
            ),
          ],
        ),
      );
    }

    if (apps.isEmpty) {
      final unavailable = controller.appsUnavailable || !controller.isAndroid;
      return SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: MentoEmptyState(
          icon: unavailable
              ? Icons.android_rounded
              : Icons.search_off_rounded,
          title: unavailable
              ? s.t('lock.allowedApps')
              : s.t('lock.noAppsFound'),
          body: unavailable
              ? s.t('lock.appsUnavailable')
              : s.t('lock.noAppsFound'),
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 104,
        mainAxisExtent: 112,
        crossAxisSpacing: 6,
        mainAxisSpacing: 4,
      ),
      itemCount: apps.length,
      itemBuilder: (context, index) {
        final app = apps[index];
        final selected = _selected.contains(app.packageName);
        return _AppGridCell(
          app: app,
          selected: selected,
          onTap: () {
            setState(() {
              if (selected) {
                _selected.remove(app.packageName);
              } else {
                _selected.add(app.packageName);
              }
            });
          },
        );
      },
    );
  }
}

class _AppGridCell extends StatelessWidget {
  const _AppGridCell({
    required this.app,
    required this.selected,
    required this.onTap,
  });

  final InstalledApp app;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);

    return Semantics(
      button: true,
      selected: selected,
      label: app.name,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
            decoration: BoxDecoration(
              color: selected
                  ? p.primary.withValues(alpha: p.isDark ? 0.22 : 0.10)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? p.cyan : Colors.transparent,
                width: 1.3,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        color: p.cardHigh,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: AppIconView(app: app, size: 46),
                    ),
                    if (selected)
                      Positioned(
                        top: -5,
                        right: -5,
                        child: Container(
                          width: 21,
                          height: 21,
                          decoration: BoxDecoration(
                            color: p.emerald,
                            shape: BoxShape.circle,
                            border: Border.all(color: p.card, width: 2),
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 13,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  app.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: selected ? p.textPrimary : p.textSecondary,
                    fontSize: 11.5,
                    height: 1.2,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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

/// Renders a real app icon decoded from the native Base64 PNG, or a tidy
/// placeholder when no icon is available.
class AppIconView extends StatelessWidget {
  const AppIconView({super.key, required this.app, this.size = 44});

  final InstalledApp app;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bytes = app.iconBytes;
    if (bytes != null && bytes.isNotEmpty) {
      return Image.memory(
        bytes,
        width: size,
        height: size,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => _placeholder(p),
      );
    }
    return _placeholder(p);
  }

  Widget _placeholder(MentoPalette p) {
    return Container(
      width: size,
      height: size,
      color: p.cardHigh,
      alignment: Alignment.center,
      child: Icon(Icons.android_rounded, size: size * 0.55, color: p.cyan),
    );
  }
}

/// Horizontal launcher for whitelisted apps, shown on the Focus screen both
/// while idle (preview) and during a session.
///
/// Set [canEdit] to false while a focus session is locked: the allowed apps
/// can still be opened, but the list itself can only be changed before
/// locking.
class AllowedAppsLauncher extends StatelessWidget {
  const AllowedAppsLauncher({
    super.key,
    this.onLaunch,
    this.canEdit = true,
  });

  /// Optional override; defaults to `ShieldController.launchApp`.
  final Future<void> Function(String packageName)? onLaunch;

  /// Whether the "Choose apps" action is offered. False while locked.
  final bool canEdit;

  Future<void> _launch(BuildContext context, String packageName) async {
    if (onLaunch != null) {
      await onLaunch!(packageName);
      return;
    }
    final s = context.strings;
    final controller = context.read<ShieldController>();
    final outcome = await controller.launchApp(packageName);
    if (!context.mounted) return;
    switch (outcome) {
      case LaunchOutcome.launched:
        break;
      case LaunchOutcome.unsupported:
        showMentoSnack(context, s.t('lock.noLaunchOnPlatform'));
      case LaunchOutcome.notAllowed:
        showMentoSnack(context, s.t('lock.appNotAllowed'), error: true);
      case LaunchOutcome.failed:
        showMentoSnack(context, s.t('lock.launchFailed'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    final controller = context.watch<ShieldController>();
    final allowed = controller.allowedPackages;
    final installedByPackage = <String, InstalledApp>{
      for (final app in controller.installedApps) app.packageName: app,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    s.t('lock.allowedApps'),
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    s.t('lock.allowedAppsSubtitle'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (canEdit)
              TextButton.icon(
                onPressed: () => showAllowedAppsSheet(context),
                icon: const Icon(Icons.tune_rounded, size: 17),
                label: Text(s.t('lock.chooseApps')),
              ),
          ],
        ),
        if (!canEdit) ...<Widget>[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.lock_outline_rounded,
                  size: 14,
                  color: p.textMuted,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  s.t('lock.appsLockedHint'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: p.textMuted,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        if (allowed.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: p.warningSoft,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.amber.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: <Widget>[
                Icon(Icons.lock_outline_rounded, size: 18, color: p.amber),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    s.t(
                      canEdit
                          ? 'lock.noAllowedApps'
                          : 'lock.noAllowedAppsLocked',
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: p.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: allowed.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final packageName = allowed[index];
                final app = installedByPackage[packageName] ??
                    InstalledApp(name: _friendlyPackage(packageName), packageName: packageName);
                return _LauncherTile(
                  app: app,
                  onTap: () => _launch(context, packageName),
                );
              },
            ),
          ),
      ],
    );
  }

  static String _friendlyPackage(String packageName) {
    final parts = packageName.split('.');
    if (parts.isEmpty) return packageName;
    final tail = parts.last;
    if (tail.isEmpty) return packageName;
    return tail[0].toUpperCase() + tail.substring(1);
  }
}

class _LauncherTile extends StatelessWidget {
  const _LauncherTile({required this.app, required this.onTap});

  final InstalledApp app;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: app.name,
      child: Material(
        color: p.cardHigh,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            width: 78,
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: p.card,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: AppIconView(app: app, size: 40),
                ),
                const SizedBox(height: 7),
                Text(
                  app.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: p.textSecondary,
                    fontSize: 11,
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
