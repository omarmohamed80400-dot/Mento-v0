import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_strings.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/hourglass_shield_logo.dart';
import '../home_shell.dart';
import 'email_verification_screen.dart';
import 'login_screen.dart';

/// Routes between the three auth states:
/// signed out → Login, signed in but unverified → Email Verification,
/// verified → the main Mento shell.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key, this.initialTab = 0, this.animate = true});

  /// Tab the main shell opens on (0 Focus, 1 Tasks, 2 Shield).
  final int initialTab;

  /// Freezes decorative animations when false (screenshots/tests).
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final status = context.select<AuthService, AuthStatus>((a) => a.status);
    final Widget child;
    switch (status) {
      case AuthStatus.loading:
        child = const _AuthSplash(key: ValueKey<String>('auth-splash'));
      case AuthStatus.signedOut:
        child = const LoginScreen(key: ValueKey<String>('auth-login'));
      case AuthStatus.unverified:
        child = const EmailVerificationScreen(
          key: ValueKey<String>('auth-verify'),
        );
      case AuthStatus.verified:
        child = HomeShell(
          key: const ValueKey<String>('auth-home'),
          initialIndex: initialTab,
          animate: animate,
        );
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      child: child,
    );
  }
}

class _AuthSplash extends StatelessWidget {
  const _AuthSplash({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: p.isDark
                ? const <Color>[Color(0xFF0E1730), Color(0xFF080E1C)]
                : const <Color>[Color(0xFFEEF4FF), Color(0xFFF8FAFC)],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const HourglassShieldLogo(size: 96),
              const SizedBox(height: 14),
              Text(
                s.t('appName'),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                s.t('tagline'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: p.textSecondary,
                ),
              ),
              const SizedBox(height: 22),
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
