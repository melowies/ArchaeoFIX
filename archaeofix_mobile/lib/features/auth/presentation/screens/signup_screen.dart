import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../providers/auth_provider.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  String? _confirmPasswordValidator(String? value) {
    final requiredMessage = Validators.requiredField(
      value,
      label: 'Confirm password',
    );
    if (requiredMessage != null) {
      return requiredMessage;
    }

    if (value!.trim() != _passwordController.text.trim()) {
      return 'Passwords do not match.';
    }

    return null;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final authProvider = context.read<AuthProvider>();
    final success = await authProvider.signUp(
      fullName: _fullNameController.text.trim(),
      email: _emailController.text.trim(),
      password: _passwordController.text.trim(),
    );

    if (!mounted) {
      return;
    }

    if (success) {
      final user = authProvider.currentUser;
      final destination = user?.hasActiveMembership != true
          ? AppRoutes.noExcavationAccess
          : user?.isSupervisor == true
          ? AppRoutes.supervisorDashboard
          : user?.isExpertArchaeologist == true
          ? AppRoutes.expertDashboard
          : AppRoutes.home;
      context.go(destination);
      return;
    }

    final message = authProvider.errorMessage;
    if (message != null && message.isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();

    return AppScaffold(
      title: 'Create account',
      scrollable: true,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sign up to start documenting fragments.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: AppSpacing.large),
            AppTextField(
              controller: _fullNameController,
              label: 'Full name',
              hintText: 'Jane Doe',
              validator: (value) =>
                  Validators.requiredField(value, label: 'Full name'),
            ),
            const SizedBox(height: AppSpacing.medium),
            AppTextField(
              controller: _emailController,
              label: 'Email',
              hintText: 'name@example.com',
              keyboardType: TextInputType.emailAddress,
              validator: Validators.email,
            ),
            const SizedBox(height: AppSpacing.medium),
            AppTextField(
              controller: _passwordController,
              label: 'Password',
              hintText: 'At least 8 characters',
              obscureText: _obscurePassword,
              validator: Validators.password,
              suffixIcon: IconButton(
                onPressed: () {
                  setState(() {
                    _obscurePassword = !_obscurePassword;
                  });
                },
                icon: Icon(
                  _obscurePassword ? Icons.visibility : Icons.visibility_off,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.medium),
            AppTextField(
              controller: _confirmPasswordController,
              label: 'Confirm password',
              hintText: 'Re-enter your password',
              obscureText: _obscureConfirmPassword,
              validator: _confirmPasswordValidator,
              suffixIcon: IconButton(
                onPressed: () {
                  setState(() {
                    _obscureConfirmPassword = !_obscureConfirmPassword;
                  });
                },
                icon: Icon(
                  _obscureConfirmPassword
                      ? Icons.visibility
                      : Icons.visibility_off,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.large),
            AppButton(
              label: 'Create account',
              isLoading: authProvider.isBusy,
              onPressed: authProvider.isBusy ? null : _submit,
            ),
            const SizedBox(height: AppSpacing.medium),
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed: authProvider.isBusy
                    ? null
                    : () => context.go(AppRoutes.login),
                child: const Text('Already have an account? Sign in'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
