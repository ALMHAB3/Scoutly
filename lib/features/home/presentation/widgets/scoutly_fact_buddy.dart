import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';

/// البوت يطل من حافة الشاشة اليمنى وتخرج من فمه سحابة بمعلومة تاريخية عن ليبيا.
/// الضغط على السحابة أو البوت ينقل إلى المعلومة التالية، وزر الإغلاق يخفي
/// السحابة، والضغط على البوت بعد الإغلاق يعيدها.
///
/// يوضع داخل Stack بملء الشاشة، ولا يلتقط اللمس إلا فوق البوت والسحابة.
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

  @override
  State<ScoutlyFactBuddy> createState() => _ScoutlyFactBuddyState();
}

class _Fact {
  final String place;
  final String text;
  const _Fact(this.place, this.text);
}

const _factsAr = [
  _Fact('ليبتس ماغنا',
      'مدينة فينيقية الأصل قرب الخمس، وُلد فيها الإمبراطور سيبتيموس سيفيروس، وهي تراث عالمي لليونسكو منذ ١٩٨٢'),
  _Fact('قورينا',
      'أسّسها مستوطنون إغريق من جزيرة ثيرا نحو ٦٣١ ق.م قرب شحات، وهي تراث عالمي لليونسكو منذ ١٩٨٢'),
  _Fact('طرابلس',
      'بدأت مدينة فينيقية باسم أويا في القرن السابع ق.م، واسمها من اليونانية «تريبوليس» أي المدن الثلاث'),
];

const _factsEn = [
  _Fact('Leptis Magna',
      'A Phoenician-origin city near Khoms, birthplace of Emperor Septimius Severus and a UNESCO World Heritage site since 1982'),
  _Fact('Cyrene',
      'Founded by Greek settlers from Thera around 631 BCE near Shahhat, and a UNESCO World Heritage site since 1982'),
  _Fact('Tripoli',
      'Began as the Phoenician city of Oea in the 7th century BCE. Its name comes from Greek Tripolis, meaning three cities'),
];

class _ScoutlyFactBuddyState extends State<ScoutlyFactBuddy> {
  int _index = 0;
  bool _showBubble = true;

  /// The first bubble sits over the flight form, so it folds away on its own;
  /// tapping the bot brings it back for as long as the user wants.
  static const autoHideAfter = Duration(seconds: 8);
  Timer? _autoHide;

  @override
  void initState() {
    super.initState();
    _autoHide = Timer(autoHideAfter, () {
      if (mounted) setState(() => _showBubble = false);
    });
  }

  @override
  void dispose() {
    _autoHide?.cancel();
    super.dispose();
  }

  void _setBubble(bool visible) {
    _autoHide?.cancel();
    setState(() => _showBubble = visible);
  }

  void _next(int count) => setState(() => _index = (_index + 1) % count);

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final facts = isAr ? _factsAr : _factsEn;
    final fact = facts[_index % facts.length];
    final label = isAr ? 'هل تعلم' : 'Did you know';
    final closeLabel = isAr ? 'إغلاق' : 'Close';
    final botLabel = isAr ? 'مساعد Scoutly' : 'Scoutly assistant';
    final topPad = MediaQuery.of(context).padding.top;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          right: 0,
          top: topPad + ScoutlyFactBuddy._botTop,
          width: ScoutlyFactBuddy._botWidth,
          height: ScoutlyFactBuddy._botHeight,
          child: Semantics(
            button: true,
            label: botLabel,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (_showBubble) {
                  _next(facts.length);
                } else {
                  _setBubble(true);
                }
              },
              child: Image.asset(
                'assets/images/scoutly_bot_peek.png',
                fit: BoxFit.fill,
                excludeFromSemantics: true,
              ),
            ),
          ),
        ),
        if (_showBubble)
          Positioned(
            right: ScoutlyFactBuddy._bubbleRight,
            top: topPad + ScoutlyFactBuddy._bubbleTop,
            width: ScoutlyFactBuddy._bubbleWidth,
            child: CustomPaint(
              painter: _BubblePainter(
                tail: ScoutlyFactBuddy._tail,
                tailY: ScoutlyFactBuddy._tailY,
                color: AppColors.surface,
                border: AppColors.border,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 9),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _next(facts.length),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$label · ${fact.place}',
                              style: const TextStyle(
                                fontSize: 11,
                                height: 1.45,
                                fontWeight: FontWeight.w500,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          Semantics(
                            button: true,
                            label: closeLabel,
                            child: InkResponse(
                              onTap: () => _setBubble(false),
                              radius: 20,
                              child: const SizedBox(
                                width: 28,
                                height: 28,
                                child: Icon(
                                  Icons.close,
                                  size: 14,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: Text(
                          fact.text,
                          key: ValueKey(_index % facts.length),
                          style: const TextStyle(
                            fontSize: 11,
                            height: 1.55,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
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
