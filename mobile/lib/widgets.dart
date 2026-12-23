import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'dart:ui' as ui show Image;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import 'api.dart';
import 'theme.dart';

final messenger = GlobalKey<ScaffoldMessengerState>();

/// Watchlist statuses in menu order (core db::WatchEntry).
const watchStatuses = [
  ('watching', 'Watching', Icons.play_circle_rounded),
  ('planning', 'Plan to watch', Icons.schedule_rounded),
  ('completed', 'Completed', Icons.check_circle_rounded),
  ('paused', 'On hold', Icons.pause_circle_rounded),
  ('dropped', 'Dropped', Icons.cancel_rounded),
];

void toast(String message) {
  messenger.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Tactile bounce micro-animation for cards and buttons.
/// Scales down gently to 0.97 on press and springs back on release.
class BouncyTap extends StatefulWidget {
  const BouncyTap({super.key, required this.child, this.onTap, this.onLongPress, this.borderRadius});

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius? borderRadius;

  @override
  State<BouncyTap> createState() => _BouncyTapState();
}

class _BouncyTapState extends State<BouncyTap> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 140));
  late final Animation<double> _scale = Tween<double>(
    begin: 1.0,
    end: 0.965,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails _) {
    if (widget.onTap != null || widget.onLongPress != null) {
      _controller.forward();
    }
  }

  void _onTapUp(TapUpDetails _) {
    _controller.reverse();
  }

  void _onTapCancel() {
    _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.borderRadius ?? BorderRadius.circular(16);
    return AnimatedBuilder(
      animation: _scale,
      builder: (context, child) => Transform.scale(scale: _scale.value, child: child),
      child: Material(
        color: Colors.transparent,
        borderRadius: r,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: r,
          onTapDown: _onTapDown,
          onTapUp: _onTapUp,
          onTapCancel: _onTapCancel,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Custom vector painter that renders the 5-petal Aikatsu sakura blossom motif.
class SakuraPainter extends CustomPainter {
  const SakuraPainter({required this.petalColor, required this.centerColor, this.innerDotColor});

  final Color petalColor;
  final Color centerColor;
  final Color? innerDotColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    final scale = radius / 128.0;

    final paintPetal = Paint()
      ..color = petalColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // Petal path matching desktop icon.svg:
    // M128 128 C104 112 92 86 106 58 c4 -6 9 -8 13 -4 l9 11 9 -11 c4 -4 9 -2 13 4 c14 28 2 54 -22 70 z
    final petalPath = Path();
    petalPath.moveTo(128 * scale, 128 * scale);
    petalPath.cubicTo(104 * scale, 112 * scale, 92 * scale, 86 * scale, 106 * scale, 58 * scale);
    petalPath.cubicTo(110 * scale, 52 * scale, 115 * scale, 50 * scale, 119 * scale, 54 * scale);
    petalPath.lineTo(128 * scale, 65 * scale);
    petalPath.lineTo(137 * scale, 54 * scale);
    petalPath.cubicTo(141 * scale, 50 * scale, 146 * scale, 52 * scale, 150 * scale, 58 * scale);
    petalPath.cubicTo(164 * scale, 86 * scale, 152 * scale, 112 * scale, 128 * scale, 128 * scale);
    petalPath.close();

    // Draw 5 petals rotated by 72° around the center:
    for (var i = 0; i < 5; i++) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(i * 72 * math.pi / 180);
      canvas.translate(-center.dx, -center.dy);
      canvas.drawPath(petalPath, paintPetal);
      canvas.restore();
    }

    // Flower center pistil
    final paintCenter = Paint()
      ..color = centerColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawCircle(center, 12 * scale, paintCenter);

    if (innerDotColor != null) {
      final paintDot = Paint()
        ..color = innerDotColor!
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
      canvas.drawCircle(center, 5 * scale, paintDot);
    }
  }

  @override
  bool shouldRepaint(covariant SakuraPainter oldDelegate) =>
      oldDelegate.petalColor != petalColor || oldDelegate.centerColor != centerColor || oldDelegate.innerDotColor != innerDotColor;
}

/// A compact Sakura Blossom icon widget.
class SakuraBlossom extends StatelessWidget {
  const SakuraBlossom({super.key, this.size = 28, this.petalColor, this.centerColor, this.innerDotColor});

  final double size;
  final Color? petalColor;
  final Color? centerColor;
  final Color? innerDotColor;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return CustomPaint(
      size: Size.square(size),
      painter: SakuraPainter(
        petalColor: petalColor ?? c.primary,
        centerColor: centerColor ?? c.tertiary,
        innerDotColor: innerDotColor ?? c.onPrimary,
      ),
    );
  }
}

