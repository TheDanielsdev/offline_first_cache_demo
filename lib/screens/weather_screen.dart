// lib/screens/weather_screen.dart
// Demonstrates:
//   • GET caching with a different base URL (Open-Meteo — free, no key)
//   • cacheTtl per request (weather caches 30 min)
//   • Tag-based invalidation ('weather' tag)
//   • stale-while-revalidate UI feedback

import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:offline_first_cache/offline_first_cache.dart';
import '../services/app_client.dart';

class WeatherScreen extends StatefulWidget {
  const WeatherScreen({super.key});

  @override
  State<WeatherScreen> createState() => _WeatherScreenState();
}

class _WeatherScreenState extends State<WeatherScreen> {
  Map<String, dynamic>? _weatherData;
  bool _loading = false;
  String _status = '';
  bool _fromCache = false;

  // Pre-defined cities with lat/lon
  static const _cities = [
    (name: 'Lagos', lat: 6.5244, lon: 3.3792),
    (name: 'London', lat: 51.5074, lon: -0.1278),
    (name: 'New York', lat: 40.7128, lon: -74.0060),
    (name: 'Tokyo', lat: 35.6762, lon: 139.6503),
    (name: 'Sydney', lat: -33.8688, lon: 151.2093),
  ];

  int _selectedCity = 0;

  @override
  void initState() {
    super.initState();
    _fetchWeather();
  }

  Future<void> _fetchWeather() async {
    setState(() {
      _loading = true;
      _status = '';
      _fromCache = false;
    });

    final city = _cities[_selectedCity];
    final client = AppClient.instance;

    // We need a separate Dio for Open-Meteo since our main dio has a different baseUrl
    // This shows how you can create secondary clients
    final weatherDio = Dio(
      BaseOptions(
        baseUrl: 'https://api.open-meteo.com',
        connectTimeout: const Duration(seconds: 8),
      ),
    );

    final weatherClient = OfflineHttpClient(
      weatherDio,
      config: const OfflineClientConfig(
        defaultCacheTtl: Duration(minutes: 30),
        staleWhileRevalidate: true,
        logLevel: OfflineLogLevel.info,
      ),
    );
    await weatherClient.init(encrypt: false);

    // Listen for cache events
    final sub = weatherClient.events.listen((event) {
      if (event is CacheHitEvent && mounted) {
        setState(() {
          _fromCache = true;
          _status = event.isStale
              ? '💾 Stale weather cache — refreshing in background'
              : '💾 Weather loaded from cache (30 min TTL)';
        });
      }
    });

    try {
      final res = await weatherClient.get(
        '/v1/forecast',
        queryParameters: {
          'latitude': city.lat,
          'longitude': city.lon,
          'current':
              'temperature_2m,weathercode,windspeed_10m,relativehumidity_2m',
          'timezone': 'auto',
        },
        //  Cache weather for 30 minutes, tagged by city
        cacheTtl: const Duration(minutes: 30),
        cacheTags: ['weather', 'weather_${city.name.toLowerCase()}'],
      );

      if (!_fromCache)
        setState(() => _status = '🌐 Weather fetched from network');

      setState(() {
        _weatherData = res.data as Map<String, dynamic>;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _loading = false;
        _status = '❌ Error: $e';
        _weatherData = null;
      });
    } finally {
      sub.cancel();
    }
  }

  Future<void> _invalidateWeather() async {
    final count = await AppClient.instance.invalidateCacheByTag('weather');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('🗑️ Invalidated $count weather cache entries'),
          backgroundColor: Colors.orange.shade800,
        ),
      );
      setState(() {
        _fromCache = false;
        _status = '🗑️ Cache cleared — fetching fresh weather...';
      });
      await _fetchWeather();
    }
  }

  String _weatherIcon(int code) {
    if (code == 0) return '☀️';
    if (code <= 3) return '⛅';
    if (code <= 48) return '🌫️';
    if (code <= 67) return '🌧️';
    if (code <= 77) return '🌨️';
    if (code <= 99) return '⛈️';
    return '🌡️';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final current = _weatherData?['current'] as Map<String, dynamic>?;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Feature label
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.blue.withOpacity(0.2),
                  Colors.cyan.withOpacity(0.1),
                ],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Text('🌦️', style: TextStyle(fontSize: 28)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Weather (Open-Meteo API)',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        'GET caching: 30 min TTL · tag-based invalidation · stale-while-revalidate',
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onSurface.withOpacity(0.6),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // City picker
          Text(
            'Select City',
            style: TextStyle(fontWeight: FontWeight.bold, color: cs.onSurface),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: _cities
                .asMap()
                .entries
                .map(
                  (e) => ChoiceChip(
                    label: Text(e.value.name),
                    selected: _selectedCity == e.key,
                    onSelected: (_) {
                      setState(() => _selectedCity = e.key);
                      _fetchWeather();
                    },
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 16),

          // Cache status
          if (_status.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: _fromCache
                    ? Colors.orange.withOpacity(0.12)
                    : cs.primaryContainer.withOpacity(0.3),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    _fromCache ? Icons.storage : Icons.cloud_done,
                    size: 14,
                    color: _fromCache ? Colors.orange : cs.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _status,
                    style: TextStyle(
                      fontSize: 12,
                      color: _fromCache ? Colors.orange : cs.primary,
                    ),
                  ),
                ],
              ),
            ),

          // Weather card
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: CircularProgressIndicator(),
              ),
            )
          else if (current != null) ...[
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.blue.shade900.withOpacity(0.6),
                    Colors.indigo.shade900.withOpacity(0.4),
                  ],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.blue.withOpacity(0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _cities[_selectedCity].name,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            _weatherData?['timezone'] ?? '',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurface.withOpacity(0.5),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        _weatherIcon(current['weathercode'] as int? ?? 0),
                        style: const TextStyle(fontSize: 52),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '${current['temperature_2m']}°C',
                    style: const TextStyle(
                      fontSize: 48,
                      fontWeight: FontWeight.w300,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _WeatherStat(
                        icon: '💨',
                        label: 'Wind',
                        value: '${current['windspeed_10m']} km/h',
                      ),
                      const SizedBox(width: 24),
                      _WeatherStat(
                        icon: '💧',
                        label: 'Humidity',
                        value: '${current['relativehumidity_2m']}%',
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Invalidate cache button
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _invalidateWeather,
                icon: const Icon(Icons.delete_sweep, size: 16),
                label: const Text('Invalidate "weather" cache tag'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.orange,
                  side: const BorderSide(color: Colors.orange),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WeatherStat extends StatelessWidget {
  final String icon;
  final String label;
  final String value;

  const _WeatherStat({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$icon $label',
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5),
          ),
        ),
        Text(
          value,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
