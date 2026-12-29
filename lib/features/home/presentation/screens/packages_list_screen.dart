import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../../core/services/api_service.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/travel_package_model.dart';
import '../../../trips/presentation/screens/package_detail_screen.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../widgets/travel_offer_card.dart';

/// نوع القائمة: "أفكار جديدة" (كل الوجهات) أو "العروض" (المميّزة أولاً).
enum PackagesListKind { ideas, deals }

class PackagesListArgs {
  final PackagesListKind kind;

  /// البيانات الحالية من الرئيسية — لو فاضية الشاشة بتجيبها بنفسها.
  final List<TravelPackage> packages;

  const PackagesListArgs({required this.kind, this.packages = const []});
}

/// شاشة "عرض الكل" لقسمي الأفكار الجديدة والعروض في الرئيسية.
/// بتاخد القائمة اللي الرئيسية بتعرضها (نفس المصدر) وتعيد تحميلها من الـ API
/// لو كانت فاضية أو لما المستخدم يسحب للتحديث.
class PackagesListScreen extends StatefulWidget {
  final PackagesListArgs args;
  const PackagesListScreen({super.key, required this.args});

  @override
  State<PackagesListScreen> createState() => _PackagesListScreenState();
}

class _PackagesListScreenState extends State<PackagesListScreen> {
  late List<TravelPackage> _packages = List.of(widget.args.packages);
  bool _loading = false;
  String? _error;
  String _category = 'all';

  @override
  void initState() {
    super.initState();
    if (_packages.isEmpty) _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await ApiService.instance.getOffers();
    if (!mounted) return;
    setState(() {
      _packages = result.data ?? [];
      _error = result.isFailure ? result.errorMessage : null;
      _loading = false;
      if (_category != 'all' &&
          !_packages.any((p) => p.category == _category)) {
        _category = 'all';
      }
    });
  }

  List<TravelPackage> get _visible {
    var list = List<TravelPackage>.of(_packages);
    if (_category != 'all') {
      list = list.where((p) => p.category == _category).toList();
    }
    if (widget.args.kind == PackagesListKind.deals) {
      // Keep every API offer visible while leading with featured packages,
      // matching the home carousel's featured-first order.
      list.sort((a, b) {
        if (a.isFeatured != b.isFeatured) return a.isFeatured ? -1 : 1;
        return a.pricePerPerson.compareTo(b.pricePerPerson);
      });
    }
    return list;
  }

  String _categoryLabel(AppLocalizations l10n, String c) => switch (c) {
        'all' => l10n.attractionCategoryAll,
        'beach' => l10n.beach,
        'cultural' => l10n.attractionCatCultural,
        'city' => l10n.packageCatCity,
        'mountain' => l10n.packageCatMountain,
        'desert' => l10n.packageCatDesert,
        _ => c,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDeals = widget.args.kind == PackagesListKind.deals;
    final categories = [
      'all',
      ...{for (final p in _packages) p.category}
    ];
    final visible = _visible;

    return Scaffold(
      appBar:
          AppBar(title: Text(isDeals ? l10n.homeOffers : l10n.homeNewIdeas)),
      body: Column(
        children: [
          if (categories.length > 2)
            SizedBox(
              height: 52,
              child: ListView.separated(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final c = categories[i];
                  final selected = c == _category;
                  return AppChip(
                    label: _categoryLabel(l10n, c),
                    selected: selected,
                    onTap: () => setState(() => _category = c),
                  );
                },
              ),
            ),
          Expanded(
            child: ScoutlyRefreshIndicator(
              onRefresh: _reload,
              child: _buildBody(l10n, visible, isDeals),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
      AppLocalizations l10n, List<TravelPackage> visible, bool isDeals) {
    if (_loading && _packages.isEmpty) {
      return const Center(child: ScoutlyLoadingIndicator());
    }
    if (visible.isEmpty) {
      final message = _error != null
          ? l10n.homeOffersLoadError
          : (isDeals ? l10n.homeNoOffers : l10n.homeNoDestinations);
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          AppEmptyState(
            icon: _error != null
                ? Icons.cloud_off_rounded
                : Icons.travel_explore_rounded,
            title: message,
            isError: _error != null,
            actions: [
              AppButton.label(
                text: l10n.retry,
                expand: false,
                onPressed: _reload,
              ),
            ],
          ),
        ],
      );
    }
    return GridView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 440,
        mainAxisExtent: 292,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
      ),
      itemCount: visible.length,
      itemBuilder: (context, i) => TravelOfferCard(
        package: visible[i],
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => PackageDetailScreen(package: visible[i])),
        ),
      ).animate(delay: Duration(milliseconds: 50 * (i % 8))).fade(),
    );
  }
}
