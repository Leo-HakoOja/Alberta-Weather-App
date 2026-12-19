import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The opening sequence: the sky as it is right now over the live background
/// (sun rising, sun up, sun setting or the moon in its real phase) and the
/// app's name growing out from the centre while the first forecast loads.
///
/// It needs no network. Sunrise and sunset are worked out on the phone, so
/// the right sky shows from the first frame, before the backend has woken.

// ---------------------------------------------------------------------------
// Sky at launch
// ---------------------------------------------------------------------------

enum SkyPhase { night, dawn, day, dusk }

/// Sunrise and sunset in UTC for the local calendar day of [day], from the
/// standard sunrise equation (NOAA's simplified form). Good to a minute or
/// two at Alberta's latitudes, which is all a sky needs. Null if the sun
/// does not rise or does not set that day (never in Alberta, but the maths
/// allows it).
({DateTime sunrise, DateTime sunset})? sunTimes(
  DateTime day,
  double latitude,
  double longitude,
) {
  double rad(double d) => d * math.pi / 180;
  double deg(double r) => r * 180 / math.pi;

  // Julian day number of the local calendar date.
  final noon = DateTime.utc(day.year, day.month, day.day, 12);
  final jd = noon.millisecondsSinceEpoch / 86400000.0 + 2440587.5;
  final n = (jd - 2451545.0 + 0.0008).roundToDouble();

  final jStar = n - longitude / 360;
  final m = (357.5291 + 0.98560028 * jStar) % 360;
  final c = 1.9148 * math.sin(rad(m)) +
      0.0200 * math.sin(rad(2 * m)) +
      0.0003 * math.sin(rad(3 * m));
  final lambda = (m + c + 180 + 102.9372) % 360;
  final transit = 2451545.0 +
      jStar +
      0.0053 * math.sin(rad(m)) -
      0.0069 * math.sin(rad(2 * lambda));
  final sinDecl = math.sin(rad(lambda)) * math.sin(rad(23.4397));
  final cosDecl = math.cos(math.asin(sinDecl));
  final cosOmega = (math.sin(rad(-0.833)) - math.sin(rad(latitude)) * sinDecl) /
      (math.cos(rad(latitude)) * cosDecl);
  if (cosOmega.abs() > 1) return null;
  final omega = deg(math.acos(cosOmega));

  DateTime fromJd(double j) => DateTime.fromMillisecondsSinceEpoch(
        ((j - 2440587.5) * 86400000).round(),
        isUtc: true,
      );
  return (
    sunrise: fromJd(transit - omega / 360),
    sunset: fromJd(transit + omega / 360),
  );
}

/// What the sky is doing at [now], and how far through it: for dawn, 0 is
/// the sun just under the horizon and 1 is the sun clear of it; for dusk the
/// reverse journey. Day and night are 0.
({SkyPhase phase, double progress}) skyAt(
  DateTime now,
  double latitude,
  double longitude,
) {
  final times = sunTimes(now.toLocal(), latitude, longitude);
  if (times == null) return (phase: SkyPhase.day, progress: 0);
  const before = Duration(minutes: 40);
  const after = Duration(minutes: 70);
  final t = now.toUtc();

  double through(DateTime from, DateTime to) =>
      (t.difference(from).inSeconds / to.difference(from).inSeconds)
          .clamp(0.0, 1.0);

  final dawnFrom = times.sunrise.subtract(before);
  final dawnTo = times.sunrise.add(after);
  final duskFrom = times.sunset.subtract(after);
  final duskTo = times.sunset.add(before);

  if (t.isBefore(dawnFrom) || !t.isBefore(duskTo)) {
    return (phase: SkyPhase.night, progress: 0);
  }
  if (t.isBefore(dawnTo)) {
    return (phase: SkyPhase.dawn, progress: through(dawnFrom, dawnTo));
  }
  if (!t.isBefore(duskFrom)) {
    return (phase: SkyPhase.dusk, progress: through(duskFrom, duskTo));
  }
  return (phase: SkyPhase.day, progress: 0);
}

