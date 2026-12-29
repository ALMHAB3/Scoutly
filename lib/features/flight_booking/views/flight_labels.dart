import '../../../l10n/app_localizations.dart';
import '../../../models/flight_checkout_passenger.dart';
import '../../../models/flight_model.dart';
import '../view_models/flight_traveler.dart';

/// The city of an airport in the app's language.
String airportCity(String code, AppLocalizations l10n) => switch (code) {
      'MJI' => l10n.cityTripoli,
      'MRA' => l10n.cityMisrata,
      'BEN' => l10n.cityBenghazi,
      'SEB' => l10n.citySebha,
      _ => AirportOption.byCode(code)?.city ?? code,
    };

String flightDuration(int minutes, AppLocalizations l10n) =>
    l10n.flightDurationShort(minutes ~/ 60, minutes % 60);

/// The class of a ticket.
String seatClassLabel(String seatClass, AppLocalizations l10n) =>
    switch (seatClass.trim().toLowerCase()) {
      'business' => l10n.business,
      'first' || 'first_class' => l10n.firstClass,
      _ => l10n.economy,
    };

/// The texts of the booking pages in both languages.
class CheckoutLabels {
  final AppLocalizations l10n;
  const CheckoutLabels(this.l10n);

  bool get _ar => l10n.localeName.startsWith('ar');
  String get chooseSeats => _ar ? 'اختر المقاعد' : 'Choose Seats';
  String get continueLabel => _ar ? 'متابعة' : 'Continue';
  String get seats => _ar ? 'المقاعد' : 'Seats';
  String get pay => _ar ? 'الدفع' : 'Pay';
  String get chooseYourFare =>
      _ar ? 'اختر الدرجة المناسبة' : 'Choose your fare';
  String get fareSubheading =>
      _ar ? 'اختر السعر الذي يناسب رحلتك' : 'Select a fare for your trip';
  String get extraLegroom => _ar ? 'مساحة إضافية للأرجل' : 'Extra legroom';
  String get yourSeat => _ar ? 'مقعدك' : 'Your seat';
  String get taken => _ar ? 'محجوز' : 'Taken';
  String get deck => _ar ? 'المقصورة' : 'DECK';
  String seatSemanticLabel(
    String seatId, {
    required bool selected,
    required bool occupied,
    required bool premium,
  }) {
    final status = _ar
        ? selected
            ? 'مقعدك'
            : occupied
                ? 'محجوز'
                : premium
                    ? 'مساحة إضافية للأرجل، متاح'
                    : 'متاح'
        : selected
            ? 'your seat'
            : occupied
                ? 'taken'
                : premium
                    ? 'extra legroom, available'
                    : 'available';
    return _ar ? 'المقعد $seatId، $status' : 'Seat $seatId, $status';
  }

  String get economy => _ar ? 'الاقتصادية' : 'Economy';
  String get business => _ar ? 'رجال الأعمال' : 'Business';
  String get firstClass => _ar ? 'الدرجة الأولى' : 'First';
  String get noFareData =>
      _ar ? 'لا توجد بيانات أسعار متاحة.' : 'Fare details are not available.';
  String get whosFlying => _ar ? 'من المسافر؟' : 'Who’s flying?';
  String get passportPrompt => _ar
      ? 'أدخل بياناتك تماماً كما تظهر في جواز السفر'
      : 'Enter your details exactly as they appear on your passport';
  String get passportFullName => l10n.passportFullName;
  String get dateOfBirth => _ar ? 'تاريخ الميلاد' : 'Date of birth';
  String get gender => l10n.passportGender;
  String get male => l10n.passportSexMale;
  String get female => l10n.passportSexFemale;
  String get unspecified => l10n.passportSexUnspecified;
  String genderLabel(String value) => switch (value) {
        'M' => male,
        'F' => female,
        'X' => unspecified,
        _ => '',
      };
  String get nationality => _ar ? 'الجنسية' : 'Nationality';
  String get passportNumber => _ar ? 'رقم جواز السفر' : 'Passport number';
  String get passportIssuingCountry => l10n.passportIssuingCountry;
  String get passportExpiry => _ar ? 'تاريخ انتهاء الجواز' : 'Passport expiry';
  String get passportPrivacy => _ar
      ? 'تُشفّر بيانات الجواز قبل حفظها مع تفاصيل الحجز.'
      : 'Passport details are encrypted before they are stored with the booking.';
  String get reviewPay => _ar ? 'مراجعة ودفع' : 'Review & Pay';
  String get priceDetails => _ar ? 'تفاصيل السعر' : 'Price details';
  String get simulatedPayment =>
      _ar ? 'الدفع التجريبي الآمن' : 'Secure simulated payment';
  String get acceptTermsBelow =>
      _ar ? 'اقبل الشروط أدناه' : 'Accept the terms below';
  String get direct => _ar ? 'مباشرة' : 'Direct';
  String fareForClass(String seatClass) => switch (seatClass.toLowerCase()) {
        'business' => business,
        'first' => firstClass,
        _ => economy,
      };
  String travellerPrice(int count) => _ar
      ? '$count مسافر · السعر الإجمالي'
      : '$count traveler${count == 1 ? '' : 's'} · total';
  String stops(int count) =>
      _ar ? 'توقف $count' : '$count stop${count == 1 ? '' : 's'}';
  String payAmount(String amount) => _ar ? 'ادفع $amount' : 'Pay $amount';
  String fareRules(String fare) => _ar
      ? 'أوافق على شروط درجة $fare وسياسة النقل الجوي.'
      : 'I accept the $fare fare rules and conditions of carriage.';
  String securePayment(String currency) => _ar
      ? 'دفع مشفّر تجريبياً · $currency'
      : 'Secure simulated payment · charged in $currency';
  String get nameLabel => l10n.nameLabel;

