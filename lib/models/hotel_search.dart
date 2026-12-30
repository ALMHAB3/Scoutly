import 'hotel_model.dart';

/// Where, when and for whom hotels are searched.
class HotelSearchParams {
  const HotelSearchParams({
    required this.city,
    required this.checkIn,
    required this.checkOut,
    this.rooms = 1,
    this.guests = 2,
    this.destinationCode,
    this.countryCode,
    this.placeId,
    this.latitude,
    this.longitude,
  });

  final String city;
  final DateTime checkIn;
  final DateTime checkOut;
  final int rooms;
  final int guests;
  final String? destinationCode;
  final String? countryCode;
  final String? placeId;
  final double? latitude;
  final double? longitude;

  int get nights => nightsBetween(checkIn, checkOut);
}

/// Calendar nights, at least one.
int nightsBetween(DateTime checkIn, DateTime checkOut) =>
    DateTime.utc(checkOut.year, checkOut.month, checkOut.day)
        .difference(DateTime.utc(checkIn.year, checkIn.month, checkIn.day))
        .inDays
        .clamp(1, 99);

enum HotelSort { priceLow, priceHigh, rating, distance }

enum HotelFilter { all, budget, midRange, luxury }

/// The hotel whose page is opened, and the stay it is wanted for.
typedef HotelChoice = ({HotelModel hotel, HotelSearchParams params});

/// Whether [hotel] is known to have fewer than [rooms] rooms left.
bool isHotelSoldOut(HotelModel hotel, int rooms) =>
    hotel.availabilityKnown && hotel.availableRooms < rooms;
