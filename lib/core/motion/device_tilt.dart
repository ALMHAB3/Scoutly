import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// How far the phone is tilted away from the way it is being held, from the
/// accelerometer: x is left/right, y is towards/away, each about -1..1.
///
/// It measures change, not absolute angle: a slowly moving baseline follows
/// the way the phone is held, so a still phone settles back to zero
/// whatever its angle. The sensor runs only while a [TiltBuilder] is shown.
class DeviceTilt {
  DeviceTilt._();

  static final ValueNotifier<Offset> value = ValueNotifier(Offset.zero);

  static int _users = 0;
  static StreamSubscription<AccelerometerEvent>? _sub;
  static Offset? _baseline;
  static Offset _smoothed = Offset.zero;

  static void _acquire() {
    _users++;
    if (_users > 1 || kIsWeb) return;
    try {
      _sub = accelerometerEventStream(
        samplingPeriod: SensorInterval.gameInterval,
      ).listen(_onEvent, onError: (Object _) => _stop(), cancelOnError: true);
    } catch (_) {
      _stop(); // no sensor on this platform
    }
  }

  static void _release() {
    _users = _users > 0 ? _users - 1 : 0;
    if (_users == 0) _stop();
  }

  static void _stop() {
    _sub?.cancel();
    _sub = null;
    _baseline = null;
    _smoothed = Offset.zero;
    value.value = Offset.zero;
  }

  static void _onEvent(AccelerometerEvent e) {
    // Gravity along the screen's axes, in g.
    final raw = Offset(-e.x / 9.81, e.y / 9.81);
    final base = _baseline = _baseline == null
        ? raw
        : Offset.lerp(_baseline, raw, 0.015)!; // drifts over ~2 s
    final delta = Offset(
      ((raw.dx - base.dx) * 2.2).clamp(-1.0, 1.0),
      ((raw.dy - base.dy) * 2.2).clamp(-1.0, 1.0),
    );
    _smoothed = Offset.lerp(_smoothed, delta, 0.18)!;
    value.value = _smoothed;
  }
}

/// Rebuilds with the current tilt. Gives [Offset.zero] (and keeps the
/// sensor off) when the system asks for reduced motion.
class TiltBuilder extends StatefulWidget {
  const TiltBuilder({super.key, required this.builder, this.child});

  final Widget Function(BuildContext context, Offset tilt, Widget? child)
      builder;
  final Widget? child;

  @override
  State<TiltBuilder> createState() => _TiltBuilderState();
}

class _TiltBuilderState extends State<TiltBuilder> {
  bool _listening = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!still && !_listening) {
      DeviceTilt._acquire();
      _listening = true;
    } else if (still && _listening) {
      DeviceTilt._release();
      _listening = false;
    }
  }

  @override
  void dispose() {
    if (_listening) DeviceTilt._release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_listening) return widget.builder(context, Offset.zero, widget.child);
    return ValueListenableBuilder<Offset>(
      valueListenable: DeviceTilt.value,
      builder: (context, tilt, child) => widget.builder(context, tilt, child),
      child: widget.child,
    );
  }
}
