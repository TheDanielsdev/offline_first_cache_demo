// lib/services/app_client.dart
import 'package:offline_first_cache/offline_first_cache.dart';

/// Global singleton so all screens share the same OfflineHttpClient instance.
class AppClient {
  AppClient._();
  static late OfflineHttpClient instance;
}
