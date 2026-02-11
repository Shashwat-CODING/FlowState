import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:ui';
import 'onboarding_page.dart';
import 'blocklist_page.dart';
import 'vpn_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(FlowStateApp(prefs: prefs));
}

// ─── App Root ─────────────────────────────────────────────

class FlowStateApp extends StatefulWidget {
  final SharedPreferences prefs;
  const FlowStateApp({super.key, required this.prefs});

  @override
  State<FlowStateApp> createState() => FlowStateAppState();

  // Global key to access theme switching
  static final GlobalKey<FlowStateAppState> globalKey = GlobalKey<FlowStateAppState>();
}

class FlowStateAppState extends State<FlowStateApp> {
  static const _fallbackSeed = Color(0xFF6750A4);

  late ThemeMode _themeMode;

  @override
  void initState() {
    super.initState();
    final saved = widget.prefs.getString('themeMode') ?? 'system';
    _themeMode = switch (saved) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  void setThemeMode(ThemeMode mode) {
    setState(() => _themeMode = mode);
    widget.prefs.setString('themeMode', switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      _ => 'system',
    });
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        final lightScheme = lightDynamic ?? ColorScheme.fromSeed(
          seedColor: _fallbackSeed,
          brightness: Brightness.light,
        );
        final darkScheme = darkDynamic ?? ColorScheme.fromSeed(
          seedColor: _fallbackSeed,
          brightness: Brightness.dark,
        );

        final isOnboardingComplete = widget.prefs.getBool('onboardingComplete') ?? false;

        return MaterialApp(
          key: FlowStateApp.globalKey,
          title: 'FlowState',
          debugShowCheckedModeBanner: false,
          themeMode: _themeMode,
          theme: _buildTheme(lightScheme),
          darkTheme: _buildTheme(darkScheme),
          home: isOnboardingComplete
              ? AppShell(prefs: widget.prefs)
              : OnboardingPage(onFinish: _completeOnboarding),
        );
      },
    );
  }

  void _completeOnboarding() {
    widget.prefs.setBool('onboardingComplete', true);
    // Force rebuild to switch home
    setState(() {});
  }

  static const platform = MethodChannel('com.shashwat.flowstate/accessibility');

  void _syncTheme(ColorScheme scheme) {
    // Fire and forget - sync colors to native Config
    // We use integer ARGB values
    platform.invokeMethod('updateTheme', {
      'surfaceContainer': scheme.surfaceContainer.value,
      'onSurface': scheme.onSurface.value,
      'primary': scheme.primary.value,
      'onPrimary': scheme.onPrimary.value,
      'outline': scheme.outline.value,
    }).catchError((e) {
      print("Failed to sync theme: $e");
    });
  }

  ThemeData _buildTheme(ColorScheme scheme) {
    // Sync whenever we build a theme (which happens on mode change or system change)
    // Use a microtask to avoid calling during build if strictly necessary, 
    // but invoking platform channel is usually fine. To be safe/clean:
    Future.microtask(() => _syncTheme(scheme));

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      textTheme: GoogleFonts.interTextTheme(
        ThemeData(brightness: scheme.brightness).textTheme,
      ),
      navigationBarTheme: NavigationBarThemeData(
        indicatorColor: scheme.secondaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
      ),
      cardTheme: CardThemeData(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }
}

// ─── App Shell (Bottom Nav) ──────────────────────────────

