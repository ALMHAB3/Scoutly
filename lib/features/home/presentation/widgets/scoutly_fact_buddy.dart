import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import 'scoutly_facts.dart';
import '../../../../global_widgets/ui/ui.dart';

/// البوت يطل من حافة الشاشة اليمنى وتخرج من فمه سحابة بمعلومة تاريخية عن ليبيا.
/// الضغط على السحابة أو البوت ينقل إلى المعلومة التالية. زر الإغلاق يطوي
/// السحابة ثم ينزلق البوت خارج الشاشة ويبقى مكانه سهم صغير على الحافة؛
/// الضغط على السهم يعيد البوت بمعلومة جديدة.
///
/// يوضع داخل Stack بملء الشاشة، ولا يلتقط اللمس إلا فوق البوت والسحابة والسهم.
class ScoutlyFactBuddy extends StatefulWidget {
  const ScoutlyFactBuddy({super.key});

  // أبعاد صورة البوت (منطقية) وموضعها من أعلى الشاشة بعد منطقة شريط الحالة.
  static const double _botWidth = 90;
  static const double _botHeight = 215;
  static const double _botTop = 52;

  // السحابة: حافتها اليمنى تنتهي قبل وجه البوت، وذيلها يشير إلى فمه.
  static const double _bubbleWidth = 190;
  static const double _bubbleRight = 74;
  static const double _bubbleTop = 86;
  static const double _tail = 15;
  static const double _tailY = 19;

  // السهم الذي يبقى على الحافة بعد إخفاء البوت.
  static const double _handleWidth = 26;
  static const double _handleHeight = 56;
  static const double _handleTop = 90;

  @override
  State<ScoutlyFactBuddy> createState() => _ScoutlyFactBuddyState();
}

