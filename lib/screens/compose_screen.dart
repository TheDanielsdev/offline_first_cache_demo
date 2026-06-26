// lib/screens/compose_screen.dart
// Demonstrates:
//   • POST with priority levels (Low/Normal/High/Critical)
//   • requestTtl per queued item
//   • skipQueue for critical requests (throws if offline)
//   • deduplication (202 + _offline_deduped flag)
//   • PUT with medium priority
//   • Dead letter replay

import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:offline_first_cache/offline_first_cache.dart';
import '../services/app_client.dart';

class ComposeScreen extends StatefulWidget {
  const ComposeScreen({super.key});

  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  int _priority = 2; // High by default
  Duration _ttl = const Duration(hours: 12);
  bool _skipQueue = false;
  bool _loading = false;
  String _result = '';

  static const _priorities = [
    (label: 'Low (0)', value: 0, color: Colors.grey),
    (label: 'Normal (1)', value: 1, color: Colors.blue),
    (label: 'High (2)', value: 2, color: Colors.orange),
    (label: 'Critical (3)', value: 3, color: Colors.red),
  ];

  static const _ttls = [
    (label: '1h TTL', value: Duration(hours: 1)),
    (label: '12h TTL', value: Duration(hours: 12)),
    (label: '24h TTL', value: Duration(hours: 24)),
  ];

  Future<void> _submit() async {
    if (_titleCtrl.text.isEmpty) return;
    setState(() {
      _loading = true;
      _result = '';
    });

    final client = AppClient.instance;

    try {
      // ── Feature: POST with priority + requestTtl + optional skipQueue ──
      final res = await client.post(
        '/posts',
        data: {
          'title': _titleCtrl.text,
          'body': _bodyCtrl.text.isEmpty ? 'No body.' : _bodyCtrl.text,
          'userId': 1,
        },
        priority: _priority,
        requestTtl: _ttl,
        skipQueue: _skipQueue,
      );

      final isQueued = res.statusCode == 202 &&
          (res.data['_offline_queued'] as bool? ?? false);
      final isDeduped = res.statusCode == 202 &&
          (res.data['_offline_deduped'] as bool? ?? false);

      if (isDeduped) {
        // ── Feature: Deduplication ─────────────────────────────────────
        setState(() => _result =
            '♻️ Deduplicated!\nIdentical request already in queue.\nNo duplicate stored.');
      } else if (isQueued) {
        // ── Feature: Offline queue response ───────────────────────────
        setState(() => _result =
            '📦 Queued offline!\nID: ${res.data["id"]}\nPriority: $_priority | TTL: $_ttl\nWill auto-retry with exponential backoff when online.');
      } else {
        setState(() =>
            _result = '✅ Posted successfully!\nNew post ID: ${res.data["id"]}');
        // Invalidate posts cache so list refreshes
        await client.invalidateCacheByTag('posts');
      }
    } on DioException catch (e) {
      // ── Feature: skipQueue throws DioException when offline ───────────
      if (_skipQueue) {
        setState(() =>
            _result = '🚫 skipQueue=true: Request failed immediately.\n${e.message}\n\nUse skipQueue for critical actions like payments.');
      } else {
        setState(() => _result = '❌ Error: ${e.message}');
      }
    } finally {
      setState(() => _loading = false);
    }
  }

  // ── Feature: PUT queued with Normal priority ───────────────────────────────
  Future<void> _updatePost() async {
    setState(() {
      _loading = true;
      _result = '';
    });
    try {
      final res = await AppClient.instance.put(
        '/posts/1',
        data: {
          'id': 1,
          'title': 'Updated: ${_titleCtrl.text.isEmpty ? "Hello" : _titleCtrl.text}',
          'body': 'PUT request — queued offline if needed.',
          'userId': 1,
        },
        priority: 1, // Normal
        requestTtl: const Duration(hours: 6),
      );

      final queued = res.statusCode == 202 &&
          (res.data['_offline_queued'] as bool? ?? false);
      setState(() => _result = queued
          ? '📦 PUT queued! ID: ${res.data["id"]}\nPriority: Normal'
          : '✅ PUT success: ${res.statusCode}');
    } catch (e) {
      setState(() => _result = '❌ $e');
    } finally {
      setState(() => _loading = false);
    }
  }

