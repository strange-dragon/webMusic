// Plugin manifest: the model and validation live in package:ypm_core so the
// browser can read the same plugin.json without duplicating the rules. This file
// only adds the localised wording for the errors the server shows when installing.

export 'package:ypm_core/ypm_core.dart' show PluginManifest, hostAllowed;

import '../l10n/l10n.dart';
import 'package:ypm_core/ypm_core.dart';

/// Parses plugin.json, with error messages in the user's language.
PluginManifest parseManifest(String text) => PluginManifest.parse(
  text,
  tr: (key, args) => switch (key) {
    'json' => L.pluginErrManifestJson(args.isEmpty ? '' : args.first),
    'object' => L.pluginErrManifestObject,
    'idChars' => L.pluginErrManifestIdChars(args.first),
    'idLocal' => L.pluginErrManifestIdLocal,
    'noName' => L.pluginErrManifestNoName,
    'main' => L.pluginErrManifestMain(args.first),
    'icon' => L.pluginErrManifestIcon(args.first),
    'player' => 'permissions.player contains unsupported value "${args.first}"; only "state" and "lyrics" are supported',
    _ => key,
  },
);
