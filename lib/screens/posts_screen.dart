// lib/screens/posts_screen.dart
// Demonstrates:
//   • GET with cacheTtl + cacheTags
//   • stale-while-revalidate (served instantly, refreshed in background)
//   • tag-based cache invalidation
//   • optimistic UI via getPendingMutationsForPath
//   • purgeExpiredCache

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:offline_first_cache/offline_first_cache.dart';
import '../models/post.dart';
import '../services/app_client.dart';
import '../widgets/post_card.dart';
import 'post_detail_screen.dart';

class PostsScreen extends StatefulWidget {
  const PostsScreen({super.key});

  @override
  State<PostsScreen> createState() => _PostsScreenState();
}

class _PostsScreenState extends State<PostsScreen> {
  List<Post> _posts = [];
  bool _loading = false;
  bool _fromCache = false;
  bool _isStale = false;
  String _cacheStatus = '';

  @override
  void initState() {
    super.initState();
    _fetchPosts();
  }

  // ── Feature 1: GET with caching (TTL + tags) + stale-while-revalidate ─────
  Future<void> _fetchPosts() async {
    setState(() => _loading = true);
    final client = AppClient.instance;

    // Listen for cache hit events to update UI status
    StreamSubscription? sub;
    sub = client.events.listen((event) {
      if (event is CacheHitEvent && event.url.contains('/posts')) {
        setState(() {
          _fromCache = true;
          _isStale = event.isStale;
          _cacheStatus = event.isStale
              ? '💾 Stale cache served — revalidating in background...'
              : '💾 Cache hit — fresh data';
        });
        sub?.cancel();
      }
    });

    try {
      final res = await client.get(
        '/posts',
        // ── Tag all /posts responses for bulk invalidation later ──────
        cacheTags: ['posts', 'feed'],
        cacheTtl: const Duration(minutes: 5),
      );

      if (!_fromCache) {
        setState(() => _cacheStatus = '🌐 Fetched from network');
      }

      final rawPosts = (res.data as List)
          .map((e) => Post.fromJson(e as Map<String, dynamic>))
          .toList();

      // ── Feature 5: Optimistic UI — merge pending queue mutations ──────
      final pending = client.getPendingMutationsForPath('/posts');
      final optimisticPosts = <Post>[];
      for (final m in pending) {
        if (m.method == 'POST') {
          optimisticPosts.add(
            Post.fromJson(m.body).copyWith(isOptimistic: true),
          );
        }
      }

      setState(() {
        _posts = [...optimisticPosts, ...rawPosts];
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _loading = false;
        _cacheStatus = '❌ Error: ${e.toString().substring(0, 60)}';
      });
    } finally {
      sub.cancel();
    }
  }

  // ── Feature 2: Tag-based cache invalidation ───────────────────────────────
  Future<void> _invalidateAndRefresh() async {
    final client = AppClient.instance;
    final count = await client.invalidateCacheByTag('posts');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('🗑️ Invalidated $count cached entries tagged "posts"'),
          backgroundColor: Colors.orange.shade800,
        ),
      );
    }
    setState(() {
      _fromCache = false;
      _cacheStatus = '🗑️ Cache cleared — fetching fresh...';
    });
    await _fetchPosts();
  }

  // ── Feature: Purge expired cache entries ──────────────────────────────────
  Future<void> _purgeExpired() async {
    final count = await AppClient.instance.purgeExpiredCache();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('🧹 Purged $count expired cache entries')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return RefreshIndicator(
      onRefresh: _fetchPosts,
      child: CustomScrollView(
        slivers: [
          // Status bar
          SliverToBoxAdapter(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: _fromCache
                    ? Colors.orange.withOpacity(0.15)
                    : cs.primaryContainer.withOpacity(0.3),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _fromCache
                      ? Colors.orange.withOpacity(0.4)
                      : cs.primary.withOpacity(0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _fromCache ? Icons.storage : Icons.cloud_done,
                    size: 16,
                    color: _fromCache ? Colors.orange : cs.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _cacheStatus.isEmpty ? 'Loading...' : _cacheStatus,
                      style: TextStyle(
                        fontSize: 12,
                        color: _fromCache ? Colors.orange : cs.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Action buttons
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _invalidateAndRefresh,
                      icon: const Icon(Icons.delete_sweep, size: 16),
                      label: const Text(
                        'Invalidate "posts" tag',
                        style: TextStyle(fontSize: 12),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.orange.shade800,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _purgeExpired,
                    icon: const Icon(Icons.cleaning_services, size: 16),
                    label: const Text(
                      'Purge expired',
                      style: TextStyle(fontSize: 12),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),

          // Optimistic section label
          if (_posts.any((p) => p.isOptimistic))
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.pending_outlined,
                      size: 14,
                      color: Colors.amber,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Optimistic — pending sync',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.amber,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Posts list
          if (_loading && _posts.isEmpty)
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate((ctx, i) {
                final post = _posts[i];
                return PostCard(
                  post: post,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PostDetailScreen(post: post),
                    ),
                  ),
                );
              }, childCount: _posts.length),
            ),
        ],
      ),
    );
  }
}
