import 'dart:async';

import 'package:flutter/material.dart';
import '../core/constants/app_colors.dart' as app_colors;
import '../features/home/presentation/screens/home_screen.dart';
import '../features/chatbot/presentation/screens/chatbot_screen.dart';
import '../features/nearby/presentation/screens/nearby_screen.dart';
import '../features/profile/presentation/screens/profile_screen.dart';
import '../features/trips/presentation/screens/my_trips_screen.dart';
import '../core/live/trip_live_activity.dart';
import '../core/tour/app_tour.dart';
import '../l10n/app_localizations.dart';
import 'offline_banner.dart';
import 'ui/ui.dart';

/// بيسمح لأي شاشة جوه الـ IndexedStack (زي HomeScreen) إنها "تنادي" على
/// AppShell وتخليه يبدّل التاب — من غير ما تعمل Navigator.push لصفحة جديدة
/// (لأن AppShell أصلاً هي الشاشة الحالية، وبس بنبدّل مين اللي ظاهر جواها).
class AppShellTabController {
  static final ValueNotifier<int?> pendingIndex = ValueNotifier<int?>(null);

  /// The tab currently shown by [AppShell]; highlighted in the dock bar that
  /// stays visible on screens pushed above the shell.
  static final ValueNotifier<int> currentIndex = ValueNotifier<int>(0);

  static void goToChatbot() => pendingIndex.value = 2;
  static void goToTab(int index) => pendingIndex.value = index;
}

