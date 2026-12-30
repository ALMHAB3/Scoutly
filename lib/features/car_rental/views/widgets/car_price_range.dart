import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/price_format.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../view_models/car_filters_view_model.dart';

/// Chooses the lowest and highest price per day.
class CarPriceRange extends StatelessWidget {
  const CarPriceRange({super.key, required this.viewModel});

  final CarFiltersViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final lowest = viewModel.lowest;
    final highest = viewModel.highest;
    if (highest <= lowest) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          viewModel.cars.isEmpty ? '—' : formatPrice(context, lowest),
          style: TextStyle(color: context.uiMuted),
        ),
      );
    }
    final values = RangeValues(viewModel.from, viewModel.to);
    return Column(
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            activeTrackColor: AppColors.primary,
            inactiveTrackColor: AppColors.primary.withValues(alpha: 0.15),
            thumbColor: AppColors.white,
            overlayColor: AppColors.primary.withValues(alpha: 0.12),
            rangeThumbShape: const _RingThumb(),
          ),
          child: RangeSlider(
            values: values,
            min: lowest,
            max: highest,
            labels: RangeLabels(
              formatPrice(context, values.start),
              formatPrice(context, values.end),
            ),
            onChanged: (range) => viewModel.setPrices(range.start, range.end),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Text(
                formatPrice(context, values.start),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: context.uiInk,
                ),
              ),
              const Spacer(),
              Text(
                formatPrice(context, values.end),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: context.uiInk,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// White thumb with a navy ring (as in the design).
class _RingThumb extends RangeSliderThumbShape {
  const _RingThumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size.fromRadius(11);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    bool isDiscrete = false,
    bool isEnabled = false,
    bool? isOnTop,
    required SliderThemeData sliderTheme,
    TextDirection? textDirection,
    Thumb? thumb,
    bool? isPressed,
  }) {
    final canvas = context.canvas;
    canvas.drawCircle(center, 11, Paint()..color = AppColors.white);
    canvas.drawCircle(
      center,
      10,
      Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }
}
