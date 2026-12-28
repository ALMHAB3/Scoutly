import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/services/api_service.dart';
import '../../../../global_widgets/app_shell.dart';
import '../../../../global_widgets/confirm_dialog.dart';
import '../../../requests/presentation/screens/passport_screen.dart';
import '../../../requests/presentation/screens/trip_request_screens.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/user_model.dart';
import '../../../../routes/app_routes.dart';
import '../../../favorites/presentation/screens/favorites_screen.dart';
import '../../../favorites/logic/favorites_controller.dart';
import '../../../auth/logic/auth_controller.dart';
import '../../../chatbot/presentation/screens/chat_history_screen.dart';
import '../../../chatbot/logic/chatbot_controller.dart';
import '../../logic/profile_controller.dart';
import '../../../trips/logic/trips_controller.dart';
import 'edit_profile_screen.dart';
import 'change_password_screen.dart';
import 'appearance_screen.dart';
import 'language_screen.dart';
import 'currency_screen.dart';
import 'notification_settings_screen.dart';
import 'travel_preferences_screen.dart';
import '../../../../global_widgets/ui/ui.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _ctrl = ProfileController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _logout() async {
    final l10n = AppLocalizations.of(context);
    final ok = await showAppConfirmDialog(context,
        title: l10n.logoutConfirmTitle, message: l10n.logoutConfirmMessage);
    if (!ok || !mounted) return;
    await AuthController().logout();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, AppRoutes.auth, (_) => false);
  }

  Future<void> _openPersonalData() async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => const EditProfileScreen()));
    // Shows the name, user name and photo that were just saved.
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final user = ApiService.instance.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
          child: Column(
            children: [
              // ── Avatar + Name ─────────────────────────────────────────
              _ProfileHeader(
                  user: user, isDark: isDark, onEdit: _openPersonalData),
              const SizedBox(height: 28),

              // ── Stats Row ─────────────────────────────────────────────
              _StatsRow(isDark: isDark).animate().fade(delay: 150.ms),
              const SizedBox(height: 24),

              // ── Menu sections ─────────────────────────────────────────
              _MenuSection(
                  title: l10n.profileSectionTripsChats,
                  items: [
                    if (user?.isAdmin == true || user?.isPartner == true)
                      _MenuItem(
                          Icons.admin_panel_settings_outlined,
                          user!.isPartner
                              ? l10n.partnerDashboard
                              : l10n.adminDashboard,
                          AppColors.primary,
                          () => Navigator.pushNamed(
                              context,
                              user.isPartner
                                  ? AppRoutes.partnerDashboard
                                  : AppRoutes.adminDashboard)),
                    _MenuItem(
                        Icons.card_travel_rounded,
                        l10n.myTrips,
                        AppColors.primary,
                        () => AppShellTabController.goToTab(3)),
                    if (user != null && !user.isAdmin && !user.isPartner) ...[
                      _MenuItem(
                          Icons.luggage_outlined,
                          l10n.tripRequestsMine,
                          AppColors.accentOrange,
                          () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      const MyTripRequestsScreen()))),
                      _MenuItem(
                          Icons.badge_outlined,
                          l10n.passportTitle,
                          AppColors.accentGreen,
                          () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const PassportScreen()))),
                    ],
                    _MenuItem(
                        Icons.bookmark_rounded,
                        l10n.favorites,
                        AppColors.accentPurple,
                        () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const FavoritesScreen()))),
                    _MenuItem(
                        Icons.history_rounded,
                        l10n.chatHistory,
                        AppColors.accentTeal,
                        () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const ChatHistoryScreen()))),
                  ],
                  isDark: isDark),
              const SizedBox(height: 16),

              _MenuSection(
                  title: l10n.profileSectionPreferences,
                  items: [
                    _MenuItem(
                        Icons.tune_rounded,
                        l10n.travelPreferencesTitle,
                        AppColors.primary,
                        () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    const TravelPreferencesScreen()))),
                    _MenuItem(
                        Icons.notifications_outlined,
                        l10n.notificationSettingsTitle,
                        AppColors.accentOrange,
                        () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    const NotificationSettingsScreen()))),
                    _MenuItem(
                        Icons.palette_outlined,
                        l10n.appearance,
                        AppColors.accentPurple,
                        () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const AppearanceScreen()))),
                    _MenuItem(
                        Icons.language_outlined,
                        l10n.language,
                        AppColors.primary,
                        () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const LanguageScreen()))),
                    _MenuItem(
                        Icons.attach_money_rounded,
                        l10n.currencyTitle,
                        AppColors.accentGreen,
                        () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const CurrencyScreen()))),
                  ],
                  isDark: isDark),
              const SizedBox(height: 16),

              _MenuSection(
                  title: l10n.profileSectionAccountSecurity,
                  items: [
                    _MenuItem(
                        Icons.lock_outlined,
                        l10n.changePasswordTitle,
                        AppColors.accentOrange,
                        () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const ChangePasswordScreen()))),
                    _MenuItem(
                        Icons.description_outlined,
                        l10n.termsAndConditions,
                        AppColors.accentTeal,
                        () => Navigator.pushNamed(context, AppRoutes.terms)),
                    _MenuItem(
                        Icons.privacy_tip_outlined,
                        l10n.privacyPolicy,
                        AppColors.primary,
                        () => Navigator.pushNamed(context, AppRoutes.privacy)),
                    _MenuItem(Icons.logout_rounded, l10n.logout,
                        AppColors.accentRed, _logout,
                        isDestructive: true),
                  ],
                  isDark: isDark),
              const SizedBox(height: 16),

              // ── App version ───────────────────────────────────────────
              Text('Scoutly v1.0.0',
                  style: TextStyle(color: context.uiMuted, fontSize: 12)),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final UserModel? user;
  final bool isDark;
  final VoidCallback onEdit;
  const _ProfileHeader(
      {required this.user, required this.isDark, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Stack(
          alignment: AlignmentDirectional.bottomEnd,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.3),
                      blurRadius: 20,
                      offset: const Offset(0, 8))
                ],
              ),
              child: user?.photoUrl != null
                  ? ClipOval(
                      child: Image.network(user!.photoUrl!, fit: BoxFit.cover))
                  : const Icon(Icons.person_rounded,
                      size: 44, color: AppColors.white),
            ),
            Semantics(
              button: true,
              label: AppLocalizations.of(context).personalData,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onEdit,
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Align(
                    alignment: AlignmentDirectional.bottomEnd,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                          color: AppColors.primary, shape: BoxShape.circle),
                      child: const Icon(Icons.edit_rounded,
                          color: AppColors.white, size: 16),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ).animate().scale(duration: 500.ms, curve: Curves.easeOutBack),
        const SizedBox(height: 14),
        Text(user?.name ?? AppLocalizations.of(context).profileDefaultUserName,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800))
            .animate()
            .fade(delay: 200.ms),
        if (user?.username?.isNotEmpty == true) ...[
          const SizedBox(height: 4),
          Text('@${user!.username}',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: context.uiMuted, fontSize: 13))
              .animate()
              .fade(delay: 280.ms),
        ],
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: onEdit,
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
          icon: const Icon(Icons.person_outline_rounded, size: 18),
          label: Text(AppLocalizations.of(context).personalData),
        ),
      ],
    );
  }
}

