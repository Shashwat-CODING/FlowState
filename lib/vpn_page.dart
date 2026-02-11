import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wireguard_flutter/wireguard_flutter.dart';

class VpnPage extends StatefulWidget {
  final SharedPreferences prefs;
  const VpnPage({super.key, required this.prefs});

  @override
  State<VpnPage> createState() => _VpnPageState();
}

class _VpnPageState extends State<VpnPage> with SingleTickerProviderStateMixin {
  static const _warpApi = 'https://warp.cloudflare.nyc.mn';

  final _wireguard = WireGuardFlutter.instance;
  StreamSubscription? _stageSub;

  // VPN state
  String _stage = 'disconnected';
  bool _isLoading = false;
  String? _errorMsg;

  // WARP credentials (cached)
  String? _privateKey;
  String? _publicKey;
  String? _deviceId;
  String? _token;
  String? _ipv4;
  String? _ipv6;
  String? _endpoint;
  String? _peerPublicKey;
  String? _accountType;
  String? _wgConfig;

  // Animation
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _loadCachedCredentials();
    _initWireGuard();
  }

  Future<void> _initWireGuard() async {
    try {
      await _wireguard.initialize(interfaceName: 'wg0');
      _stageSub = _wireguard.vpnStageSnapshot.listen((event) {
        if (mounted) {
          setState(() {
            _stage = event.toString().toLowerCase();
            if (_stage.contains('connected') && !_stage.contains('dis')) {
              _pulseController.repeat(reverse: true);
            } else {
              _pulseController.stop();
              _pulseController.value = 0;
            }
          });
        }
      });
    } catch (e) {
      debugPrint('WireGuard init error: $e');
    }
  }

  void _loadCachedCredentials() {
    _privateKey = widget.prefs.getString('warp_private_key');
    _publicKey = widget.prefs.getString('warp_public_key');
    _deviceId = widget.prefs.getString('warp_device_id');
    _token = widget.prefs.getString('warp_token');
    _ipv4 = widget.prefs.getString('warp_ipv4');
    _ipv6 = widget.prefs.getString('warp_ipv6');
    _endpoint = widget.prefs.getString('warp_endpoint');
    _peerPublicKey = widget.prefs.getString('warp_peer_public_key');
    _accountType = widget.prefs.getString('warp_account_type');
    _wgConfig = widget.prefs.getString('warp_wg_config');
  }

  Future<void> _saveCredentials() async {
    if (_privateKey != null) await widget.prefs.setString('warp_private_key', _privateKey!);
    if (_publicKey != null) await widget.prefs.setString('warp_public_key', _publicKey!);
    if (_deviceId != null) await widget.prefs.setString('warp_device_id', _deviceId!);
    if (_token != null) await widget.prefs.setString('warp_token', _token!);
    if (_ipv4 != null) await widget.prefs.setString('warp_ipv4', _ipv4!);
    if (_ipv6 != null) await widget.prefs.setString('warp_ipv6', _ipv6!);
    if (_endpoint != null) await widget.prefs.setString('warp_endpoint', _endpoint!);
    if (_peerPublicKey != null) await widget.prefs.setString('warp_peer_public_key', _peerPublicKey!);
    if (_accountType != null) await widget.prefs.setString('warp_account_type', _accountType!);
    if (_wgConfig != null) await widget.prefs.setString('warp_wg_config', _wgConfig!);
  }

  // ─── WARP API Calls ───

  Future<bool> _generateKeys() async {
    try {
      final url = Uri.parse('$_warpApi/?run=key&format=json');
      final res = await http.get(url);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        _privateKey = data['PrivateKey'] ?? data['private_key'];
        _publicKey = data['PublicKey'] ?? data['public_key'];
        return _privateKey != null && _publicKey != null;
      }
    } catch (e) {
      debugPrint('Key generation error: $e');
    }
    return false;
  }

  Future<bool> _registerDevice() async {
    try {
      final url = Uri.parse('$_warpApi/?run=register&format=json');
      final res = await http.get(url, headers: {
        'User-Agent':
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
      });

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        _deviceId = data['Id'] ?? data['id'];
        _token = data['Token'] ?? data['token'];

        // IMPORTANT: Some regions/APIs return a new private key during registration.
        // We must use it if provided to ensure the handshake works.
        final newPrivateKey = data['PrivateKey'] ?? data['private_key'];
        if (newPrivateKey != null) {
          _privateKey = newPrivateKey;
        }

        final account = data['Account'] ?? data['account'] ?? {};
        _accountType = account['AccountType'] ?? account['account_type'] ?? 'free';

        final config = data['Config'] ?? data['config'] ?? {};
        final peers = config['Peers'] ?? config['peers'] ?? [];
        if (peers is List && peers.isNotEmpty) {
          final peer = peers[0];
          _peerPublicKey = peer['PublicKey'] ?? peer['public_key'];
          final endpointInfo = peer['Endpoint'] ?? peer['endpoint'] ?? {};
          _endpoint = endpointInfo['Host'] ?? endpointInfo['host'] ?? 'engage.cloudflareclient.com';
        }
        final iface = config['Interface'] ?? config['interface'] ?? {};
        final addresses = iface['Addresses'] ?? iface['addresses'] ?? {};
        _ipv4 = addresses['V4'] ?? addresses['v4'] ?? '172.16.0.2';
        _ipv6 = addresses['V6'] ?? addresses['v6'] ?? '2606:4700:110::/128';

        return _deviceId != null && _token != null;
      }
    } catch (e) {
      debugPrint('Registration error: $e');
    }
    return false;
  }

  Future<bool> _getFullConfig() async {
    try {
      final url = Uri.parse('$_warpApi/?run=device&device_id=$_deviceId&token=$_token');
      final res = await http.get(url);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        // Update with full config if available
        final config = data['Config'] ?? data['config'] ?? {};
        final peers = config['Peers'] ?? config['peers'] ?? [];
        if (peers is List && peers.isNotEmpty) {
          final peer = peers[0];
          _peerPublicKey = peer['PublicKey'] ?? peer['public_key'];
          final endpointInfo = peer['Endpoint'] ?? peer['endpoint'] ?? {};
          _endpoint = endpointInfo['Host'] ?? endpointInfo['host'] ?? 'engage.cloudflareclient.com';
        }
        final iface = config['Interface'] ?? config['interface'] ?? {};
        final addresses = iface['Addresses'] ?? iface['addresses'] ?? {};
        _ipv4 = addresses['V4'] ?? addresses['v4'] ?? _ipv4;
        _ipv6 = addresses['V6'] ?? addresses['v6'] ?? _ipv6;
        return true;
      }
    } catch (e) {
      debugPrint('Config retrieval error: $e');
    }
    return true; // Continue anyway if we have basic registration data
  }

  String _buildWgConfig() {
    final endpointClean = (_endpoint ?? 'engage.cloudflareclient.com').split(':').first;
    final config = '''[Interface]
PrivateKey = $_privateKey
Address = ${_ipv4 ?? '172.16.0.2'}/32, ${_ipv6 ?? '2606:4700:110::/128'}
DNS = 1.1.1.1, 1.0.0.1

[Peer]
PublicKey = ${_peerPublicKey ?? 'bmXOC+F1FxEMF9dyiK2H5/1SUtzH0JuVo51h2wPfgyo='}
AllowedIPs = 0.0.0.0/0, ::/0
Endpoint = $endpointClean:2408
PersistentKeepalive = 25''';
    return config;
  }

  Future<void> _setupAndConnect() async {
    setState(() { _isLoading = true; _errorMsg = null; });

    try {
      // If we don't have credentials, register
      if (_wgConfig == null || _privateKey == null) {
        // Step 1: Generate keys
        setState(() { _errorMsg = null; });
        final keysOk = await _generateKeys();
        if (!keysOk) {
          setState(() { _errorMsg = 'Failed to generate keys'; _isLoading = false; });
          return;
        }

        // Step 2: Register device
        final regOk = await _registerDevice();
        if (!regOk) {
          setState(() { _errorMsg = 'Failed to register device'; _isLoading = false; });
          return;
        }

        // Step 3: Get full config
        await _getFullConfig();

        // Step 4: Build config
        _wgConfig = _buildWgConfig();
        await _saveCredentials();
      }

      // Connect WireGuard
      final endpointClean = (_endpoint ?? 'engage.cloudflareclient.com').split(':').first;
      await _wireguard.startVpn(
        serverAddress: '$endpointClean:2408',
        wgQuickConfig: _wgConfig!,
        providerBundleIdentifier: 'com.shashwat.flowstate',
      );
    } catch (e) {
      setState(() { _errorMsg = e.toString(); });
    } finally {
      setState(() { _isLoading = false; });
    }
  }

  Future<void> _disconnect() async {
    setState(() { _isLoading = true; });
    try {
      await _wireguard.stopVpn();
    } catch (e) {
      setState(() { _errorMsg = e.toString(); });
    } finally {
      setState(() { _isLoading = false; });
    }
  }

  bool get _isConnected => _stage.contains('connected') && !_stage.contains('dis');
  bool get _isConnecting => _stage.contains('connecting') || _stage.contains('preparing');

  @override
  void dispose() {
    _stageSub?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Text('VPN', style: tt.headlineLarge?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(
                'Secure your browsing with FlowState',
                style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 28),

              // ─── Connection Card ───
              _buildConnectionCard(cs, tt),
              const SizedBox(height: 20),

              // ─── Error ───
              if (_errorMsg != null)
                Card(
                  color: cs.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline, color: cs.onErrorContainer),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _errorMsg!,
                            style: tt.bodySmall?.copyWith(color: cs.onErrorContainer),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConnectionCard(ColorScheme cs, TextTheme tt) {
    final statusColor = _isConnected
        ? Colors.green
        : _isConnecting
            ? Colors.amber
            : cs.onSurfaceVariant;
    final statusText = _isConnected
        ? 'Connected'
        : _isConnecting
            ? 'Connecting…'
            : 'Disconnected';
    final statusIcon = _isConnected
        ? Icons.shield_rounded
        : _isConnecting
            ? Icons.sync_rounded
            : Icons.shield_outlined;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: cs.outlineVariant.withOpacity(0.5)),
      ),
      color: cs.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
        child: Column(
          children: [
            // Animated shield icon
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                final scale = 1.0 + (_pulseController.value * 0.08);
                return Transform.scale(
                  scale: _isConnected ? scale : 1.0,
                  child: Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: statusColor.withOpacity(0.12),
                      border: Border.all(
                        color: statusColor.withOpacity(0.3),
                        width: 2,
                      ),
                    ),
                    child: Icon(statusIcon, size: 48, color: statusColor),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),

            // Status text
            Text(
              statusText,
              style: tt.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: statusColor,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _isConnected
                  ? 'Your connection is encrypted'
                  : 'Tap to secure your connection',
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),

            // Connect / Disconnect button
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton.icon(
                onPressed: _isLoading
                    ? null
                    : _isConnected
                        ? _disconnect
                        : _setupAndConnect,
                icon: _isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(_isConnected ? Icons.stop_rounded : Icons.power_settings_new_rounded),
                label: Text(
                  _isLoading
                      ? 'Please wait…'
                      : _isConnected
                          ? 'Disconnect'
                          : 'Connect',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: _isConnected ? cs.error : cs.primary,
                  foregroundColor: _isConnected ? cs.onError : cs.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
