import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const CacheDemoApp());
}

class CacheDemoApp extends StatelessWidget {
  const CacheDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: CacheDemoPage(),
    );
  }
}

class CacheDemoPage extends StatefulWidget {
  const CacheDemoPage({super.key});

  @override
  State<CacheDemoPage> createState() => _CacheDemoPageState();
}

enum DataOrigin { cache, api }

class _CacheDemoPageState extends State<CacheDemoPage> {
  DemoRepository? _repository;
  DemoPost? _post;
  DataOrigin? _origin;
  String _status = 'Booting demo...';
  bool _isLoading = false;
  bool _bootstrapped = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  // Executes: open app -> check cache -> fetch/save/show (if needed).
  Future<void> _bootstrap() async {
    setState(() {
      _status = 'Checking cache...';
    });

    final prefs = await SharedPreferences.getInstance();
    final repo = DemoRepository(prefs);
    final cached = repo.readCachedPost();

    if (!mounted) return;

    if (cached != null) {
      setState(() {
        _repository = repo;
        _bootstrapped = true;
        _post = cached;
        _origin = DataOrigin.cache;
        _status = 'Cache hit -> showing cached data instantly.';
      });
      return;
    }

    setState(() {
      _repository = repo;
      _bootstrapped = true;
      _status = 'Cache miss -> fetching from API...';
    });

    await _refreshFromApi();
  }

  Future<void> _refreshFromApi() async {
    final repo = _repository;
    if (repo == null) return;

    setState(() {
      _isLoading = true;
      _status = 'Fetching fresh data from API...';
    });

    try {
      final post = await repo.fetchAndCachePost();
      if (!mounted) return;
      final fetchedAt = TimeOfDay.now().format(context);
      setState(() {
        _post = post;
        _origin = DataOrigin.api;
        _status = 'Fetched & cached at $fetchedAt.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _status = 'Fetch failed: $error';
      });
    } finally {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _clearCache() async {
    final repo = _repository;
    if (repo == null) return;
    await repo.clearCache();
    if (!mounted) return;
    setState(() {
      _post = null;
      _origin = null;
      _status = 'Cache cleared. Next load will call the API again.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Flutter Cache Demo'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Flow: open app → check cache → use cache or fetch → cache result',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              _StatusBanner(status: _status),
              const SizedBox(height: 24),
              Expanded(
                child: _bootstrapped
                    ? _post != null
                        ? _PostCard(post: _post!, origin: _origin)
                        : const _EmptyState()
                    : const Center(child: CircularProgressIndicator()),
              ),
              const SizedBox(height: 24),
              _ActionButtons(
                onRefresh: _isLoading ? null : _refreshFromApi,
                onClear: _isLoading ? null : _clearCache,
              ),
              if (_isLoading) ...[
                const SizedBox(height: 16),
                const LinearProgressIndicator(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blueGrey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blueGrey.shade100),
      ),
      child: Text(
        status,
        style: const TextStyle(fontSize: 16),
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({required this.post, required this.origin});

  final DemoPost post;
  final DataOrigin? origin;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Post #${post.id}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Chip(
                  label: Text(
                    origin == DataOrigin.cache ? 'Cached' : 'Fresh from API',
                  ),
                  backgroundColor:
                      origin == DataOrigin.cache ? Colors.green.shade100 : Colors.orange.shade100,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              post.title,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                child: Text(
                  post.body,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          Icon(Icons.hourglass_empty, size: 48, color: Colors.grey),
          SizedBox(height: 8),
          Text('No data yet. Tap "Fetch from API" to populate the cache.'),
        ],
      ),
    );
  }
}

class _ActionButtons extends StatelessWidget {
  const _ActionButtons({this.onRefresh, this.onClear});

  final VoidCallback? onRefresh;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: onRefresh,
            icon: const Icon(Icons.cloud_download),
            label: const Text('Fetch from API'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: onClear,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Clear cache'),
          ),
        ),
      ],
    );
  }
}

class DemoRepository {
  DemoRepository(this._prefs);

  final SharedPreferences _prefs;
  static const _cacheKey = 'cachedDemoPost';

  DemoPost? readCachedPost() {
    final cached = _prefs.getString(_cacheKey);
    if (cached == null) return null;
    final decoded = jsonDecode(cached) as Map<String, dynamic>;
    return DemoPost.fromJson(decoded);
  }

  Future<DemoPost> fetchAndCachePost() async {
    final uri = Uri.https('jsonplaceholder.typicode.com', 'posts/1');
    final response = await http.get(uri);
    if (response.statusCode != 200) {
      throw Exception('Unexpected status: ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final post = DemoPost.fromJson(decoded);
    await _prefs.setString(_cacheKey, jsonEncode(post.toJson()));
    return post;
  }

  Future<void> clearCache() async {
    await _prefs.remove(_cacheKey);
  }
}

class DemoPost {
  const DemoPost({required this.id, required this.title, required this.body});

  final int id;
  final String title;
  final String body;

  factory DemoPost.fromJson(Map<String, dynamic> json) {
    return DemoPost(
      id: (json['id'] as num).toInt(),
      title: json['title'] as String,
      body: json['body'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
      };
}
