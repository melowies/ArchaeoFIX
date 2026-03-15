import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../models/fragment.dart';
import '../../providers/fragment_provider.dart';

class FragmentAddScreen extends StatefulWidget {
  const FragmentAddScreen({super.key});

  @override
  State<FragmentAddScreen> createState() => _FragmentAddScreenState();
}

class _FragmentAddScreenState extends State<FragmentAddScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fragmentCodeController = TextEditingController();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _materialController = TextEditingController();
  final _colorController = TextEditingController();

  @override
  void dispose() {
    _fragmentCodeController.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    _materialController.dispose();
    _colorController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final fragmentProvider = context.read<FragmentProvider>();
    final fragment = Fragment(
      id: '',
      fragmentCode: _fragmentCodeController.text.trim(),
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
      material: _materialController.text.trim(),
      color: _colorController.text.trim(),
    );

    final createdFragment = await fragmentProvider.createFragment(fragment);

    if (!mounted) {
      return;
    }

    if (createdFragment != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Fragment ${createdFragment.fragmentCode} created.'),
        ),
      );
      context.pop();
      return;
    }

    if (fragmentProvider.errorMessage != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(fragmentProvider.errorMessage!)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final fragmentProvider = context.watch<FragmentProvider>();

    return AppScaffold(
      title: 'Add fragment',
      scrollable: true,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Use representative metadata now, then extend the form later with site, QR, and find spot fields.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: AppSpacing.large),
            AppTextField(
              controller: _fragmentCodeController,
              label: 'Fragment code',
              hintText: 'CF-2026-001',
              validator: (value) =>
                  Validators.requiredField(value, label: 'Fragment code'),
            ),
            const SizedBox(height: AppSpacing.medium),
            AppTextField(
              controller: _titleController,
              label: 'Title',
              hintText: 'Rim fragment',
              validator: (value) =>
                  Validators.requiredField(value, label: 'Title'),
            ),
            const SizedBox(height: AppSpacing.medium),
            AppTextField(
              controller: _descriptionController,
              label: 'Description',
              hintText: 'Short field documentation note',
              maxLines: 4,
            ),
            const SizedBox(height: AppSpacing.medium),
            AppTextField(
              controller: _materialController,
              label: 'Material',
              hintText: 'Earthenware',
            ),
            const SizedBox(height: AppSpacing.medium),
            AppTextField(
              controller: _colorController,
              label: 'Color',
              hintText: 'Red-brown',
            ),
            const SizedBox(height: AppSpacing.large),
            AppButton(
              label: 'Create fragment',
              isLoading: fragmentProvider.isSaving,
              onPressed: fragmentProvider.isSaving ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}
