class AppVersion {
  static const Set<int> _flutterSplitAbiPrefixes = {1, 2, 3, 4};

  /// Flutter split-per-ABI APKs encode Android versionCode as:
  /// ABI prefix * 1000 + pubspec build number.
  static String publicBuildNumber(String buildNumber) {
    final value = int.tryParse(buildNumber.trim());
    if (value == null) return buildNumber;

    final abiPrefix = value ~/ 1000;
    final publicBuild = value % 1000;
    if (_flutterSplitAbiPrefixes.contains(abiPrefix)) {
      return publicBuild.toString();
    }

    return value.toString();
  }

  static String label({required String version, required String buildNumber}) {
    return 'v $version (${publicBuildNumber(buildNumber)})';
  }

  /// Whether the release [tag] (e.g. `2.0.56+15`) is newer than the installed
  /// app. The build number breaks ties when the tag carries one.
  static bool isNewer({
    required String tag,
    required String version,
    required String buildNumber,
  }) {
    final match = RegExp(
      r'^v?(\d+(?:\.\d+)*)(?:\+(\d+))?',
      caseSensitive: false,
    ).firstMatch(tag.trim());
    if (match == null) return false;

    final latest = _segments(match.group(1)!);
    final current = _segments(version.trim().split(RegExp(r'[+-]')).first);
    for (var i = 0; i < latest.length || i < current.length; i++) {
      final a = i < latest.length ? latest[i] : 0;
      final b = i < current.length ? current[i] : 0;
      if (a != b) return a > b;
    }

    final latestBuild = int.tryParse(match.group(2) ?? '');
    final currentBuild = int.tryParse(publicBuildNumber(buildNumber));
    return latestBuild != null &&
        currentBuild != null &&
        latestBuild > currentBuild;
  }

  static List<int> _segments(String version) =>
      version.split('.').map((part) => int.tryParse(part) ?? 0).toList();
}