/// Moon age as a fraction of the synodic month: 0 new, 0.25 first quarter,
/// 0.5 full, 0.75 last quarter. Same reference new moon as the glyphs use.
double moonPhaseFraction(DateTime when) {
  const synodicMonthDays = 29.53058867;
  final referenceNewMoon = DateTime.utc(2000, 1, 6, 18, 14);
  final days =
      when.toUtc().difference(referenceNewMoon).inSeconds / 86400.0;
  var cycle = days % synodicMonthDays;
  if (cycle < 0) cycle += synodicMonthDays;
  return cycle / synodicMonthDays;
}

// ---------------------------------------------------------------------------
// The widget
// ---------------------------------------------------------------------------

class LaunchIntro extends StatefulWidget {
  const LaunchIntro({
    super.key,
    required this.ready,
    required this.latitude,
    required this.longitude,
    required this.onFinished,
    this.now,
    this.frozenAt,
  });

  /// The first forecast has settled (loaded or failed). The intro finishes
  /// its title, then fades away to show what is underneath.
  final bool ready;
  final double latitude;
  final double longitude;
  final VoidCallback onFinished;

  /// For tests and previews: the clock, and a fixed point in the animation.
  final DateTime? now;
  final double? frozenAt;

  /// How long the name takes to grow. A warm launch, whose forecast is in
  /// well before this, still sees the whole title before the fade.
  static const grow = Duration(milliseconds: 1800);
  static const fade = Duration(milliseconds: 700);

  /// After this long without a forecast, a quiet line says what is going on.
  static const patience = Duration(seconds: 5);

  @override
  State<LaunchIntro> createState() => _LaunchIntroState();
}

