// lib/screens/home_screen.dart
// Demonstrates: queueSizeNotifier badge, connectivity banner, QueueInspector nav

import 'package:flutter/material.dart';
import 'package:offline_first_cache/offline_first_cache.dart';
import '../services/app_client.dart';
import 'posts_screen.dart';
import 'compose_screen.dart';
import 'weather_screen.dart';
import 'stats_screen.dart';
import '../widgets/connectivity_banner.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  bool _isOnline = true;

  @override
  void initState() {
    super.initState();
    // Listen for connectivity changes to show/hide the offline banner
    AppClient.instance.events.listen((event) {
      if (event is ConnectivityChangedEvent && mounted) {
        setState(() => _isOnline = event.isOnline);
      }
    });
  }

  final _screens = const [
    PostsScreen(),
    ComposeScreen(),
    WeatherScreen(),
    StatsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final client = AppClient.instance;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: cs.surface,
        title: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [cs.primary, cs.tertiary],
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.wifi_off, size: 18, color: Colors.white),
            ),
            const SizedBox(width: 10),
            const Text(
              'OfflineFirst Demo',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        actions: [
          // ── Feature: queueSizeNotifier badge ──────────────────────────
          ValueListenableBuilder<int>(
            valueListenable: client.queueSizeNotifier,
            builder: (_, count, __) => Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Badge(
                isLabelVisible: count > 0,
                label: Text('$count'),
                backgroundColor: Colors.orange,
                child: IconButton(
                  icon: const Icon(Icons.cloud_upload_outlined),
                  tooltip: '$count requests pending sync',
                  onPressed: count > 0
                      ? () async {
                          await client.retryPending();
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('🔄 Queue flush triggered')),
                            );
                          }
                        }
                      : null,
                ),
              ),
            ),
          ),
          // ── Feature: Open QueueInspector debug UI ─────────────────────
          IconButton(
            icon: const Icon(Icons.bug_report_outlined),
            tooltip: 'Queue Inspector',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => QueueInspector(
                  queueBox: client.queueBox,
                  deadLetterBox: client.deadLetterBox,
                  retryAll: client.retryPending,
                  replayDeadLetters: client.replayDeadLetters,
                  replayDeadLetter: client.replayDeadLetter,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Feature: Connectivity banner from event stream ─────────────
          ConnectivityBanner(isOnline: _isOnline),
          Expanded(child: _screens[_selectedIndex]),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (i) => setState(() => _selectedIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.article_outlined),
            selectedIcon: Icon(Icons.article),
            label: 'Posts',
          ),
          NavigationDestination(
            icon: Icon(Icons.edit_outlined),
            selectedIcon: Icon(Icons.edit),
            label: 'Compose',
          ),
          NavigationDestination(
            icon: Icon(Icons.cloud_outlined),
            selectedIcon: Icon(Icons.cloud),
            label: 'Weather',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'Stats',
          ),
        ],
      ),
    );
  }
}
