import 'dart:math';
import 'package:flutter/material.dart';
import '../theme.dart';

// ─── ARC RING ────────────────────────────────────────────────
class ArcRing extends StatelessWidget {
  final double value;
  final double max;
  final Color color;
  final double size;
  final double stroke;
  final Widget? child;

  const ArcRing({
    super.key,
    required this.value,
    required this.max,
    required this.color,
    this.size = 100,
    this.stroke = 9,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _ArcPainter(
              value: value,
              max: max,
              color: color,
              stroke: stroke,
              trackColor: C.raised,
            ),
          ),
          if (child != null) child!,
        ],
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  final double value, max, stroke;
  final Color color, trackColor;

  _ArcPainter({
    required this.value,
    required this.max,
    required this.color,
    required this.stroke,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - stroke) / 2;
    final pct = (value / max).clamp(0.0, 1.0);

    final trackPaint = Paint()
      ..color = trackColor
      ..strokeWidth = stroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final arcPaint = Paint()
      ..color = color
      ..strokeWidth = stroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -pi / 2,
      2 * pi * pct,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.value != value || old.max != max || old.color != color;
}

// ─── MACRO BAR ───────────────────────────────────────────────
// FIX: Removed Expanded wrapper — caller is responsible for constraining width.
// Was crashing the render tree when placed inside a Column (Expanded only valid
// inside Row/Column/Flex as a direct child, not as a root return value of a widget
// used arbitrarily).
class MacroBar extends StatelessWidget {
  final String label;
  final double value;
  final double max;
  final Color color;

  const MacroBar({
    super.key,
    required this.label,
    required this.value,
    required this.max,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    // No Expanded here — the parent (Row/Column) handles sizing.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: F.raj(size: 9, weight: FontWeight.w700, color: C.muted)),
            Text('${value.toStringAsFixed(0)}g', style: F.mono(size: 9, color: C.text)),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: (value / max).clamp(0.0, 1.0),
            backgroundColor: C.raised,
            valueColor: AlwaysStoppedAnimation<Color>(color),
            minHeight: 4,
          ),
        ),
      ],
    );
  }
}

// ─── SECTOR DIVIDER ──────────────────────────────────────────
class SectorDivider extends StatelessWidget {
  const SectorDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(width: 12, height: 2, color: C.orange),
          const SizedBox(width: 8),
          Expanded(child: Container(height: 1, color: C.border)),
        ],
      ),
    );
  }
}

// ─── LABEL ───────────────────────────────────────────────────
class LTPLabel extends StatelessWidget {
  final String text;
  const LTPLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(width: 12, height: 2, color: C.orange),
          const SizedBox(width: 7),
          Text(
            text,
            style: F.raj(size: 9, weight: FontWeight.w700, color: C.muted),
          ),
        ],
      ),
    );
  }
}

// ─── CARD ────────────────────────────────────────────────────
class LTPCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets? padding;
  final double? marginBottom;

  const LTPCard({
    super.key,
    required this.child,
    this.padding,
    this.marginBottom,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.only(bottom: marginBottom ?? 10),
      padding: padding ?? const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: child,
    );
  }
}

// ─── BADGE ───────────────────────────────────────────────────
class StatusBadge extends StatelessWidget {
  final String status;
  const StatusBadge(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final cfg = switch (status) {
      'NOMINAL' => (color: C.green,  bg: const Color(0x1A00E676)),
      'CAUTION' => (color: C.amber,  bg: const Color(0x1AFFB300)),
      'REDLINE' => (color: C.red,    bg: const Color(0x1AFF3D3D)),
      _         => (color: C.muted,  bg: C.raised),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: cfg.bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('● ', style: F.raj(size: 7, color: cfg.color, weight: FontWeight.w700)),
          Text(status, style: F.raj(size: 9, color: cfg.color, weight: FontWeight.w700)),
        ],
      ),
    );
  }
}

// ─── BUTTON ──────────────────────────────────────────────────
class LTPBtn extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool outline;
  final bool small;
  final Color? color;

  const LTPBtn(this.label, {
    super.key,
    this.onTap,
    this.outline = false,
    this.small = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.orange;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: small
            ? const EdgeInsets.symmetric(horizontal: 8, vertical: 5)
            : const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: outline ? Colors.transparent : c,
          border: outline ? Border.all(color: c) : null,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: F.raj(
            size: small ? 9 : 11,
            weight: FontWeight.w700,
            color: outline ? c : Colors.white,
          ),
        ),
      ),
    );
  }
}
