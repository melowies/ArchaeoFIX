import 'package:flutter/foundation.dart';

import '../../../core/utils/error_parser.dart';
import '../data/repositories/fragment_repository.dart';
import '../models/fragment.dart';

class FragmentProvider extends ChangeNotifier {
  FragmentProvider({required FragmentRepository fragmentRepository})
    : _fragmentRepository = fragmentRepository;

  final FragmentRepository _fragmentRepository;

  final List<Fragment> _fragments = [];
  bool _isLoading = false;
  bool _isSaving = false;
  bool _hasLoadedOnce = false;
  String? _errorMessage;

  List<Fragment> get fragments => List.unmodifiable(_fragments);
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  bool get hasLoadedOnce => _hasLoadedOnce;
  String? get errorMessage => _errorMessage;

  Future<void> loadFragments({bool forceRefresh = false}) async {
    if (_isLoading || (_hasLoadedOnce && !forceRefresh)) {
      return;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final fragments = await _fragmentRepository.fetchFragments();
      _fragments
        ..clear()
        ..addAll(fragments);
      _hasLoadedOnce = true;
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to load fragments.',
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<Fragment?> createFragment(Fragment fragment) async {
    if (_isSaving) {
      return null;
    }

    _isSaving = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final createdFragment = await _fragmentRepository.createFragment(
        fragment,
      );
      _fragments.insert(0, createdFragment);
      return createdFragment;
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to create the fragment.',
      );
      return null;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
}