// Normalized single sakura petal path (from desktop/qml/components/Petal.qml), centered around (0, 0).
final Path _unitPetalPath = () {
  const s = 1 / 100.0;
  return Path()
    ..moveTo((50 - 50) * s, (96 - 52) * s)
    ..cubicTo((24 - 50) * s, (80 - 52) * s, (10 - 50) * s, (50 - 52) * s, (26 - 50) * s, (18 - 52) * s)
    ..cubicTo((30 - 50) * s, (11 - 52) * s, (36 - 50) * s, (9 - 52) * s, (41 - 50) * s, (13 - 52) * s)
    ..lineTo((50 - 50) * s, (25 - 52) * s)
    ..lineTo((59 - 50) * s, (13 - 52) * s)
    ..cubicTo((64 - 50) * s, (9 - 52) * s, (70 - 50) * s, (11 - 52) * s, (74 - 50) * s, (18 - 52) * s)
    ..cubicTo((90 - 50) * s, (50 - 52) * s, (76 - 50) * s, (80 - 52) * s, (50 - 50) * s, (96 - 52) * s)
    ..close();
}();

/// Material 3 Expressive scalloped flower-cookie border (`r(θ) = R * (1 - depth + depth * cos(lobes * θ))`).
class ScallopBorder extends OutlinedBorder {
  const ScallopBorder({super.side, this.lobes = 8, this.depth = 0.095, this.rotation = 0});

  final int lobes;
  final double depth;
  final double rotation;

  @override
  ScallopBorder copyWith({BorderSide? side, int? lobes, double? depth, double? rotation}) => ScallopBorder(
    side: side ?? this.side,
    lobes: lobes ?? this.lobes,
    depth: depth ?? this.depth,
    rotation: rotation ?? this.rotation,
  );

  @override
  ShapeBorder scale(double t) => ScallopBorder(side: side.scale(t), lobes: lobes, depth: depth, rotation: rotation);

  Path _buildPath(Rect rect) {
    final cx = rect.center.dx, cy = rect.center.dy;
    final rx = rect.width / 2, ry = rect.height / 2;
    final steps = math.max(48, lobes * 12);
    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final a = (i / steps) * 2 * math.pi + rotation;
      final r = 1 - depth + depth * math.cos(lobes * (a - rotation));
      final x = cx + rx * r * math.cos(a);
      final y = cy + ry * r * math.sin(a);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _buildPath(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _buildPath(rect.deflate(side.strokeInset));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width <= 0) return;
    canvas.drawPath(
      _buildPath(rect.deflate(side.strokeInset / 2)),
      side.toPaint()..isAntiAlias = true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ScallopBorder && other.side == side && other.lobes == lobes && other.depth == depth && other.rotation == rotation;

  @override
  int get hashCode => Object.hash(side, lobes, depth, rotation);
}

/// Sculpted 8-lobe flower seal for expressive status icons and emblems.
class ScallopBadge extends StatelessWidget {
  const ScallopBadge({
    super.key,
    this.size = 44,
    this.color,
    this.borderColor,
    this.lobes = 8,
    this.depth = 0.095,
    this.rotation = 0,
    required this.child,
  });

  final double size;
  final Color? color;
  final Color? borderColor;
  final int lobes;
  final double depth;
  final double rotation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: color ?? c.primaryContainer,
          shape: ScallopBorder(
            lobes: lobes,
            depth: depth,
            rotation: rotation,
            side: borderColor != null ? BorderSide(color: borderColor!, width: 1) : BorderSide.none,
          ),
        ),
        child: Center(child: child),
      ),
    );
  }
}

/// Tonal squircle icon badge matching desktop's section & room squircles.
class SquircleBadge extends StatelessWidget {
  const SquircleBadge({super.key, this.size = 34, this.radius = 11, this.color, required this.child});

  final double size;
  final double radius;
  final Color? color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color ?? c.secondaryContainer,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Center(child: child),
    );
  }
}

/// Static clipped vector decoration: sweeping tonal arcs, an oversized corner sakura watermark,
/// and scattered single petals. Zero per-frame cost during scroll.
class SakuraBackdrop extends StatelessWidget {
  const SakuraBackdrop({
    super.key,
    this.color,
    this.secondaryColor,
    this.blossomSize = 116,
    this.opacity = 1.0,
    this.bottomRight = false,
  });

