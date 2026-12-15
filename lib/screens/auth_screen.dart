import 'package:flutter/material.dart';

import '../config.dart';
import '../repo.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();

  bool _signUp = false;
  bool _busy = false;
  bool _hidePassword = true;
  String? _codeError;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _codeError = null);
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      if (_signUp) {
        if (!await Repo.checkJoinCode(_code.text)) {
          setState(() => _codeError = 'Wrong join code');
          return;
        }
        final needsConfirm = await Repo.signUp(
          name: _name.text,
          email: _email.text,
          password: _password.text,
          joinCode: _code.text,
        );
        if (needsConfirm && mounted) {
          await showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
              icon: const Icon(Icons.mark_email_read_outlined),
              title: const Text('Check your email'),
              content: Text(
                'We sent a confirmation link to ${_email.text.trim()}. '
                'Open it, then come back and sign in.',
              ),
              actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
            ),
          );
          setState(() => _signUp = false);
        }
      } else {
        await Repo.signIn(_email.text, _password.text);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    final controller = TextEditingController(text: _email.text);
    final email = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Reset password'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Your email'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(c, controller.text),
            child: const Text('Send link'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (email == null || email.trim().isEmpty || !mounted) return;
    try {
      await Repo.sendPasswordReset(email);
      if (mounted) showSnack(context, 'If that account exists, a reset link is on its way.');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(kBrandColor, scheme.surface, 0.15)!,
              Color.lerp(const Color(0xFF8E4EC6), scheme.surface, 0.25)!,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 24, offset: Offset(0, 8)),
                        ],
                      ),
                      child: const AppLogo(size: 92),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      AppConfig.appName,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Every class, every day: shared notes in one place.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(color: Colors.white70),
                    ),
                    const SizedBox(height: 28),
                    Card(
                      color: scheme.surface,
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Form(
                          key: _form,
                          child: AutofillGroup(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SegmentedButton<bool>(
                                  segments: const [
                                    ButtonSegment(value: false, label: Text('Sign in')),
                                    ButtonSegment(value: true, label: Text('Create account')),
                                  ],
                                  selected: {_signUp},
                                  showSelectedIcon: false,
                                  onSelectionChanged: _busy
                                      ? null
                                      : (s) => setState(() {
                                          _signUp = s.first;
                                          _codeError = null;
                                        }),
                                ),
                                const SizedBox(height: 20),
                                if (_signUp) ...[
                                  TextFormField(
                                    controller: _name,
                                    textCapitalization: TextCapitalization.words,
                                    autofillHints: const [AutofillHints.name],
                                    textInputAction: TextInputAction.next,
                                    maxLength: 40,
                                    decoration: const InputDecoration(
                                      labelText: 'Your name',
                                      prefixIcon: Icon(Icons.person_outline),
                                      counterText: '',
                                    ),
                                    validator: (v) => (v ?? '').trim().isEmpty
                                        ? 'Tell classmates who you are'
                                        : null,
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                TextFormField(
                                  controller: _email,
                                  keyboardType: TextInputType.emailAddress,
                                  autofillHints: const [AutofillHints.email],
                                  textInputAction: TextInputAction.next,
                                  decoration: const InputDecoration(
                                    labelText: 'Email',
                                    prefixIcon: Icon(Icons.alternate_email),
                                  ),
                                  validator: (v) =>
                                      RegExp(r'^\S+@\S+\.\S+$').hasMatch((v ?? '').trim())
                                      ? null
                                      : 'Enter a valid email',
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _password,
                                  obscureText: _hidePassword,
                                  autofillHints: [
                                    _signUp ? AutofillHints.newPassword : AutofillHints.password,
                                  ],
                                  textInputAction: _signUp
                                      ? TextInputAction.next
                                      : TextInputAction.done,
                                  onFieldSubmitted: (_) => _signUp ? null : _submit(),
                                  decoration: InputDecoration(
                                    labelText: 'Password',
                                    prefixIcon: const Icon(Icons.lock_outline),
                                    suffixIcon: IconButton(
                                      tooltip: _hidePassword ? 'Show password' : 'Hide password',
                                      icon: Icon(
                                        _hidePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                      onPressed: () =>
                                          setState(() => _hidePassword = !_hidePassword),
                                    ),
                                  ),
                                  validator: (v) =>
                                      (v ?? '').length < 6 ? 'At least 6 characters' : null,
                                ),
                                if (_signUp) ...[
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _code,
                                    textInputAction: TextInputAction.done,
                                    onFieldSubmitted: (_) => _submit(),
                                    decoration: InputDecoration(
                                      labelText: 'Class join code',
                                      helperText: 'Ask a classmate for the code',
                                      prefixIcon: const Icon(Icons.key_outlined),
                                      errorText: _codeError,
                                    ),
                                    validator: (v) =>
                                        (v ?? '').trim().isEmpty ? 'Required to join' : null,
                                  ),
                                ],
                                const SizedBox(height: 20),
                                FilledButton(
                                  onPressed: _busy ? null : _submit,
                                  child: _busy
                                      ? const SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(strokeWidth: 2.5),
                                        )
                                      : Text(_signUp ? 'Create account' : 'Sign in'),
                                ),
                                if (!_signUp)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: TextButton(
                                      onPressed: _busy ? null : _forgotPassword,
                                      child: const Text('Forgot password?'),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
