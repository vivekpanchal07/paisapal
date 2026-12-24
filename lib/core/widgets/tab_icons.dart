import 'package:material_ui/material_ui.dart';

/// The four tab icons, drawn from the 24x24 SVG paths in design/html.
enum TabIconShape { home, sort, budgets, split }

class TabIcon extends StatelessWidget {
  const TabIcon(this.shape, {super.key, required this.color, this.size = 22});

  final TabIconShape shape;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _TabIconPainter(shape, color),
    );
  }
}

class _TabIconPainter extends CustomPainter {
  _TabIconPainter(this.shape, this.color);

  final TabIconShape shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.butt;

    switch (shape) {
      case TabIconShape.home:
        // M4 11l8-7 8 7v9h-5v-6H9v6H4z
        canvas.drawPath(
          Path()
            ..moveTo(4, 11)
            ..lineTo(12, 4)
            ..lineTo(20, 11)
            ..lineTo(20, 20)
            ..lineTo(15, 20)
            ..lineTo(15, 14)
            ..lineTo(9, 14)
            ..lineTo(9, 20)
            ..lineTo(4, 20)
            ..close(),
          paint,
        );
      case TabIconShape.sort:
        // M4 5h16v11H10l-4 4v-4H4z
        canvas.drawPath(
          Path()
            ..moveTo(4, 5)
            ..lineTo(20, 5)
            ..lineTo(20, 16)
            ..lineTo(10, 16)
            ..lineTo(6, 20)
            ..lineTo(6, 16)
            ..lineTo(4, 16)
            ..close(),
          paint,
        );
      case TabIconShape.budgets:
        // M4 7h16M4 12h11M4 17h6
        paint.strokeCap = StrokeCap.round;
        canvas.drawLine(const Offset(4, 7), const Offset(20, 7), paint);
        canvas.drawLine(const Offset(4, 12), const Offset(15, 12), paint);
        canvas.drawLine(const Offset(4, 17), const Offset(10, 17), paint);
      case TabIconShape.split:
        canvas.drawCircle(const Offset(15, 9), 6, paint);
        canvas.drawCircle(const Offset(9, 15), 6, paint);
    }
  }

  @override
  bool shouldRepaint(_TabIconPainter old) =>
      old.shape != shape || old.color != color;
}
