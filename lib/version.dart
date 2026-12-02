export 'package:ypm_core/ypm_core.dart' show compareVersions;

/// App version, same as version in pubspec.yaml (checked by test/version_test.dart).
const appVersion = '3.1.1';

/// Version the server reports (/api/version). Kept in step with
/// `_serverVersion` in server/lib/src/server.dart: this is the build the
/// release notes describe, so it carries the `-web` suffix.
const appVersionWeb = '3.1.1-web';

/// Where this build's source and releases live.
///
/// This is a self-hosted web port of YesPlayMusic, so these point at the port
/// rather than upstream. Replace with your own fork before publishing, or set
/// `YPM_REPO_URL` on the server: /api/version sends that value back and the
/// About page prefers it.
const repoPage = 'https://github.com/strange-dragon/webMusic';
const releasesPage = '$repoPage/releases';

/// The desktop project this port started from, credited in About.
const upstreamRepoPage = 'https://github.com/qier222/YesPlayMusic';
