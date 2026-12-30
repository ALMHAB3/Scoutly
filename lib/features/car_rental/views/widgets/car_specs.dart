import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../models/car_model.dart';
import '../car_labels.dart';

/// Year, seats, bags and what else the partner entered about the car.
class CarSpecs extends StatelessWidget {
  const CarSpecs({super.key, required this.car, required this.labels});

  final CarModel car;
  final CarLabels labels;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Engine and fuel economy when the partner entered them
          // (as in the design), otherwise year and bags.
          _SpecGrid(specs: [
            if (car.engine.isNotEmpty)
              (car.engine, labels.engine)
            else
              (car.year > 0 ? '${car.year}' : '—', labels.year),
            (labels.transmission(car.transmission), labels.transmissionTitle),
            ('${car.seats}', labels.seats),
            if (car.fuelEconomy.isNotEmpty)
              (car.fuelEconomy, labels.fuelEconomy)
            else
              ('${car.bags}', labels.bags),
          ]),
          if (car.engine.isNotEmpty ||
              car.fuelEconomy.isNotEmpty ||
              car.doors != null ||
              car.color.isNotEmpty) ...[
            const SizedBox(height: 10),
            _SpecGrid(specs: [
              if (car.engine.isNotEmpty && car.year > 0)
                ('${car.year}', labels.year),
              if (car.fuelEconomy.isNotEmpty) ('${car.bags}', labels.bags),
              if (car.doors != null) ('${car.doors}', labels.doors),
              if (car.color.isNotEmpty) (car.color, labels.color),
            ]),
          ],
        ],
      );
}

class _SpecGrid extends StatelessWidget {
  final List<(String, String)> specs;
  const _SpecGrid({required this.specs});

  @override
  Widget build(BuildContext context) {
    if (specs.isEmpty) return const SizedBox.shrink();
    return AppCard(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (var i = 0; i < specs.length; i++) ...[
              if (i > 0) VerticalDivider(width: 1, color: context.uiBorder),
              _Spec(value: specs[i].$1, label: specs[i].$2),
            ],
          ],
        ),
      ),
    );
  }
}

class _Spec extends StatelessWidget {
  final String value;
  final String label;
  const _Spec({required this.value, required this.label});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            children: [
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: context.uiInk,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: context.uiMuted),
              ),
            ],
          ),
        ),
      );
}
