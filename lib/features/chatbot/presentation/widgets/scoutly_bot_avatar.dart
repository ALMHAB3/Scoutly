import 'dart:async';

import 'package:flutter/material.dart';

/// وجوه البوت الأربعة: جاهز، يفكر، وجدت لك، لم أجد.
enum BotPose { ready, think, happy, lost }

/// أيقونة البوت الدائرية بوجوه متغيرة.
///
/// - بدون [pose]: تتفاعل مع الحالة. وجه "جاهز" مع غمزة كل بضع ثوانٍ، و"يفكر"
///   أثناء [isLoading]، و"وجدت لك" لثانيتين عند انتهاء التحميل.
/// - مع [interactive]: الضغط يمرّر الوجوه: وجدت لك، لم أجد، يفكر، ثم يعود.
/// - مع [pose]: وجه ثابت.
class ScoutlyBotAvatar extends StatefulWidget {
  const ScoutlyBotAvatar({
    super.key,
    required this.size,
    this.pose,
    this.isLoading = false,
    this.interactive = false,
  });

  final double size;
  final BotPose? pose;
  final bool isLoading;
  final bool interactive;

  @override
  State<ScoutlyBotAvatar> createState() => _ScoutlyBotAvatarState();
}

class _ScoutlyBotAvatarState extends State<ScoutlyBotAvatar> {
  static const _cycle = [BotPose.happy, BotPose.lost, BotPose.think];

  BotPose? _tapPose;
  BotPose? _mood;
  bool _blinking = false;
  Timer? _blinkTimer;
  Timer? _blinkEnd;
  Timer? _tapTimer;
  Timer? _moodTimer;

  @override
  void initState() {
    super.initState();
    if (widget.pose == null) {
      _blinkTimer = Timer.periodic(const Duration(milliseconds: 4500), (_) {
        if (!mounted) return;
        setState(() => _blinking = true);
        _blinkEnd = Timer(const Duration(milliseconds: 140), () {
          if (mounted) setState(() => _blinking = false);
        });
      });
    }
  }

  @override
  void didUpdateWidget(ScoutlyBotAvatar old) {
    super.didUpdateWidget(old);
    if (old.isLoading && !widget.isLoading) {
      setState(() => _mood = BotPose.happy);
      _moodTimer?.cancel();
      _moodTimer = Timer(const Duration(milliseconds: 2200), () {
        if (mounted) setState(() => _mood = null);
      });
    }
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _blinkEnd?.cancel();
    _tapTimer?.cancel();
    _moodTimer?.cancel();
    super.dispose();
  }

  void _onTap() {
    final i = _cycle.indexOf(_tapPose ?? BotPose.ready);
    setState(() => _tapPose = _cycle[(i + 1) % _cycle.length]);
    _tapTimer?.cancel();
    _tapTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _tapPose = null);
    });
  }

  BotPose get _current =>
      widget.pose ??
      _tapPose ??
      (widget.isLoading ? BotPose.think : (_mood ?? BotPose.ready));

  String get _asset {
    final pose = _current;
    if (pose == BotPose.ready && _blinking) {
      return 'assets/images/bot_avatar_blink.png';
    }
    return 'assets/images/bot_avatar_${pose.name}.png';
  }

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      _asset,
      width: widget.size,
      height: widget.size,
      gaplessPlayback: true,
      excludeFromSemantics: true,
    );
    if (!widget.interactive) return image;
    return Semantics(
      button: true,
      label: 'Scoutly AI',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _onTap,
        child: image,
      ),
    );
  }
}
