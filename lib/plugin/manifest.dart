// Plugin manifest: the model and validation live in package:ypm_core so the
// server (which installs plugins) and the browser (which renders their settings,
// navigation and search kinds) share one implementation.
export 'package:ypm_core/ypm_core.dart' show PluginManifest, hostAllowed;
