import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../shared/widgets/app_empty_state.dart';
import '../../../../shared/widgets/app_loading_indicator.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../providers/fragment_provider.dart';

class FragmentListScreen extends StatefulWidget {
  const FragmentListScreen({super.key});

  @override
  State<FragmentListScreen> createState() => _FragmentListScreenState();
}

class _FragmentListScreenState extends State<FragmentListScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<FragmentProvider>();
      unawaited(provider.loadFragments());
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FragmentProvider>();

    return AppScaffold(
      title: 'Fragments',
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: provider.isLoading
              ? null
              : () => provider.loadFragments(forceRefresh: true),
          icon: const Icon(Icons.refresh),
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.fragmentAdd),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      scrollable: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Track documented ceramic fragments and keep the list ready for backend integration.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: AppSpacing.large),
          Expanded(
            child: Builder(
              builder: (context) {
                if (provider.isLoading && provider.fragments.isEmpty) {
                  return const AppLoadingIndicator(
                    label: 'Loading fragments...',
                  );
                }

                if (provider.errorMessage != null &&
                    provider.fragments.isEmpty) {
                  return AppEmptyState(
                    icon: Icons.error_outline,
                    title: 'Could not load fragments',
                    message: provider.errorMessage!,
                    actionLabel: 'Try again',
                    onAction: () => provider.loadFragments(forceRefresh: true),
                  );
                }

                if (provider.fragments.isEmpty) {
                  return AppEmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: 'No fragments yet',
                    message:
                        'Create the first fragment record to start the field workflow.',
                    actionLabel: 'Add fragment',
                    onAction: () => context.push(AppRoutes.fragmentAdd),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () => provider.loadFragments(forceRefresh: true),
                  child: ListView.separated(
                    itemCount: provider.fragments.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.medium),
                    itemBuilder: (context, index) {
                      final fragment = provider.fragments[index];
                      final createdAt = fragment.createdAt != null
                          ? DateFormat.yMMMd().format(fragment.createdAt!)
                          : 'Unknown date';

                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.medium),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      fragment.displayTitle,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  Chip(label: Text(fragment.fragmentCode)),
                                ],
                              ),
                              if (fragment.description.trim().isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.small),
                                Text(fragment.description),
                              ],
                              const SizedBox(height: AppSpacing.medium),
                              Wrap(
                                spacing: AppSpacing.small,
                                runSpacing: AppSpacing.small,
                                children: [
                                  if (fragment.material.isNotEmpty)
                                    Chip(
                                      label: Text(
                                        'Material: ${fragment.material}',
                                      ),
                                    ),
                                  if (fragment.color.isNotEmpty)
                                    Chip(
                                      label: Text('Color: ${fragment.color}'),
                                    ),
                                  Chip(label: Text('Created: $createdAt')),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
