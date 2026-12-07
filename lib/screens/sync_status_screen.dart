import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/sync_service.dart';
import '../widgets/worddown_scaffold.dart';
import 'login_screen.dart';

class SyncStatusScreen extends StatefulWidget {
  const SyncStatusScreen({super.key});

  @override
  State<SyncStatusScreen> createState() => _SyncStatusScreenState();
}

class _SyncStatusScreenState extends State<SyncStatusScreen> {
  final SyncService _sync = SyncService();

  @override
  void initState() {
    super.initState();
    _sync.isSyncing.addListener(_refresh);
    _sync.lastSynced.addListener(_refresh);
    _sync.lastError.addListener(_refresh);
    _sync.syncStatus.addListener(_refresh);
  }

  @override
  void dispose() {
    _sync.isSyncing.removeListener(_refresh);
    _sync.lastSynced.removeListener(_refresh);
    _sync.lastError.removeListener(_refresh);
    _sync.syncStatus.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    User? user;
    try {
      user = FirebaseAuth.instance.currentUser;
    } catch (_) {}

    return WordDownScaffold(
      title: 'Cloud Sync',
      maxWidth: WordDownScaffold.responsiveMaxWidth(desktop: 820, mobile: 640),
      actions: [
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Pull from Cloud',
          onPressed: _sync.isSyncing.value ? null : () => _sync.forceSyncDown(),
        ),
      ],
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: WordDownScaffold.glassCardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user != null
                      ? 'Signed in as ${user.email ?? user.uid}'
                      : 'Not signed in (Local-Only Mode)',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Status: ${_sync.syncStatus.value}'
                  '${_sync.lastSynced.value != null ? ' · Last synced ${_sync.lastSynced.value!.toLocal().toString().substring(11, 19)}' : ''}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                if (_sync.lastError.value != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _sync.lastError.value!,
                    style:
                        const TextStyle(color: Colors.redAccent, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (user == null)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Theme.of(context).primaryColor,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const LoginScreen()),
                          );
                        },
                        icon: const Icon(Icons.login),
                        label: const Text('Sign In / Register'),
                      )
                    else ...[
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.cyan,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: _sync.isSyncing.value
                            ? null
                            : () => _sync.forceSyncDown(),
                        icon: const Icon(Icons.cloud_download),
                        label: const Text('Pull & Merge'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _sync.isSyncing.value
                            ? null
                            : () => _sync.forceSyncUp(),
                        icon: const Icon(Icons.cloud_upload),
                        label: const Text('Push Local'),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          await FirebaseAuth.instance.signOut();
                          _refresh();
                        },
                        icon: const Icon(Icons.logout, color: Colors.redAccent),
                        label: const Text(
                          'Sign Out',
                          style: TextStyle(color: Colors.redAccent),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Sync Logs',
            style: TextStyle(
              color: Colors.indigoAccent,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: WordDownScaffold.glassCardDecoration(),
            child: _sync.logs.isEmpty
                ? const Text(
                    'No sync activity yet.',
                    style: TextStyle(color: Colors.white54),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final log in _sync.logs.reversed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            log,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
