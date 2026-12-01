// ABOUTME: Root scaffold with bottom navigation bar switching between dashboard, map, and about tabs.
// ABOUTME: Uses IndexedStack to preserve tab state across navigation.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:saobracajke/presentation/logic/dashboard_provider.dart';
import 'package:saobracajke/presentation/logic/onboarding_provider.dart';
import 'package:saobracajke/presentation/ui/screens/about_screen.dart';
import 'package:saobracajke/presentation/ui/screens/home_screen.dart';
import 'package:saobracajke/presentation/ui/screens/map_screen.dart';
import 'package:saobracajke/presentation/ui/screens/onboarding_screen.dart';

//-------------------------------------------------------------------------------
class MainScaffold extends ConsumerStatefulWidget {
  const MainScaffold({super.key});

  @override
  ConsumerState<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends ConsumerState<MainScaffold> {
  int _currentIndex = 0;

  Future<void> _replayGuide() async {
    try {
      await ref.read(onboardingProvider.notifier).resetTips();
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (context) => OnboardingScreen(
            onComplete: () {
              setState(() => _currentIndex = 0);
              Navigator.pop(context);
            },
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Vodič nije moguće otvoriti. Pokušajte ponovo.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final datasetInfo = ref.watch(dashboardProvider).value?.datasetInfo;
    return Scaffold(
      body: Semantics(
        label: switch (_currentIndex) {
          0 => 'Sadržaj kartice Pregled',
          1 => 'Sadržaj kartice Mapa',
          2 => 'Sadržaj kartice O aplikaciji',
          _ => '',
        },
        child: IndexedStack(
          index: _currentIndex,
          children: [
            const HomeScreen(),
            MapScreen(showBasemap: _currentIndex == 1),
            AboutScreen(datasetInfo: datasetInfo, onReplayGuide: _replayGuide),
          ],
        ),
      ),
      bottomNavigationBar: Semantics(
        label: 'Glavna navigacija. Izabrana kartica ${_currentIndex + 1} od 3.',
        child: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (index) =>
              setState(() => _currentIndex = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              tooltip: 'Pregled',
              label: 'Pregled',
            ),
            NavigationDestination(
              icon: Icon(Icons.map_outlined),
              selectedIcon: Icon(Icons.map),
              tooltip: 'Mapa',
              label: 'Mapa',
            ),
            NavigationDestination(
              icon: Icon(Icons.info_outline),
              selectedIcon: Icon(Icons.info),
              tooltip: 'O aplikaciji',
              label: 'O aplikaciji',
            ),
          ],
        ),
      ),
    );
  }
}
