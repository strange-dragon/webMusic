// Server-side localisation: the same wording the desktop app uses, taken from
// the client's ARB files by tool/gen_l10n.py.
//
// The client localises all of its own UI; this only covers strings the server
// itself produces (plugin errors, local-library hints) and sends over the wire.
import 'messages.dart';

export 'messages.dart';

/// Strings for a BCP-47 tag such as `zh-CN`; English when the tag is unknown.
Messages l10nForTag(String tag) => Messages(tag);

/// Global current strings, mirroring the desktop app's `L`. Updated when a
/// request comes in with a different language, and when a plugin reports its
/// own language. Defaults to English.
Messages L = const Messages('en');
