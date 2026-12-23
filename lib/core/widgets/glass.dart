import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

bool _isDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// The soft, mirror-like backdrop behind every page: an off-white (or black)
/// field lit by a few large, slow gradients so glass surfaces have depth.
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xFF0B0B0E), Color(0xFF000000)]
              : const [Color(0xFFF7F7FA), Color(0xFFEDEDF2)],
        ),
      ),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: IgnorePointer(
                child: CustomPaint(painter: _AmbientPainter(dark: dark)),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _AmbientPainter extends CustomPainter {
  const _AmbientPainter({required this.dark});

  final bool dark;

  void _glow(Canvas canvas, Offset center, double radius, Color color) {
    final paint = Paint()
      ..shader = ui.Gradient.radial(center, radius, [
        color,
        color.withValues(alpha: 0),
      ]);
    canvas.drawCircle(center, radius, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = math.max(w, h);
    if (dark) {
      _glow(
        canvas,
        Offset(w * 0.1, h * 0.02),
        r * 0.65,
        const Color(0x1FFFFFFF),
      );
      _glow(
        canvas,
        Offset(w * 1.05, h * 0.45),
        r * 0.5,
        const Color(0x149AA4C0),
      );
      _glow(canvas, Offset(w * 0.2, h * 1.0), r * 0.5, const Color(0x0FFFFFFF));
    } else {
      _glow(
        canvas,
        Offset(w * 0.12, h * 0.0),
        r * 0.7,
        const Color(0xFFFFFFFF),
      );
      _glow(
        canvas,
        Offset(w * 1.0, h * 0.38),
        r * 0.55,
        const Color(0x40C9CCD8),
      );
      _glow(
        canvas,
        Offset(w * 0.0, h * 0.82),
        r * 0.5,
        const Color(0x33D8D5E0),
      );
      _glow(
        canvas,
        Offset(w * 0.85, h * 1.0),
        r * 0.45,
        const Color(0x99FFFFFF),
      );
    }
  }

  @override
  bool shouldRepaint(_AmbientPainter oldDelegate) => oldDelegate.dark != dark;
}

/// Thick frosted glass: a translucent body, a bright specular rim on the
/// upper edge and a deep, soft shadow. A drop-in replacement for [Card].
class GlassCard extends StatelessWidget {
  const GlassCard({
    required this.child,
    super.key,
    this.margin,
    this.padding,
    this.color,
    this.radius = 22,
    this.onTap,
    this.onLongPress,
    this.blur = false,
    this.elevated = true,
  });

  final Widget child;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;

  /// Optional tint. Dark tints (like the primary ink) produce a polished
  /// obsidian card with light content.
  final Color? color;
  final double radius;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Blurs whatever scrolls behind. Reserve for floating surfaces.
  final bool blur;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final borderRadius = BorderRadius.circular(radius);
    final tint = color;
    final Gradient body;
    final Color rim;
    if (tint != null) {
      final hsl = HSLColor.fromColor(tint);
      final lighter = hsl
          .withLightness((hsl.lightness + 0.12).clamp(0.0, 1.0))
          .toColor();
      body = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [lighter, tint],
      );
      rim = Colors.white.withValues(alpha: dark ? 0.25 : 0.18);
    } else {
      body = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark
            ? [
                Colors.white.withValues(alpha: 0.11),
                Colors.white.withValues(alpha: 0.045),
              ]
            : [
                Colors.white.withValues(alpha: 0.96),
                Colors.white.withValues(alpha: 0.72),
              ],
      );
      rim = dark
          ? Colors.white.withValues(alpha: 0.13)
          : Colors.white.withValues(alpha: 0.95);
    }

    Widget content = Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: borderRadius,
        child: padding == null
            ? child
            : Padding(padding: padding!, child: child),
      ),
    );
    if (onTap == null && onLongPress == null) {
      content = Material(
        type: MaterialType.transparency,
        child: padding == null
            ? child
            : Padding(padding: padding!, child: child),
      );
    }

    // Text on tinted cards switches to whichever ink contrasts.
    if (tint != null) {
      final onDark =
          ThemeData.estimateBrightnessForColor(tint) == Brightness.dark;
      final fg = onDark ? Colors.white : const Color(0xFF0B0B0D);
      final fgMuted = onDark ? Colors.white70 : const Color(0xFF5C5C62);
      final base = Theme.of(context);
      content = Theme(
        data: base.copyWith(
          textTheme: base.textTheme.apply(bodyColor: fg, displayColor: fg),
          iconTheme: IconThemeData(color: fg),
          listTileTheme: base.listTileTheme.copyWith(
            iconColor: fg,
            textColor: fg,
          ),
          colorScheme: base.colorScheme.copyWith(
            onSurface: fg,
            onSurfaceVariant: fgMuted,
            primary: fg,
            onPrimary: onDark ? Colors.black : Colors.white,
            outlineVariant: fg.withValues(alpha: 0.16),
          ),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: fg),
          child: content,
        ),
      );
    }

    Widget surface = DecoratedBox(
      decoration: BoxDecoration(
        gradient: body,
        borderRadius: borderRadius,
        border: Border.all(color: rim, width: dark ? 0.8 : 1.1),
      ),
      child: ClipRRect(borderRadius: borderRadius, child: content),
    );

    if (blur) {
      surface = ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: surface,
        ),
      );
    }

    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: elevated
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? 0.45 : 0.055),
                    blurRadius: 28,
                    spreadRadius: -4,
                    offset: const Offset(0, 14),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? 0.3 : 0.035),
                    blurRadius: 3,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: surface,
      ),
    );
  }
}