class _ScoutlyFactBuddyState extends State<ScoutlyFactBuddy>
    with TickerProviderStateMixin {
  int _index = 0;

  /// The first bubble sits over the flight form, so it folds away on its own;
  /// tapping the bot brings it back for as long as the user wants.
  static const autoHideAfter = Duration(seconds: 8);
  Timer? _autoHide;

  /// 1 = bubble open. Grows out of the bot's mouth and folds back into it.
  late final AnimationController _bubble = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 320),
    reverseDuration: const Duration(milliseconds: 220),
  );

  /// 1 = bot tucked away past the edge, with the arrow showing instead.
  late final AnimationController _tuck = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  late final Animation<double> _bubbleCurve = CurvedAnimation(
    parent: _bubble,
    curve: Curves.easeOutBack,
    reverseCurve: Curves.easeInCubic,
  );
  late final Animation<double> _botOut = CurvedAnimation(
    parent: _tuck,
    curve: const Interval(0, 0.75, curve: Curves.easeInOutCubic),
  );
  late final Animation<double> _handleIn = CurvedAnimation(
    parent: _tuck,
    curve: const Interval(0.55, 1, curve: Curves.easeOutCubic),
  );

  /// Bumped on every close/open so an older sequence stops when a newer
  /// one starts (fast taps).
  int _sequence = 0;

  /// 0 = eyes open, 1 = shut. Runs one quick blink at a time.
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 90),
    reverseDuration: const Duration(milliseconds: 120),
  );
  Timer? _nextBlink;
  final _random = Random();

  /// Waits a natural, uneven pause, then blinks (now and then twice).
  void _scheduleBlink() {
    _nextBlink?.cancel();
    final wait = Duration(milliseconds: 2400 + _random.nextInt(3200));
    _nextBlink = Timer(wait, () async {
      if (!mounted) return;
      final times = _random.nextInt(5) == 0 ? 2 : 1;
      for (var i = 0; i < times; i++) {
        if (!mounted) return;
        await _blink.forward(from: 0).orCancel.catchError((_) {});
        if (!mounted) return;
        await _blink.reverse().orCancel.catchError((_) {});
      }
      if (mounted) _scheduleBlink();
    });
  }

  @override
  void initState() {
    super.initState();
    _scheduleBlink();
    _autoHide = Timer(autoHideAfter, () {
      if (mounted) unawaited(_close());
    });
  }

  @override
  void dispose() {
    _autoHide?.cancel();
    _bubble.dispose();
    _tuck.dispose();
    _nextBlink?.cancel();
    _blink.dispose();
    super.dispose();
  }

  bool get _bubbleOpen =>
      _bubble.status == AnimationStatus.forward ||
      _bubble.status == AnimationStatus.completed;

  bool get _tucked =>
      _tuck.status == AnimationStatus.forward ||
      _tuck.status == AnimationStatus.completed;

  void _next(int count) => setState(() => _index = (_index + 1) % count);

  void _onBotTap(int count) {
    _autoHide?.cancel();
    if (_bubbleOpen) {
      _next(count);
    } else {
      _bubble.forward();
    }
  }

  /// X: fold the bubble into the bot, then slide the bot off the edge.
  Future<void> _close() async {
    _autoHide?.cancel();
    final run = ++_sequence;
    await _bubble.reverse().orCancel.catchError((_) {});
    if (!mounted || run != _sequence) return;
    await _tuck.forward().orCancel.catchError((_) {});
  }

  /// Arrow: bring the bot back and open the bubble on a new fact.
  Future<void> _reopen(int count) async {
    final run = ++_sequence;
    _next(count);
    await _tuck.reverse().orCancel.catchError((_) {});
    if (!mounted || run != _sequence) return;
    await _bubble.forward().orCancel.catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final facts = isAr ? scoutlyFactsAr : scoutlyFactsEn;
    final fact = facts[_index % facts.length];
    final label = isAr ? 'هل تعلم' : 'Did you know';
    final closeLabel = isAr ? 'إغلاق' : 'Close';
    final botLabel = isAr ? 'مساعد Scoutly' : 'Scoutly assistant';
    final showLabel = isAr ? 'إظهار مساعد Scoutly' : 'Show Scoutly assistant';
    final topPad = MediaQuery.of(context).padding.top;

    return AnimatedBuilder(
      animation: Listenable.merge([_bubble, _tuck]),
      builder: (context, _) {
        final bubbleT = _bubbleCurve.value;
        final botT = _botOut.value;
        final handleT = _handleIn.value;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // البوت: ينزلق إلى اليمين خارج الشاشة مع ميلان خفيف.
            if (botT < 1)
              Positioned(
                right: -ScoutlyFactBuddy._botWidth * 1.05 * botT,
                top: topPad + ScoutlyFactBuddy._botTop,
                width: ScoutlyFactBuddy._botWidth,
                height: ScoutlyFactBuddy._botHeight,
                child: IgnorePointer(
                  ignoring: _tucked,
                  child: ExcludeSemantics(
                    excluding: _tucked,
                    child: Transform.rotate(
                      angle: 0.12 * botT,
                      alignment: Alignment.bottomRight,
                      child: Semantics(
                        button: true,
                        label: botLabel,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _onBotTap(facts.length),
                          child: CustomPaint(
                            foregroundPainter: _EyelidPainter(_blink),
                            child: Image.asset(
                              'assets/images/scoutly_bot_peek.png',
                              fit: BoxFit.fill,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (handleT > 0)
              Positioned(
                right: -ScoutlyFactBuddy._handleWidth * (1 - handleT),
                top: topPad + ScoutlyFactBuddy._handleTop,
                width: ScoutlyFactBuddy._handleWidth,
                height: ScoutlyFactBuddy._handleHeight,
                child: IgnorePointer(
                  ignoring: !_tucked,
                  child: Opacity(
                    opacity: handleT.clamp(0.0, 1.0),
                    child: _EdgeHandle(
                      label: showLabel,
                      onTap: () => _reopen(facts.length),
                    ),
                  ),
                ),
              ),
            if (bubbleT > 0.001)
              Positioned(
                right: ScoutlyFactBuddy._bubbleRight,
                top: topPad + ScoutlyFactBuddy._bubbleTop,
                width: ScoutlyFactBuddy._bubbleWidth,
                child: IgnorePointer(
                  ignoring: !_bubbleOpen,
                  child: Opacity(
                    opacity: bubbleT.clamp(0.0, 1.0),
                    child: Transform.scale(
                      // ينمو من ذيل السحابة عند فم البوت.
                      scale: 0.4 + 0.6 * bubbleT,
                      alignment: const Alignment(1.15, -0.7),
                      child: _bubbleBody(
                        fact: fact,
                        index: _index % facts.length,
                        label: label,
                        closeLabel: closeLabel,
                        onTap: () => _next(facts.length),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _bubbleBody({
    required ScoutlyFact fact,
    required int index,
    required String label,
    required String closeLabel,
    required VoidCallback onTap,
  }) {
    // Own transparent Material so the X's ripple scales and fades with the
    // bubble instead of lingering on the screen behind it.
    return Material(
      type: MaterialType.transparency,
      child: CustomPaint(
        painter: _BubblePainter(
          tail: ScoutlyFactBuddy._tail,
          tailY: ScoutlyFactBuddy._tailY,
          color: context.uiSurface,
          border: context.uiBorder,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 2, 10, 9),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  children: [...previous, if (current != null) current],
                ),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.08),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: Column(
                  key: ValueKey(index),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$label · ${fact.place}',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.45,
                              fontWeight: FontWeight.w500,
                              color: context.uiPrimary,
                            ),
                          ),
                        ),
                        Semantics(
                          button: true,
                          label: closeLabel,
                          child: InkResponse(
                            onTap: _close,
                            radius: 20,
                            child: SizedBox(
                              width: 28,
                              height: 28,
                              child: Icon(
                                Icons.close,
                                size: 14,
                                color: context.uiMuted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      fact.text,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.55,
                        color: context.uiInk,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// لسان صغير ملتصق بحافة الشاشة اليمنى فيه سهم يشير إلى الداخل.
class _EdgeHandle extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _EdgeHandle({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: AppColors.primary,
        elevation: 3,
        shadowColor: AppColors.shadowSoft,
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(14)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          // Always points into the screen, in Arabic too.
          child: const Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: Icon(
                Icons.chevron_left_rounded,
                size: 22,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// سحابة بيضاء بحافة رفيعة وذيل على الجانب الأيمن يشير إلى فم البوت.
class _BubblePainter extends CustomPainter {
  final double tail;
  final double tailY;
  final Color color;
  final Color border;

  const _BubblePainter({
    required this.tail,
    required this.tailY,
    required this.color,
    required this.border,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      const Radius.circular(14),
    );
    final y = tailY.clamp(14.0, size.height - 14);
    final tailPath = Path()
      ..moveTo(size.width - 1, y - 9)
      ..lineTo(size.width + tail, y)
      ..lineTo(size.width - 1, y + 9)
      ..close();
    final path = Path.combine(
      PathOperation.union,
      Path()..addRRect(body),
      tailPath,
    );
    canvas.drawShadow(path, AppColors.shadowSoft, 4, false);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_BubblePainter old) =>
      old.color != color || old.border != border || old.tailY != tailY;
}

/// Draws the bot's blink over the picture: while [blink] runs, each round
/// eye is covered with skin and redrawn squashed, down to a thin line.
class _EyelidPainter extends CustomPainter {
  final Animation<double> blink;

  _EyelidPainter(this.blink) : super(repaint: blink);

  // Eye centres and radius in the 270×645 source picture.
  static const _imageSize = Size(270, 645);
  static const _eyes = [Offset(136.5, 144.5), Offset(173.5, 131)];
  static const _eyeRadius = 6.6;
  static const _skin = Color(0xFFF4ECDA);
  static const _eye = Color(0xFF0E5A67);

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeInOut.transform(blink.value.clamp(0.0, 1.0));
    if (t <= 0) return;
    final sx = size.width / _imageSize.width;
    final sy = size.height / _imageSize.height;
    final skin = Paint()..color = _skin;
    final eye = Paint()..color = _eye;
    for (final c in _eyes) {
      final centre = Offset(c.dx * sx, c.dy * sy);
      final r = _eyeRadius * sx;
      canvas.drawCircle(centre, r + 1.2 * sx, skin);
      final height = max(2 * r * (1 - t), 1.6 * sx);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: centre, width: 2 * r, height: height),
          Radius.circular(height / 2),
        ),
        eye,
      );
    }
  }

  @override
  bool shouldRepaint(_EyelidPainter old) => old.blink != blink;
}
