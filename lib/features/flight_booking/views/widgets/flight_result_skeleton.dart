import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../../../../global_widgets/ui/ui.dart';

class FlightResultSkeleton extends StatelessWidget {
  const FlightResultSkeleton({super.key});

  @override
  Widget build(BuildContext context) => AppCard(
        margin: const EdgeInsets.only(bottom: 12),
        padding: EdgeInsets.zero,
        radius: 15,
        shadow: false,
        child: SizedBox(
          height: 152,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: Shimmer.fromColors(
              baseColor: context.uiBorder,
              highlightColor: context.uiSurface,
              child: Column(
                children: [
                  Container(height: 34, color: context.uiField),
                  const Expanded(
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Expanded(child: _SkeletonBlock(height: 37)),
                              SizedBox(width: 12),
                              Expanded(child: _SkeletonBlock(height: 25)),
                              SizedBox(width: 12),
                              Expanded(child: _SkeletonBlock(height: 37)),
                            ],
                          ),
                          Row(
                            children: [
                              Expanded(child: _SkeletonBlock(height: 19)),
                              SizedBox(width: 8),
                              Expanded(child: _SkeletonBlock(height: 19)),
                              SizedBox(width: 8),
                              Expanded(child: _SkeletonBlock(height: 19)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _SkeletonBlock extends StatelessWidget {
  final double height;

  const _SkeletonBlock({required this.height});

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        decoration: BoxDecoration(
          color: context.uiField,
          borderRadius: BorderRadius.circular(6),
        ),
      );
}
