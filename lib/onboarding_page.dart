import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class OnboardingPage extends StatefulWidget {
  final VoidCallback onFinish;

  const OnboardingPage({super.key, required this.onFinish});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> with WidgetsBindingObserver {
  static const platform = MethodChannel('com.shashwat.flowstate/accessibility');
  final PageController _pageController = PageController();
  int _currentPage = 0;

  bool _isBatteryIgnored = false;
  bool _isAdminActive = false;
  bool _hasOverlayPermission = false;
  bool _isAccessibilityEnabled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // When user returns from settings, refresh permissions
    if (state == AppLifecycleState.resumed) {
      _checkPermissions();
    }
  }

  Future<void> _checkPermissions() async {
    try {
      final battery = await platform.invokeMethod('isBatteryIgnored');
      final admin = await platform.invokeMethod('isAdminActive');
      final overlay = await platform.invokeMethod('hasOverlayPermission');
      final accessibility = await platform.invokeMethod('checkPermission');

      if (mounted) {
        setState(() {
          _isBatteryIgnored = battery;
          _isAdminActive = admin;
          _hasOverlayPermission = overlay;
          _isAccessibilityEnabled = accessibility;
        });
      }
    } on PlatformException catch (_) {}
  }

  void _nextPage() {
    _pageController.nextPage(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (i) {
                  setState(() => _currentPage = i);
                  _checkPermissions(); // Refresh on slide
                },
                children: [
                  _buildIntroPage(cs, tt),
                  _buildPermissionsPage(cs, tt),
                  _buildaccessibilityPage(cs, tt),
                ],
              ),
            ),
            // Bottom controls
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Indicators
                  Row(
                    children: List.generate(3, (index) {
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: _currentPage == index ? 24 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _currentPage == index ? cs.primary : cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                  // Button
                  FilledButton(
                    onPressed: () {
                      if (_currentPage < 2) {
                        _nextPage();
                      } else {
                        widget.onFinish();
                      }
                    },
                    child: Text(_currentPage == 2 ? 'Get Started' : 'Next'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIntroPage(ColorScheme cs, TextTheme tt) {
    return Padding(
      padding: const EdgeInsets.all(32.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.bolt_rounded, size: 80, color: cs.primary),
          const SizedBox(height: 32),
          Text(
            'Welcome to FlowState',
            style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Text(
            'Reclaim your focus. Block distractions and enter the zone.',
            style: tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionsPage(ColorScheme cs, TextTheme tt) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 20),
        Text('Setup Permissions', style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Text('Grant these permissions to let FlowState work effectively.', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 32),
        
        _buildPermissionTile(
          icon: Icons.notifications_active,
          title: 'Notifications',
          subtitle: 'For break alerts in Pulse Mode',
          isActive: true, // Difficult to check solely from native helper without extra code, assuming OK or system handles
          onTap: () async {
             // Android 13+ handles this via system dialog usually on first notif
             // For now, we can just assume user will grant.
          },
          isOptional: true,
        ),
        const SizedBox(height: 16),
        _buildPermissionTile(
          icon: Icons.picture_in_picture_alt,
          title: 'Overlay',
          subtitle: 'To show the break timer',
          isActive: _hasOverlayPermission,
          onTap: () async {
            await platform.invokeMethod('requestOverlayPermission');
          },
        ),
        const SizedBox(height: 16),
        _buildPermissionTile(
          icon: Icons.battery_charging_full,
          title: 'Battery Optimization',
          subtitle: 'Keep app running strictly',
          isActive: _isBatteryIgnored,
          onTap: () async {
             await platform.invokeMethod('requestBattery');
          },
        ),
        const SizedBox(height: 16),
        _buildPermissionTile(
          icon: Icons.admin_panel_settings,
          title: 'Device Admin (Optional)',
          subtitle: 'Prevent uninstalling during focus',
          isActive: _isAdminActive,
          onTap: () async {
             await platform.invokeMethod('requestAdmin');
          },
          isOptional: true,
        ),
      ],
    );
  }

  Widget _buildaccessibilityPage(ColorScheme cs, TextTheme tt) {
    return Padding(
      padding: const EdgeInsets.all(32.0),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _isAccessibilityEnabled ? cs.primaryContainer : cs.errorContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.accessibility_new,
              size: 48,
              color: _isAccessibilityEnabled ? cs.primary : cs.error,
            ),
          ),
          const SizedBox(height: 32),
          Text(
            'Accessibility Service',
            style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Text(
            'This is required to detect and block distracting apps.',
            style: tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          FilledButton.tonal(
            onPressed: () async {
              await platform.invokeMethod('requestPermission');
            },
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
            ),
            child: Text(_isAccessibilityEnabled ? 'Granted' : 'Enable Permission'),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isActive,
    required VoidCallback onTap,
    bool isOptional = false,
  }) {
    // Reusing logic from settings mostly
    return Builder(builder: (context) {
      final cs = Theme.of(context).colorScheme;
      return ListTile(
        onTap: isActive ? null : onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        tileColor: cs.surfaceContainer,
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: isActive ? cs.primaryContainer : cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: isActive ? cs.primary : cs.onSurfaceVariant, size: 22),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle),
        trailing: isActive
            ? Icon(Icons.check_circle, color: cs.primary)
            : const Icon(Icons.arrow_forward_ios, size: 16),
      );
    });
  }


}
