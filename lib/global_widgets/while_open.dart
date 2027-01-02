import 'dart:async';

import 'package:flutter/widgets.dart';

/// Calls [call] again and again while the app is on the screen, and at once
/// when the customer comes back to it. Nothing is called while it is away.
class WhileOpen extends StatefulWidget {
  const WhileOpen({
    super.key,
    required this.every,
    required this.call,
    required this.child,
  });

  final Duration every;
  final VoidCallback call;
  final Widget child;

  @override
  State<WhileOpen> createState() => _WhileOpenState();
}

class _WhileOpenState extends State<WhileOpen> {
  late final AppLifecycleListener _app;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _start();
    _app = AppLifecycleListener(
      onHide: () => _timer?.cancel(),
      onShow: () {
        widget.call();
        _start();
      },
    );
  }

  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(widget.every, (_) => widget.call());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _app.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
