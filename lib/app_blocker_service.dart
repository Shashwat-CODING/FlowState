import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppBlockerService {
  static const MethodChannel _channel = MethodChannel('com.shashwat.flowstate/accessibility');

  static const String _keyBlockShorts = 'blockShorts';
  static const String _keyBlockReels = 'blockReels';
  static const String _keyBlockTikTok = 'blockTikTok';
  static const String _keyBlockSnapchat = 'blockSnapchat';
  static const String _keyAutoSkipAds = 'autoSkipAds';

  bool blockShorts = true;
  bool blockReels = true;
  bool blockTikTok = true;
  bool blockSnapchat = true;
  bool autoSkipAds = true;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    blockShorts = prefs.getBool(_keyBlockShorts) ?? true;
    blockReels = prefs.getBool(_keyBlockReels) ?? true;
    blockTikTok = prefs.getBool(_keyBlockTikTok) ?? true;
    blockSnapchat = prefs.getBool(_keyBlockSnapchat) ?? true;
    autoSkipAds = prefs.getBool(_keyAutoSkipAds) ?? true;
    
    await _syncConfig();
  }

  Future<bool> isAccessibilityServiceEnabled() async {
    try {
      final bool result = await _channel.invokeMethod('isAccessibilityServiceEnabled');
      return result;
    } on PlatformException catch (e) {
      print("Failed to check permission: '${e.message}'.");
      return false;
    }
  }

  Future<void> requestAccessibilityPermission() async {
    try {
      await _channel.invokeMethod('requestAccessibilityPermission');
    } on PlatformException catch (e) {
      print("Failed to request permission: '${e.message}'.");
    }
  }

  Future<void> updateConfig({
    bool? blockShorts,
    bool? blockReels,
    bool? blockTikTok,
    bool? blockSnapchat,
    bool? autoSkipAds,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (blockShorts != null) {
      this.blockShorts = blockShorts;
      await prefs.setBool(_keyBlockShorts, blockShorts);
    }
    if (blockReels != null) {
      this.blockReels = blockReels;
      await prefs.setBool(_keyBlockReels, blockReels);
    }
    if (blockTikTok != null) {
      this.blockTikTok = blockTikTok;
      await prefs.setBool(_keyBlockTikTok, blockTikTok);
    }
    if (blockSnapchat != null) {
      this.blockSnapchat = blockSnapchat;
      await prefs.setBool(_keyBlockSnapchat, blockSnapchat);
    }
    if (autoSkipAds != null) {
      this.autoSkipAds = autoSkipAds;
      await prefs.setBool(_keyAutoSkipAds, autoSkipAds);
    }
    
    await _syncConfig();
  }

  Future<void> _syncConfig() async {
    try {
      await _channel.invokeMethod('updateConfig', {
        'blockShorts': blockShorts,
        'blockReels': blockReels,
        'blockTikTok': blockTikTok,
        'blockSnapchat': blockSnapchat,
        'autoSkipAds': autoSkipAds,
      });
    } on PlatformException catch (e) {
      print("Failed to update config: '${e.message}'.");
    }
  }
}
