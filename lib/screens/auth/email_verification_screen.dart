import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_strings.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/auth_scaffold.dart';
import '../../widgets/common.dart';
import '../../widgets/hourglass_shield_logo.dart';

/// Mandatory email verification step. Polls Firebase every few seconds, lets
/// the user re-check manually, and resends the email with a 60-second cooldown.
class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({super.key, this.email});

  /// The address the link was sent to. Falls back to the signed-in user.
  final String? email;

  @override
  State<EmailVerificationScreen> createState() => _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  static const Duration pollInterval = Duration(seconds: 3);
  static const Duration tickInterval = Duration(seconds: 1);

  Timer? _pollTimer;
  Timer? _cooldownTimer;
  bool _checking = false;
  bool _resending = false;
  bool _leaving = false;
  bool _justVerified = false;
  String? _errorKey;
  String? _infoKey;
  Duration _cooldown = Duration.zero;

  @override
  void initState() {
    super.initState();
    _cooldown = context.read<AuthService>().resendCooldownRemaining;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _startTimers();
    });
  }

  void _startTimers() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(pollInterval, (_) {
      if (!mounted || _checking || _leaving) return;
      _check(silent: true);
    });
    _syncCooldownTimer();
  }

  void _syncCooldownTimer() {
    final remaining = context.read<AuthService>().resendCooldownRemaining;
    _cooldown = remaining;
    if (remaining <= Duration.zero) {
      _cooldownTimer?.cancel();
      _cooldownTimer = null;
      return;
    }
    _cooldownTimer ??= Timer.periodic(tickInterval, (_) {
      if (!mounted) return;
      final next = context.read<AuthService>().resendCooldownRemaining;
      setState(() => _cooldown = next);
      if (next <= Duration.zero) {
        _cooldownTimer?.cancel();
        _cooldownTimer = null;
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  Future<void> _check({bool silent = false}) async {
    if (_checking || _leaving) return;
    final auth = context.read<AuthService>();
    if (!silent) {
      setState(() {
        _checking = true;
        _errorKey = null;
      });
    } else {
      _checking = true;
    }
    final verified = await auth.checkVerification();
    if (!mounted) return;
    if (verified) {
      _leaveVerified();
      return;
    }
    setState(() {
      _checking = false;
      if (!silent) _errorKey = 'auth.notVerifiedYet';
    });
  }

  void _leaveVerified() {
    if (_leaving) return;
    _leaving = true;
    _pollTimer?.cancel();
    _cooldownTimer?.cancel();
    setState(() {
      _checking = false;
      _justVerified = true;
      _errorKey = null;
    });
    // Let the success frame paint, then return to AuthGate which now routes
    // to the main app.
    Future<void>.delayed(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    });
  }

  Future<void> _resend() async {
    if (_resending || _leaving) return;
    final auth = context.read<AuthService>();
    final s = context.strings;
    if (auth.resendCooldownRemaining > Duration.zero) {
      setState(() => _errorKey = 'auth.cooldownActive');
      return;
    }
    setState(() {
      _resending = true;
      _errorKey = null;
      _infoKey = null;
    });
    final result = await auth.resendVerificationEmail();
    if (!mounted) return;
    setState(() {
      _resending = false;
      if (result.isSuccess) {
        _infoKey = 'auth.resendSent';
        _cooldown = auth.resendCooldownRemaining;
        _errorKey = null;
      } else {
        _errorKey = result.errorKey;
        _cooldown = auth.resendCooldownRemaining;
      }
    });
    if (!mounted) return;
    _syncCooldownTimer();
    final text = result.isSuccess ? s.t('auth.resendSent') : s.t(result.errorKey ?? 'auth.genericError');
    showMentoSnack(context, text, error: !result.isSuccess, success: result.isSuccess);
  }

  Future<void> _signOutToLogin() async {
    if (_leaving) return;
    _leaving = true;
    _pollTimer?.cancel();
    _cooldownTimer?.cancel();
    await context.read<AuthService>().signOut();
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    final auth = context.watch<AuthService>();
    final email = widget.email ?? auth.user?.email ?? '';
    final cooldownSeconds = (_cooldown.inMilliseconds / 1000).ceil();
    final verified = _justVerified || auth.isVerified;

    // If the session was verified elsewhere (e.g. another tab), leave too.
    if (auth.isVerified && !_leaving && !_justVerified) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _leaveVerified();
      });
    }

    return AuthScaffold(
      title: s.t('auth.verificationTitle'),
      subtitle: s.t('auth.verificationSubtitle'),
      trailing: IconButton(
        tooltip: s.t('auth.signOut'),
        onPressed: _leaving ? null : _signOutToLogin,
        icon: Icon(Icons.logout_rounded, color: p.textSecondary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // ---- Animated envelope + shield -----------------------------
          Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              child: verified
                  ? Container(
                      key: const ValueKey<String>('verified'),
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: p.successSoft,
                        border: Border.all(color: p.emerald, width: 1.5),
                      ),
                      child: Icon(
                        Icons.mark_email_read_rounded,
                        color: p.emerald,
                        size: 38,
                      ),
                    )
                  : SizedBox(
                      key: const ValueKey<String>('waiting'),
                      width: 96,
                      height: 96,
                      child: Stack(
                        alignment: Alignment.center,
                        children: <Widget>[
                          const SizedBox(
                            width: 92,
                            height: 92,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.electricCyan,
                            ),
                          ),
                          const HourglassShieldLogo(size: 74, showGlow: false),
                          Positioned(
                            right: 2,
                            bottom: 2,
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: p.primary,
                                shape: BoxShape.circle,
                                border: Border.all(color: p.card, width: 2.5),
                              ),
                              child: const Icon(
                                Icons.mail_outline_rounded,
                                color: Colors.white,
                                size: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 14),
          // ---- Sent-to address -----------------------------------------
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: p.isDark ? const Color(0xFF101A30) : p.cardHigh,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.border),
            ),
            child: Column(
              children: <Widget>[
                Text(
                  s.t('auth.verificationSentTo').toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: p.textMuted,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(Icons.mail_lock_outlined, size: 16, color: p.cyan),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        email,
                        textDirection: TextDirection.ltr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // ---- Status line --------------------------------------------
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (verified)
                Icon(Icons.verified_rounded, size: 17, color: p.emerald)
              else
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: p.cyan,
                    shape: BoxShape.circle,
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: p.cyan.withValues(alpha: 0.65),
                        blurRadius: 7,
                      ),
                    ],
                  ),
                ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  verified
                      ? s.t('auth.verifiedSuccess')
                      : s.t('auth.verificationWaiting'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: verified ? p.emerald : p.cyan,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_errorKey != null && !verified) ...<Widget>[
            AuthErrorPanel(message: s.t(_errorKey!)),
            const SizedBox(height: 12),
          ],
          if (_infoKey != null && _errorKey == null && !verified) ...<Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: p.successSoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.emerald.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: <Widget>[
                  Icon(Icons.mark_email_read_outlined,
                      size: 18, color: p.emerald),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      s.t(_infoKey!),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: p.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          // ---- Check button -------------------------------------------
          FilledButton.icon(
            onPressed: verified || _checking ? null : () => _check(),
            icon: _checking
                ? const SizedBox(
                    width: 17,
                    height: 17,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    verified
                        ? Icons.check_circle_rounded
                        : Icons.refresh_rounded,
                    size: 20,
                  ),
            label: Text(
              verified
                  ? s.t('auth.verifiedSuccess')
                  : _checking
                      ? s.t('auth.checking')
                      : s.t('auth.checkVerification'),
            ),
          ),
          const SizedBox(height: 10),
          // ---- Resend button with cooldown ----------------------------
          OutlinedButton.icon(
            onPressed:
                verified || _resending || cooldownSeconds > 0 ? null : _resend,
            icon: _resending
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.forward_to_inbox_rounded, size: 18),
            label: Text(
              cooldownSeconds > 0
                  ? s.t(
                      'auth.resendIn',
                      args: <String, Object>{'seconds': cooldownSeconds},
                    )
                  : s.t('auth.resendEmail'),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            s.t('auth.verificationHelp'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: p.textMuted,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: _leaving ? null : _signOutToLogin,
            style: TextButton.styleFrom(foregroundColor: p.textSecondary),
            child: Text(s.t('auth.signOut')),
          ),
        ],
      ),
    );
  }
}
