import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/date_utils.dart';
import '../../data/models/staff.dart';
import '../../data/models/staff_directory_entry.dart';
import '../../data/repositories/registration_repository.dart';
import '../../providers/auth_providers.dart';
import '../../providers/firebase_providers.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/form_error_banner.dart';
import '../../widgets/primary_button.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _empIdController = TextEditingController();
  final _nameController = TextEditingController();
  final _designationController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _nameFocus = FocusNode();
  final _designationFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _loading = false;
  String _restDay = Staff.restDayNotFixed;
  StaffDirectoryEntry? _directoryEntry;
  bool _checkingDirectory = false;
  bool _recordNotFound = false;
  bool _autoFilled = false;
  int _lookupSeq = 0;
  String? _error;

  @override
  void dispose() {
    _empIdController.dispose();
    _nameController.dispose();
    _designationController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _nameFocus.dispose();
    _designationFocus.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  /// Looks the typed employee number up in the office staff directory
  /// (debounced). A found record prefills name/designation — both stay
  /// editable. A missing record just leaves manual entry.
  void _onEmpIdChanged(String value) {
    final seq = ++_lookupSeq;
    final normalized = StaffDirectoryEntry.normalizeEmpId(value);
    if (_autoFilled) {
      _nameController.clear();
      _designationController.clear();
      _autoFilled = false;
    }
    setState(() {
      _directoryEntry = null;
      _recordNotFound = false;
      _checkingDirectory = normalized.length >= 3;
    });
    if (normalized.length < 3) {
      return;
    }
    Future.delayed(const Duration(milliseconds: 600), () async {
      if (!mounted || seq != _lookupSeq) {
        return;
      }
      StaffDirectoryEntry? entry;
      try {
        entry = await ref
            .read(staffDirectoryGatewayProvider)
            .fetchByEmpId(normalized);
      } catch (_) {
        entry = null;
      }
      if (!mounted || seq != _lookupSeq) {
        return;
      }
      setState(() {
        _checkingDirectory = false;
        _directoryEntry = entry;
        _recordNotFound = entry == null;
        if (entry != null) {
          _nameController.text = entry.name;
          _designationController.text = entry.designation;
          _autoFilled = true;
        }
      });
    });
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
      final credential = await ref
          .read(registrationRepositoryProvider)
          .register(
            empId: _empIdController.text,
            name: _nameController.text,
            password: _passwordController.text,
            restDay: _restDay,
            designation: _designationController.text,
          );

      // The Firestore profile was created in the same transaction. Seeding the
      // local cache makes the very first home load free as well.
      final user = credential.user;
      if (user != null) {
        try {
          await ref
              .read(staffRepositoryProvider)
              .cacheStaff(
                Staff(
                  uid: user.uid,
                  empId: _empIdController.text.trim().toUpperCase(),
                  name: _nameController.text.trim(),
                  designation: _designationController.text.trim(),
                  phone: '',
                  role: _directoryEntry?.role ?? 'staff',
                  active: true,
                  mustChangePassword: false,
                  restDay: _restDay,
                ),
              );
          await ref
              .read(attendanceRepositoryProvider)
              .seedEmptyMonth(user.uid, AppDate.monthStart(AppDate.todayIst()));
        } catch (error) {
          // The account exists; a cache miss only causes one extra read.
          debugPrint(
            'Could not seed the local cache after registration: $error',
          );
        }
      }

      if (!mounted) {
        return;
      }
      ref.invalidate(currentStaffProvider);
      context.go('/');
    } catch (error) {
      if (mounted) {
        setState(() => _error = registrationErrorMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  String? _validateEmpId(String? value) {
    final empId = (value ?? '').trim().toUpperCase();
    if (empId.isEmpty) {
      return 'Enter your employee ID';
    }
    if (!RegExp(r'^[A-Z0-9][A-Z0-9._-]{1,18}[A-Z0-9]$').hasMatch(empId)) {
      return 'Use 3–20 characters (letters, numbers, dot, dash or underscore)';
    }
    return null;
  }

  String? _validateName(String? value) {
    final name = (value ?? '').trim();
    if (name.length < 2) {
      return 'Enter your full name';
    }
    if (name.length > 80) {
      return 'Name is too long';
    }
    return null;
  }

  String? _validateDesignation(String? value) {
    final designation = (value ?? '').trim();
    if (designation.length < 2) {
      return 'Enter your designation';
    }
    if (designation.length > 60) {
      return 'Designation is too long';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Create a password';
    }
    if (value.length < 6) {
      return 'Use at least 6 characters';
    }
    return null;
  }

  String? _validateConfirm(String? value) {
    if (value == null || value.isEmpty) {
      return 'Re-enter your password';
    }
    if (value != _passwordController.text) {
      return 'Passwords do not match';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return PopScope(
      canPop: !_loading,
      child: Scaffold(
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
                        'Create your account',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(color: AppTheme.ink),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'New staff can set up a sign-in with their employee ID.',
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
                                  'Staff registration',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 14),
                                TextFormField(
                                  controller: _empIdController,
                                  enabled: !_loading,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.username],
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp(r'[A-Za-z0-9._-]'),
                                    ),
                                    const _UpperCaseTextFormatter(),
                                  ],
                                  decoration: InputDecoration(
                                    labelText: 'Employee ID',
                                    hintText: 'e.g. KIR005',
                                    prefixIcon: const Icon(
                                      Icons.badge_outlined,
                                    ),
                                    suffixIcon: _checkingDirectory
                                        ? const Padding(
                                            padding: EdgeInsets.all(12),
                                            child: SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            ),
                                          )
                                        : _directoryEntry != null
                                        ? const Icon(
                                            Icons.check_circle_rounded,
                                            color: AppTheme.success,
                                            size: 20,
                                          )
                                        : null,
                                  ),
                                  onChanged: _onEmpIdChanged,
                                  validator: _validateEmpId,
                                  onFieldSubmitted: (_) =>
                                      _nameFocus.requestFocus(),
                                ),
                                if (_directoryEntry != null) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.check_circle_rounded,
                                        size: 15,
                                        color: AppTheme.success,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          [
                                            'Staff record found',
                                            if (_directoryEntry!
                                                .workingUnder
                                                .isNotEmpty)
                                              _directoryEntry!.workingUnder,
                                            if (_directoryEntry!
                                                .gradePayLevel
                                                .isNotEmpty)
                                              'Grade ${_directoryEntry!.gradePayLevel}',
                                          ].join(' • '),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AppTheme.success,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ] else if (_recordNotFound) ...[
                                  const SizedBox(height: 6),
                                  const Text(
                                    'No staff record found — fill details manually.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.muted,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _nameController,
                                  focusNode: _nameFocus,
                                  enabled: !_loading,
                                  textCapitalization: TextCapitalization.words,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.name],
                                  decoration: const InputDecoration(
                                    labelText: 'Full name',
                                    hintText: 'e.g. Rahul Kumar',
                                    prefixIcon: Icon(
                                      Icons.person_outline_rounded,
                                    ),
                                  ),
                                  validator: _validateName,
                                  onFieldSubmitted: (_) =>
                                      _designationFocus.requestFocus(),
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  controller: _designationController,
                                  focusNode: _designationFocus,
                                  enabled: !_loading,
                                  textCapitalization: TextCapitalization.words,
                                  textInputAction: TextInputAction.next,
                                  decoration: const InputDecoration(
                                    labelText: 'Designation',
                                    hintText: 'e.g. Technician',
                                    prefixIcon: Icon(
                                      Icons.work_outline_rounded,
                                    ),
                                  ),
                                  validator: _validateDesignation,
                                  onFieldSubmitted: (_) =>
                                      _passwordFocus.requestFocus(),
                                ),
                                const SizedBox(height: 12),
                                _PasswordField(
                                  controller: _passwordController,
                                  focusNode: _passwordFocus,
                                  enabled: !_loading,
                                  label: 'Password',
                                  hint: 'At least 6 characters',
                                  obscure: _obscurePassword,
                                  onToggle: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                  validator: _validatePassword,
                                  onSubmitted: (_) =>
                                      _confirmFocus.requestFocus(),
                                ),
                                const SizedBox(height: 12),
                                _PasswordField(
                                  controller: _confirmController,
                                  focusNode: _confirmFocus,
                                  enabled: !_loading,
                                  label: 'Confirm password',
                                  hint: 'Enter password again',
                                  obscure: _obscureConfirm,
                                  onToggle: () => setState(
                                    () => _obscureConfirm = !_obscureConfirm,
                                  ),
                                  validator: _validateConfirm,
                                  onSubmitted: (_) => _submit(),
                                  textInputAction: TextInputAction.done,
                                ),
                                const SizedBox(height: 12),
                                DropdownButtonFormField<String>(
                                  initialValue: _restDay,
                                  decoration: const InputDecoration(
                                    labelText: 'Rest day',
                                    prefixIcon: Icon(Icons.weekend_outlined),
                                    helperText:
                                        'This day auto-marks as rest every '
                                        'week. Choose Not fixed if it keeps '
                                        'changing.',
                                    helperMaxLines: 2,
                                  ),
                                  items: [
                                    for (final key in Staff.allRestDayKeys)
                                      DropdownMenuItem(
                                        value: key,
                                        child: Text(Staff.labelForRestDay(key)),
                                      ),
                                  ],
                                  onChanged: _loading
                                      ? null
                                      : (value) {
                                          if (value != null) {
                                            setState(() => _restDay = value);
                                          }
                                        },
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: AppTheme.background,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: AppTheme.line),
                                  ),
                                  child: const Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.info_outline_rounded,
                                        size: 18,
                                        color: AppTheme.muted,
                                      ),
                                      SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'Check your employee ID carefully — it becomes your login ID and cannot be changed later. You can sign in with it on any phone.',
                                          style: TextStyle(
                                            color: AppTheme.muted,
                                            fontSize: 12.5,
                                            height: 1.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (_error != null) ...[
                                  const SizedBox(height: 12),
                                  FormErrorBanner(message: _error!),
                                ],
                                const SizedBox(height: 16),
                                PrimaryButton(
                                  label: 'Create account',
                                  onPressed: _submit,
                                  loading: _loading || _checkingDirectory,
                                  icon: Icons.person_add_alt_1_rounded,
                                ),
                                const SizedBox(height: 8),
                                TextButton(
                                  onPressed: _loading
                                      ? null
                                      : () => context.go('/login'),
                                  child: const Text(
                                    'Already have an account? Sign in',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const _HelpNote(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PasswordField extends StatelessWidget {
  const _PasswordField({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.label,
    required this.hint,
    required this.obscure,
    required this.onToggle,
    required this.validator,
    required this.onSubmitted,
    this.textInputAction = TextInputAction.next,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final String label;
  final String hint;
  final bool obscure;
  final VoidCallback onToggle;
  final FormFieldValidator<String> validator;
  final ValueChanged<String> onSubmitted;
  final TextInputAction textInputAction;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      obscureText: obscure,
      textInputAction: textInputAction,
      autofillHints: const [AutofillHints.newPassword],
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: const Icon(Icons.lock_outline),
        suffixIcon: IconButton(
          tooltip: obscure ? 'Show password' : 'Hide password',
          onPressed: onToggle,
          icon: Icon(
            obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          ),
        ),
      ),
      validator: validator,
      onFieldSubmitted: onSubmitted,
    );
  }
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  const _UpperCaseTextFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}

class _HelpNote extends StatelessWidget {
  const _HelpNote();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.support_agent_rounded,
          size: 18,
          color: AppTheme.muted,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Employee ID already registered or forgot your password? '
            'Contact your office in-charge for help.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppTheme.muted, height: 1.5),
          ),
        ),
      ],
    );
  }
}
