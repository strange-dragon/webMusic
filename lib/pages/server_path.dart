// Picking a folder used to open the OS file dialog (file_selector). In a browser
// the filesystem that matters is the server's, so the user types the path that is
// mounted into the container. It is validated server-side against the allowed
// roots, so a typo or a traversal attempt is rejected there, not here.

import 'package:flutter/widgets.dart';

import '../l10n/l10n.dart';
import 'common.dart' show askName;

/// Asks for a directory on the server. Returns null when cancelled.
Future<String?> askServerFolder(
  BuildContext context, {
  String title = '',
  String placeholder = '/music',
  String initial = '',
}) {
  final l = context.l10n;
  return askName(
    context,
    title: title.isEmpty ? l.sourceAddMusicFolder : title,
    placeholder: placeholder,
    initial: initial,
    maxLength: 512,
  );
}
