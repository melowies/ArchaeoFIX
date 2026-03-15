import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';

class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.title,
    required this.child,
    this.actions,
    this.scrollable = false,
    this.floatingActionButton,
  });

  final String title;
  final Widget child;
  final List<Widget>? actions;
  final bool scrollable;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    final content = scrollable
        ? SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.large),
            child: child,
          )
        : Padding(
            padding: const EdgeInsets.all(AppSpacing.large),
            child: child,
          );

    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      floatingActionButton: floatingActionButton,
      body: SafeArea(child: content),
    );
  }
}
