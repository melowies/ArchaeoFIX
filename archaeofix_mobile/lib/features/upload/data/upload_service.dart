import 'dart:io';

import 'package:dio/dio.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../fragments/models/fragment_image.dart';

class UploadService {
  UploadService(this._dio);

  final Dio _dio;

  Future<FragmentImage> uploadFragmentImage({
    required String fragmentId,
    required File file,
    String? caption,
  }) async {
    final fileName = file.path.split(RegExp(r'[\\/]')).last;

    final formData = FormData.fromMap({
      'file_path': await MultipartFile.fromFile(file.path, filename: fileName),
      'fragment': fragmentId,
      'image_order': 0,
      if (caption != null && caption.trim().isNotEmpty)
        'caption': caption.trim(),
    });

    final response = await _dio.post(
      ApiEndpoints.fragmentImageUpload(fragmentId),
      data: formData,
    );

    return FragmentImage.fromJson(
      Map<String, dynamic>.from(response.data as Map),
    );
  }
}
