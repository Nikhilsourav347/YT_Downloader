class UrlValidator {
  static bool isValidUrl(String url) {
    if (url.trim().isEmpty) return false;
    try {
      final uri = Uri.parse(url.trim());
      return uri.hasScheme &&
          (uri.scheme == 'http' || uri.scheme == 'https') &&
          uri.host.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static String? validate(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter a URL';
    }
    if (!isValidUrl(value)) {
      return 'Please enter a valid URL (http:// or https://)';
    }
    return null;
  }
}