  final Color? color;
  final Color? secondaryColor;
  final double blossomSize;
  final double opacity;
  final bool bottomRight;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final isDark = c.brightness == Brightness.dark;
    final primary = color ?? c.primary;
    final secondary = secondaryColor ?? c.tertiary;
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _SakuraBackdropPainter(
            primary: primary,
            secondary: secondary,
            blossomSize: blossomSize,
            alphaScale: (isDark ? 1.0 : 0.85) * opacity,
            bottomRight: bottomRight,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _SakuraBackdropPainter extends CustomPainter {
  const _SakuraBackdropPainter({
    required this.primary,
    required this.secondary,
    required this.blossomSize,
    required this.alphaScale,
    required this.bottomRight,
  });

  final Color primary;
  final Color secondary;
  final double blossomSize;
  final double alphaScale;
  final bool bottomRight;

  void _drawSinglePetal(Canvas canvas, Offset at, double size, double angle, Color color) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(angle)
      ..scale(size)
      ..drawPath(
        _unitPetalPath,
        Paint()
          ..color = color
          ..isAntiAlias = true,
      )
      ..restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final anchorX = size.width - blossomSize * 0.14;
    final anchorY = bottomRight ? size.height - blossomSize * 0.12 : blossomSize * 0.16;

    // Soft sweeping tonal rings in the corner
    canvas.drawCircle(
      Offset(anchorX + 10, bottomRight ? size.height + 12 : -14),
      blossomSize * 0.92,
      Paint()
        ..color = primary.withValues(alpha: (0.065 * alphaScale).clamp(0.0, 1.0))
        ..isAntiAlias = true,
    );
    canvas.drawCircle(
      Offset(anchorX - blossomSize * 0.45, bottomRight ? size.height + 24 : -26),
      blossomSize * 0.62,
      Paint()
        ..color = secondary.withValues(alpha: (0.055 * alphaScale).clamp(0.0, 1.0))
        ..isAntiAlias = true,
    );

    // Oversized rotated 5-petal sakura watermark
    canvas
      ..save()
      ..translate(anchorX, anchorY)
      ..rotate(0.32)
      ..translate(-blossomSize / 2, -blossomSize / 2);
    SakuraPainter(
      petalColor: primary.withValues(alpha: (0.105 * alphaScale).clamp(0.0, 1.0)),
      centerColor: secondary.withValues(alpha: (0.14 * alphaScale).clamp(0.0, 1.0)),
    ).paint(canvas, Size.square(blossomSize));
    canvas.restore();

    // Two drifting single petals nearby
    final dir = bottomRight ? -1.0 : 1.0;
    _drawSinglePetal(
      canvas,
      Offset(size.width - blossomSize * 0.88, anchorY + dir * blossomSize * 0.18),
      18,
      -0.65,
      primary.withValues(alpha: (0.14 * alphaScale).clamp(0.0, 1.0)),
    );
    _drawSinglePetal(
      canvas,
      Offset(size.width - blossomSize * 1.22, anchorY + dir * blossomSize * 0.42),
      13,
      0.85,
      secondary.withValues(alpha: (0.13 * alphaScale).clamp(0.0, 1.0)),
    );
  }

  @override
  bool shouldRepaint(_SakuraBackdropPainter old) =>
      old.primary != primary ||
      old.secondary != secondary ||
      old.blossomSize != blossomSize ||
      old.alphaScale != alphaScale ||
      old.bottomRight != bottomRight;
}

/// A page's background: soft fields of [colors] over the surface, or of the
/// tones of the art at [image] once it loads. Colour changes cross-fade.
class Ambient extends StatefulWidget {
  const Ambient({super.key, this.colors = const [], this.image = '', required this.child});

  final List<Color> colors;
  final String image;
  final Widget child;

  @override
  State<Ambient> createState() => _AmbientState();
}

class _AmbientState extends State<Ambient> {
  static final _known = <(String, Brightness), List<Color>>{};
  static ui.Image? _grain;
  // Drawn once and shown as a picture: full-screen gradients are too much to shade again on every scrolled frame.
  // shortcut: one screen-sized texture (about 10 MB) per open page, drop it for covered pages if deep stacks run out of memory.
  final _snapshot = SnapshotController(allowSnapshotting: true);
  List<Color>? _art;

  @override
  void initState() {
    super.initState();
    if (_grain == null) {
      _makeGrain().then((g) {
        _grain = g;
        if (mounted) setState(_snapshot.clear);
      });
    }
  }

  @override
  void dispose() {
    _snapshot.dispose();
    super.dispose();
  }

  /// Faint gradients band into rings on 8-bit screens; a fixed grain over them hides the steps.
  static Future<ui.Image> _makeGrain() {
    final rnd = math.Random(7), px = Uint8List(64 * 64 * 4);
    for (var i = 0; i < px.length; i += 4) {
      px.fillRange(i, i + 3, rnd.nextInt(256));
      px[i + 3] = 255;
    }
    final done = Completer<ui.Image>();
    decodeImageFromPixels(px, 64, 64, PixelFormat.rgba8888, done.complete);
    return done.future;
  }
  (String, Brightness)? _artFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _extract();
  }