class AppShell extends StatefulWidget {
  final int initialIndex;
  const AppShell({super.key, this.initialIndex = 0});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with TickerProviderStateMixin {
  late int _selectedIndex;
  late final AnimationController _animController;

  final List<Widget> _screens = const [
    HomeScreen(),
    NearbyScreen(),
    ChatbotScreen(),
    MyTripsScreen(),
    ProfileScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _selectedIndex =
        AppShellTabController.pendingIndex.value ?? widget.initialIndex;
    AppShellTabController.pendingIndex.value = null;
    AppShellTabController.currentIndex.value = _selectedIndex;
    AppShellTabController.pendingIndex.addListener(_onPendingIndexChanged);
    _animController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 250));
    _animController.forward();
    AppTour.register();
    // Show the next flight on the Lock Screen / Dynamic Island (iOS only).
    unawaited(TripLiveActivity.refreshFromServer());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _selectedIndex == 0) AppTour.startIfNew();
    });
  }

  void _onPendingIndexChanged() {
    final target = AppShellTabController.pendingIndex.value;
    if (target != null) {
      _onItemTapped(target);
      AppShellTabController.pendingIndex.value = null;
    }
  }

  @override
  void dispose() {
    AppShellTabController.pendingIndex.removeListener(_onPendingIndexChanged);
    _animController.dispose();
    AppTour.unregister();
    super.dispose();
  }

  void _onItemTapped(int index) {
    if (index == _selectedIndex) return;
    setState(() => _selectedIndex = index);
    AppShellTabController.currentIndex.value = index;
    _animController
      ..reset()
      ..forward();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const SafeArea(bottom: false, child: OfflineBanner()),
          Expanded(
            child: AnimatedBuilder(
              animation: _animController,
              builder: (_, __) => FadeTransition(
                opacity: _animController,
                child: IndexedStack(index: _selectedIndex, children: _screens),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: AppDockBar(
        selectedIndex: _selectedIndex,
        onSelected: _onItemTapped,
        showTourStop: true,
      ),
    );
  }
}

/// The app's bottom navigation bar (Home, Nearby, AI hub, Trips, Profile).
/// Used by [AppShell] and by full-screen flows that keep the bar visible
/// (e.g. car rental); there, [AppDockBar.leaveTo] returns to the shell.
class AppDockBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Only the shell's own bar is a tour stop; copies on pushed screens
  /// would duplicate its key.
  final bool showTourStop;

  const AppDockBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    this.showTourStop = false,
  });

  /// For screens pushed above the shell: closes them and opens [index].
  static void leaveTo(BuildContext context, int index) {
    leaveWith(Navigator.of(context), index);
  }

  static void leaveWith(NavigatorState navigator, int index) {
    AppShellTabController.goToTab(index);
    navigator.popUntil(
        (route) => route.settings.name == _homeRouteName || route.isFirst);
  }

  Widget _maybeTour(AppLocalizations l10n, Widget fab) => showTourStop
      ? TourTarget(
          tourKey: AppTour.assistant,
          title: l10n.tourChatTitle,
          body: l10n.tourChatBody,
          isLast: true,
          radius: 28,
          child: fab,
        )
      : fab;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final navBg =
        isDark ? app_colors.AppColors.darkSurface : app_colors.AppColors.white;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: SizedBox(
          height: 84,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 68,
                child: Container(
                  decoration: BoxDecoration(
                    color: navBg,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: app_colors.AppColors.black
                            .withValues(alpha: isDark ? 0.3 : 0.1),
                        blurRadius: 28,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      _dockItem(
                        icon: Icons.explore_outlined,
                        activeIcon: Icons.explore_rounded,
                        label: l10n.navHome,
                        index: 0,
                        isDark: isDark,
                      ),
                      _dockItem(
                        icon: Icons.place_outlined,
                        activeIcon: Icons.place_rounded,
                        label: l10n.navNearby,
                        index: 1,
                        isDark: isDark,
                      ),
                      const Expanded(child: SizedBox()),
                      _dockItem(
                        icon: Icons.card_travel_outlined,
                        activeIcon: Icons.card_travel_rounded,
                        label: l10n.navTrips,
                        index: 3,
                        isDark: isDark,
                      ),
                      _dockItem(
                        icon: Icons.person_outline_rounded,
                        activeIcon: Icons.person_rounded,
                        label: l10n.navProfile,
                        index: 4,
                        isDark: isDark,
                      ),
                    ],
                  ),
                ),
              ),
              Align(
                alignment: Alignment.topCenter,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _maybeTour(
                      l10n,
                      FloatingActionButton(
                        heroTag: 'app-shell-ai-hub',
                        tooltip: l10n.navChatbot,
                        onPressed: () => onSelected(2),
                        backgroundColor: app_colors.AppColors.primary,
                        foregroundColor: app_colors.AppColors.white,
                        elevation: 4,
                        child: const Icon(Icons.auto_awesome_rounded),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.navChatbot,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: selectedIndex == 2
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selectedIndex == 2
                            ? context.uiPrimary
                            : isDark
                                ? app_colors.AppColors.darkTextSecondary
                                : context.uiMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dockItem({
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required int index,
    required bool isDark,
  }) {
    final isSelected = selectedIndex == index;
    final color = isSelected
        ? (isDark
            ? app_colors.AppColors.darkPrimary
            : app_colors.AppColors.primary)
        : isDark
            ? app_colors.AppColors.darkTextSecondary
            : app_colors.AppColors.textSecondary;
    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        label: label,
        excludeSemantics: true,
        child: InkWell(
          onTap: () => onSelected(index),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(isSelected ? activeIcon : icon, color: color, size: 23),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const String _homeRouteName = '/home';

/// Route names whose screens never show the customer dock bar.
const Set<String> _dockFreeRoutes = {
  '/',
  '/onboarding',
  '/auth',
  '/register',
  '/forgot-password',
  '/verify-code',
  '/admin-dashboard',
  '/partner-dashboard',
};

/// Tracks the page stack so the dock bar can stay visible on every customer
/// screen pushed above [AppShell] (which draws its own bar).
class DockRouteObserver extends NavigatorObserver {
  DockRouteObserver._();
  static final DockRouteObserver instance = DockRouteObserver._();

  final ValueNotifier<bool> showDock = ValueNotifier<bool>(false);
  final List<Route<dynamic>> _pages = [];

  void _update() {
    final names = _pages.map((route) => route.settings.name).toList();
    final shell = names.lastIndexOf(_homeRouteName);
    if (shell == -1 || shell == names.length - 1) {
      showDock.value = false;
      return;
    }
    // Only the screens opened on top of the shell decide; sign-in and
    // dashboard flows never show the customer bar.
    showDock.value = !names
        .skip(shell + 1)
        .any((name) => name != null && _dockFreeRoutes.contains(name));
  }

  bool _isPage(Route<dynamic>? route) => route is PageRoute;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isPage(route)) {
      _pages.add(route);
      _update();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_pages.remove(route)) _update();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_pages.remove(route)) _update();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _pages.indexOf(oldRoute);
    if (index != -1) {
      if (_isPage(newRoute)) {
        _pages[index] = newRoute!;
      } else {
        _pages.removeAt(index);
      }
    } else if (_isPage(newRoute)) {
      _pages.add(newRoute!);
    }
    _update();
  }
}

/// Wraps the whole app (MaterialApp.builder) and shows the dock bar under any
/// customer screen opened from the main tabs, so navigation is always one tap
/// away. Hidden while the on-screen keyboard is open.
class PersistentDockScope extends StatelessWidget {
  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;

  const PersistentDockScope({
    super.key,
    required this.child,
    required this.navigatorKey,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: DockRouteObserver.instance.showDock,
      builder: (context, show, _) {
        final media = MediaQuery.of(context);
        if (!show || media.viewInsets.bottom > 0) return child;
        final bottomInset = media.padding.bottom;
        return Column(
          children: [
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeBottom: true,
                child: child,
              ),
            ),
            SizedBox(
              height: 92 + bottomInset,
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: Overlay(
                  initialEntries: [
                    OverlayEntry(
                      builder: (_) => Material(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        child: ValueListenableBuilder<int>(
                          valueListenable: AppShellTabController.currentIndex,
                          builder: (_, index, __) => AppDockBar(
                            selectedIndex: index,
                            onSelected: (tab) {
                              final navigator = navigatorKey.currentState;
                              if (navigator != null) {
                                AppDockBar.leaveWith(navigator, tab);
                              }
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
