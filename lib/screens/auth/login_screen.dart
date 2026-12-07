import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../data/repositories/auth_repository.dart';
import '../../providers/auth_providers.dart';
import '../../providers/firebase_providers.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/form_error_banner.dart';
import '../../widgets/primary_button.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _empIdController = TextEditingController();
  final _passwordController = TextEditingController();
  final _empIdFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool _obscurePassword = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _empIdController.dispose();
    _passwordController.dispose();
    _empIdFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _loadSavedCredentials(),
    );
  }

  /// Prefills remembered credentials and, on the first login-screen visit
  /// of this launch, automatically signs in with them. After an explicit
  /// sign-out in the same session the fields stay prefilled but no
  /// automatic attempt is made (see CredentialsStore.claimAutoLoginAttempt).
  Future<void> _loadSavedCredentials() async {
    final store = ref.read(credentialsStoreProvider);
    final saved = await store.load();
    if (!mounted || saved == null) {
      return;
    }
    _empIdController.text = saved.empId;
    _passwordController.text = saved.password;
    if (saved.password.isEmpty || !store.claimAutoLoginAttempt()) {
      return;
    }
    await _submit();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await ref
          .read(authRepositoryProvider)
          .signIn(
            empId: _empIdController.text,
            password: _passwordController.text,
          );
      await ref
          .read(credentialsStoreProvider)
          .save(
            empId: _empIdController.text,
            password: _passwordController.text,
          );
      // Clear cached signed-out auth/profile state so the splash screen
      // waits for the new session instead of showing the blocked screen on
      // the first login attempt.
      ref.invalidate(authStateProvider);
      ref.invalidate(currentStaffProvider);
      if (mounted) {
        context.go('/');
      }
    } catch (error) {
      if (isCredentialError(error) && mounted) {
        // The remembered password no longer works (changed/reset):
        // forget it, but keep the employee ID prefilled.
        await ref.read(credentialsStoreProvider).clearPassword();
      }
      if (mounted) {
        setState(() => _error = authErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Scaffold(
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(24, 28, 24, 28 + bottomInset),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: AppLogo(size: 48),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Welcome back',
                      style: Theme.of(
                        context,
                      ).textTheme.headlineSmall?.copyWith(color: AppTheme.ink),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Sign in with your employee ID to continue.',
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
                    ),
                    const SizedBox(height: 18),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Staff sign in',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _empIdController,
                                focusNode: _empIdFocus,
                                enabled: !_loading,
                                textCapitalization:
                                    TextCapitalization.characters,
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.username],
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'[A-Za-z0-9._-]'),
                                  ),
                                ],
                                decoration: const InputDecoration(
                                  labelText: 'Employee ID',
                                  hintText: 'e.g. KIR001',
                                  prefixIcon: Icon(Icons.badge_outlined),
                                ),
                                validator: (value) {
                                  if (value == null || value.trim().isEmpty) {
                                    return 'Enter your employee ID';
                                  }
                                  return null;
                                },
                                onFieldSubmitted: (_) =>
                                    _passwordFocus.requestFocus(),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _passwordController,
                                focusNode: _passwordFocus,
                                enabled: !_loading,
                                obscureText: _obscurePassword,
                                textInputAction: TextInputAction.done,
                                autofillHints: const [AutofillHints.password],
                                decoration: InputDecoration(
                                  labelText: 'Password',
                                  hintText: 'Enter your password',
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                    tooltip: _obscurePassword
                                        ? 'Show password'
                                        : 'Hide password',
                                    onPressed: () => setState(
                                      () =>
                                          _obscurePassword = !_obscurePassword,
                                    ),
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                    ),
                                  ),
                                ),
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return 'Enter your password';
                                  }
                                  return null;
                                },
                                onFieldSubmitted: (_) => _submit(),
                              ),
                              if (_error != null) ...[
                                const SizedBox(height: 12),
                                FormErrorBanner(message: _error!),
                              ],
                              const SizedBox(height: 16),
                              PrimaryButton(
                                label: 'Sign in',
                                onPressed: _submit,
                                loading: _loading,
                                icon: Icons.arrow_forward_rounded,
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: _loading
                                    ? null
                                    : () => context.push('/register'),
                                icon: const Icon(
                                  Icons.person_add_alt_1_rounded,
                                  size: 20,
                                ),
                                label: const Text('Create account'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const _HelpNote(),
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

class _HelpNote extends StatelessWidget {
  const _HelpNote();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline_rounded, size: 18, color: AppTheme.muted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'New staff can create an account with their employee ID. '
            'Existing staff can sign in with their employee ID and password. '
            'For help, contact your in-charge.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppTheme.muted, height: 1.5),
          ),
        ),
      ],
    );
  }
}