  @override
  void didUpdateWidget(Ambient old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image) _extract();
  }

  Future<void> _extract() async {
    final key = (widget.image, Theme.of(context).brightness);
    final route = ModalRoute.of(context), provider = artImage(context, key.$1);
    if (key == _artFor) return;
    _artFor = key;
    _art = _known[key];
    if (key.$1.isEmpty || _art != null) return;
    // Sorting the colours out blocks this thread, which would stutter the page's entrance.
    if (route?.animation?.isAnimating ?? false) await Future<void>.delayed(route!.transitionDuration);
    if (!mounted || _artFor != key) return;
    try {
      final s = await ColorScheme.fromImageProvider(
        provider: provider,
        brightness: key.$2,
        dynamicSchemeVariant: DynamicSchemeVariant.content,
      );
      final art = _known[key] = [s.primary, s.tertiary, s.secondary];
      if (mounted && _artFor == key) setState(() => _art = art);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final colors = _art ?? (widget.colors.isEmpty ? [c.primary, c.tertiary, c.secondary] : widget.colors);
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: c.surface,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 700),
                child: SnapshotWidget(
                  key: ValueKey(Object.hash(c.surface, Object.hashAll(colors))),
                  controller: _snapshot,
                  autoresize: true,
                  child: ColoredBox(
                    color: c.surface,
                    child: CustomPaint(
                      painter: _AmbientPainter(colors, c.brightness == Brightness.dark ? 0.2 : 0.22),
                      foregroundPainter: switch (_grain) {
                        final grain? => _GrainPainter(grain, MediaQuery.devicePixelRatioOf(context)),
                        null => null,
                      },
                      size: Size.infinite,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _GrainPainter extends CustomPainter {
  const _GrainPainter(this.grain, this.pixelRatio);

  final ui.Image grain;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
    Offset.zero & size,
    Paint()
      ..color = const Color(0x05000000)
      ..shader = ImageShader(grain, TileMode.repeated, TileMode.repeated, Matrix4.diagonal3Values(1 / pixelRatio, 1 / pixelRatio, 1).storage),
  );

  @override
  bool shouldRepaint(_GrainPainter old) => old.grain != grain || old.pixelRatio != pixelRatio;
}

class _AmbientPainter extends CustomPainter {
  const _AmbientPainter(this.colors, this.strength);

  final List<Color> colors;
  final double strength;

  // Where each field sits and how far it reaches, as a share of the page's longer side.
  static const _fields = [(Alignment(-1.15, -1.05), 0.75), (Alignment(1.25, -0.2), 0.6), (Alignment(-0.7, 1.15), 0.7)];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    for (var i = 0; i < _fields.length; i++) {
      final (at, reach) = _fields[i];
      final color = colors[i % colors.length];
      final center = at.withinRect(Offset.zero & size), radius = size.longestSide * reach;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [color.withValues(alpha: strength), color.withValues(alpha: strength * 0.35), color.withValues(alpha: 0)],
            stops: const [0.0, 0.5, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
  }

  @override
  bool shouldRepaint(_AmbientPainter old) => !listEquals(old.colors, colors) || old.strength != strength;
}

/// Gentle ambient drifting sakura petals (port of desktop/qml/components/SakuraFall.qml).
/// Automatically pauses when hidden or when animations are disabled / under widget tests.
class SakuraFall extends StatefulWidget {
  const SakuraFall({super.key, this.count = 8, this.color});

  final int count;
  final Color? color;

  @override
  State<SakuraFall> createState() => _SakuraFallState();
}

class _SakuraFallState extends State<SakuraFall> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 12));

  bool get _inWidgetTest => WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final header = context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    final collapsed = header != null && header.currentExtent <= header.minExtent;
    final shouldAnimate = !collapsed && !MediaQuery.disableAnimationsOf(context) && TickerMode.valuesOf(context).enabled && !_inWidgetTest;
    if (shouldAnimate) {
      if (!_c.isAnimating) _c.repeat();
    } else if (_c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final petalColor = widget.color ?? Theme.of(context).colorScheme.primary;
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => CustomPaint(
            painter: _SakuraFallPainter(progress: _c.value, count: widget.count, color: petalColor),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _SakuraFallPainter extends CustomPainter {
  const _SakuraFallPainter({required this.progress, required this.count, required this.color});

  final double progress;
  final int count;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    for (var i = 0; i < count; i++) {
      final seed = (i * 0.61803398875) % 1.0;
      final speed = (i % 3 == 0) ? 1.0 : 1.0; // integer cycle so 0->1 loops seamlessly
      final t = (progress * speed + seed) % 1.0;
      final startX = ((i + 0.5) / count) * size.width * 1.15 - size.width * 0.05;
      final sway = math.sin((t * 2 * math.pi) + i * 1.7) * 22;
      final x = startX - t * (size.width * 0.16) + sway;
      final y = -18 + t * (size.height + 36);
      final fade = (math.sin(math.pi * t) * 1.35).clamp(0.0, 1.0);
      final petalSize = 11.0 + (i % 4) * 3.2;
      final spin = (t * 2 * math.pi * (i.isEven ? 1 : -1)) + i * 0.9;

      canvas
        ..save()
        ..translate(x, y)
        ..rotate(spin)
        ..scale(petalSize)
        ..drawPath(
          _unitPetalPath,
          Paint()
            ..color = color.withValues(alpha: (0.34 * fade).clamp(0.0, 1.0))
            ..isAntiAlias = true,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_SakuraFallPainter old) => old.progress != progress || old.count != count || old.color != color;
}

/// Tinted status & header band at the top of a tab or management screen (mobile twin of desktop's StateBand).
class StateBand extends StatelessWidget {
  const StateBand({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.statusLine = '',
    this.statusError = false,
    this.active = false,
    this.actions = const [],
    this.bottom,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String statusLine;
  final bool statusError;
  final bool active;
  final List<Widget> actions;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final aikatsu = context.aikatsu;

    return Container(
      decoration: BoxDecoration(
        color: aikatsu.bandColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.fromBorderSide(aikatsu.bandBorder),
        boxShadow: aikatsu.softShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: SakuraBackdrop(
              color: c.primary,
              secondaryColor: c.tertiary,
              blossomSize: 112,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ScallopBadge(
                      size: 46,
                      color: active ? c.primary : c.primaryContainer,
                      borderColor: c.primary.withValues(alpha: 0.35),
                      child: Icon(icon, size: 21, color: active ? c.onPrimary : c.onPrimaryContainer),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, fontSize: 22, height: 1.15),
                          ),
                          if (subtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: t.textTheme.bodySmall?.copyWith(
                                color: c.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                          if (statusLine.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              statusLine,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: t.textTheme.labelSmall?.copyWith(
                                color: statusError ? c.error : c.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: actions),
                ],
                if (bottom != null) ...[
                  const SizedBox(height: 12),
                  bottom!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Remote art, decoded no taller than the tallest poster card: some sites serve covers many times that size.
/// Every user of a URL goes through here, so they share one download.
ImageProvider artImage(BuildContext context, String url) =>
    ResizeImage(NetworkImage(url), height: (260 * MediaQuery.devicePixelRatioOf(context)).round());

/// Cover art with a warm placeholder and clean rounded corners.
class Cover extends StatelessWidget {
  const Cover(this.url, {super.key, this.radius = 18, this.fit = BoxFit.cover, this.showBorder = true});

  final String url;
  final double radius;
  final BoxFit fit;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final r = BorderRadius.circular(radius);

    final placeholder = DecoratedBox(
      decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: r),
      child: Center(
        child: SakuraBlossom(
          size: 36,
          petalColor: c.primary.withValues(alpha: 0.25),
          centerColor: c.secondary.withValues(alpha: 0.25),
          innerDotColor: c.onPrimary.withValues(alpha: 0.25),
        ),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: r,
        border: showBorder ? Border.all(color: c.outlineVariant.withValues(alpha: 0.45), width: 1) : null,
      ),
      child: ClipRRect(
        borderRadius: r,
        child: url.isEmpty
            ? placeholder
            : Image(
                image: artImage(context, url),
                fit: fit,
                width: double.infinity,
                height: double.infinity,
                errorBuilder: (_, _, _) => placeholder,
                frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : placeholder,
              ),
      ),
    );
  }
}

/// Blurred cover or banner behind a header, under its fade (`overlay`).
///
/// The blur is drawn once into a small image and shown as a plain picture: a
/// live blur filter inside a scrolling page leaks a line of bright art past its
/// clip while Impeller renders Android's stretch overscroll (Flutter 3.47).
class BlurredArt extends StatefulWidget {
  const BlurredArt(this.url, {super.key, required this.sigma, this.overlay});

  final String url;
  final double sigma;
  final Gradient? overlay;

  @override
  State<BlurredArt> createState() => _BlurredArtState();
}

class _BlurredArtState extends State<BlurredArt> {
  ImageStream? _stream;
  late final _listener = ImageStreamListener(_loaded, onError: (_, _) {});
  ImageInfo? _source;
  ui.Image? _baked;
  (Size, double)? _bakedFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(BlurredArt old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _resolve();
  }

  void _resolve() {
    if (widget.url.isEmpty) {
      _stream?.removeListener(_listener);
      _stream = null;
      _forget();
      return;
    }
    final stream = artImage(context, widget.url).resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  void _loaded(ImageInfo info, bool _) {
    if (!mounted) return info.dispose();
    setState(() {
      _forget();
      _source = info;
    });
  }

  void _forget() {
    _source?.dispose();
    _source = null;
    _baked?.dispose();
    _baked = null;
    _bakedFor = null;
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _forget();
    super.dispose();
  }

  /// The box's final look (cover-fit, zoomed 1.2× so the blur's clamped edges
  /// stay outside, blurred) at up to 256 px wide, which the blur makes
  /// indistinguishable from full size.
  ui.Image _bake(ui.Image src, Size box) {
    final f = math.min(1.0, 256 / box.width);
    final srcSize = Size(src.width.toDouble(), src.height.toDouble());
    final fitted = applyBoxFit(BoxFit.cover, srcSize, box * 1.2);
    final sigma = widget.sigma * 1.2;
    final recorder = PictureRecorder();
    Canvas(recorder)
      ..scale(f)
      ..drawImageRect(
        src,
        Alignment.center.inscribe(fitted.source, Offset.zero & srcSize),
        Alignment.center.inscribe(fitted.destination, Offset.zero & box),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..imageFilter = ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp),
      );
    return recorder.endRecording().toImageSync(math.max(1, (box.width * f).round()), math.max(1, (box.height * f).round()));
  }

  @override
  Widget build(BuildContext context) {
    final overlay = widget.overlay;
    return LayoutBuilder(
      builder: (context, constraints) {
        final box = constraints.biggest, src = _source?.image;
        if (src != null && box.isFinite && !box.isEmpty && _bakedFor != (box, widget.sigma)) {
          _baked?.dispose();
          _baked = _bake(src, box);
          _bakedFor = (box, widget.sigma);
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            if (_baked != null) RawImage(image: _baked, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
            if (overlay != null) DecoratedBox(decoration: BoxDecoration(gradient: overlay)),
          ],
        );
      },
    );
  }
}

/// Solid, tactile anime poster card with warm styling and bouncy tap animation.
class PosterCard extends StatelessWidget {
  const PosterCard({
    super.key,
    required this.title,
    required this.image,
    this.subtitle = '',
    this.badge = '',
    this.progress = -1,
    this.onTap,
    this.onLongPress,
  });

  final String title, image, subtitle, badge;
  final double progress;
  final VoidCallback? onTap, onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final aikatsu = context.aikatsu;
    const r = BorderRadius.vertical(top: Radius.circular(18));

    return BouncyTap(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: r,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Cover(image, radius: 18),
                // Subtle bottom gradient scrim to give badges and progress clear legibility
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 48,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black.withValues(alpha: 0.65)],
                      ),
                    ),
                  ),
                ),
                // Source / Score pill badge
                if (badge.isNotEmpty)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      decoration: BoxDecoration(
                        color: badge.startsWith('★') ? c.tertiaryContainer.withValues(alpha: 0.94) : c.surfaceContainerHighest.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: badge.startsWith('★') ? c.tertiary.withValues(alpha: 0.45) : c.outlineVariant.withValues(alpha: 0.5),
                          width: 0.75,
                        ),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      child: Text(
                        badge,
                        style: t.textTheme.labelSmall?.copyWith(
                          color: badge.startsWith('★') ? c.onTertiaryContainer : c.onSurface,
                          fontWeight: FontWeight.w700,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),
                // Warm glowing progress bar
                if (progress >= 0)
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 8,
                    child: Container(
                      height: 5,
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(999)),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: progress.clamp(0.0, 1.0),
                          backgroundColor: Colors.transparent,
                          valueColor: AlwaysStoppedAnimation<Color>(aikatsu.sakuraGlow),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600, height: 1.25),
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant, fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }
}

/// Poster grid that adapts smoothly across phone & tablet widths.
SliverGridDelegate posterGrid() => const SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 165,
  childAspectRatio: 1 / 1.88,
  crossAxisSpacing: 12,
  mainAxisSpacing: 14,
);

/// A titled row above a sliver section with a tonal icon squircle and optional count pill.
Widget sectionHeader(BuildContext context, String title, IconData icon, {String subtitle = '', int? count, Widget? action}) {
  final t = Theme.of(context);
  final c = t.colorScheme;
  return SliverPadding(
    padding: const EdgeInsets.fromLTRB(18, 22, 16, 10),
    sliver: SliverToBoxAdapter(
      child: Row(
        children: [
          SquircleBadge(
            size: 32,
            radius: 10,
            color: c.secondaryContainer,
            child: Icon(icon, size: 17, color: c.onSecondaryContainer),
          ),
          const SizedBox(width: 10),
          Flexible(
            flex: subtitle.isNotEmpty ? 0 : 1,
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: c.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: c.outlineVariant.withValues(alpha: 0.45), width: 0.75),
              ),
              child: Text(
                '$count',
                style: t.textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant, fontWeight: FontWeight.w700),
              ),
            ),
          ],
          if (subtitle.isNotEmpty) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
              ),
            ),
          ],
          if (action != null) ...[if (subtitle.isEmpty) const Spacer(), action],
        ],
      ),
    ),
  );
}

