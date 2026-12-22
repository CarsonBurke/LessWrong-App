import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/cubit/auth_cubit.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Signs in with a password, or by way of the site's own page.
class SignInPage extends StatefulWidget {
  const SignInPage({super.key});

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _login = TextEditingController();
  final _password = TextEditingController();
  bool _isObscured = true;
  bool _isBusy = false;
  String? _error;

  @override
  void dispose() {
    _login.dispose();
    _password.dispose();
    super.dispose();
  }

  bool get _isFilled =>
      _login.text.trim().isNotEmpty && _password.text.isNotEmpty;

  /// What went wrong was about what has now been changed.
  void _onChanged(String _) {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _submit() async {
    if (_isBusy || !_isFilled) return;
    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      await context.read<AuthCubit>().signIn(
        _login.text.trim(),
        _password.text,
      );
      TextInput.finishAutofillContext();
      _leave();
    } on Object catch (error) {
      if (!mounted) return;
      final l10n = context.l10n;
      setState(() {
        _isBusy = false;
        _error = switch (error) {
          ApiException() => error.localizedMessage(l10n),
          // The device would not keep the session.
          _ => l10n.errorUnknown,
        };
      });
    }
  }

  Future<void> _useWebsite() async {
    if (await context.push<bool>('/sign-in/web') ?? false) _leave();
  }

  void _leave() {
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  Future<void> _resetPassword() async {
    final l10n = context.l10n;
    final email = await showDialog<String>(
      context: context,
      builder: (_) => _ResetDialog(
        initialEmail: _login.text.contains('@') ? _login.text.trim() : '',
      ),
    );
    if (email == null || email.isEmpty || !mounted) return;
    try {
      await context.read<AuthCubit>().requestPasswordReset(email);
      if (mounted) context.showMessage(l10n.passwordResetSent);
    } on ApiException catch (error) {
      if (mounted) context.showFailure(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ReadableWidth(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: CompassMark(size: 48),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(l10n.signInTitle, style: theme.textTheme.headlineMedium),
              const SizedBox(height: AppSpacing.xl),
              AutofillGroup(
                child: Column(
                  children: [
                    TextField(
                      controller: _login,
                      enabled: !_isBusy,
                      autocorrect: false,
                      onChanged: _onChanged,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [
                        AutofillHints.username,
                        AutofillHints.email,
                      ],
                      decoration: InputDecoration(labelText: l10n.signInName),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: _password,
                      enabled: !_isBusy,
                      obscureText: _isObscured,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.password],
                      onChanged: _onChanged,
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: l10n.password,
                        suffixIcon: IconButton(
                          tooltip: _isObscured
                              ? l10n.passwordShow
                              : l10n.passwordHide,
                          icon: Icon(
                            _isObscured
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _isObscured = !_isObscured),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.md),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      error,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.lg),
              ListenableBuilder(
                listenable: Listenable.merge([_login, _password]),
                builder: (_, _) => FilledButton(
                  onPressed: _isBusy || !_isFilled ? null : _submit,
                  child: _isBusy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(l10n.signIn),
                ),
              ),
              TextButton(
                onPressed: _isBusy ? null : _resetPassword,
                child: Text(l10n.passwordForgot),
              ),
              const SizedBox(height: AppSpacing.lg),
              const Divider(),
              const SizedBox(height: AppSpacing.lg),
              OutlinedButton(
                onPressed: _isBusy ? null : _useWebsite,
                child: Text(l10n.signInOnWebsite),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                l10n.signInGoogleHint,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResetDialog extends StatefulWidget {
  const _ResetDialog({required this.initialEmail});

  final String initialEmail;

  @override
  State<_ResetDialog> createState() => _ResetDialogState();
}

class _ResetDialogState extends State<_ResetDialog> {
  late final _email = TextEditingController(text: widget.initialEmail);

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    void submit() => Navigator.pop(context, _email.text.trim());
    return AlertDialog(
      title: Text(l10n.passwordForgot),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.passwordResetExplanation),
          const SizedBox(height: AppSpacing.lg),
          TextField(
            controller: _email,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(labelText: l10n.email),
            onSubmitted: (_) => submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: submit, child: Text(l10n.send)),
      ],
    );
  }
}
