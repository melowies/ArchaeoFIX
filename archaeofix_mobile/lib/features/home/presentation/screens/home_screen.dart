import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../auth/providers/auth_provider.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.currentUser;
    final colorScheme = Theme.of(context).colorScheme;

    return AppScaffold(
      title: 'ArchaeoFIX',
      scrollable: true,
      actions: [
        IconButton(
          tooltip: 'Settings',
          onPressed: () => context.push(AppRoutes.settings),
          icon: const Icon(Icons.settings_outlined),
        ),
        IconButton(
          tooltip: 'Logout',
          onPressed: () async {
            await context.read<AuthProvider>().logout();
            if (context.mounted) {
              context.go(AppRoutes.login);
            }
          },
          icon: const Icon(Icons.logout),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.large),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome back',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: AppSpacing.xSmall),
                Text(
                  user?.displayName ?? 'Field user',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.small),
                Chip(label: Text(user?.accountBadge ?? 'Not authenticated')),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.large),
          const _NavigationTile(
            title: 'Fragment list',
            subtitle: 'Browse existing ceramic fragment records.',
            icon: Icons.inventory_2_outlined,
            route: AppRoutes.fragments,
          ),
          const SizedBox(height: AppSpacing.medium),
          const _NavigationTile(
            title: 'Add fragment',
            subtitle: 'Create a new fragment record in the field.',
            icon: Icons.add_box_outlined,
            route: AppRoutes.fragmentAdd,
          ),
          const SizedBox(height: AppSpacing.medium),
          const _NavigationTile(
            title: 'Image upload',
            subtitle: 'Select an image and prepare multipart upload.',
            icon: Icons.add_a_photo_outlined,
            route: AppRoutes.upload,
          ),
          const SizedBox(height: AppSpacing.medium),
          const _NavigationTile(
            title: 'QR scan',
            subtitle: 'Scan QR tags and display the captured value.',
            icon: Icons.qr_code_scanner_outlined,
            route: AppRoutes.qr,
          ),
        ],
      ),
    );
  }
}

class _NavigationTile extends StatelessWidget {
  const _NavigationTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.route,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String route;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push(route),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.medium),
          child: Row(
            children: [
              CircleAvatar(radius: 24, child: Icon(icon)),
              const SizedBox(width: AppSpacing.medium),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(subtitle),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