/// Solid, tactile episode card with warm Japanese anime styling.
class EpisodeTile extends StatelessWidget {
  const EpisodeTile({
    super.key,
    required this.num,
    required this.title,
    this.filler = false,
    this.recap = false,
    this.record,
    this.current = false,
    this.downloaded = false,
    this.onTap,
    this.onLongPress,
  });

  final int num;
  final String title;
  final bool filler, recap, current;

  /// On this phone: plays from the file instead of streaming.
  final bool downloaded;
  final Map<String, dynamic>? record;
  final VoidCallback? onTap, onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final aikatsu = context.aikatsu;
    final completed = record?['completed'] == true;
    final duration = toInt(record?['duration']);
    final fraction = duration > 0 ? toInt(record?['playback_time']) / duration : 0.0;
    final r = BorderRadius.circular(18);

    // Border and surface: current episode has a warm sakura highlight
    final borderColor = current ? c.primary.withValues(alpha: 0.8) : c.outlineVariant.withValues(alpha: 0.45);
    final bgColor = current ? c.primaryContainer.withValues(alpha: 0.35) : c.surfaceContainer;

    return BouncyTap(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: r,
      child: Container(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: r,
          border: Border.all(color: borderColor, width: current ? 1.5 : 1),
          boxShadow: current ? aikatsu.softShadow : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (current)
              Positioned.fill(
                child: SakuraBackdrop(color: c.primary, secondaryColor: c.secondary, blossomSize: 84, opacity: 0.75),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  // Episode status seal: scalloped blossom for watched, squircle for unwatched/current
                  if (completed)
                    ScallopBadge(
                      size: 42,
                      color: c.primary,
                      child: Icon(Icons.check_rounded, size: 20, color: c.onPrimary),
                    )
                  else
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: current ? c.primaryContainer : c.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: current ? c.primary : c.outlineVariant.withValues(alpha: 0.5),
                          width: 1,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          '$num',
                          style: TextStyle(
                            fontFamily: 'GoogleSansFlex',
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: current ? c.onPrimaryContainer : c.onSurface,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(width: 14),
                  // Title & metadata
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                title.isEmpty ? 'Episode $num' : title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (current) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(999)),
                                child: Text(
                                  'Next',
                                  style: t.textTheme.labelSmall?.copyWith(
                                    color: c.onPrimary,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                            if (filler || recap) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(color: c.tertiaryContainer, borderRadius: BorderRadius.circular(999)),
                                child: Text(
                                  recap ? 'Recap' : 'Filler',
                                  style: t.textTheme.labelSmall?.copyWith(
                                    color: c.onTertiaryContainer,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                            if (downloaded) ...[const SizedBox(width: 6), Icon(Icons.download_done_rounded, size: 16, color: c.primary)],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          completed ? 'Watched' : (current ? 'Playing next' : 'Episode $num'),
                          style: t.textTheme.bodySmall?.copyWith(color: current ? c.primary : c.onSurfaceVariant, fontSize: 12),
                        ),
                        if (!completed && fraction > 0) ...[
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: fraction.clamp(0.0, 1.0),
                              minHeight: 4,
                              backgroundColor: c.surfaceContainerHighest,
                              valueColor: AlwaysStoppedAnimation<Color>(aikatsu.sakuraGlow),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!completed && fraction > 0) ...[
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(color: c.surfaceContainerHighest, borderRadius: BorderRadius.circular(999)),
                      child: Text(
                        '${(fraction * 100).round()}%',
                        style: t.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600, fontSize: 11),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Warm, themed empty state with a sculpted scalloped sakura medallion and kaomoji face.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.face,
    required this.title,
    this.message = '',
    this.details = '',
    this.error = false,
    this.action,
  });

  final String face, title, message, details;
  final bool error;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final accent = error ? c.error : c.primary;
    final halo = error
        ? Color.alphaBlend(c.errorContainer.withValues(alpha: 0.45), c.surfaceContainerHigh)
        : Color.alphaBlend(c.secondaryContainer.withValues(alpha: 0.45), c.surfaceContainerHigh);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ScallopBadge(
              size: 64,
              lobes: 8,
              depth: 0.095,
              color: halo,
              borderColor: accent.withValues(alpha: 0.32),
              child: error
                  ? Icon(Icons.sentiment_dissatisfied_rounded, size: 28, color: accent)
                  : SakuraBlossom(size: 32, petalColor: accent, centerColor: c.tertiary),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: c.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: accent.withValues(alpha: 0.28)),
              ),
              child: Text(
                face,
                textAlign: TextAlign.center,
                style: t.textTheme.titleMedium?.copyWith(color: accent, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            if (message.isNotEmpty) ...[
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: t.textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant, height: 1.4),
                ),
              ),
            ],
            if (details.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: c.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.outlineVariant.withValues(alpha: 0.5)),
                ),
                child: SelectableText(
                  details,
                  textAlign: TextAlign.center,
                  style: t.textTheme.bodySmall?.copyWith(color: c.outline),
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

/// Reusable cute tag badge for genres, ratings, status, etc.
class PillBadge extends StatelessWidget {
  const PillBadge({super.key, required this.label, this.icon, this.color, this.backgroundColor});

  final String label;
  final IconData? icon;
  final Color? color;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = t.colorScheme;
    final fg = color ?? c.onSurface;
    final bg = backgroundColor ?? c.surfaceContainerHigh;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.5), width: 0.75),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.labelSmall?.copyWith(color: fg, fontWeight: FontWeight.w600, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}

/// The home banner's pill button, full width; greyed out without [onTap].
class PillButton extends StatelessWidget {
  const PillButton({super.key, required this.icon, required this.label, required this.onTap, this.filled = false});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final on = onTap != null;
    final ink = !on ? c.onSurface.withValues(alpha: 0.38) : (filled ? c.onPrimary : c.onSurface);
    return BouncyTap(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 15),
        decoration: BoxDecoration(
          gradient: on && filled ? context.aikatsu.sakuraGradient : null,
          color: !on ? c.onSurface.withValues(alpha: 0.12) : (filled ? null : c.surfaceContainerHighest),
          borderRadius: BorderRadius.circular(999),
          border: filled ? null : Border.all(color: c.outlineVariant.withValues(alpha: 0.5)),
          boxShadow: filled && on ? context.aikatsu.softShadow : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18, color: ink),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700, fontSize: 14, color: ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows or hides a password field's text.
Widget revealButton(bool shown, VoidCallback toggle) => IconButton(
  tooltip: shown ? 'Hide' : 'Show',
  icon: Icon(shown ? Icons.visibility_off_rounded : Icons.visibility_rounded),
  onPressed: toggle,
);

/// Solid bottom sheet listing choices with a warm sakura check on the active choice.
Future<T?> pickFrom<T>(BuildContext context, String header, List<(String label, T value, bool checked)> items) {
  final c = Theme.of(context).colorScheme;
  return showModalBottomSheet<T>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text(header, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          ),
          for (final (label, value, checked) in items)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              title: Text(
                label,
                style: TextStyle(fontWeight: checked ? FontWeight.w600 : FontWeight.w400, color: checked ? c.primary : c.onSurface),
              ),
              trailing: checked
                  ? Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(color: c.primary, shape: BoxShape.circle),
                      child: Icon(Icons.check_rounded, size: 16, color: c.onPrimary),
                    )
                  : null,
              onTap: () => Navigator.pop(context, value),
            ),
        ],
      ),
    ),
  );
}

