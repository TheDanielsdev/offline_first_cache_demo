// lib/screens/stats_screen.dart
// Demonstrates:
//   • cacheSize, queueLength, deadLetterLength stats
//   • retryPending (manual flush)
//   • purgeExpiredCache
//   • replayDeadLetters
//   • Custom retry policy info

import 'package:flutter/material.dart';
import '../services/app_client.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  int _cacheSize = 0;
  int _queueLength = 0;
  int _deadLetterLength = 0;
  bool _loading = false;
  String _lastAction = '';

  @override
  void initState() {
    super.initState();
    _refreshStats();
  }

  void _refreshStats() {
    final client = AppClient.instance;
    setState(() {
      _cacheSize = client.cacheSize;
      _queueLength = client.queueLength;
      _deadLetterLength = client.deadLetterLength;
    });
  }

  Future<void> _run(Future<String> Function() fn) async {
    setState(() => _loading = true);
    try {
      final msg = await fn();
      setState(() => _lastAction = msg);
    } catch (e) {
      setState(() => _lastAction = '❌ $e');
    } finally {
      _refreshStats();
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Stats cards
          _SectionLabel('📊 Live Stats'),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  icon: Icons.storage,
                  label: 'Cache Items',
                  value: '$_cacheSize',
                  color: cs.primary,
                  subtitle: 'GET responses stored',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  icon: Icons.pending_outlined,
                  label: 'Queue Length',
                  value: '$_queueLength',
                  color: Colors.orange,
                  subtitle: 'Mutations pending',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  icon: Icons.dangerous_outlined,
                  label: 'Dead Letters',
                  value: '$_deadLetterLength',
                  color: Colors.red,
                  subtitle: 'Failed permanently',
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _refreshStats,
              icon: const Icon(Icons.refresh, size: 14),
              label: const Text('Refresh', style: TextStyle(fontSize: 12)),
            ),
          ),

          const SizedBox(height: 4),
          _SectionLabel('🔧 Queue Operations'),
          const SizedBox(height: 10),

          // Manual flush
          _ActionTile(
            icon: Icons.cloud_sync,
            iconColor: cs.primary,
            title: 'Flush Pending Queue',
            subtitle:
                'retryPending() — sends all queued mutations now with exponential backoff',
            onTap: () => _run(() async {
              await AppClient.instance.retryPending();
              return '🔄 Queue flush complete. Pending: ${AppClient.instance.queueLength}';
            }),
          ),

          // Purge expired cache
          _ActionTile(
            icon: Icons.cleaning_services,
            iconColor: Colors.teal,
            title: 'Purge Expired Cache',
            subtitle:
                'purgeExpiredCache() — removes all cache entries past their TTL',
            onTap: () => _run(() async {
              final count = await AppClient.instance.purgeExpiredCache();
              return '🧹 Purged $count expired cache entries';
            }),
          ),

          // Clear all cache
          _ActionTile(
            icon: Icons.delete_sweep,
            iconColor: Colors.orange,
            title: 'Invalidate Tag "feed"',
            subtitle:
                'invalidateCacheByTag() — bulk-clears all responses tagged "feed"',
            onTap: () => _run(() async {
              final n =
                  await AppClient.instance.invalidateCacheByTag('feed');
              return '🗑️ Invalidated $n entries tagged "feed"';
            }),
          ),

          // Replay dead letters
          _ActionTile(
            icon: Icons.replay,
            iconColor: Colors.purple,
            title: 'Replay Dead Letters',
            subtitle:
                'replayDeadLetters() — moves DLQ items back into the pending queue',
            onTap: () => _run(() async {
              final count =
                  await AppClient.instance.replayDeadLetters();
              return '↩️ Replayed $count dead-letter(s) into queue';
            }),
          ),

          const SizedBox(height: 16),
          _SectionLabel('📋 Custom Retry Policy'),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: cs.outline.withOpacity(0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'This app uses the default retry policy (maxRetries: 3).\nYou can plug in a custom OfflineRetryPolicy:',
                  style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurface.withOpacity(0.7)),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    '''class MyPolicy implements OfflineRetryPolicy {
  @override
  bool shouldRetry(DioException e, int attempt) {
    if (attempt >= 5) return false;
    final code = e.response?.statusCode ?? 0;
    if (code == 401) return false; // dead-letter immediately
    return true; // retry 5xx and network errors
  }
}''',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: Colors.lightGreenAccent,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Last action output
          if (_lastAction.isNotEmpty) ...[
            const SizedBox(height: 16),
            _SectionLabel('📤 Last Action Result'),
            const SizedBox(height: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _lastAction.startsWith('❌')
                    ? Colors.red.withOpacity(0.1)
                    : cs.primaryContainer.withOpacity(0.3),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: _lastAction.startsWith('❌')
                        ? Colors.red.withOpacity(0.3)
                        : cs.primary.withOpacity(0.3)),
              ),
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : Text(
                      _lastAction,
                      style: const TextStyle(
                          fontFamily: 'monospace', fontSize: 13),
                    ),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final String subtitle;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: color),
          ),
          Text(label,
              style: const TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w600)),
          Text(subtitle,
              style: TextStyle(
                  fontSize: 10,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withOpacity(0.5))),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
            color: Theme.of(context)
                .colorScheme
                .outline
                .withOpacity(0.15)),
      ),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.15),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: iconColor, size: 20),
        ),
        title: Text(title,
            style: const TextStyle(
                fontWeight: FontWeight.w600, fontSize: 14)),
        subtitle: Text(subtitle,
            style: const TextStyle(fontSize: 11), maxLines: 2),
        trailing: Icon(Icons.chevron_right,
            color:
                Theme.of(context).colorScheme.onSurface.withOpacity(0.3)),
        onTap: onTap,
      ),
    );
  }
}
