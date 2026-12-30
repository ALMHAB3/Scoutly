import '../../../core/constants/app_colors.dart';
import '../../../core/mvvm/view_model.dart';
import '../../../models/attraction_model.dart';
import '../../../models/flight_model.dart';
import '../../../models/offer_stop.dart';
import '../../../models/travel_package_model.dart';

/// The written fields of an offer or a monument.
enum CatalogField {
  title(isRequired: true),
  titleAr(),
  location(isRequired: true),
  locationAr(),
  country(isRequired: true),
  countryAr(),
  destinationCode(),
  category(),
  categoryTag(isRequired: true),
  description(isRequired: true),
  descriptionAr(),
  imageUrl(),
  badge(),
  workingHours(),
  bestTimeToVisit(),
  entryFee(isNumber: true),
  hotelPricePerNight(isRequired: true, isNumber: true),
  originalPrice(isNumber: true),
  durationNights(isRequired: true, isNumber: true),
  rating(isRequired: true, isNumber: true),
  reviewCount(isRequired: true, isNumber: true);

  const CatalogField({this.isRequired = false, this.isNumber = false});

  final bool isRequired;
  final bool isNumber;
}

/// [notAboveTotal]: a price before the discount that is no discount.
enum CatalogProblem { missing, invalid, notAboveTotal }

/// Fills one entry of the catalog.
abstract class CatalogEditorViewModel<T> extends ViewModel {
  CatalogEditorViewModel(this._texts, {required this.isNew, List<String>? tags})
      : _tags = [...?tags];

  final Map<CatalogField, String> _texts;
  final List<String> _tags;

  /// Added rather than edited.
  final bool isNew;

  List<String> get tags => List.unmodifiable(_tags);

  String text(CatalogField field) => _texts[field] ?? '';

  void write(CatalogField field, String text) {
    _texts[field] = text;
    notifyListeners();
  }

  /// Several at once, separated by commas; each is kept once.
  void addTags(String written) => _add(_tags, written);

  void removeTag(String tag) {
    _tags.remove(tag);
    notifyListeners();
  }

  void _add(List<String> tags, String written) {
    for (final tag in written.split(',').map((part) => part.trim())) {
      final isKnown =
          tags.any((known) => known.toLowerCase() == tag.toLowerCase());
      if (tag.isNotEmpty && !isKnown) tags.add(tag);
    }
    notifyListeners();
  }

  CatalogProblem? problem(CatalogField field) {
    final text = _trimmed(field);
    if (text.isEmpty) return field.isRequired ? CatalogProblem.missing : null;
    if (!field.isNumber) return null;
    final number = double.tryParse(text);
    if (number == null || number < 0) return CatalogProblem.invalid;
    final whole = int.tryParse(text);
    final isValid = switch (field) {
      CatalogField.durationNights =>
        whole != null && whole >= 1 && whole <= 365,
      CatalogField.reviewCount => whole != null,
      CatalogField.rating => number <= 5,
      _ => true,
    };
    return isValid ? null : CatalogProblem.invalid;
  }

  /// The finished entry; null while a field is wrong.
  T? build() =>
      _texts.keys.any((field) => problem(field) != null) ? null : _build();

  T _build();

  String _trimmed(CatalogField field) => text(field).trim();

  double _number(CatalogField field) => double.tryParse(_trimmed(field)) ?? 0;

  int _whole(CatalogField field, [int fallback = 0]) =>
      int.tryParse(_trimmed(field)) ?? fallback;

  String _category(String fallback) {
    final category = _trimmed(CatalogField.category);
    return category.isEmpty ? fallback : category;
  }
}

class OfferEditorViewModel extends CatalogEditorViewModel<TravelPackage> {
  /// A [template] fills a new offer; unlike [offer] it is not an entry that
  /// exists already.
  factory OfferEditorViewModel({
    TravelPackage? offer,
    TravelPackage? template,
    List<FlightModel> flights = const [],
  }) =>
      OfferEditorViewModel._(offer, offer ?? template, flights);

  OfferEditorViewModel._(
      TravelPackage? offer, TravelPackage? start, this.flights)
      : _id = offer?.id ?? '',
        _announced = offer?.announced ?? false,
        _featured = start?.isFeatured ?? false,
        _tagsAr = [...?start?.highlightsAr],
        _stops = [...?start?.itinerary],
        _flight = start?.flightListingId == null
            ? null
            : flights
                .where((flight) =>
                    flight.partnerListingId == start!.flightListingId)
                .firstOrNull,
        super({
          CatalogField.title: start?.title ?? '',
          CatalogField.titleAr: start?.titleAr ?? '',
          CatalogField.location: start?.location ?? '',
          CatalogField.locationAr: start?.locationAr ?? '',
          CatalogField.country: start?.country ?? '',
          CatalogField.countryAr: start?.countryAr ?? '',
          CatalogField.destinationCode: start?.destinationCode ?? '',
          CatalogField.description: start?.description ?? '',
          CatalogField.descriptionAr: start?.descriptionAr ?? '',
          CatalogField.imageUrl: start?.imageUrl ?? '',
          CatalogField.badge: start?.badge ?? '',
          CatalogField.hotelPricePerNight: _nightlyPrice(start),
          CatalogField.originalPrice:
              start?.originalPricePerPerson?.toString() ?? '',
          CatalogField.durationNights: '${start?.durationNights ?? 7}',
          CatalogField.rating: '${start?.rating ?? 0}',
          CatalogField.reviewCount: '${start?.reviewCount ?? 0}',
          CatalogField.category: start?.category ?? 'city',
        }, isNew: offer == null, tags: start?.highlights);