/// A floating, heavily blurred bar (tab bar, toolbars, sheets).
class GlassBar extends StatelessWidget {
  const GlassBar({
    required this.child,
    super.key,
    this.radius = 30,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final borderRadius = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.55 : 0.12),
            blurRadius: 34,
            spreadRadius: -6,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: dark
                    ? [
                        const Color(0xFF2A2A2E).withValues(alpha: 0.72),
                        const Color(0xFF151517).withValues(alpha: 0.78),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.82),
                        Colors.white.withValues(alpha: 0.66),
                      ],
              ),
              border: Border.all(
                color: dark
                    ? Colors.white.withValues(alpha: 0.14)
                    : Colors.white.withValues(alpha: 0.9),
                width: 1,
              ),
            ),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Shrinks slightly while pressed, like an iOS control.
class Pressable extends StatefulWidget {
  const Pressable({
    required this.child,
    required this.onTap,
    super.key,
    this.onLongPress,
    this.scale = 0.96,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool haptic;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool value) {
    if (_down != value) setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => _set(true),
      onTapCancel: () => _set(false),
      onTapUp: (_) => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.selectionClick();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              HapticFeedback.mediumImpact();
              widget.onLongPress!();
            },
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// A round glass button for toolbar actions.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    super.key,
    this.size = 42,
    this.filled = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final double size;

  /// Solid ink instead of glass, for the single primary action.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Pressable(
          onTap: onPressed,
          child: Container(
            width: size,
            height: size,
            margin: const EdgeInsets.only(left: 8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: filled
                  ? scheme.primary
                  : (dark
                        ? Colors.white.withValues(alpha: 0.09)
                        : Colors.white.withValues(alpha: 0.85)),
              border: Border.all(
                color: filled
                    ? Colors.transparent
                    : (dark
                          ? Colors.white.withValues(alpha: 0.14)
                          : Colors.white),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.4 : 0.07),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Icon(
              icon,
              size: size * 0.48,
              color: filled ? scheme.onPrimary : scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

/// A rounded-square glass tile holding an icon, used as a list leading.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.color, this.size = 40});

  final IconData icon;

  /// Optional semantic tint; monochrome when null.
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final ink = Theme.of(context).colorScheme.onSurface;
    final tint = color;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.32),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: tint != null
              ? [
                  tint.withValues(alpha: dark ? 0.32 : 0.16),
                  tint.withValues(alpha: dark ? 0.18 : 0.08),
                ]
              : dark
              ? [
                  Colors.white.withValues(alpha: 0.16),
                  Colors.white.withValues(alpha: 0.06),
                ]
              : [const Color(0xFFFFFFFF), const Color(0xFFEDEDF1)],
        ),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.black.withValues(alpha: 0.05),
          width: 0.8,
        ),
        boxShadow: tint == null && !dark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Icon(icon, size: size * 0.5, color: tint ?? ink),
    );
  }
}

/// The LifeOS mark, painted to match the launcher icon: an obsidian tile,
/// a polished silver orbit and a glowing orb.
class LifeOSMark extends StatelessWidget {
  const LifeOSMark({
    super.key,
    this.size = 96,
    this.tile = true,
    this.glow = 1,
  });

  final double size;

  /// Draws the obsidian tile behind the ring.
  final bool tile;

