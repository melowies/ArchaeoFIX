import '../../models/fragment.dart';
import '../services/fragment_service.dart';

class FragmentRepository {
  FragmentRepository({required FragmentService fragmentService})
    : _fragmentService = fragmentService;

  final FragmentService _fragmentService;

  Future<List<Fragment>> fetchFragments() {
    return _fragmentService.fetchFragments();
  }

  Future<Fragment> createFragment(Fragment fragment) {
    return _fragmentService.createFragment(fragment);
  }
}