class _StatsRow extends StatefulWidget {
  final bool isDark;
  const _StatsRow({required this.isDark});

  @override
  State<_StatsRow> createState() => _StatsRowState();
}

class _StatsRowState extends State<_StatsRow> {
  int? _tripsCount;
  int? _chatsCount;
  bool _isLoading = true;
  int _loadGeneration = 0;
  late final TripsController _tripsController;

  @override
  void initState() {
    super.initState();
    _tripsController = TripsController()..addListener(_onTripsChanged);
    _load();
  }

  @override
  void dispose() {
    _tripsController.removeListener(_onTripsChanged);
    _tripsController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    final sessionsFuture = ChatbotController.loadHistory();
    await _tripsController.loadTrips();
    final sessions = await sessionsFuture;
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      _tripsCount = _tripsController.profileTripCount;
      _chatsCount = sessions.length;
      _isLoading = false;
    });
  }

  void _onTripsChanged() {
    if (!mounted) return;
    setState(() {
      _tripsCount = _tripsController.profileTripCount;
      _isLoading = _tripsController.isLoading && _tripsCount == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: widget.isDark ? AppColors.darkSurface : context.uiSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: widget.isDark ? AppColors.darkBorder : context.uiBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _StatItem(
            value: _isLoading ? '-' : '${_tripsCount ?? 0}',
            label: l10n.profileStatTrips,
            icon: Icons.flight_rounded,
            color: AppColors.primary,
          ),
          Container(
              width: 1,
              height: 40,
              color: widget.isDark ? AppColors.darkBorder : context.uiBorder),
          _StatItem(
            value: _isLoading ? '-' : '${_chatsCount ?? 0}',
            label: l10n.profileStatChats,
            icon: Icons.auto_awesome_rounded,
            color: AppColors.accentPurple,
          ),
          Container(
              width: 1,
              height: 40,
              color: widget.isDark ? AppColors.darkBorder : context.uiBorder),
          ListenableBuilder(
            listenable: FavoritesController.instance,
            builder: (_, __) => _StatItem(
              value: '${FavoritesController.instance.all.length}',
              label: l10n.profileStatSaved,
              icon: Icons.bookmark_rounded,
              color: AppColors.accentOrange,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String value;
  final String label;
  final IconData icon;
  final Color color;
  const _StatItem(
      {required this.value,
      required this.label,
      required this.icon,
      required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: context.uiAccent(color), size: 22),
        const SizedBox(height: 6),
        Text(value,
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: context.uiAccent(color))),
        Text(label, style: TextStyle(fontSize: 12, color: context.uiMuted)),
      ],
    );
  }
}

class _MenuSection extends StatelessWidget {
  final String title;
  final List<_MenuItem> items;
  final bool isDark;
  const _MenuSection(
      {required this.title, required this.items, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(bottom: 10, end: 4),
          child: Text(title,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: context.uiMuted)),
        ),
        AppCard(
          padding: EdgeInsets.zero,
          shadow: false,
          child: Column(
            children: items.asMap().entries.map((e) {
              final isLast = e.key == items.length - 1;
              return Column(
                children: [
                  _MenuTileWidget(item: e.value),
                  if (!isLast)
                    Divider(
                        height: 1,
                        color: isDark ? AppColors.darkBorder : context.uiBorder,
                        indent: 56),
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

class _MenuItem {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool isDestructive;
  const _MenuItem(this.icon, this.label, this.color, this.onTap,
      {this.isDestructive = false});
}

class _MenuTileWidget extends StatelessWidget {
  final _MenuItem item;
  const _MenuTileWidget({required this.item});

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        onTap: item.onTap,
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
              color: item.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10)),
          child: Icon(item.icon, color: context.uiAccent(item.color), size: 18),
        ),
        title: Text(item.label,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              color: item.isDestructive ? context.uiDanger : null,
            )),
        trailing:
            Icon(Icons.chevron_right_rounded, color: context.uiMuted, size: 18),
      ),
    );
  }
}