class AppShell extends StatefulWidget {
  final SharedPreferences prefs;
  const AppShell({super.key, required this.prefs});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardPage(prefs: widget.prefs), 
      BlocklistPage(prefs: widget.prefs),
      VpnPage(prefs: widget.prefs),
      SettingsPage(prefs: widget.prefs)
    ];

    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.03),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          );
        },
        child: KeyedSubtree(key: ValueKey(_currentIndex), child: pages[_currentIndex]),
      ),
      bottomNavigationBar: NavigationBarTheme(
        data: NavigationBarThemeData(
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest, // Distinct color
          labelTextStyle: MaterialStateProperty.resolveWith((states) {
            if (states.contains(MaterialState.selected)) {
              return const TextStyle(fontSize: 12, fontWeight: FontWeight.bold);
            }
            return const TextStyle(fontSize: 12, fontWeight: FontWeight.normal);
          }),
        ),
        child: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (i) => setState(() => _currentIndex = i),
          animationDuration: const Duration(milliseconds: 500),
          height: 70,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.dashboard_outlined), 
              selectedIcon: Icon(Icons.dashboard), 
              label: 'Dashboard'
            ),
            NavigationDestination(
              icon: Icon(Icons.app_blocking_outlined), 
              selectedIcon: Icon(Icons.app_blocking), 
              label: 'Block Apps'
            ),
            NavigationDestination(
              icon: Icon(Icons.vpn_key_outlined), 
              selectedIcon: Icon(Icons.vpn_key), 
              label: 'VPN'
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined), 
              selectedIcon: Icon(Icons.settings), 
              label: 'Settings'
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Dashboard Page ──────────────────────────────────────

