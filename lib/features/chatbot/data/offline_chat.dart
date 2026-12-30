// Answers of the offline demo (`ApiService.useMockMode`). The server sends its
// plans as data, so only the demo looks for a plan in the text.

final _itineraryIntent = RegExp(
  r'\b(?:itinerary|travel plan|trip plan|plan (?:a |my |our )?trip)\b|برنامج|خطة سفر|جدول الرحلة|مسار الرحلة',
  caseSensitive: false,
);

/// Whether [message] asks for a day plan.
bool asksForItinerary(String message) => _itineraryIntent.hasMatch(message);

/// The day plan written in the text [response], or null when there is none.
Map<String, dynamic>? itineraryOf(
  String response, {
  String? requestedDestination,
}) {
  final dayHeading = RegExp(
    r'^\s*(?:#{1,6}\s*)?(?:\*{1,2}\s*)?(?:day|اليوم)\s*([0-9٠-٩]+(?:\s*[-–—]\s*[0-9٠-٩]+)?)\s*(?:\|\s*|[：:–—-]\s*)?(.*?)(?:\*{1,2})?\s*$',
    caseSensitive: false,
  );
  final bullet = RegExp(r'^\s*(?:[-*•●▪]\s*|\d+[.)]\s*)(.+?)\s*$');
  final budgetPattern = RegExp(
    r'(?:estimated (?:cost|budget)|التكلفة التقديرية|الميزانية التقديرية|ميزانية تقديرية)\s*[:：]?\s*(.+)$',
    caseSensitive: false,
  );
  final days = <Map<String, dynamic>>[];
  Map<String, dynamic>? currentDay;
  String? budget;

  for (final rawLine in response.split('\n')) {
    final line = rawLine.replaceAll(RegExp(r'[*_`]'), '').trim();
    if (line.isEmpty) continue;

    final dayMatch = dayHeading.firstMatch(rawLine.trim());
    if (dayMatch != null) {
      final number = dayMatch.group(1)!.replaceAll(RegExp(r'\s+'), '');
      final title = dayMatch.group(2)?.trim() ?? '';
      final dayLabel = RegExp(r'اليوم', caseSensitive: false).hasMatch(rawLine)
          ? 'اليوم'
          : 'Day';
      currentDay = <String, dynamic>{
        'title':
            title.isEmpty ? '$dayLabel $number' : '$dayLabel $number | $title',
        'activities': <String>[],
      };
      days.add(currentDay);
      continue;
    }

    budget ??= budgetPattern.firstMatch(line)?.group(1)?.trim();
    final activity = bullet.firstMatch(rawLine)?.group(1)?.trim();
    if (currentDay != null && activity != null && activity.isNotEmpty) {
      (currentDay['activities'] as List<String>).add(activity);
    }
  }

  if (days.isEmpty) return null;

  final destination = _destinationIn(requestedDestination ?? '');
  return <String, dynamic>{
    if (destination != null) 'destination': destination,
    'days': days,
    if (budget != null && budget.isNotEmpty) 'estimated_budget': budget,
  };
}

String? _destinationIn(String text) {
  if (text.trim().isEmpty) return null;
  final match = RegExp(
    r'\b(?:to|for)\s+([^.!?,\n]+)|(?:إلى|الى|عن)\s*([^،.!؟?\n]+)',
    caseSensitive: false,
  ).firstMatch(text);
  var destination = (match?.group(1) ?? match?.group(2) ?? '').trim();
  destination = destination.replaceFirst(
    RegExp(
      r'\s+(?:(?:for|over|lasting)\b|لمدة|للمدة).*$',
      caseSensitive: false,
    ),
    '',
  );
  return destination.isEmpty ? null : destination;
}

