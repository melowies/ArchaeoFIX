import 'package:flutter/material.dart';

import '../../../../shared/widgets/app_loading_indicator.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: Center(
          child: AppLoadingIndicator(label: 'Preparing ArchaeoFIX...'),
        ),
      ),
    );
  }
}
