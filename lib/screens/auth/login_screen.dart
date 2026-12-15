import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_strings.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/auth_scaffold.dart';
import '../../widgets/common.dart';
import 'register_screen.dart';

final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Exposed for tests so the same validation rules are used everywhere.
bool isValidEmail(String value) => _emailPattern.hasMatch(value.trim());

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;
  bool _googleBusy = false;
  bool _offlineBusy = false;
  String? _errorKey;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value, AppStrings s) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return s.t('auth.emailRequired');
    if (!isValidEmail(v)) return s.t('auth.emailInvalid');
    return null;
  }

  String? _validatePassword(String? value, AppStrings s) {
    final v = value ?? '';
    if (v.isEmpty) return s.t('auth.passwordRequired');
    if (v.length < 6) return s.t('auth.passwordTooShort');
    return null;
  }

  Future<void> _submit() async {
    if (_submitting || _googleBusy) return;
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _errorKey = null;
    });
    final auth = context.read<AuthService>();
    final result = await auth.signIn(
      email: _email.text.trim(),
      password: _password.text,
    );
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _errorKey = result.isSuccess ? null : result.errorKey;
    });
  }

  Future<void> _google() async {
    if (_submitting || _googleBusy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _googleBusy = true;
      _errorKey = null;
    });
    final auth = context.read<AuthService>();
    final result = await auth.signInWithGoogle();
    if (!mounted) return;
    setState(() {
      _googleBusy = false;
      _errorKey = result.isSuccess || result.cancelled ? null : result.errorKey;
    });
  }

  Future<void> _forgotPassword() async {
    final s = context.strings;
    final auth = context.read<AuthService>();
    final controller = TextEditingController(text: _email.text.trim());
    final formKey = GlobalKey<FormState>();
    final sent = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        var busy = false;
        String? errorKey;
        var done = false;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            Future<void> send() async {
              if (busy) return;
              if (!(formKey.currentState?.validate() ?? false)) return;
              setDialogState(() {
                busy = true;
                errorKey = null;
              });
              final result = await auth.sendPasswordResetEmail(
                controller.text.trim(),
              );
              if (!dialogContext.mounted) return;
              if (result.isSuccess) {
                setDialogState(() {
                  busy = false;
                  done = true;
                });
              } else {
                setDialogState(() {
                  busy = false;
                  errorKey = result.errorKey;
                });
              }
            }

            final p = dialogContext.palette;
            final theme = Theme.of(dialogContext);
            return AlertDialog(
              icon: Icon(Icons.lock_reset_rounded, color: p.cyan, size: 30),
              title: Text(s.t('auth.resetPasswordTitle')),
              content: done
                  ? Text(
                      s.t('auth.resetSent'),
                      style: theme.textTheme.bodyMedium,
                    )
                  : Form(
                      key: formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text(
                            s.t('auth.resetPasswordSubtitle'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: p.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: controller,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.done,
                            autofillHints: const <String>[AutofillHints.email],
                            onFieldSubmitted: (_) => send(),
                            validator: (v) => _validateEmail(v, s),
                            decoration: InputDecoration(
                              labelText: s.t('auth.email'),
                              prefixIcon: const Icon(Icons.mail_outline_rounded),
                            ),
                          ),
                          if (errorKey != null) ...<Widget>[
                            const SizedBox(height: 10),
                            AuthErrorPanel(message: s.t(errorKey!)),
                          ],
                        ],
                      ),
                    ),
              actions: done
                  ? <Widget>[
                      FilledButton(
                        onPressed: () => Navigator.of(dialogContext).pop(true),
                        child: Text(s.t('common.done')),
                      ),
                    ]
                  : <Widget>[
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => Navigator.of(dialogContext).pop(false),
                        child: Text(s.t('common.cancel')),
                      ),
                      FilledButton(
                        onPressed: busy ? null : send,
                        child: busy
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(s.t('auth.resetPasswordSend')),
                      ),
                    ],
            );
          },
        );
      },
    );
    controller.dispose();
    if (sent == true && mounted) {
      showMentoSnack(context, s.t('auth.resetSent'), success: true);
    }
  }

  Future<void> _openRegister() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const RegisterScreen()),
    );
  }

  /// Enters local-only mode: no account, no cloud sync, data stays on device.
  Future<void> _continueOffline() async {
    if (_offlineBusy || _submitting || _googleBusy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _offlineBusy = true;
      _errorKey = null;
    });
    await context.read<AuthService>().continueOffline();
    // AuthGate swaps this screen out once the status becomes verified, so
    // only touch state if we are still mounted (e.g. a storage failure).
    if (!mounted) return;
    setState(() => _offlineBusy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    final auth = context.watch<AuthService>();
    final busy = _submitting || _googleBusy || _offlineBusy;
    final missing = auth.initializationMessage;

    return AuthScaffold(
      title: s.t('auth.loginTitle'),
      subtitle: s.t('auth.loginSubtitle'),
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (missing != null) ...<Widget>[
                // Firebase is not configured in this build: email/Google
                // sign-in cannot work, so offer the local-only way in.
                FirebaseMissingBanner(
                  message: s.t(missing),
                  detail: s.t('auth.notConfiguredDetail'),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: busy ? null : _continueOffline,
                  icon: _offlineBusy
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.offline_bolt_outlined, size: 20),
                  label: Text(s.t('auth.continueOffline')),
                ),
                const SizedBox(height: 12),
                Text(
                  s.t('auth.offlineHint'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: p.textSecondary,
                    height: 1.45,
                  ),
                ),
              ] else ...<Widget>[
              if (_errorKey != null) ...<Widget>[
                AuthErrorPanel(message: s.t(_errorKey!)),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _email,
                enabled: !busy,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const <String>[AutofillHints.email],
                autocorrect: false,
                textDirection: TextDirection.ltr,
                validator: (v) => _validateEmail(v, s),
                decoration: InputDecoration(
                  labelText: s.t('auth.email'),
                  hintText: 'you@example.com',
                  prefixIcon: const Icon(Icons.mail_outline_rounded),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                enabled: !busy,
                obscureText: _obscure,
                textInputAction: TextInputAction.done,
                autofillHints: const <String>[AutofillHints.password],
                onFieldSubmitted: (_) => _submit(),
                validator: (v) => _validatePassword(v, s),
                decoration: InputDecoration(
                  labelText: s.t('auth.password'),
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    tooltip: s.t(
                      _obscure ? 'auth.showPassword' : 'auth.hidePassword',
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: busy ? null : _forgotPassword,
                  child: Text(s.t('auth.forgotPassword')),
                ),
              ),
              const SizedBox(height: 6),
              FilledButton(
                onPressed: busy ? null : _submit,
                child: _submitting
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(s.t('auth.signingIn')),
                        ],
                      )
                    : Text(s.t('auth.signIn')),
              ),
              const SizedBox(height: 14),
              AuthDivider(label: s.t('auth.orContinueWith')),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: busy ? null : _google,
                icon: _googleBusy
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      )
                    : const _GoogleGlyph(),
                label: Text(s.t('auth.googleSignIn')),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      s.t('auth.noAccount'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: busy ? null : _openRegister,
                    child: Text(s.t('auth.createAccount')),
                  ),
                ],
              ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A tidy multicolour "G" drawn locally so the Google button keeps working
/// offline and on every platform.
class _GoogleGlyph extends StatelessWidget {
  const _GoogleGlyph();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 19,
      height: 19,
      child: CustomPaint(painter: _GoogleGlyphPainter()),
    );
  }
}

class _GoogleGlyphPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    canvas.save();
    canvas.scale(s, s);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.2
      ..strokeCap = StrokeCap.butt;

    final rect = const Rect.fromLTWH(2.5, 2.5, 19, 19);
    // Red (top), yellow (left), green (bottom), blue (right)
    canvas.drawArc(rect, -2.55, 1.45, false, stroke..color = const Color(0xFFEA4335));
    canvas.drawArc(rect, 2.55, 1.15, false, stroke..color = const Color(0xFFFBBC05));
    canvas.drawArc(rect, 0.75, 1.0, false, stroke..color = const Color(0xFF34A853));
    canvas.drawLine(const Offset(12.2, 12), const Offset(21.2, 12), stroke..color = const Color(0xFF4285F4));
    canvas.drawLine(const Offset(21.2, 12), const Offset(21.0, 8.6), stroke..color = const Color(0xFF4285F4));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
