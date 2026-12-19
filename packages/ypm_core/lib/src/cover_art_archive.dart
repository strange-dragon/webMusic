/// Builds an official Cover Art Archive thumbnail only for a canonical front
/// image. It does not resolve an arbitrary remote URL.
String? coverArtArchiveThumbnailUrl(String source, {required int size}) {
  if (size != 250 && size != 500 && size != 1200) return null;
  final url = Uri.tryParse(source);
  if (url == null ||
      url.scheme != 'https' ||
      url.host != 'coverartarchive.org' ||
      url.hasPort ||
      url.userInfo.isNotEmpty ||
      url.hasQuery ||
      url.hasFragment ||
      !_frontPath.hasMatch(url.path)) {
    return null;
  }
  return url.replace(path: '${url.path}-$size').toString();
}

final _frontPath = RegExp(
  r'^/(?:release|release-group)/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-'
  r'[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/front$',
);