  /// Orb glow intensity, 0..1 (animatable).
  final double glow;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _MarkPainter(
          tile: tile,
          glow: glow,
          ringColor: tile ? null : Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter({required this.tile, required this.glow, this.ringColor});

  final bool tile;
  final double glow;
  final Color? ringColor;

  // Mirrors tool/icon/generate_icon.py.
  static const _ringRadius = 0.245;
  static const _ringWidth = 0.078;
  static const _gapStart = -78.0;
  static const _gapEnd = -12.0;
  static const _orbAngle = -45.0;
  static const _orbRadius = 0.064;

  double _rad(double deg) => deg * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final rect = Offset.zero & size;
    if (tile) {
      final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.2237));
      canvas.drawShadow(Path()..addRRect(rrect), Colors.black, s * 0.06, false);
      canvas.drawRRect(
        rrect,
        Paint()
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            rect.bottomCenter,
            const [Color(0xFF3A3A40), Color(0xFF060608)],
          ),
      );
      canvas.save();
      canvas.clipRRect(rrect);
      final sheen = Offset(s * 0.28, s * 0.12);
      canvas.drawCircle(
        sheen,
        s * 0.7,
        Paint()
          ..shader = ui.Gradient.radial(sheen, s * 0.7, const [
            Color(0x2EFFFFFF),
            Color(0x00FFFFFF),
          ]),
      );
      canvas.restore();
      canvas.drawRRect(
        rrect.deflate(s * 0.003),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1, s * 0.005)
          ..color = const Color(0x30FFFFFF),
      );
    }

    final c = Offset(s / 2, s / 2);
    final w = _ringWidth * s;
    final mid = _ringRadius * s - w / 2;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    if (ringColor != null) {
      ring.color = ringColor!;
    } else {
      ring.shader = ui.Gradient.linear(
        Offset(c.dx - mid, c.dy - mid),
        Offset(c.dx + mid, c.dy + mid),
        const [Color(0xFFFFFFFF), Color(0xFF9698A0)],
      );
    }
    final sweep = 360 - (_gapEnd - _gapStart);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: mid),
      _rad(_gapEnd),
      _rad(sweep),
      false,
      ring,
    );

    final orb =
        c + Offset(math.cos(_rad(_orbAngle)), math.sin(_rad(_orbAngle))) * mid;
    final orbR = _orbRadius * s;
    final orbColor = ringColor ?? Colors.white;
    if (glow > 0) {
      canvas.drawCircle(
        orb,
        orbR * 2.8,
        Paint()
          ..shader = ui.Gradient.radial(orb, orbR * 2.8, [
            orbColor.withValues(alpha: 0.42 * glow),
            orbColor.withValues(alpha: 0),
          ]),
      );
    }
    canvas.drawCircle(orb, orbR, Paint()..color = orbColor);
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) =>
      oldDelegate.glow != glow ||
      oldDelegate.tile != tile ||
      oldDelegate.ringColor != ringColor;
}

/// A circular progress ring with a rounded, polished stroke.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    required this.fraction,
    super.key,
    this.size = 76,
    this.stroke = 8,
    this.color,
    this.child,
  });

  final double fraction;
  final double size;
  final double stroke;
  final Color? color;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? Theme.of(context).colorScheme.onSurface;
    final value = fraction.isNaN ? 0.0 : fraction.clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _RingPainter(fraction: v, color: ink, stroke: stroke),
          child: Center(child: child),
        ),
      ),
      child: child,
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.fraction,
    required this.color,
    required this.stroke,
  });

  final double fraction;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = color.withValues(alpha: 0.14),
    );
    if (fraction <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * fraction,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.fraction != fraction || oldDelegate.color != color;
}

/// Initials on a glass tile, for services and people without a picture.
class Monogram extends StatelessWidget {
  const Monogram(this.name, {super.key, this.size = 40, this.round = false});

  final String name;
  final double size;
  final bool round;

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final initials = words.isEmpty
        ? '?'
        : words.take(2).map((w) => w.characters.first.toUpperCase()).join();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: round ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: round ? null : BorderRadius.circular(size * 0.32),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFFF2F2F5), Color(0xFFB9B9C0)]
              : const [Color(0xFF3C3C42), Color(0xFF0B0B0D)],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.3 : 0.12),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Text(
        initials,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: size * (initials.length > 1 ? 0.36 : 0.42),
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: dark ? Colors.black : Colors.white,
        ),
      ),
    );
  }
}
