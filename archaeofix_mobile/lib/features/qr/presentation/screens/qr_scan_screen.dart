import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../shared/widgets/app_scaffold.dart';

class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final MobileScannerController _scannerController = MobileScannerController();

  String? _scannedValue;

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  Future<void> _resetScanner() async {
    setState(() {
      _scannedValue = null;
    });
    await _scannerController.start();
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'QR scan',
      actions: [
        IconButton(
          tooltip: 'Scan again',
          onPressed: _resetScanner,
          icon: const Icon(Icons.refresh),
        ),
      ],
      scrollable: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Scan a QR tag and capture its value for a future site or fragment lookup flow.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: AppSpacing.large),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: MobileScanner(
                controller: _scannerController,
                onDetect: (capture) async {
                  final barcode = capture.barcodes.isNotEmpty
                      ? capture.barcodes.first
                      : null;
                  final rawValue = barcode?.rawValue;

                  if (rawValue == null || _scannedValue == rawValue) {
                    return;
                  }

                  setState(() {
                    _scannedValue = rawValue;
                  });

                  await _scannerController.stop();
                },
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.large),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.medium),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Scanned value',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.small),
                  SelectableText(_scannedValue ?? 'No QR code scanned yet.'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
