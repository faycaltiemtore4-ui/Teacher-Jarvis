import 'package:flutter/material.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

class JarvisAvatar extends StatelessWidget {
  final double size;
  final bool happy;

  const JarvisAvatar({super.key, this.size = 48, this.happy = false});

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final bg = AppTokens.primarySoftBg(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.3),
        border: Border.all(color: accent.withValues(alpha: 0.28), width: 1.5),
      ),
      child: CustomPaint(
        painter: _JarvisFacePainter(color: accent, happy: happy),
      ),
    );
  }
}

class _JarvisFacePainter extends CustomPainter {
  final Color color;
  final bool happy;

  _JarvisFacePainter({required this.color, required this.happy});

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.065
      ..strokeCap = StrokeCap.round;

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final w = size.width;
    final h = size.height;

    // Clear glasses frames
    final lensW = w * 0.25;
    final lensH = h * 0.19;
    final leftRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.17, h * 0.34, lensW, lensH),
      Radius.circular(w * 0.07),
    );
    final rightRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.58, h * 0.34, lensW, lensH),
      Radius.circular(w * 0.07),
    );
    canvas.drawRRect(leftRect, stroke);
    canvas.drawRRect(rightRect, stroke);
    // Bridge
    canvas.drawLine(
      Offset(w * 0.42, h * 0.43),
      Offset(w * 0.58, h * 0.43),
      stroke,
    );

    // Eyes
    canvas.drawCircle(Offset(w * 0.295, h * 0.435), w * 0.042, fill);
    canvas.drawCircle(Offset(w * 0.705, h * 0.435), w * 0.042, fill);

    // Friendly smile
    final mouthPath = Path();
    if (happy) {
      mouthPath.moveTo(w * 0.34, h * 0.65);
      mouthPath.quadraticBezierTo(w * 0.5, h * 0.80, w * 0.66, h * 0.65);
    } else {
      mouthPath.moveTo(w * 0.38, h * 0.67);
      mouthPath.quadraticBezierTo(w * 0.5, h * 0.75, w * 0.62, h * 0.67);
    }
    canvas.drawPath(mouthPath, stroke);
  }

  @override
  bool shouldRepaint(covariant _JarvisFacePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.happy != happy;
}

class JarvisTag extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  final IconData? icon;

  const JarvisTag({
    super.key,
    required this.label,
    required this.bg,
    required this.fg,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class JarvisCorrectionCard extends StatelessWidget {
  final JarvisCorrection correction;

  const JarvisCorrectionCard({super.key, required this.correction});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTokens.subtleBg(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTokens.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (correction.wrong.isNotEmpty)
            Text(
              '✗ ${correction.wrong}',
              style: TextStyle(
                fontSize: 12,
                color: AppTokens.errorText(context),
                decoration: TextDecoration.lineThrough,
              ),
            ),
          Text(
            '✓ ${correction.right}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTokens.successText(context),
            ),
          ),
          if (correction.ruleFr.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              correction.ruleFr,
              style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context)),
            ),
          ],
        ],
      ),
    );
  }
}

class JarvisSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  const JarvisSectionHeader({super.key, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: AppTokens.textPrimary(context),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: TextStyle(fontSize: 12, color: AppTokens.textSecondary(context)),
            ),
          ],
        ],
      ),
    );
  }
}