class DashboardPage extends StatefulWidget {
  final SharedPreferences prefs;
  const DashboardPage({super.key, required this.prefs});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> with TickerProviderStateMixin, WidgetsBindingObserver {
  static const platform = MethodChannel('com.shashwat.flowstate/accessibility');

  bool _isServiceEnabled = false;

  // Blocking config
  bool _blockShorts = true;
  bool _blockReels = true;
  bool _blockSnapchat = true;
  bool _blockFacebook = true;

  // Modes
  static const int modeFlow = 0;
  static const int modePulse = 1;
  static const int modeCustom = 2; // NEW
  int _currentMode = modeFlow;
  // Durations (in minutes)
  int _workDurationMin = 55;
  int _breakDurationMin = 5;

  // Pulse state
  bool _isBreak = false;
  int _timeRemainingMs = 0;
  
  // Custom Mode State
  bool _isCustomBlocking = false;
  double _customSliderValue = 30;
  int _customTimerDurationInMins = 0;
  int _customTimerRemainingMs = 0;

  // Secret instant break (5-tap)
  int _secretTapCount = 0;
  Timer? _secretTapTimer;

  Timer? _ticker;
  AnimationController? _pulseAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSettings();
    _checkStatus();
    _pulseAnimation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      _checkBreakStatus();
    });
    // Initial sync
    _syncToNative();
  }

  Future<void> _syncToNative() async {
    // Sync Durations
    await _updateDurations();
    // Sync Mode & Logic — If Pulse, ensure started?
    // Native Config resets on app kill, so we must re-apply mode.
    // If local is Pulse, we tell Native to be Pulse.
    // Native will start a new cycle if cycleStartTime is 0. 
    // This resets the timer on app kill/restart, which is acceptable for MVP,
    // or we could save start time in Prefs too. User didn't request full persistence of timer state across kills, just "fix 00:00".
    // Re-applying mode fixes it.
    await _setMode(_currentMode);
    
    // Sync Block Settings
    await _updateConfig();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkStatus();
      _checkBreakStatus();
      // Also handy to re-sync durations if needed, or check other perms
      _updateDurations(); 
    }
  }

  void _loadSettings() {
    _blockShorts = widget.prefs.getBool('blockShorts') ?? true;
    _blockReels = widget.prefs.getBool('blockReels') ?? true;
    _blockSnapchat = widget.prefs.getBool('blockSnapchat') ?? true;
    _blockFacebook = widget.prefs.getBool('blockFacebook') ?? true;
    _currentMode = widget.prefs.getInt('currentMode') ?? modeFlow;
    _workDurationMin = widget.prefs.getInt('workDurationMin') ?? 55;
    _breakDurationMin = widget.prefs.getInt('breakDurationMin') ?? 5;
    _updateDurations(); // sync with native
  }

  void _saveSettings() {
    widget.prefs.setBool('blockShorts', _blockShorts);
    widget.prefs.setBool('blockReels', _blockReels);
    widget.prefs.setBool('blockSnapchat', _blockSnapchat);
    widget.prefs.setBool('blockFacebook', _blockFacebook);
    widget.prefs.setInt('currentMode', _currentMode);
    widget.prefs.setInt('workDurationMin', _workDurationMin);
    widget.prefs.setInt('breakDurationMin', _breakDurationMin);
  }

  Future<void> _updateDurations() async {
    try {
      await platform.invokeMethod('updateDurations', {
        'workDurationMs': _workDurationMin * 60 * 1000,
        'breakDurationMs': _breakDurationMin * 60 * 1000,
      });
    } on PlatformException catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _secretTapTimer?.cancel();
    _pulseAnimation?.dispose();
    super.dispose();
  }

  Future<void> _checkStatus() async {
    try {
      final bool enabled = await platform.invokeMethod('checkPermission');
      if (mounted) setState(() => _isServiceEnabled = enabled);
    } on PlatformException catch (_) {}
  }

  Future<void> _checkBreakStatus() async {
    try {
      final Map result = await platform.invokeMethod('getBreakStatus');
      
      // Also check Custom Timer status if in Custom Mode
      if (_currentMode == modeCustom) {
        final Map customResult = await platform.invokeMethod('getCustomStatus');
        if (mounted) {
           setState(() {
             _isCustomBlocking = customResult['isActive'] ?? false;
             _customTimerRemainingMs = (customResult['remainingMs'] as num?)?.toInt() ?? 0;
           });
        }
      }

      if (mounted) {
        setState(() {
          _isBreak = result['isBreak'] ?? false;
          _timeRemainingMs = (result['timeRemaining'] as num?)?.toInt() ?? 0;
        });
      }
    } on PlatformException catch (_) {}
  }

  Future<void> _setMode(int mode) async {
    try {
      await platform.invokeMethod('setMode', mode);
      setState(() => _currentMode = mode);
      _saveSettings();
      _checkBreakStatus();
    } on PlatformException catch (_) {}
  }
  
  Future<void> _updateCustomConfig({int durationMs = 0, bool isActive = false}) async {
    try {
      if (durationMs > 0) isActive = true; // Timer implies active
      await platform.invokeMethod('setCustomConfig', {
        'isActive': isActive,
        'durationMs': durationMs,
      });
      _checkBreakStatus();
    } on PlatformException catch (_) {}
  }

  Future<void> _endBreak() async {
    // Ending break -> restart Pulse mode (which resets cycle to work phase)
    await _setMode(modePulse);
  }

  Future<void> _updateConfig() async {
    _saveSettings();
    try {
      await platform.invokeMethod('updateConfig', {
        'blockShorts': _blockShorts,
        'blockReels': _blockReels,
        'blockTikTok': false,
        'blockSnapchat': _blockSnapchat,
        'blockFacebook': _blockFacebook,
      });
    } on PlatformException catch (_) {}
  }

  String _formatTime(int ms) {
    final totalSeconds = ms ~/ 1000;
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  void _onTimerTap() {
    _secretTapCount++;
    _secretTapTimer?.cancel();
    _secretTapTimer = Timer(const Duration(seconds: 2), () {
      _secretTapCount = 0;
    });
    if (_secretTapCount >= 5) {
      _secretTapCount = 0;
      _secretTapTimer?.cancel();
      _triggerInstantBreak();
    }
  }

  Future<void> _triggerInstantBreak() async {
    try {
      await platform.invokeMethod('forceBreak', {'isSecret': true});
      _checkBreakStatus();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Secret break activated!'),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    } on PlatformException catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          await _checkStatus();
          await _checkBreakStatus();
        },
        child: CustomScrollView(
          slivers: [
            // ─── App Bar ───
            SliverAppBar.medium(
              title: Text('FlowState', style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
              centerTitle: false,
            ),

            // ─── Content ───
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.list(
                children: [
                  const SizedBox(height: 8),

                  // ─── Accessibility Alert ───
                  if (!_isServiceEnabled) ...[
                    _buildAccessibilityAlert(cs, tt),
                    const SizedBox(height: 16),
                  ],

                  // ─── Mode Selector ───
                  Text('FOCUS MODE', style: tt.labelMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.w600,
                  )),
                  const SizedBox(height: 12),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: modeFlow, label: Text('Flow'), icon: Icon(Icons.bolt)),
                      ButtonSegment(value: modePulse, label: Text('Pulse'), icon: Icon(Icons.monitor_heart)),
                      ButtonSegment(value: modeCustom, label: Text('Custom'), icon: Icon(Icons.tune)),
                    ],
                    selected: {_currentMode},
                    onSelectionChanged: (s) => _setMode(s.first),
                    style: SegmentedButton.styleFrom(
                      selectedForegroundColor: cs.onSecondaryContainer,
                      selectedBackgroundColor: cs.secondaryContainer,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ─── Status Card ───
                  _buildStatusCard(cs, tt),
                  const SizedBox(height: 20),

                  // ─── Block List ───
                  Text('BLOCK LIST', style: tt.labelMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.w600,
                  )),
                  const SizedBox(height: 12),

                  // Blur when accessibility not enabled
                  Stack(
                    children: [
                      ImageFiltered(
                        imageFilter: _isServiceEnabled
                            ? ImageFilter.blur(sigmaX: 0, sigmaY: 0)
                            : ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                        child: IgnorePointer(
                          ignoring: !_isServiceEnabled,
                          child: Card.filled(
                            child: Column(
                              children: [
                                _buildBlockTile('YouTube Shorts', 'assets/shorts.png', _blockShorts,
                                    (v) { setState(() => _blockShorts = v); _updateConfig(); }),
                                Divider(height: 1, indent: 72, color: cs.outlineVariant),
                                _buildBlockTile('Instagram Reels', 'assets/insta.png', _blockReels,
                                    (v) { setState(() => _blockReels = v); _updateConfig(); }),
                                Divider(height: 1, indent: 72, color: cs.outlineVariant),
                                _buildBlockTile('Facebook Reels', 'assets/fbk.webp', _blockFacebook,
                                    (v) { setState(() => _blockFacebook = v); _updateConfig(); }),
                                Divider(height: 1, indent: 72, color: cs.outlineVariant),
                                _buildBlockTile('Snapchat', 'assets/sc.png', _blockSnapchat,
                                    (v) { setState(() => _blockSnapchat = v); _updateConfig(); }),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (!_isServiceEnabled)
                        Positioned.fill(
                          child: Center(
                            child: FilledButton.icon(
                              onPressed: () async {
                                await platform.invokeMethod('requestPermission');
                                Future.delayed(const Duration(seconds: 1), _checkStatus);
                              },
                              icon: const Icon(Icons.lock_open),
                              label: const Text('Enable Accessibility'),
                            ),
                          ),
                        ),
                    ],
                  ),

                  const SizedBox(height: 40),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccessibilityAlert(ColorScheme cs, TextTheme tt) {
    return Card(
      color: cs.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.error,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(Icons.warning_amber_rounded, color: cs.onError, size: 28),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Accessibility Not Enabled', style: tt.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: cs.onErrorContainer,
                  )),
                  const SizedBox(height: 4),
                  Text('FlowState needs accessibility access to block distracting content.', style: tt.bodySmall?.copyWith(
                    color: cs.onErrorContainer.withValues(alpha: 0.8),
                  )),
                  const SizedBox(height: 12),
                  FilledButton.tonal(
                    onPressed: () async {
                      await platform.invokeMethod('requestPermission');
                      Future.delayed(const Duration(seconds: 1), _checkStatus);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: cs.error,
                      foregroundColor: cs.onError,
                    ),
                    child: const Text('Enable Now'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard(ColorScheme cs, TextTheme tt) {
    if (_currentMode == modeFlow) {
      return Card(
        color: cs.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.primary,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(Icons.shield, color: cs.onPrimary, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total Focus', style: tt.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onPrimaryContainer,
                    )),
                    const SizedBox(height: 4),
                    Text('All distractions are blocked', style: tt.bodyMedium?.copyWith(
                      color: cs.onPrimaryContainer.withValues(alpha: 0.7),
                    )),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Pulse Mode or Custom Mode Card
    if (_currentMode == modeCustom) {
      return _buildCustomModeCard(cs, tt);
    }

    final isBreak = _isBreak;
    final timeStr = _formatTime(_timeRemainingMs);
    final totalDurationMs = isBreak ? _breakDurationMin * 60 * 1000 : _workDurationMin * 60 * 1000;
    final progress = _currentMode == modePulse
        ? (_timeRemainingMs / totalDurationMs).clamp(0.0, 1.0)
        : 0.0;

    final anim = _pulseAnimation;
    if (anim == null) return const SizedBox.shrink();

    return AnimatedBuilder(
      animation: anim,
      builder: (context, child) {
        final glowOpacity = isBreak ? (anim.value * 0.15 + 0.05) : 0.0;
        return Card(
          color: isBreak ? cs.tertiaryContainer : cs.secondaryContainer,
          elevation: isBreak ? 2 + (anim.value * 4) : 1,
          shadowColor: isBreak ? cs.tertiary.withValues(alpha: glowOpacity) : Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Row(
                  children: [
                    // Progress ring
                    SizedBox(
                      width: 56, height: 56,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: progress,
                            strokeWidth: 5,
                            strokeCap: StrokeCap.round,
                            backgroundColor: (isBreak ? cs.onTertiaryContainer : cs.onSecondaryContainer).withValues(alpha: 0.15),
                            color: isBreak ? cs.tertiary : cs.secondary,
                          ),
                          Icon(
                            isBreak ? Icons.coffee_rounded : Icons.lock_clock_rounded,
                            size: 22,
                            color: isBreak ? cs.onTertiaryContainer : cs.onSecondaryContainer,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isBreak ? 'BREAK TIME' : 'FOCUSING',
                            style: tt.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                              color: isBreak ? cs.tertiary : cs.secondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            isBreak ? 'Relax, you earned it!' : 'Next break in',
                            style: tt.bodyMedium?.copyWith(
                              color: (isBreak ? cs.onTertiaryContainer : cs.onSecondaryContainer).withValues(alpha: 0.7),
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Timer — tap 5 times to trigger secret break
                    GestureDetector(
                      onTap: _currentMode == modePulse && !isBreak ? _onTimerTap : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: (isBreak ? cs.onTertiaryContainer : cs.onSecondaryContainer).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(
                          timeStr,
                          style: tt.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: [const FontFeature.tabularFigures()],
                            color: isBreak ? cs.onTertiaryContainer : cs.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Progress bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    height: 8,
                    width: double.infinity,
                    child: LinearProgressIndicator(
                      value: progress,
                      borderRadius: BorderRadius.circular(8),
                      backgroundColor: (isBreak ? cs.onTertiaryContainer : cs.onSecondaryContainer).withValues(alpha: 0.1),
                      color: isBreak ? cs.tertiary : cs.secondary,
                    ),
                  ),
                ),
                if (isBreak) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _endBreak,
                      icon: const Icon(Icons.stop_circle_outlined),
                      label: const Text('End Break Early'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: cs.tertiary,
                        side: BorderSide(color: cs.tertiary),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCustomModeCard(ColorScheme cs, TextTheme tt) {
    return Card(
      color: cs.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cs.tertiary,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(Icons.tune, color: cs.onTertiary, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Custom Focus', style: tt.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: cs.onTertiaryContainer,
                      )),
                      const SizedBox(height: 4),
                      Text('Manual control or Timer', style: tt.bodyMedium?.copyWith(
                        color: cs.onTertiaryContainer.withOpacity(0.7),
                      )),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            
            // Infinite Blocking Action
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  setState(() => _isCustomBlocking = !_isCustomBlocking);
                  _updateCustomConfig(durationMs: 0, isActive: _isCustomBlocking);
                },
                icon: Icon(_isCustomBlocking ? Icons.stop : Icons.all_inclusive),
                label: Text(_isCustomBlocking ? 'Stop Infinite Focus' : 'Start Infinite Focus'),
                style: FilledButton.styleFrom(
                  backgroundColor: _isCustomBlocking ? cs.error : cs.primary,
                  foregroundColor: _isCustomBlocking ? cs.onError : cs.onPrimary,
                ),
              ),
            ),
            
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),
            
            // Timer Control
            Text('OR SET TIMER', style: tt.labelSmall?.copyWith(letterSpacing: 1.2, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            
            if (_customTimerRemainingMs > 0) ...[
               // Timer Running
               Container(
                 padding: const EdgeInsets.all(16),
                 decoration: BoxDecoration(
                   color: cs.tertiary.withOpacity(0.1),
                   borderRadius: BorderRadius.circular(12),
                   border: Border.all(color: cs.tertiary.withOpacity(0.3)),
                 ),
                 child: Row(
                   mainAxisAlignment: MainAxisAlignment.spaceBetween,
                   children: [
                     Column(
                       crossAxisAlignment: CrossAxisAlignment.start,
                       children: [
                         Text('Blocking Ends In', style: tt.labelSmall),
                         Text(_formatTime(_customTimerRemainingMs), style: tt.headlineMedium?.copyWith(
                           fontWeight: FontWeight.bold, fontFeatures: [const FontFeature.tabularFigures()]
                         )),
                       ],
                     ),
                     IconButton.filledTonal(
                       onPressed: () {
                         setState(() => _customTimerDurationInMins = 0);
                         _updateCustomConfig(durationMs: 0, isActive: false);
                       }, 
                       icon: const Icon(Icons.stop), 
                       tooltip: 'Stop Timer',
                     )
                   ],
                 ),
               )
            ] else ...[
              // Timer Setup
              Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: _customSliderValue,
                      min: 15,
                      max: 240, // 4 hours
                      divisions: 15,
                      label: '${_customSliderValue.round()}m',
                      onChanged: _isCustomBlocking ? null : (v) => setState(() => _customSliderValue = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${_customSliderValue.round()} min', style: const TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _isCustomBlocking ? null : () {
                    _updateCustomConfig(durationMs: (_customSliderValue * 60 * 1000).toInt(), isActive: true);
                  },
                  icon: const Icon(Icons.timer),
                  label: const Text('Start Timer'),
                  style: FilledButton.styleFrom(
                    backgroundColor: cs.tertiary, 
                    foregroundColor: cs.onTertiary
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBlockTile(String title, String asset, bool value, Function(bool) onChange) {
    final cs = Theme.of(context).colorScheme;
    return SwitchListTile(
      value: value,
      onChanged: onChange,
      secondary: Container(
        width: 44, height: 44,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Image.asset(asset),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    );
  }
}

// ─── Settings Page ───────────────────────────────────────

class SettingsPage extends StatefulWidget {
  final SharedPreferences prefs;
  const SettingsPage({super.key, required this.prefs});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const platform = MethodChannel('com.shashwat.flowstate/accessibility');

  bool _isBatteryIgnored = false;
  bool _isAdminActive = false;
  bool _hasOverlayPermission = false;
  late ThemeMode _selectedThemeMode;
  
  // Durations
  int _workDurationMin = 55;
  int _breakDurationMin = 5;

  @override
  void initState() {
    super.initState();
    _checkPermissions();
    _checkPermissions();
    _loadSettings();
    final saved = widget.prefs.getString('themeMode') ?? 'system';
    _selectedThemeMode = switch (saved) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  void _loadSettings() {
    _workDurationMin = widget.prefs.getInt('workDurationMin') ?? 55;
    _breakDurationMin = widget.prefs.getInt('breakDurationMin') ?? 5;
  }

  Future<void> _updateDuration(String key, int value) async {
    setState(() {
      if (key == 'workDurationMin') _workDurationMin = value;
      if (key == 'breakDurationMin') _breakDurationMin = value;
    });
    await widget.prefs.setInt(key, value);
    
    // Sync with native
    try {
      await platform.invokeMethod('updateDurations', {
        'workDurationMs': _workDurationMin * 60 * 1000,
        'breakDurationMs': _breakDurationMin * 60 * 1000,
      });
    } on PlatformException catch (_) {}
  }

  Future<void> _checkPermissions() async {
    try {
      final battery = await platform.invokeMethod('isBatteryIgnored');
      final admin = await platform.invokeMethod('isAdminActive');
      final overlay = await platform.invokeMethod('hasOverlayPermission');
      if (mounted) {
        setState(() {
          _isBatteryIgnored = battery;
          _isAdminActive = admin;
          _hasOverlayPermission = overlay;
        });
      }
    } on PlatformException catch (_) {}
  }

  void _setThemeMode(ThemeMode mode) {
    setState(() => _selectedThemeMode = mode);
    // Find FlowStateAppState and update theme
    context.findAncestorStateOfType<FlowStateAppState>()?.setThemeMode(mode);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar.medium(
            title: Text('Settings', style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverList.list(
              children: [
                const SizedBox(height: 8),

                // ─── Appearance ───
                Text('APPEARANCE', style: tt.labelMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w600,
                )),
                const SizedBox(height: 12),
                Card.filled(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Theme', style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 12),
                        SegmentedButton<ThemeMode>(
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.system,
                              label: Text('Auto'),
                              icon: Icon(Icons.brightness_auto),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              label: Text('Light'),
                              icon: Icon(Icons.light_mode),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              label: Text('Dark'),
                              icon: Icon(Icons.dark_mode),
                            ),
                          ],
                          selected: {_selectedThemeMode},
                          onSelectionChanged: (s) => _setThemeMode(s.first),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 28),

                // ─── System Shields ───
                Text('SYSTEM SHIELDS', style: tt.labelMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w600,
                )),
                const SizedBox(height: 12),
                Card.filled(
                  child: Column(
                    children: [
                      _buildPermissionTile(
                        icon: Icons.battery_charging_full,
                        title: 'Battery Unrestricted',
                        subtitle: 'Keeps FlowState running in background',
                        isActive: _isBatteryIgnored,
                        onTap: () async {
                          if (!_isBatteryIgnored) await platform.invokeMethod('requestBattery');
                          Future.delayed(const Duration(seconds: 1), _checkPermissions);
                        },
                      ),
                      Divider(height: 1, indent: 72, color: cs.outlineVariant),
                      _buildPermissionTile(
                        icon: Icons.admin_panel_settings,
                        title: 'Device Admin',
                        subtitle: 'Prevents uninstall during focus',
                        isActive: _isAdminActive,
                        onTap: () async {
                          if (!_isAdminActive) await platform.invokeMethod('requestAdmin');
                          Future.delayed(const Duration(seconds: 1), _checkPermissions);
                        },
                      ),
                      Divider(height: 1, indent: 72, color: cs.outlineVariant),
                      _buildPermissionTile(
                        icon: Icons.picture_in_picture_alt,
                        title: 'Overlay Permission',
                        subtitle: 'Shows break timer over other apps',
                        isActive: _hasOverlayPermission,
                        onTap: () async {
                          if (!_hasOverlayPermission) await platform.invokeMethod('requestOverlayPermission');
                          Future.delayed(const Duration(seconds: 1), _checkPermissions);
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 28),

                // ─── About ───
                Text('ABOUT', style: tt.labelMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w600,
                )),
                const SizedBox(height: 12),
                Card.filled(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.bolt, color: cs.primary, size: 28),
                            const SizedBox(width: 12),
                            Text('FlowState', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Your focus companion. Blocks distracting content so you can stay in the zone.',
                          style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                        ),
                        const SizedBox(height: 12),
                        Text('v1.0.0', style: tt.bodySmall?.copyWith(color: cs.outline)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 40),
                Center(
                  child: Text(
                    'Made with ❤️ by Shashwat',
                    style: tt.titleSmall?.copyWith(
                      color: cs.outline,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 80),
              ],
            ),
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
  }) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      onTap: isActive ? null : onTap,
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isActive ? cs.primaryContainer : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: isActive ? cs.primary : cs.onSurfaceVariant, size: 22),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
      subtitle: Text(subtitle),
      trailing: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
        child: isActive
            ? Icon(Icons.check_circle, key: const ValueKey('check'), color: cs.primary, size: 24)
            : Icon(Icons.arrow_forward_ios, key: const ValueKey('arrow'), color: cs.outline, size: 16),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    );
  }

  Widget _buildSliderTile(
    BuildContext context,
    String title,
    String valueLabel,
    double value,
    double min,
    double max,
    int divisions,
    ValueChanged<double> onChanged,
  ) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: cs.secondaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  valueLabel,
                  style: tt.labelMedium?.copyWith(
                    color: cs.onSecondaryContainer,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: (max - min) ~/ divisions,
          label: valueLabel,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