/// Yes/no dialog for destructive actions; false when dismissed.
Future<bool> confirm(BuildContext context, String title, String message, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

/// The GitHub mark, drawn from the Octicons path: Material Icons has no brand logos and this avoids an SVG package.
class GithubMark extends StatelessWidget {
  const GithubMark({super.key, this.size = 20, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _GithubMarkPainter(color ?? IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface),
  );
}

class _GithubMarkPainter extends CustomPainter {
  _GithubMarkPainter(this.color);

  final Color color;

  // Relative cubics (c1x, c1y, c2x, c2y, x, y) that follow the first absolute curve and run up to the closing arc.
  static const _curves = <List<double>>[
    [0, 3.54, 2.29, 6.53, 5.47, 7.59],
    [.4, .07, .55, -.17, .55, -.38],
    [0, -.19, -.01, -.82, -.01, -1.49],
    [-2.01, .37, -2.53, -.49, -2.69, -.94],
    [-.09, -.23, -.48, -.94, -.82, -1.13],
    [-.28, -.15, -.68, -.52, -.01, -.53],
    [.63, -.01, 1.08, .58, 1.23, .82],
    [.72, 1.21, 1.87, .87, 2.33, .66],
    [.07, -.52, .28, -.87, .51, -1.07],
    [-1.78, -.2, -3.64, -.89, -3.64, -3.95],
    [0, -.87, .31, -1.59, .82, -2.15],
    [-.08, -.2, -.36, -1.02, .08, -2.12],
    [0, 0, .67, -.21, 2.2, .82],
    [.64, -.18, 1.32, -.27, 2, -.27],
    [.68, 0, 1.36, .09, 2, .27],
    [1.53, -1.04, 2.2, -.82, 2.2, -.82],
    [.44, 1.1, .16, 1.92, .08, 2.12],
    [.51, .56, .82, 1.27, .82, 2.15],
    [0, 3.07, -1.87, 3.75, -3.65, 3.95],
    [.29, .25, .54, .73, .54, 1.48],
    [0, 1.07, -.01, 1.93, -.01, 2.2],
    [0, .21, .15, .46, .55, .38],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(8, 0)
      ..cubicTo(3.58, 0, 0, 3.58, 0, 8);
    for (final c in _curves) {
      path.relativeCubicTo(c[0], c[1], c[2], c[3], c[4], c[5]);
    }
    path
      ..arcToPoint(const Offset(16, 8), radius: const Radius.circular(8.013), clockwise: false)
      ..relativeCubicTo(0, -4.42, -3.58, -8, -8, -8)
      ..close();
    canvas
      ..scale(size.width / 16, size.height / 16)
      ..drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_GithubMarkPainter old) => old.color != color;
}
