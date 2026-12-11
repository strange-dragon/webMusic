// Text that shows a few lines and opens fully when tapped (introductions).

import 'package:flutter/widgets.dart';

import '../theme.dart';
import 'tap.dart';

class ExpandableText extends StatefulWidget {
  const ExpandableText({
    super.key,
    required this.text,
    this.color,
    this.size = 14,
    this.maxLines = 3,
    this.maxWidth = 760,
    this.maxOpenHeight = 260,
  });

  final String text;

  /// Text color; defaults to the page's muted color.
  final Color? color;
  final double size;
  final int maxLines;
  final double maxWidth;

  /// Opened text scrolls inside this height, so a long introduction cannot
  /// push the rest of the page out of view.
  final double maxOpenHeight;

  @override
  State<ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<ExpandableText> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final style = ts(
      widget.size,
      w: w500,
      c: widget.color ?? P.muted,
      h: 1.6,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: widget.maxWidth),
      child: Tap(
        onTap: () => setState(() => _open = !_open),
        builder: (_, _, _) => _open
            ? ConstrainedBox(
                constraints: BoxConstraints(maxHeight: widget.maxOpenHeight),
                child: SingleChildScrollView(
                  child: Text(widget.text, style: style),
                ),
              )
            : Text(
                widget.text,
                maxLines: widget.maxLines,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
      ),
    );
  }
}
