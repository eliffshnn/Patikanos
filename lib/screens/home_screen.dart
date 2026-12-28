import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/user_service.dart';
import '../theme/app_theme.dart';

import 'today_screen.dart';
import 'explore_screen.dart';
import 'map_screen.dart';
import 'favorites_screen.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  String _selectedActivity = Session.current.value?.activity ?? 'Bisiklet';

  static const _exploreIndex = 1;

  @override
  void initState() {
    super.initState();
    Session.current.addListener(_onSessionChanged);
  }

  @override
  void dispose() {
    Session.current.removeListener(_onSessionChanged);
    super.dispose();
  }

  /// Profilde aktivite tercihi değişince Bugün ekranı da güncellenir.
  void _onSessionChanged() {
    final activity = Session.current.value?.activity;
    if (activity != null && activity != _selectedActivity) _onActivitySelected(activity);
  }

  final List<_NavItem> _navItems = const [
    _NavItem(label: 'Bugün', icon: Icons.wb_sunny_outlined, selectedIcon: Icons.wb_sunny_rounded),
    _NavItem(label: 'Keşfet', icon: Icons.explore_outlined, selectedIcon: Icons.explore_rounded),
    _NavItem(label: 'Harita', icon: Icons.map_outlined, selectedIcon: Icons.map_rounded),
    _NavItem(label: 'Favoriler', icon: Icons.favorite_border_rounded, selectedIcon: Icons.favorite_rounded),
    _NavItem(label: 'Profil', icon: Icons.person_outline_rounded, selectedIcon: Icons.person_rounded),
  ];

  void _onNavTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  void _onActivitySelected(String activity) {
    setState(() {
      _selectedActivity = activity;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      // Bugün fotoğrafla başlar; üst boşluğu kendisi ayarlar
      TodayScreen(
        selectedActivity: _selectedActivity,
        onActivitySelected: _onActivitySelected,
        onSeeAllRoutes: () => _onNavTapped(_exploreIndex),
      ),
      const _Plain(child: ExploreScreen()),
      const _Plain(child: MapScreen()),
      _Plain(child: FavoritesScreen(onExplore: () => _onNavTapped(_exploreIndex))),
      const _Plain(child: ProfileScreen()),
    ];

    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: pages),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          boxShadow: AppShadows.soft,
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: _onNavTapped,
          destinations: _navItems
              .map(
                (item) => NavigationDestination(
                  icon: Icon(item.icon),
                  selectedIcon: Icon(item.selectedIcon),
                  label: item.label,
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}

/// Fotoğrafsız sekmeler: durum çubuğunun altında kalmaz, saat simgeleri koyu
class _Plain extends StatelessWidget {
  const _Plain({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: SafeArea(bottom: false, child: child),
    );
  }
}

class _NavItem {
  const _NavItem({required this.label, required this.icon, required this.selectedIcon});

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