  // ── Feature: Replay dead letters ──────────────────────────────────────────
  Future<void> _replayDead() async {
    setState(() => _loading = true);
    final count = await AppClient.instance.replayDeadLetters();
    setState(() {
      _loading = false;
      _result =
          '↩️ Replayed $count dead-letter request(s) back into the pending queue.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final prioConfig =
        _priorities.firstWhere((p) => p.value == _priority);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  cs.primaryContainer.withOpacity(0.5),
                  cs.secondaryContainer.withOpacity(0.3),
                ],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Icon(Icons.edit_note, color: cs.primary, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Compose Post',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                              color: cs.primary)),
                      Text(
                        'POST/PUT/DELETE requests queue offline automatically',
                        style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurface.withOpacity(0.6)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Title
          TextField(
            controller: _titleCtrl,
            decoration: InputDecoration(
              labelText: 'Title',
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12)),
              prefixIcon: const Icon(Icons.title),
            ),
          ),
          const SizedBox(height: 12),

          // Body
          TextField(
            controller: _bodyCtrl,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: 'Body (optional)',
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12)),
              prefixIcon: const Icon(Icons.notes),
            ),
          ),
          const SizedBox(height: 16),

          // Priority selector
          Text('Queue Priority',
              style: TextStyle(
                  fontWeight: FontWeight.bold, color: cs.onSurface)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: _priorities
                .map((p) => ChoiceChip(
                      label: Text(p.label),
                      selected: _priority == p.value,
                      selectedColor: p.color.withOpacity(0.3),
                      side: BorderSide(
                          color: _priority == p.value
                              ? p.color
                              : Colors.transparent),
                      onSelected: (_) =>
                          setState(() => _priority = p.value),
                    ))
                .toList(),
          ),
          const SizedBox(height: 12),

          // TTL selector
          Text('Request TTL (discard if not sent in time)',
              style: TextStyle(
                  fontWeight: FontWeight.bold, color: cs.onSurface)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: _ttls
                .map((t) => ChoiceChip(
                      label: Text(t.label),
                      selected: _ttl == t.value,
                      onSelected: (_) => setState(() => _ttl = t.value),
                    ))
                .toList(),
          ),
          const SizedBox(height: 12),

          // skipQueue toggle
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: _skipQueue
                  ? Colors.red.withOpacity(0.1)
                  : cs.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: _skipQueue
                      ? Colors.red.withOpacity(0.4)
                      : cs.outline.withOpacity(0.3)),
            ),
            child: Row(
              children: [
                Icon(
                    _skipQueue
                        ? Icons.no_accounts
                        : Icons.queue_outlined,
                    size: 18,
                    color: _skipQueue ? Colors.red : cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('skipQueue',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: _skipQueue ? Colors.red : null)),
                      Text(
                        _skipQueue
                            ? 'Throws DioException if offline (use for payments/auth)'
                            : 'Queues automatically when offline',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _skipQueue,
                  onChanged: (v) => setState(() => _skipQueue = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Action buttons
          Row(
            children: [
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _loading ? null : _submit,
                  icon: Icon(
                    Icons.send,
                    size: 16,
                    color: prioConfig.color == Colors.grey
                        ? null
                        : prioConfig.color,
                  ),
                  label: _loading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('POST'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : _updatePost,
                  icon: const Icon(Icons.update, size: 16),
                  label: const Text('PUT'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : _replayDead,
                  icon: const Icon(Icons.replay, size: 16),
                  label: const Text('Replay\nDLQ',
                      style: TextStyle(fontSize: 11)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.purple,
                    side: const BorderSide(color: Colors.purple),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Result output
          if (_result.isNotEmpty)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _result.startsWith('✅')
                    ? Colors.green.withOpacity(0.1)
                    : _result.startsWith('📦')
                        ? Colors.orange.withOpacity(0.1)
                        : _result.startsWith('♻️')
                            ? Colors.blue.withOpacity(0.1)
                            : Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _result.startsWith('✅')
                      ? Colors.green.withOpacity(0.4)
                      : _result.startsWith('📦')
                          ? Colors.orange.withOpacity(0.4)
                          : _result.startsWith('♻️')
                              ? Colors.blue.withOpacity(0.4)
                              : Colors.red.withOpacity(0.4),
                ),
              ),
              child: Text(
                _result,
                style:
                    const TextStyle(fontFamily: 'monospace', fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}
