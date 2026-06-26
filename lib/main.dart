// lib/main.dart
// Demonstrates: client init, global event stream, connectivity monitoring

import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:offline_first_cache/offline_first_cache.dart';
import 'screens/home_screen.dart';
import 'services/app_client.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  //  1. Create Dio instance with a base URL
  final dio = Dio(
    BaseOptions(
      baseUrl: 'https://jsonplaceholder.typicode.com',
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 8),
    ),
  );

  //  2. Create OfflineHttpClient with full config
  final client = OfflineHttpClient(
    dio,
    config: const OfflineClientConfig(
      defaultCacheTtl: Duration(minutes: 10),
      defaultRequestTtl: Duration(hours: 24),
      maxRetries: 3,
      maxCacheItems: 100,
      staleWhileRevalidate: true, // Serve cached, refresh in background
      logLevel: OfflineLogLevel.debug,
    ),
  );

  //  3. Initialize Hive storage with AES encryption
  await client.init(encrypt: false); // set true in production

  //  4. Bootstrap the global singleton so all screens can access it
  AppClient.instance = client;

  //  5. Listen to reactive event stream
  client.events.listen((event) {
    switch (event) {
      case ConnectivityChangedEvent(:final isOnline):
        debugPrint('🌐 Network: ${isOnline ? "🟢 Online" : "🔴 Offline"}');
      case RequestQueuedEvent(:final requestId, :final url):
        debugPrint('📦 Queued [$url] → $requestId');
      case RequestDedupedEvent(:final url):
        debugPrint('♻️  Deduped (already queued): $url');
      case RetrySucceededEvent(:final requestId):
        debugPrint('✅ Retry success: $requestId');
      case RequestDeadLetteredEvent(:final url, :final reason):
        debugPrint('☠️  Dead lettered $url: $reason');
      case QueueFlushedEvent(:final successCount, :final deadLetteredCount):
        debugPrint(
          '🔄 Flushed: $successCount ok, $deadLetteredCount dead-lettered',
        );
      case CacheHitEvent(:final url, :final isStale):
        debugPrint('💾 Cache hit${isStale ? " (stale-revalidate)" : ""}: $url');
      default:
        break;
    }
  });

  runApp(const OfflineFirstDemoApp());
}

class OfflineFirstDemoApp extends StatelessWidget {
  const OfflineFirstDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Offline First Cache Demo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      home: const HomeScreen(),
    );
  }
}

class AppTheme {
  static final light = ThemeData(
    colorSchemeSeed: const Color(0xFF6C63FF),
    brightness: Brightness.light,
    useMaterial3: true,
  );

  static final dark = ThemeData(
    colorSchemeSeed: const Color(0xFF6C63FF),
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: const Color(0xFF0F0F1A),
    cardColor: const Color(0xFF1A1A2E),
  );
}
