import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_strings.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/auth_scaffold.dart';
import 'email_verification_screen.dart';
import 'login_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  bool _obscure = true;
  bool _obscureConfirm = true;
  bool _submitting = false;
  String? _errorKey;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final form = _formKey.currentState;
    if (form == null || !form.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _errorKey = null;
    });
    final auth = context.read<AuthService>();
    final name = _name.text.trim();
    final email = _email.text.trim();
    final result = await auth.register(
      name: name,
      email: email,
      password: _password.text,
    );
    if (!mounted) return;
    if (!result.isSuccess) {
      setState(() {
        _submitting = false;
        _errorKey = result.errorKey;
      });
      return;
    }
    // Account created and the verification email is on its way. Replace this
    // route with the verification step; AuthGate takes over once verified.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => EmailVerificationScreen(email: email),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = context.strings;
    final theme = Theme.of(context);
    final auth = context.watch<AuthService>();
    final missing = auth.initializationMessage;

    String? validateName(String? value) {
      if ((value ?? '').trim().isEmpty) return s.t('auth.nameRequired');
      return null;
    }

    String? validatePassword(String? value) {
      final v = value ?? '';
      if (v.isEmpty) return s.t('auth.passwordRequired');
      if (v.length < 6) return s.t('auth.passwordTooShort');
      return null;
    }

    String? validateConfirm(String? value) {
      final v = value ?? '';
      if (v.isEmpty) return s.t('auth.confirmRequired');
      if (v != _password.text) return s.t('auth.passwordMismatch');
      return null;
    }

    return AuthScaffold(
      showBrand: false,
      trailing: IconButton(
        tooltip: s.t('common.back'),
        onPressed: _submitting ? null : () => Navigator.of(context).pop(),
        icon: Icon(Icons.arrow_back_rounded, color: p.textSecondary),
      ),
      title: s.t('auth.registerTitle'),
      subtitle: s.t('auth.registerSubtitle'),
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (missing != null) ...<Widget>[
                FirebaseMissingBanner(
                  message: s.t(missing),
                  detail: s.t('auth.notConfiguredDetail'),
                ),
                const SizedBox(height: 14),
              ],
              if (_errorKey != null) ...<Widget>[
                AuthErrorPanel(message: s.t(_errorKey!)),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _name,
                enabled: !_submitting,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const <String>[AutofillHints.name],
                validator: validateName,
                decoration: InputDecoration(
                  labelText: s.t('auth.name'),
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                enabled: !_submitting,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const <String>[AutofillHints.email],
                autocorrect: false,
                textDirection: TextDirection.ltr,
                validator: (v) {
                  final value = v?.trim() ?? '';
                  if (value.isEmpty) return s.t('auth.emailRequired');
                  if (!isValidEmail(value)) return s.t('auth.emailInvalid');
                  return null;
                },
                decoration: InputDecoration(
                  labelText: s.t('auth.email'),
                  hintText: 'you@example.com',
                  prefixIcon: const Icon(Icons.mail_outline_rounded),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                enabled: !_submitting,
                obscureText: _obscure,
                textInputAction: TextInputAction.next,
                autofillHints: const <String>[AutofillHints.newPassword],
                validator: validatePassword,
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
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirm,
                enabled: !_submitting,
                obscureText: _obscureConfirm,
                textInputAction: TextInputAction.done,
                autofillHints: const <String>[AutofillHints.newPassword],
                onFieldSubmitted: (_) => _submit(),
                validator: validateConfirm,
                decoration: InputDecoration(
                  labelText: s.t('auth.confirmPassword'),
                  prefixIcon: const Icon(Icons.lock_reset_rounded),
                  suffixIcon: IconButton(
                    tooltip: s.t(
                      _obscureConfirm ? 'auth.showPassword' : 'auth.hidePassword',
                    ),
                    onPressed: () =>
                        setState(() => _obscureConfirm = !_obscureConfirm),
                    icon: Icon(
                      _obscureConfirm
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _submitting ? null : _submit,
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
                          Text(s.t('auth.creatingAccount')),
                        ],
                      )
                    : Text(s.t('auth.createAccountButton')),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      s.t('auth.haveAccount'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: Text(s.t('auth.signInLink')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