  // The details page
  String get tripDetails => _ar ? 'تفاصيل الرحلة' : 'Trip Details';
  String get details => _ar ? 'التفاصيل' : 'Details';
  String get perTraveler => _ar ? 'لكل مسافر' : 'per traveler';
  String get adults => _ar ? 'البالغون' : 'Adults';
  String get adultsHint => _ar ? '12 سنة فأكثر' : '12+ years';
  String get children => _ar ? 'الأطفال' : 'Children';
  String get childrenHint => _ar ? 'من 2 إلى 11 سنة' : '2–11 years';
  String get infants => _ar ? 'الرضّع' : 'Infants';
  String get infantsHint =>
      _ar ? 'أقل من سنتين · في الحضن بدون مقعد' : 'Under 2 · on lap, no seat';
  String get adult => _ar ? 'بالغ' : 'Adult';
  String get child => _ar ? 'طفل' : 'Child';
  String get infant => _ar ? 'رضيع' : 'Infant';
  String get infantsNeedAdults => _ar
      ? 'كل رضيع يجب أن يسافر مع بالغ.'
      : 'Each infant must travel with an adult.';
  String notEnoughSeats(int count) => _ar
      ? 'تبقّى $count مقاعد فقط بهذه الدرجة.'
      : 'Only $count seats are left at this fare.';
  String get fieldRequired =>
      _ar ? 'هذا الحقل مطلوب' : 'This field is required';
  String get invalidName => _ar ? 'استخدم الحروف فقط' : 'Use letters only';
  String get invalidPassport =>
      _ar ? 'استخدم من 5 إلى 20 حرفًا أو رقمًا' : 'Use 5–20 letters or digits';
  String get invalidIssuingCountry => l10n.passportCountryCodeInvalid;
  String get invalidEmail =>
      _ar ? 'أدخل بريدًا إلكترونيًا صحيحًا' : 'Enter a valid email';
  String get invalidPhone =>
      _ar ? 'أدخل رقم هاتف صحيحًا' : 'Enter a valid phone number';
  String get passportExpired => _ar
      ? 'يجب أن يكون الجواز ساريًا في تاريخ السفر'
      : 'Passport must be valid on the travel date';
  String ageMismatch(String type) =>
      _ar ? 'العمر لا يطابق فئة $type' : 'Age doesn’t match the $type category';
  String get seatNotAvailable =>
      _ar ? 'اختيار المقاعد غير متاح' : 'Seat selection not available';
  String get seatNotAvailableBody => _ar
      ? 'تعذّر تحميل خريطة المقاعد لهذه الرحلة. حاول مرة أخرى.'
      : 'We couldn’t load the seat map for this flight. Please try again.';
  String chooseSeatFor(String traveller) =>
      _ar ? 'اختر مقعدًا لـ $traveller' : 'Tap a seat for $traveller';
  String get seatsMissing =>
      _ar ? 'اختر مقعدًا لكل مسافر' : 'Choose a seat for every traveler';
  String get onLap => _ar ? 'في الحضن' : 'On lap';
  String get seatFees => _ar ? 'مقاعد بمساحة إضافية' : 'Extra-legroom seats';
  String get extrasLabel => _ar ? 'الإضافات' : 'Extras';
  String travellerOfType(int index, String type) =>
      _ar ? 'مسافر ${index + 1} · $type' : 'Traveler ${index + 1} · $type';

  String typeLabel(FlightTravelerType type) => switch (type) {
        FlightTravelerType.adult => adult,
        FlightTravelerType.child => child,
        FlightTravelerType.infant => infant,
      };

  String problem(TravelerProblem problem, FlightTravelerType type) =>
      switch (problem) {
        TravelerProblem.missing => fieldRequired,
        TravelerProblem.name => invalidName,
        TravelerProblem.age => ageMismatch(typeLabel(type)),
        TravelerProblem.passport => invalidPassport,
        TravelerProblem.issuingCountry => invalidIssuingCountry,
        TravelerProblem.expired => passportExpired,
        TravelerProblem.email => invalidEmail,
        TravelerProblem.phone => invalidPhone,
      };

  // The tickets
  String ticketHeading(int index, int count, FlightTravelerType type) =>
      '${_ar ? 'التذكرة ${index + 1} من $count' : 'Ticket ${index + 1} of $count'}'
      ' · ${typeLabel(type)}';
  String saveTickets(int count) => count > 1
      ? (_ar ? 'حفظ كل التذاكر (PDF)' : 'Save all tickets (PDF)')
      : (_ar ? 'حفظ التذكرة (PDF)' : 'Save ticket (PDF)');
  String get pdfFailed =>
      _ar ? 'تعذّر إنشاء ملف PDF' : 'Could not create the PDF';
}
