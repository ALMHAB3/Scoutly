import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/chatbot/data/offline_chat.dart';

void main() {
  group('Scoutly AI itinerary parsing', () {
    test('parses English day headings, activities, destination and budget', () {
      final itinerary = itineraryOf(
        '''
        Day 1 | Old Town
        • Visit the historic square
        - Try local food

        Day 2 | Coast
        • Walk along the beach
        Estimated budget: \$250 per person
        ''',
        requestedDestination: 'Plan a trip to Tripoli for 2 days',
      );

      expect(itinerary?['destination'], 'Tripoli');
      expect(itinerary?['estimated_budget'], '\$250 per person');
      expect(itinerary?['days'], [
        {
          'title': 'Day 1 | Old Town',
          'activities': ['Visit the historic square', 'Try local food'],
        },
        {
          'title': 'Day 2 | Coast',
          'activities': ['Walk along the beach'],
        },
      ]);
    });

    test('parses Arabic day headings and destination', () {
      final itinerary = itineraryOf(
        '''
        **اليوم ١ | المدينة القديمة**
        • زيارة المدينة القديمة
        اليوم ٢: الساحل
        - المشي على الشاطئ
        ''',
        requestedDestination: 'أريد برنامج سفر إلى طرابلس لمدة يومين',
      );

      expect(itinerary?['destination'], 'طرابلس');
      expect(itinerary?['days'], [
        {
          'title': 'اليوم ١ | المدينة القديمة',
          'activities': ['زيارة المدينة القديمة'],
        },
        {
          'title': 'اليوم ٢ | الساحل',
          'activities': ['المشي على الشاطئ'],
        },
      ]);
    });

    test('does not make an itinerary card from unstructured text', () {
      expect(
        itineraryOf(
          'I can help you plan a trip. What dates are you considering?',
        ),
        isNull,
      );
    });
  });

  test('the demo answers in the language of the customer', () async {
    expect(await offlineReply('Istanbul', language: 'en'), contains('Day 1-2'));
    expect(
        await offlineReply('إسطنبول', language: 'ar'), contains('اليوم 1-2'));
    expect(await offlineReply('Hello', language: 'en'), contains('Thanks'));
  });
}
