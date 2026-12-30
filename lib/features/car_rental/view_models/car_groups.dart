import '../../../models/car_model.dart';

/// Cars of one kind, under a heading of their own.
typedef CarGroup = ({String kind, List<CarModel> cars});

const _kinds = [
  'economy',
  'compact',
  'midsize',
  'suv',
  'luxury',
  'electric',
  'van',
  'rental_office',
];

/// The kind of well-known models, for cars that name none.
const _kindOfModel = {
  'elantra': 'economy',
  'rio': 'economy',
  'polo': 'economy',
  '500': 'economy',
  'accent': 'economy',
  'yaris': 'economy',
  'sunny': 'compact',
  'cruze': 'compact',
  'cerato': 'compact',
  'megane': 'compact',
  'corolla': 'compact',
  'golf': 'compact',
  'camry': 'midsize',
  'tucson': 'suv',
  'sportage': 'suv',
};

String _kindOf(CarModel car) {
  final given = (car.vehicleType ?? '').trim();
  if (_kinds.contains(given)) return given;
  final category = car.category.toLowerCase().trim();
  if (_kinds.contains(category)) return category;
  final model = car.model.toLowerCase();
  for (final MapEntry(key: name, value: kind) in _kindOfModel.entries) {
    if (model.contains(name)) return kind;
  }
  return 'rental_office';
}

/// [cars] by kind, in the order of the kinds.
List<CarGroup> groupedCars(List<CarModel> cars) {
  final groups = <String, List<CarModel>>{};
  for (final car in cars) {
    groups.putIfAbsent(_kindOf(car), () => []).add(car);
  }
  return [
    for (final kind in _kinds)
      if (kind != 'rental_office' && groups[kind] != null)
        (kind: kind, cars: groups[kind]!),
  ];
}
