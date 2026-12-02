// The "mini window" glyph for the player bar.
//
// Drawn rather than added to assets/icons: those ship as three pre-rendered
// PNG sizes (see ui/icons.dart), so a new SVG would mean regenerating nine PNG
// files. This shape is only axis-aligned edges and small radii, which Flutter's
// anti-aliasing handles well.

import 'package:flutter/widgets.dart';

class PipIcon extends StatelessWidget {
  const PipIcon({super.key, this.size = 24, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(size, size),
    painter: _PipPainter(color),
  );
}

class _PipPainter extends CustomPainter {
  const _PipPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color
      ..isAntiAlias = true;
    // Outer frame, on the same 24 grid as the icon set.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(3.25, 4.75, 17.5, 14.5),
        const Radius.circular(3.5),
      ),
      stroke,
    );
    // The small window in the corner; filled so it still reads at 24px.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(11.25, 11.75, 8, 6),
        const Radius.circular(1.6),
      ),
      Paint()..color = color,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PipPainter old) => old.color != color;
}
