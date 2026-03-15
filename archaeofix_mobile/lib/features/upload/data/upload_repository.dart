import 'dart:io';

import '../../fragments/models/fragment_image.dart';
import 'upload_service.dart';

class UploadRepository {
  UploadRepository({required UploadService uploadService})
    : _uploadService = uploadService;

  final UploadService _uploadService;

  Future<FragmentImage> uploadFragmentImage({
    required String fragmentId,
    required File file,
    String? caption,
  }) {
    return _uploadService.uploadFragmentImage(
      fragmentId: fragmentId,
      file: file,
      caption: caption,
    );
  }
}
