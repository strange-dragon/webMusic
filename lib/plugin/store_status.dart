import 'package:ypm_core/ypm_core.dart';

import 'installer.dart';

/// Where a store plugin stands against what is installed.
enum StoreStatus {
  /// Not installed.
  available,

  /// Installed from this same place, and up to date.
  installed,

  /// Installed from this same place, and the store has a newer version.
  updatable,

  /// A plugin with the same id is installed but from somewhere else (or from
  /// somewhere unknown, e.g. placed in the folder by hand). Installing replaces
  /// it as a fresh install, so the install dialog warns first.
  otherSource,
}

/// [installedVersion] and [installedOrigin] describe the installed plugin with
/// the same manifest id (null when none is installed); [link] and [version] are
/// the store entry. Several community plugins declare the same id, so the
/// origin, not the id alone, says whether it is the same plugin.
StoreStatus storeStatus({
  required String? installedVersion,
  required String? installedOrigin,
  required String link,
  required String version,
}) {
  if (installedVersion == null) return StoreStatus.available;
  if (!sameOrigin(installedOrigin ?? '', link)) return StoreStatus.otherSource;
  return compareVersions(version, installedVersion) > 0
      ? StoreStatus.updatable
      : StoreStatus.installed;
}
