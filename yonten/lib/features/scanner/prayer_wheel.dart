import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/colors.dart';
import '../../theme/motion.dart';
import '../../widgets/motion_scope.dart';

/// The shutter while Yonten is thinking: a prayer wheel seen from above,
/// turning clockwise with its weight swinging on the rim. Six gold marks
/// stand for the six syllables of the mantra. Holds still when motion is
/// reduced.
class PrayerWheel extends StatelessWidget {
  const PrayerWheel({super.key, this.size = 52});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: LoopBuilder(
        period: YMotion.prayerWheel,
        builder: (context, t, _) =>
            CustomPaint(painter: _WheelPainter(t * 2 * math.pi)),
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  const _WheelPainter(this.angle);

  /// Clockwise turn in radians.
  final double angle;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final ink = Paint()
      ..color = YColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(angle);

    // The drum, with a gold band.
    final drum = r * 0.78;
    canvas.drawCircle(Offset.zero, drum, Paint()..color = YColors.maroon);
    canvas.drawCircle(Offset.zero, drum, ink);
    canvas.drawCircle(
      Offset.zero,
      drum * 0.72,
      Paint()
        ..color = YColors.yellow
        ..style = PaintingStyle.stroke
        ..strokeWidth = drum * 0.16,
    );

    // Six syllable marks around the band.
    final mark = Paint()..color = YColors.yellow;
    for (var i = 0; i < 6; i++) {
      final a = i * math.pi / 3;
      canvas.drawCircle(
        Offset(math.cos(a), math.sin(a)) * drum * 0.42,
        drum * 0.09,
        mark,
      );
    }

    // The hub.
    canvas.drawCircle(Offset.zero, drum * 0.2, Paint()..color = YColors.white);
    canvas.drawCircle(Offset.zero, drum * 0.2, ink..strokeWidth = 1.5);

    // The weight on its chain, swinging around the rim.
    final weight = Offset(r * 0.88, 0);
    canvas.drawLine(Offset(drum, 0), weight, ink..strokeWidth = 1.5);
    canvas.drawCircle(weight, r * 0.11, Paint()..color = YColors.yellowDark);
    canvas.drawCircle(weight, r * 0.11, ink);

    canvas.restore();
  }

  @override
  bool shouldRepaint(_WheelPainter old) => old.angle != angle;
}
