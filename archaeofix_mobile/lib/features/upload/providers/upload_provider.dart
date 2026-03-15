import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/utils/error_parser.dart';
import '../../fragments/models/fragment_image.dart';
import '../data/upload_repository.dart';

class UploadProvider extends ChangeNotifier {
  UploadProvider({
    required UploadRepository uploadRepository,
    ImagePicker? imagePicker,
  }) : _uploadRepository = uploadRepository,
       _imagePicker = imagePicker ?? ImagePicker();

  final UploadRepository _uploadRepository;
  final ImagePicker _imagePicker;

  File? _selectedImage;
  FragmentImage? _lastUploadedImage;
  bool _isUploading = false;
  String? _errorMessage;

  File? get selectedImage => _selectedImage;
  FragmentImage? get lastUploadedImage => _lastUploadedImage;
  bool get isUploading => _isUploading;
  String? get errorMessage => _errorMessage;

  Future<bool> pickFromCamera() => _pickImage(ImageSource.camera);

  Future<bool> pickFromGallery() => _pickImage(ImageSource.gallery);

  Future<bool> _pickImage(ImageSource source) async {
    final file = await _imagePicker.pickImage(source: source, imageQuality: 85);

    if (file == null) {
      return false;
    }

    _selectedImage = File(file.path);
    _errorMessage = null;
    notifyListeners();
    return true;
  }

  Future<FragmentImage?> upload({
    required String fragmentId,
    String? caption,
  }) async {
    if (_selectedImage == null) {
      _errorMessage = 'Select an image before uploading.';
      notifyListeners();
      return null;
    }

    _isUploading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final uploadedImage = await _uploadRepository.uploadFragmentImage(
        fragmentId: fragmentId,
        file: _selectedImage!,
        caption: caption,
      );
      _lastUploadedImage = uploadedImage;
      return uploadedImage;
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to upload the image.',
      );
      return null;
    } finally {
      _isUploading = false;
      notifyListeners();
    }
  }

  void clearSelection() {
    _selectedImage = null;
    _errorMessage = null;
    notifyListeners();
  }
}