  static String _nightlyPrice(TravelPackage? offer) {
    if (offer == null) return '';
    return offer.hasPriceBreakdown || offer.durationNights < 1
        ? '${offer.hotelPricePerNight}'
        // One price for everything, spread over the nights.
        : (offer.pricePerPerson / offer.durationNights).toStringAsFixed(2);
  }

  final String _id;
  final List<FlightModel> flights;

  FlightModel? get flight => _flight;
  FlightModel? _flight;
  set flight(FlightModel? flight) => _change(() => _flight = flight);

  bool get isFeatured => _featured;
  bool _featured;
  set isFeatured(bool value) => _change(() => _featured = value);

  /// Shown on the announcement board.
  bool get isAnnounced => _announced;
  bool _announced;
  set isAnnounced(bool value) => _change(() => _announced = value);

  List<OfferStop> get stops => _stops;
  List<OfferStop> _stops;
  set stops(List<OfferStop> stops) => _change(() => _stops = stops);

  List<String> get tagsAr => List.unmodifiable(_tagsAr);
  final List<String> _tagsAr;

  void addArabicTags(String written) => _add(_tagsAr, written);

  void removeArabicTag(String tag) => _change(() => _tagsAr.remove(tag));

  void _change(void Function() change) {
    change();
    notifyListeners();
  }

  int get _nights => _whole(CatalogField.durationNights, 7);

  /// The day after the last night.
  int get lastDay => _nights.clamp(1, 365) + 1;

  /// What one person pays.
  double get total =>
      (_flight?.economyPrice ?? 0) +
      _number(CatalogField.hotelPricePerNight) * _nights;

  bool get showsTotal =>
      _flight != null || text(CatalogField.hotelPricePerNight).isNotEmpty;

  @override
  CatalogProblem? problem(CatalogField field) {
    final problem = super.problem(field);
    if (problem != null || field != CatalogField.originalPrice) return problem;
    final before = double.tryParse(_trimmed(field));
    return before != null && before <= total
        ? CatalogProblem.notAboveTotal
        : null;
  }

  @override
  TravelPackage _build() {
    final category = _category('city');
    return TravelPackage(
      id: _id,
      title: _trimmed(CatalogField.title),
      titleAr: _trimmed(CatalogField.titleAr),
      location: _trimmed(CatalogField.location),
      locationAr: _trimmed(CatalogField.locationAr),
      country: _trimmed(CatalogField.country),
      countryAr: _trimmed(CatalogField.countryAr),
      destinationCode: _trimmed(CatalogField.destinationCode),
      description: _trimmed(CatalogField.description),
      descriptionAr: _trimmed(CatalogField.descriptionAr),
      imageUrl: _trimmed(CatalogField.imageUrl),
      pricePerPerson: total,
      originalPricePerPerson:
          double.tryParse(_trimmed(CatalogField.originalPrice)),
      flightPricePerPerson: _flight?.economyPrice ?? 0,
      hotelPricePerNight: _number(CatalogField.hotelPricePerNight),
      durationNights: _nights,
      rating: _number(CatalogField.rating),
      reviewCount: _whole(CatalogField.reviewCount),
      gradient: AppColors.destinationGradients[
          _id.hashCode.abs() % AppColors.destinationGradients.length],
      icon: TravelPackage.iconForCategory(category),
      highlights: tags,
      highlightsAr: tagsAr,
      isFeatured: _featured,
      badge: _trimmed(CatalogField.badge),
      category: category,
      flightListingId: _flight?.partnerListingId,
      flight: _flight,
      announced: _announced,
      // Stops after the last day (nights shortened) move to the last day.
      itinerary: OfferStop.sorted(_stops.map((stop) =>
          stop.day > _nights + 1 ? stop.copyWith(day: _nights + 1) : stop)),
    );
  }
}

class MonumentEditorViewModel extends CatalogEditorViewModel<AttractionModel> {
  MonumentEditorViewModel({AttractionModel? monument})
      : _id = monument?.id ?? '',
        super({
          CatalogField.title: monument?.title ?? '',
          CatalogField.location: monument?.location ?? '',
          CatalogField.categoryTag: monument?.categoryLabel ?? '',
          CatalogField.description: monument?.description ?? '',
          CatalogField.workingHours: monument?.workingHours ?? '',
          CatalogField.bestTimeToVisit: monument?.bestTimeToVisit ?? '',
          CatalogField.entryFee: monument?.entryFee?.toString() ?? '',
          CatalogField.imageUrl: monument?.imageUrl ?? '',
          CatalogField.rating: '${monument?.rating ?? 0}',
          CatalogField.reviewCount: '${monument?.reviewCount ?? 0}',
          CatalogField.category: monument?.category ?? 'historical',
        }, isNew: monument == null, tags: monument?.tags);

  final String _id;

  @override
  AttractionModel _build() => AttractionModel(
        id: _id,
        name: _trimmed(CatalogField.title),
        city: _trimmed(CatalogField.location),
        country: '',
        description: _trimmed(CatalogField.description),
        category: _category('historical'),
        categoryTag: _trimmed(CatalogField.categoryTag),
        rating: _number(CatalogField.rating),
        reviewCount: _whole(CatalogField.reviewCount),
        entryFee: double.tryParse(_trimmed(CatalogField.entryFee)),
        imageUrl: _trimmed(CatalogField.imageUrl),
        latitude: 0,
        longitude: 0,
        openingHours: _trimmed(CatalogField.workingHours),
        tags: tags,
        bestTimeToVisit: _trimmed(CatalogField.bestTimeToVisit),
      );
}
