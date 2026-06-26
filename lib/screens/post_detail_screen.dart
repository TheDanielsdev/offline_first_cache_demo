// lib/screens/post_detail_screen.dart
// Demonstrates: per-request cacheTtl, nested cache tags, DELETE with priority

import 'package:flutter/material.dart';
import '../models/post.dart';
import '../models/comment.dart';
import '../services/app_client.dart';

class PostDetailScreen extends StatefulWidget {
  final Post post;
  const PostDetailScreen({super.key, required this.post});

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  List<Comment> _comments = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetchComments();
  }

  // ── GET cached comments with a per-resource tag ───────────────────────────
  Future<void> _fetchComments() async {
    setState(() => _loading = true);
    try {
      final res = await AppClient.instance.get(
        '/posts/${widget.post.id}/comments',
        cacheTags: ['comments', 'post_${widget.post.id}_comments'],
        cacheTtl: const Duration(minutes: 15), // longer TTL for comments
      );
      setState(() {
        _comments = (res.data as List)
            .map((e) => Comment.fromJson(e as Map<String, dynamic>))
            .toList();
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  // ── DELETE with high priority (will queue if offline) ────────────────────
  Future<void> _deletePost() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete post?'),
        content: const Text(
            'This DELETE will be queued if offline and replayed when back online.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style:
                FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final res = await AppClient.instance.delete(
      '/posts/${widget.post.id}',
      priority: 2, // High priority
      requestTtl: const Duration(hours: 6),
    );

    if (!mounted) return;
    final queued = res.statusCode == 202 &&
        (res.data['_offline_queued'] as bool? ?? false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(queued
            ? '📦 DELETE queued — will sync when online'
            : '🗑️ Post deleted (${res.statusCode})'),
        backgroundColor: queued ? Colors.orange.shade800 : Colors.red.shade800,
      ),
    );

    // Invalidate the post's cache tag so the list refreshes
    await AppClient.instance.invalidateCacheByTag('post_${widget.post.id}');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text('Post #${widget.post.id}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.red),
            tooltip: 'Delete (queues offline)',
            onPressed: _deletePost,
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          // Post content
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: cs.primaryContainer.withOpacity(0.2),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: cs.primary.withOpacity(0.2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.post.isOptimistic)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: Colors.amber.withOpacity(0.5)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.pending, size: 14, color: Colors.amber),
                          SizedBox(width: 4),
                          Text('Optimistic — pending sync',
                              style: TextStyle(
                                  fontSize: 11, color: Colors.amber)),
                        ],
                      ),
                    ),
                  Text(
                    widget.post.title.toUpperCase(),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: cs.primary,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.post.body,
                    style: const TextStyle(fontSize: 14, height: 1.6),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(Icons.person_outline,
                          size: 14, color: cs.onSurface.withOpacity(0.5)),
                      const SizedBox(width: 4),
                      Text(
                        'User ${widget.post.userId}',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurface.withOpacity(0.5),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Comments header
          SliverToBoxAdapter(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Icon(Icons.comment_outlined, size: 18, color: cs.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Comments (cached 15 min)',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: cs.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (_loading)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (_, i) {
                  final c = _comments[i];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: cs.primary.withOpacity(0.2),
                      radius: 18,
                      child: Text(
                        c.name[0].toUpperCase(),
                        style: TextStyle(
                            fontSize: 13,
                            color: cs.primary,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    title: Text(c.name,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(c.body,
                        style: const TextStyle(fontSize: 12),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                    dense: true,
                  );
                },
                childCount: _comments.length,
              ),
            ),
        ],
      ),
    );
  }
}
