import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_spacing.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/app_button.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../../shared/widgets/app_text_field.dart';
import '../../providers/upload_provider.dart';

class ImageUploadScreen extends StatefulWidget {
  const ImageUploadScreen({super.key});

  @override
  State<ImageUploadScreen> createState() => _ImageUploadScreenState();
}

class _ImageUploadScreenState extends State<ImageUploadScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fragmentIdController = TextEditingController();
  final _captionController = TextEditingController();

  @override
  void dispose() {
    _fragmentIdController.dispose();
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _upload() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final uploadProvider = context.read<UploadProvider>();
    final uploadedImage = await uploadProvider.upload(
      fragmentId: _fragmentIdController.text.trim(),
      caption: _captionController.text.trim(),
    );

    if (!mounted) {
      return;
    }

    if (uploadedImage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Image uploaded for fragment ${uploadedImage.fragmentId}.',
          ),
        ),
      );
    } else if (uploadProvider.errorMessage != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(uploadProvider.errorMessage!)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final uploadProvider = context.watch<UploadProvider>();

    return AppScaffold(
      title: 'Image upload',
      scrollable: true,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This starter flow selects an image and prepares a multipart request for a fragment image upload endpoint.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: AppSpacing.large),
            AppTextField(
              controller: _fragmentIdController,
              label: 'Fragment ID',
              hintText: 'UUID from your backend',
              validator: (value) =>
                  Validators.requiredField(value, label: 'Fragment ID'),
            ),
            const SizedBox(height: AppSpacing.medium),
            AppTextField(
              controller: _captionController,
              label: 'Caption',
              hintText: 'Front side, cleaned edge, etc.',
            ),
            const SizedBox(height: AppSpacing.large),
            Row(
              children: [
                Expanded(
                  child: AppButton.secondary(
                    label: 'Camera',
                    icon: Icons.photo_camera_outlined,
                    onPressed: uploadProvider.isUploading
                        ? null
                        : () => context.read<UploadProvider>().pickFromCamera(),
                  ),
                ),
                const SizedBox(width: AppSpacing.medium),
                Expanded(
                  child: AppButton.secondary(
                    label: 'Gallery',
                    icon: Icons.photo_library_outlined,
                    onPressed: uploadProvider.isUploading
                        ? null
                        : () =>
                              context.read<UploadProvider>().pickFromGallery(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.large),
            if (uploadProvider.selectedImage != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.file(
                  uploadProvider.selectedImage!,
                  height: 240,
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.large),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.image_outlined, size: 40),
                    SizedBox(height: AppSpacing.small),
                    Text('No image selected yet'),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.large),
            AppButton(
              label: 'Upload image',
              isLoading: uploadProvider.isUploading,
              onPressed: uploadProvider.isUploading ? null : _upload,
            ),
            if (uploadProvider.lastUploadedImage != null) ...[
              const SizedBox(height: AppSpacing.large),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.medium),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Latest upload',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: AppSpacing.small),
                      Text(
                        'Fragment: ${uploadProvider.lastUploadedImage!.fragmentId}',
                      ),
                      Text(
                        'Image URL: ${uploadProvider.lastUploadedImage!.imageUrl}',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
