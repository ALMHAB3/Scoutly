import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../models/hotel_model.dart';
import 'hotel_widgets.dart';

/// The photos of a hotel, one at a time.
class HotelPhotos extends StatefulWidget {
  const HotelPhotos({super.key, required this.hotel});

  final HotelModel hotel;

  @override
  State<HotelPhotos> createState() => _HotelPhotosState();
}

class _HotelPhotosState extends State<HotelPhotos> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final hotel = widget.hotel;
    final photos = hotel.photos;
    return Stack(
      children: [
        SizedBox(
          height: 300,
          child: photos.isEmpty
              ? HotelPhoto(hotel: hotel, height: 300)
              : PageView.builder(
                  itemCount: photos.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (_, i) => HotelPhoto(
                    hotel: hotel,
                    url: photos[i],
                    height: 300,
                  ),
                ),
        ),
        if (photos.length > 1)
          PositionedDirectional(
            start: 16,
            bottom: 30,
            child: AppPill(
              icon: Icons.photo_library_outlined,
              text: '${_index + 1}/${photos.length}',
            ),
          ),
      ],
    );
  }
}
