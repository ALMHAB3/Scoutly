import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';

/// البوت يطل من يمين الشاشة وتخرج من فمه سحابة بمعلومة تاريخية عن ليبيا.
/// الضغط على السحابة ينقل إلى المعلومة التالية، وزر الإغلاق يخفي السحابة،
/// والضغط على البوت يعيدها.
class ScoutlyFactBuddy extends StatefulWidget {
  const ScoutlyFactBuddy({super.key});

  static const double _botWidth = 170;
  static const double _botHeight = 230;
  // موضع الفم داخل الصورة (من الأعلى) حتى يشير ذيل السحابة إليه.
  static const double _mouthFromTop = 97;
  // حافة وجه البوت اليسرى داخل الصورة، وعندها تنتهي السحابة.
  static const double _faceLeft = 56;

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
      'مدينة فينيقية الأصل قرب الخمس، وُلد فيها الإمبراطور سيبتيموس سيفيروس، وهي تراث عالمي لدى اليونسكو منذ ١٩٨٢'),
  _Fact('قورينا',
      'أسّسها مستوطنون إغريق من جزيرة ثيرا نحو ٦٣١ ق.م قرب شحات، وهي تراث عالمي لدى اليونسكو منذ ١٩٨٢'),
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

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final facts = isAr ? _factsAr : _factsEn;
    final fact = facts[_index % facts.length];
    final label = isAr ? 'هل تعلم' : 'Did you know';
    final closeLabel = isAr ? 'إغلاق' : 'Close';
    final botLabel = isAr ? 'مساعد Scoutly' : 'Scoutly assistant';

    const tail = 14.0;
    const bubbleWidth = 164.0;
    return Directionality(
      // الموضع فيزيائي (يمين الشاشة) ولا يتبع اتجاه اللغة.
      textDirection: isAr ? TextDirection.rtl : TextDirection.ltr,
      child: SizedBox(
        width: ScoutlyFactBuddy._botWidth -
            ScoutlyFactBuddy._faceLeft +
            tail +
            bubbleWidth,
        height: ScoutlyFactBuddy._botHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              right: 0,
              bottom: 0,
              width: ScoutlyFactBuddy._botWidth,
              height: ScoutlyFactBuddy._botHeight,
              child: Semantics(
                button: true,
                label: botLabel,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() {
                    if (_showBubble) {
                      _index++;
                    } else {
                      _showBubble = true;
                    }
                  }),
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
                right: ScoutlyFactBuddy._botWidth -
                    ScoutlyFactBuddy._faceLeft +
                    tail,
                top: ScoutlyFactBuddy._mouthFromTop - 56,
                width: bubbleWidth,
                child: CustomPaint(
                  painter: _BubblePainter(
                    tail: tail,
                    tailY: 56,
                    color: AppColors.surface,
                    border: AppColors.border,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _index++),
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
                                    fontSize: 12,
                                    height: 1.4,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                              Semantics(
                                button: true,
                                label: closeLabel,
                                child: InkResponse(
                                  onTap: () =>
                                      setState(() => _showBubble = false),
                                  radius: 22,
                                  child: const SizedBox(
                                    width: 32,
                                    height: 32,
                                    child: Icon(
                                      Icons.close,
                                      size: 16,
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
                                fontSize: 13,
                                height: 1.6,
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
      const Radius.circular(16),
    );
    final y = tailY.clamp(20.0, size.height - 20);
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
    canvas.drawShadow(path, AppColors.shadowSoft, 6, false);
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
