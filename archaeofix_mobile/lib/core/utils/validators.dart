class Validators {
  static String? requiredField(String? value, {String label = 'This field'}) {
    if (value == null || value.trim().isEmpty) {
      return '$label is required.';
    }

    return null;
  }

  static String? email(String? value) {
    final requiredMessage = requiredField(value, label: 'Email');
    if (requiredMessage != null) {
      return requiredMessage;
    }

    final emailPattern = RegExp(r'^[^@]+@[^@]+\.[^@]+');
    if (!emailPattern.hasMatch(value!.trim())) {
      return 'Enter a valid email address.';
    }

    return null;
  }

  static String? password(String? value) {
    final requiredMessage = requiredField(value, label: 'Password');
    if (requiredMessage != null) {
      return requiredMessage;
    }

    if (value!.trim().length < 8) {
      return 'Password must be at least 8 characters.';
    }

    return null;
  }
}
