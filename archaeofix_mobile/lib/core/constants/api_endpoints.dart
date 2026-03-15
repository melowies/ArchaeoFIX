abstract final class ApiEndpoints {
  static const signup = '/auth/signup/';
  static const login = '/auth/login/';
  static const refresh = '/auth/refresh/';
  static const me = '/auth/me/';
  static const fragments = '/ceramics/fragments/';
  static const fragmentImages = '/ceramics/fragment-images/';

  static String fragmentImageUpload(String fragmentId) {
    return fragmentImages;
  }
}
