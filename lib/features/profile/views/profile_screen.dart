import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../core/constants/app_colors.dart';
import '../../../global_widgets/app_shell.dart';
import '../../../global_widgets/confirm_dialog.dart';
import '../../requests/views/my_trip_requests_screen.dart';
import '../../requests/views/passport_screen.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/user_model.dart';
import '../../../routes/app_routes.dart';
import '../../favorites/views/favorites_screen.dart';
import '../../chatbot/presentation/screens/chat_history_screen.dart';
import 'edit_profile_screen.dart';
import 'change_password_screen.dart';
import 'appearance_screen.dart';
import 'language_screen.dart';
import 'currency_screen.dart';
import 'notification_settings_screen.dart';
import 'travel_preferences_screen.dart';
import '../../../global_widgets/ui/ui.dart';
import '../view_models/profile_view_model.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.create = ProfileViewModel.new});

  final ProfileViewModel Function() create;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final _viewModel = widget.create();

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _logout() async {
    final l10n = AppLocalizations.of(context);
    final ok = await showAppConfirmDialog(context,
        title: l10n.logoutConfirmTitle, message: l10n.logoutConfirmMessage);
    if (!ok || !mounted) return;
    await _viewModel.signOut();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, AppRoutes.auth, (_) => false);
  }

  Future<void> _openPersonalData() async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => const EditProfileScreen()));
    _viewModel.refresh();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _page(context),
      );

  Widget _page(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final user = _viewModel.user;
    final dashboard = _viewModel.dashboard;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
          child: Column(
            children: [
              // ── Avatar + Name ─────────────────────────────────────────
              _ProfileHeader(user: user),
              const SizedBox(height: 24),

              // ── Menu sections ─────────────────────────────────────────
              _MenuSection(
                  title: l10n.profileSectionAccount,
                  items: [
                    _MenuItem(Icons.person_outline_rounded, l10n.personalData,
                        AppColors.primary, _openPersonalData),
                  ],
                  isDark: isDark),
              const SizedBox(height: 16),

              _MenuSection(
                  title: l10n.profileSectionTripsChats,
                  items: [
                    if (dashboard != null)
                      _MenuItem(
                          Icons.admin_panel_settings_outlined,
                          dashboard == AccountDashboard.partner
                              ? l10n.partnerDashboard
                              : l10n.adminDashboard,
                          AppColors.primary,
                          () => Navigator.pushNamed(
                              context,
                              dashboard == AccountDashboard.partner
                                  ? AppRoutes.partnerDashboard
                                  : AppRoutes.adminDashboard)),
                    _MenuItem(
                        Icons.card_travel_rounded,
                        l10n.myTrips,
                        AppColors.primary,
                        () => AppShellTabController.goToTab(3)),
                    if (_viewModel.isCustomer) ...[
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
  const _ProfileHeader({required this.user});

  @override
  Widget build(BuildContext context) {
    final displayName = user?.name?.trim();
    final displayTitle = displayName != null && displayName.isNotEmpty
        ? displayName
        : AppLocalizations.of(context).profileDefaultUserName;

    return Row(
      children: [
        _ProfileAvatar(photoUrl: user?.photoUrl, fallbackName: displayTitle)
            .animate()
            .scale(duration: 450.ms, curve: Curves.easeOutBack),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                displayTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ).animate().fade(delay: 120.ms),
              if (user?.username?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 5),
                Text(
                  '@${user!.username!.trim()}',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: context.uiMuted, fontSize: 13),
                ).animate().fade(delay: 180.ms),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileAvatar extends StatelessWidget {
  final String? photoUrl;
  final String fallbackName;

  const _ProfileAvatar({
    required this.photoUrl,
    required this.fallbackName,
  });

  @override
  Widget build(BuildContext context) {
    final url = photoUrl?.trim();
    return Container(
      width: 76,
      height: 76,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.18),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipOval(
        child: url != null && url.isNotEmpty
            ? Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _fallback(context),
              )
            : _fallback(context),
      ),
    );
  }

  Widget _fallback(BuildContext context) => ColoredBox(
        color: AppColors.primary,
        child: Center(
          child: Text(
            _initials,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );

  String get _initials {
    final parts = fallbackName
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty);
    final words = parts.toList();
    if (words.isEmpty) return 'S';
    final first = String.fromCharCode(words.first.runes.first);
    if (words.length == 1) return first.toUpperCase();
    final last = String.fromCharCode(words.last.runes.first);
    return '$first$last'.toUpperCase();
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
