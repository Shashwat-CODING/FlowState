import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Simple model for app info
class AppInfo {
  final String packageName;
  final String appName;
  final Uint8List icon;

  AppInfo({required this.packageName, required this.appName, required this.icon});

  factory AppInfo.fromMap(Map<dynamic, dynamic> map) {
    return AppInfo(
      packageName: map['packageName'] as String,
      appName: map['appName'] as String,
      icon: map['icon'] as Uint8List,
    );
  }
}

class BlocklistPage extends StatefulWidget {
  final SharedPreferences prefs;
  const BlocklistPage({super.key, required this.prefs});

  @override
  State<BlocklistPage> createState() => _BlocklistPageState();
}

class _BlocklistPageState extends State<BlocklistPage> with AutomaticKeepAliveClientMixin {
  static const platform = MethodChannel('com.shashwat.flowstate/accessibility');

  List<AppInfo> _apps = [];
  bool _isLoading = true;
  Set<String> _blockedApps = {};

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      // Load Apps from native
      final List<dynamic>? appsList = await platform.invokeMethod('getInstalledApps');
      final List<AppInfo> apps = (appsList ?? []).map((e) => AppInfo.fromMap(e as Map)).toList();
      
      // Sort by name
      apps.sort((a, b) => a.appName.compareTo(b.appName));

      // Load Blocklist
      final List? blockedAppsList = await platform.invokeMethod('getBlockedApps');
      
      if (mounted) {
        setState(() {
          _apps = apps;
          _blockedApps = (blockedAppsList?.cast<String>() ?? <String>[]).toSet();
          _isLoading = false;
        });
      }
    } on PlatformException catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleAppBlock(String packageName, bool block) async {
    setState(() {
      if (block) _blockedApps.add(packageName);
      else _blockedApps.remove(packageName);
    });
    // Sync
    try {
      await platform.invokeMethod('setBlockedApps', {'apps': _blockedApps.toList()});
    } on PlatformException catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    
    return Scaffold(
      appBar: AppBar(title: const Text('Block Apps')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: _apps.length,
              itemBuilder: (context, index) {
                final app = _apps[index];
                final isBlocked = _blockedApps.contains(app.packageName);
                
                return Card(
                  elevation: 0,
                  color: isBlocked ? Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.3) : null,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: isBlocked ? BorderSide(color: Theme.of(context).colorScheme.error.withValues(alpha: 0.5)) : BorderSide.none,
                  ),
                  child: SwitchListTile(
                    value: isBlocked,
                    onChanged: (val) => _toggleAppBlock(app.packageName, val),
                    secondary: Image.memory(app.icon, width: 48, height: 48, gaplessPlayback: true),
                    title: Text(app.appName, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(app.packageName, style: const TextStyle(fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                );
              },
            ),
    );
  }
}