class _LaunchIntroState extends State<LaunchIntro>
    with TickerProviderStateMixin {
  late final AnimationController _grow = AnimationController(
    vsync: this,
    duration: LaunchIntro.grow,
  );
  late final AnimationController _ambient = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: LaunchIntro.fade,
  );
  late final ({SkyPhase phase, double progress}) _sky;
  late final double _moon;
  bool _waitedLong = false;
  Timer? _patience;

  @override
  void initState() {
    super.initState();
    final now = widget.now ?? DateTime.now();
    _sky = skyAt(now, widget.latitude, widget.longitude);
    _moon = moonPhaseFraction(now);

    final frozen = widget.frozenAt;
    if (frozen != null) {
      _grow.value = frozen.clamp(0.0, 1.0);
      _ambient.value = 0.35;
      return;
    }
    _grow.forward().whenComplete(_maybeFinish);
    _ambient.repeat();
    _patience = Timer(LaunchIntro.patience, () {
      if (mounted && !widget.ready) setState(() => _waitedLong = true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduce Motion: the finished frame, no movement, a quicker fade.
    if (widget.frozenAt == null && MediaQuery.of(context).disableAnimations) {
      _grow.value = 1;
      _ambient.stop();
      _fade.duration = const Duration(milliseconds: 250);
    }
  }

  @override
  void didUpdateWidget(LaunchIntro old) {
    super.didUpdateWidget(old);
    if (widget.ready && !old.ready) _maybeFinish();
  }

  void _maybeFinish() {
    if (!mounted || widget.frozenAt != null) return;
    if (!widget.ready || _grow.value < 1 || _fade.isAnimating) return;
    _fade.forward().whenComplete(() {
      if (mounted) widget.onFinished();
    });
  }

  @override
  void dispose() {
    _patience?.cancel();
    _grow.dispose();
    _ambient.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: _fade.isAnimating,
      // Its own text defaults, whatever it is placed over.
      child: Material(
        type: MaterialType.transparency,
        child: AnimatedBuilder(
        animation: Listenable.merge([_grow, _ambient, _fade]),
        builder: (context, _) {
          final grow = Curves.easeOutCubic.transform(_grow.value);
          final opacity = 1 - Curves.easeIn.transform(_fade.value);
          return Opacity(
            opacity: opacity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  painter: _SkyPainter(
                    phase: _sky.phase,
                    progress: _sky.progress,
                    moon: _moon,
                    entrance: grow,
                    ambient: _ambient.value,
                  ),
                ),
                _Title(grow: grow),
                if (_waitedLong && !widget.ready)
                  Align(
                    alignment: const Alignment(0, 0.30),
                    child: Opacity(
                      opacity: 0.45 +
                          0.25 * math.sin(_ambient.value * 2 * math.pi * 2),
                      child: const Text(
                        'Waking the forecast',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
      ),
    );
  }
}

/// "ALBERTA" over "WEATHER", spreading out from the centre: the tracking
/// widens from nothing as the letters fade in, "WEATHER" a beat behind.
class _Title extends StatelessWidget {
  const _Title({required this.grow});

  final double grow;

  static const _family = 'Avenir Next';
  static const _fallback = ['Helvetica Neue', 'Ubuntu Sans', 'Roboto'];

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final big = (width * 0.115).clamp(30.0, 56.0);
    final shadow = [
      Shadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 18),
    ];
    // The second line follows the first by a beat.
    final second = ((grow - 0.25) / 0.75).clamp(0.0, 1.0);
    return Align(
      alignment: const Alignment(0, 0.08),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        // One line at any width: shrinks rather than wraps.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Opacity(
            opacity: grow,
            child: Transform.scale(
              scale: 0.9 + 0.1 * grow,
              child: Text(
                'ALBERTA',
                textAlign: TextAlign.center,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontFamily: _family,
                  fontFamilyFallback: _fallback,
                  fontSize: big,
                  fontWeight: FontWeight.w300,
                  letterSpacing: big * 0.34 * grow,
                  color: const Color(0xFFFFF9EC),
                  shadows: shadow,
                ),
              ),
            ),
          ),
          SizedBox(height: big * 0.18),
          Opacity(
            opacity: second,
            child: Text(
              'WEATHER',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: _family,
                fontFamilyFallback: _fallback,
                fontSize: big * 0.36,
                fontWeight: FontWeight.w500,
                letterSpacing: big * 0.36 * 0.9 * second,
                color: const Color(0xFFF2C94C),
                shadows: shadow,
              ),
            ),
          ),
        ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Painting the sky
// ---------------------------------------------------------------------------

class _SkyPainter extends CustomPainter {
  _SkyPainter({
    required this.phase,
    required this.progress,
    required this.moon,
    required this.entrance,
    required this.ambient,
  });

  final SkyPhase phase;
  final double progress;
  final double moon;
  final double entrance;
  final double ambient;

  static const _horizon = 0.40; // where the sun meets the mountains

  @override
  void paint(Canvas canvas, Size size) {
    _paintWash(canvas, size);
    switch (phase) {
      case SkyPhase.night:
        _paintStars(canvas, size);
        _paintMoon(canvas, size);
      case SkyPhase.dawn:
        // Rises over the launch: starts where the clock says and climbs a
        // little more while the name grows.
        _paintSun(canvas, size, lift: progress * 0.8 + 0.2 * entrance);
      case SkyPhase.day:
        _paintSun(canvas, size, lift: 1);
      case SkyPhase.dusk:
        // Sunrise, run backwards.
        _paintSun(canvas, size, lift: (1 - progress) * 0.8 + 0.2 * (1 - entrance));
    }
  }

  /// A veil over the live background, strong at the top and clear by the
  /// fields, coloured for the time of day.
  void _paintWash(Canvas canvas, Size size) {
    final (List<Color> colors, List<double> stops) = switch (phase) {
      SkyPhase.night => (
          const [Color(0xFA040C22), Color(0xF2071A3D), Color(0x99071A3D), Color(0x33040C22)],
          const [0.0, 0.30, 0.55, 1.0],
        ),
      SkyPhase.dawn => (
          const [Color(0xF50B3A82), Color(0xEB6E5A9A), Color(0x99F0A35E), Color(0x22F2C94C)],
          const [0.0, 0.28, 0.44, 0.75],
        ),
      SkyPhase.day => (
          const [Color(0xF50B3A82), Color(0xE62F6FB2), Color(0x662F6FB2), Color(0x00000000)],
          const [0.0, 0.28, 0.46, 0.75],
        ),
      SkyPhase.dusk => (
          const [Color(0xF5142357), Color(0xEB7A3F6E), Color(0x99D9743F), Color(0x22F2C94C)],
          const [0.0, 0.28, 0.44, 0.75],
        ),
    };
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
          stops: stops,
        ).createShader(rect),
    );
  }

  /// [lift] 0 is the sun's centre on the horizon, 1 is high in the sky.
  void _paintSun(Canvas canvas, Size size, {required double lift}) {
    final r = size.width * 0.085;
    final lowY = size.height * _horizon + r * 0.4;
    final highY = size.height * 0.20;
    final x = size.width * (phase == SkyPhase.dusk ? 0.64 : 0.36) +
        (phase == SkyPhase.day ? size.width * 0.14 : 0);
    final y = lowY + (highY - lowY) * Curves.easeOut.transform(lift.clamp(0.0, 1.0));
    final centre = Offset(x, y);
    final breathe = 1 + 0.04 * math.sin(ambient * 2 * math.pi);
    final low = phase != SkyPhase.day;
    final core = low ? const Color(0xFFFFD27A) : const Color(0xFFFFF4C8);
    final glow = low ? const Color(0xFFF0A35E) : const Color(0xFFF2C94C);
    final fadeIn = 0.35 + 0.65 * entrance;

    // Below the horizon the mountains would hide it: clip there.
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, 0, size.width, size.height * _horizon + r * 0.9));
    canvas.drawCircle(
      centre,
      r * 5 * breathe,
      Paint()
        ..shader = RadialGradient(
          colors: [
            glow.withValues(alpha: 0.42 * fadeIn),
            glow.withValues(alpha: 0.12 * fadeIn),
            glow.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.35, 1.0],
        ).createShader(Rect.fromCircle(center: centre, radius: r * 5 * breathe)),
    );
    canvas.drawCircle(
      centre,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.white.withValues(alpha: fadeIn), core.withValues(alpha: fadeIn)],
          stops: const [0.2, 1.0],
        ).createShader(Rect.fromCircle(center: centre, radius: r)),
    );
    canvas.restore();
  }

  void _paintStars(Canvas canvas, Size size) {
    final rng = math.Random(7); // the same sky every launch
    final paint = Paint();
    for (var i = 0; i < 70; i++) {
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height * 0.45;
      final base = 0.25 + rng.nextDouble() * 0.55;
      final speed = 1 + rng.nextInt(3);
      final twinkle =
          0.5 + 0.5 * math.sin((ambient * speed + rng.nextDouble()) * 2 * math.pi);
      paint.color = Colors.white.withValues(
        alpha: (base * (0.55 + 0.45 * twinkle) * entrance).clamp(0.0, 1.0),
      );
      canvas.drawCircle(Offset(x, y), 0.6 + rng.nextDouble() * 1.1, paint);
    }
  }

  void _paintMoon(Canvas canvas, Size size) {
    final r = size.width * 0.075;
    final centre = Offset(
      size.width * 0.68,
      size.height * 0.20 + (1 - entrance) * size.height * 0.03,
    );
    final a = entrance;

    canvas.drawCircle(
      centre,
      r * 4,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFDDE6FF).withValues(alpha: 0.22 * a * (0.3 + moonLight)),
            const Color(0xFFDDE6FF).withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: centre, radius: r * 4)),
    );
    // The unlit disc, just visible, then the lit part on top.
    canvas.drawCircle(
      centre,
      r,
      Paint()..color = const Color(0xFF8A97B8).withValues(alpha: 0.18 * a),
    );
    canvas.drawPath(
      _litPath(centre, r, moon),
      Paint()..color = const Color(0xFFF5F8FF).withValues(alpha: 0.95 * a),
    );
  }

  /// How much of the disc is lit, 0 new to 1 full.
  double get moonLight => (1 - math.cos(2 * math.pi * moon)) / 2;

  /// The lit part of the disc as seen from the northern hemisphere: waxing
  /// lit on the right, waning on the left. It runs between the limb and the
  /// terminator, an ellipse whose width follows the phase.
  static Path _litPath(Offset c, double r, double phase) {
    const steps = 48;
    final waxing = phase < 0.5;
    final side = waxing ? 1.0 : -1.0;
    final k = math.cos(2 * math.pi * phase) * side;
    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final y = -r + 2 * r * i / steps;
      final half = math.sqrt(math.max(0, r * r - y * y));
      final p = Offset(c.dx + side * half, c.dy + y);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    for (var i = steps; i >= 0; i--) {
      final y = -r + 2 * r * i / steps;
      final half = math.sqrt(math.max(0, r * r - y * y));
      path.lineTo(c.dx + k * half, c.dy + y);
    }
    return path..close();
  }

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.entrance != entrance ||
      old.ambient != ambient ||
      old.phase != phase ||
      old.progress != progress;
}
