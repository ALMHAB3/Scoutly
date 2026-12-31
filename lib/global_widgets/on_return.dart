import 'package:flutter/widgets.dart';

/// Calls [onReturn] when the customer comes back to the app, such as from the
/// settings of the phone.
class OnReturn extends StatefulWidget {
  const OnReturn({super.key, required this.onReturn, required this.child});

  final VoidCallback onReturn;
  final Widget child;

  @override
  State<OnReturn> createState() => _OnReturnState();
}

class _OnReturnState extends State<OnReturn> {
  late final AppLifecycleListener _app;

  @override
  void initState() {
    super.initState();
    _app = AppLifecycleListener(onResume: () => widget.onReturn());
  }

  @override
  void dispose() {
    _app.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
