import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/config/env.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../auth/providers/auth_provider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.currentUser;

    return AppScaffold(
      title: 'Settings',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.medium),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Current session',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.small),
                  Text('User: ${user?.displayName ?? 'Unknown'}'),
                  Text('Email: ${user?.email ?? 'Unknown'}'),
                  Text('Access: ${user?.accountBadge ?? 'Unknown'}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.medium),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.medium),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Environment',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.small),
                  Text('API base URL: ${Env.apiBaseUrl}'),
                  const SizedBox(height: AppSpacing.small),
                  const Text(
                    'Future expansion: selected site context, offline sync preferences, and role-aware feature toggles.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