/// What the demo answers without a server.
Future<String> offlineReply(String input, {required String language}) async {
  final arabic = language == 'ar';
  await Future.delayed(const Duration(milliseconds: 1200));
  final lower = input.toLowerCase();
  if (lower.contains('إسطنبول') || lower.contains('istanbul')) {
    return arabic
        ? '''🗺️ **برنامج إسطنبول — 7 أيام**

**اليوم 1-2 | الجانب الأوروبي**
• آيا صوفيا والمسجد الأزرق
• قصر توبقابي
• جامعة إسطنبول والبازار الكبير

**اليوم 3 | مضيق البوسفور**
• جولة بحرية عبر المضيق
• قصر دولمة بهجة

**اليوم 4-5 | الجانب الآسيوي**
• حي كاديكوي وسوق الحي
• برج العذراء والمنارة الضوئية

**اليوم 6-7 | التسوق والترفيه**
• شارع الاستقلال وتقسيم
• تجربة حمام تركي تقليدي

💰 **التكلفة التقديرية:** من \$900 للشخص'''
        : '''🗺️ **Istanbul Itinerary — 7 Days**

**Day 1-2 | European Side**
• Hagia Sophia & the Blue Mosque
• Topkapi Palace
• Istanbul University & the Grand Bazaar

**Day 3 | The Bosphorus**
• Cruise along the strait
• Dolmabahçe Palace

**Day 4-5 | Asian Side**
• Kadıköy district & local market
• Maiden's Tower & the lighthouse

**Day 6-7 | Shopping & Leisure**
• Istiklal Avenue & Taksim
• A traditional Turkish bath experience

💰 **Estimated cost:** from \$900 per person''';
  }
  if (lower.contains('ميزان') ||
      lower.contains('تكلف') ||
      lower.contains('سعر') ||
      lower.contains('budget') ||
      lower.contains('cost') ||
      lower.contains('price')) {
    return arabic
        ? 'تتراوح تكاليف السفر بشكل عام بين:\n\n🟢 اقتصادي: \$500-800/شخص/أسبوع\n🔵 متوسط: \$1200-2000/شخص/أسبوع\n🟡 فاخر: \$3000+/شخص/أسبوع\n\nأخبرني بوجهتك وميزانيتك وسأقترح لك أفضل الخيارات!'
        : 'Travel costs generally fall into these ranges:\n\n🟢 Budget: \$500-800/person/week\n🔵 Mid-range: \$1200-2000/person/week\n🟡 Luxury: \$3000+/person/week\n\nTell me your destination and budget, and I\'ll suggest the best options for you!';
  }
  if (lower.contains('بالي') || lower.contains('bali')) {
    return arabic
        ? '🌴 بالي وجهة رائعة!\n\nأفضل وقت للزيارة: أبريل-أكتوبر\nمتوسط التكلفة: \$1200-1800/أسبوع\n\nالأماكن الأبرز:\n• معابد أوبود\n• شاطئ سيمينياك\n• منازل أوبود الريفية\n• جبل أغونج (لمحبي الطبيعة)\n\nهل تريد برنامجاً تفصيلياً؟ 🗺️'
        : '🌴 Bali is a wonderful choice!\n\nBest time to visit: April-October\nAverage cost: \$1200-1800/week\n\nTop highlights:\n• Ubud temples\n• Seminyak beach\n• Ubud countryside villas\n• Mount Agung (for nature lovers)\n\nWould you like a detailed itinerary? 🗺️';
  }
  return arabic
      ? 'شكراً على سؤالك! 😊\n\nلمساعدتك بشكل أفضل، أخبرني:\n• ما هي وجهتك المفضلة؟\n• كم مدة الرحلة؟\n• ما ميزانيتك التقريبية؟\n\nوسأعدّ لك برنامجاً سفر مثالياً! ✈️'
      : 'Thanks for your question! 😊\n\nTo help you better, tell me:\n• What\'s your favorite destination?\n• How long is the trip?\n• What\'s your approximate budget?\n\nAnd I\'ll craft the perfect travel itinerary for you! ✈️';
}
