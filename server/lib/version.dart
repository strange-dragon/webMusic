export 'package:ypm_core/ypm_core.dart' show compareVersions;


// The desktop build read this from lib/version.dart, which is generated from
// pubspec.yaml by the release workflow. The web fork reports the server build.
const appVersion = '3.1.1-web';
