import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../car_labels.dart';

/// The field that finds cars and cities, with the button of the filters.
class CarSearchBar extends StatelessWidget {
  final CarLabels labels;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool filtersActive;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onFilters;

  const CarSearchBar({
    super.key,
    required this.labels,
    required this.controller,
    required this.focusNode,
    required this.filtersActive,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onFilters,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 4, 4),
      child: Row(
        children: [
          Icon(Icons.search_rounded, color: context.uiMuted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              key: const ValueKey('car-search-field'),
              controller: controller,
              focusNode: focusNode,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.search,
              maxLength: 60,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: context.uiInk,
              ),
              decoration: InputDecoration(
                isDense: true,
                counterText: '',
                filled: false,
                hintText: labels.searchHint,
                hintStyle: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: context.uiMuted,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          ValueListenableBuilder(
            valueListenable: controller,
            builder: (context, value, _) => value.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    key: const ValueKey('car-search-clear'),
                    tooltip: labels.clearSearch,
                    onPressed: onClear,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: context.uiMuted,
                    ),
                  ),
          ),
          Container(width: 1, height: 26, color: context.uiBorder),
          IconButton(
            key: const ValueKey('car-filters-button'),
            tooltip: labels.filters,
            onPressed: onFilters,
            icon: Badge(
              isLabelVisible: filtersActive,
              backgroundColor: AppColors.accentOrange,
              smallSize: 8,
              child: Icon(Icons.tune_rounded, color: context.uiPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

/// The cities the typed text could mean.
class CarCityOptions extends StatelessWidget {
  const CarCityOptions({
    super.key,
    required this.cities,
    required this.labels,
    required this.onPick,
  });

  final List<String> cities;
  final CarLabels labels;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            for (final option in cities)
              InkWell(
                key: ValueKey('car-city-$option'),
                onTap: () => onPick(option),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        size: 20,
                        color: context.uiPrimary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          labels.city(option),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: context.uiInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
}
