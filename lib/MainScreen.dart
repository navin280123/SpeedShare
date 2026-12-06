import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:open_file/open_file.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speedsharemob/PermissionManager.dart';
import 'package:speedsharemob/SharedContentService.dart';
import 'package:speedsharemob/screens/activity_screen.dart';
import 'package:speedsharemob/screens/browse_screen.dart';
import 'package:speedsharemob/screens/nearby_screen.dart';
import 'package:speedsharemob/screens/settings_screen_view.dart';
import 'package:speedsharemob/services/browse_engine.dart';
import 'package:speedsharemob/services/nearby_engine.dart';
import 'package:speedsharemob/services/settings_controller.dart';
import 'package:speedsharemob/services/transfer_history_service.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';
import 'package:speedsharemob/widgets/app_tour_overlay.dart';
import 'package:speedsharemob/widgets/audio_mini_player.dart';
import 'package:speedsharemob/widgets/speedshare_components.dart';

enum AppTab { nearby, activity, browse, settings }

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> with WidgetsBindingObserver {
  final SettingsController _settings = SettingsController();
  final TransferHistoryService _history = TransferHistoryService();
  final NearbyEngine _nearby = NearbyEngine();
  final BrowseEngine _browse = BrowseEngine();

  final AppTourTargets _tourTargets = AppTourTargets();

  late final PageController _pageController;
  AppTab _activeTab = AppTab.nearby;
  int? _programmaticTargetPage;
  bool? _lastIsDesktop;
  bool _isWindowDragging = false;
  bool _showTour = false;
  bool _checkedStartupFlow = false;

  StreamSubscription<List<String>>? _sharedFilesSub;
  StreamSubscription<NearbyToastEvent>? _nearbyToastSub;
  StreamSubscription<BrowseToastEvent>? _browseToastSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _runHomeStartupFlow();
    });

    _initEngines();

    if (SharedContentService().pendingFiles.isNotEmpty) {
      _activeTab = AppTab.nearby;
    }
    _pageController = PageController(initialPage: _activeTab.index);

    _sharedFilesSub = SharedContentService().onFilesReceived.listen((paths) {
      if (mounted && paths.isNotEmpty) {
        _selectTab(AppTab.nearby);
        _nearby.loadFilesFromPaths(paths, append: true);
      }
    });

    _nearbyToastSub = _nearby.toasts.listen((ev) {
      if (!mounted) return;
      showSpeedShareToast(
        context,
        ev.message,
        isError: ev.isError,
        actionLabel: ev.openFilePath != null ? 'Open' : null,
        onAction: ev.openFilePath != null
            ? () => OpenFile.open(ev.openFilePath!)
            : null,
      );
    });

    _browseToastSub = _browse.toasts.listen((ev) {
      if (!mounted) return;
      showSpeedShareToast(context, ev.message, isError: ev.isError);
    });
  }

  Future<void> _initEngines() async {
    await _settings.load();
    await _history.load(downloadPath: _settings.downloadPath);
    await _nearby.initialize();
    await _browse.initialize();
  }

  Future<void> _runHomeStartupFlow() async {
    if (_checkedStartupFlow || !mounted) return;
    _checkedStartupFlow = true;
    final prefs = await SharedPreferences.getInstance();
    final completed = prefs.getBool(kOnboardingCompletedKey) ?? false;
    if (!mounted) return;
    if (!completed) {
      setState(() => _showTour = true);
      return;
    }
    await _requestPermissionsOnHomePage();
  }

  Future<void> _requestPermissionsOnHomePage() async {
    if (!mounted || _activeTab != AppTab.nearby) return;
    await PermissionManager().showPermissionRationaleDialog(context);
  }

  Future<void> _completeTour() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(kOnboardingCompletedKey, true);
    if (!mounted) return;
    setState(() => _showTour = false);
    await _selectTab(AppTab.nearby);
    if (mounted) {
      await _requestPermissionsOnHomePage();
    }
  }

  void _replayTour() {
    _selectTab(AppTab.nearby);
    setState(() => _showTour = true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _nearby.handleLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _settings.refreshLocalIp();
      _settings.refreshBatteryStatus();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sharedFilesSub?.cancel();
    _nearbyToastSub?.cancel();
    _browseToastSub?.cancel();
    _pageController.dispose();
    _nearby.dispose();
    _browse.dispose();
    super.dispose();
  }

  Future<void> _selectTab(AppTab tab) async {
    if (_activeTab != tab) {
      setState(() => _activeTab = tab);
    }
    if (_pageController.hasClients &&
        _pageController.page?.round() != tab.index) {
      _programmaticTargetPage = tab.index;
      try {
        await _pageController.animateToPage(
          tab.index,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      } finally {
        if (_programmaticTargetPage == tab.index) {
          _programmaticTargetPage = null;
        }
      }
    }
  }

  void _onMobilePageChanged(int index) {
    if (_programmaticTargetPage != null && index != _programmaticTargetPage) {
      return;
    }
    _programmaticTargetPage = null;
    final nextTab = AppTab.values[index];
    if (_activeTab != nextTab) {
      setState(() => _activeTab = nextTab);
    }
  }

  Future<void> _onCenterSendAction() async {
    if (_activeTab != AppTab.nearby && _nearby.selectedFiles.isNotEmpty) {
      await _selectTab(AppTab.nearby);
      return;
    }
    await _selectTab(AppTab.nearby);
    if (!_nearby.isSending && !_nearby.isConnecting) {
      await _nearby.pickFiles(append: true);
    }
  }

  String _deviceLabel() {
    if (kIsWeb) return 'This device';
    if (Platform.isMacOS) return 'This Mac';
    if (Platform.isWindows) return 'This PC';
    if (Platform.isLinux) return 'This Linux';
    if (Platform.isIOS) return 'This iPhone';
    if (Platform.isAndroid) return 'This phone';
    return 'This device';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    return DropTarget(
      onDragEntered: (_) => setState(() => _isWindowDragging = true),
      onDragExited: (_) => setState(() => _isWindowDragging = false),
      onDragDone: (detail) {
        setState(() => _isWindowDragging = false);
        final paths = detail.files
            .map((f) => f.path)
            .where((p) => p.isNotEmpty)
            .toList();
        if (paths.isNotEmpty) {
          SharedContentService().emitFiles(paths);
          _selectTab(AppTab.nearby);
          _nearby.loadFilesFromPaths(paths, append: true);
          showSpeedShareToast(context, 'Added to your send list');
        }
      },
      child: Stack(
        children: [
          Scaffold(
            backgroundColor: c.bg,
            body: ListenableBuilder(
              listenable: Listenable.merge([
                _settings,
                _history,
                _nearby,
                _browse,
              ]),
              builder: (context, _) {
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final isDesktop = constraints.maxWidth >= 720;
                    if (_lastIsDesktop == true &&
                        !isDesktop &&
                        _activeTab != AppTab.nearby) {
                      final targetIndex = _activeTab.index;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted &&
                            _pageController.hasClients &&
                            _pageController.page?.round() != targetIndex) {
                          _pageController.jumpToPage(targetIndex);
                        }
                      });
                    }
                    _lastIsDesktop = isDesktop;

                    if (isDesktop) {
                      final page = _buildPage(
                        _activeTab,
                        isDesktopShell: true,
                      );
                      return Row(
                        children: [
                          _buildDesktopSidebar(context),
                          Expanded(
                            child: Column(
                              children: [
                                Expanded(child: page),
                                AudioMiniPlayerBar(
                                  engine: _browse,
                                  horizontalPadding: 28,
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    }

                    final mq = MediaQuery.of(context);
                    final hasAudio = _browse.currentAudioItem != null;
                    final bottomBarClearance =
                        62.0 + mq.padding.bottom + (hasAudio ? 68.0 : 0.0);

                    // Mobile / compact layout: overlay notched bar + mini player cleanly over PageView
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: MediaQuery(
                            data: mq.copyWith(
                              padding: mq.padding.copyWith(
                                bottom: mq.padding.bottom + bottomBarClearance,
                              ),
                            ),
                            child: SafeArea(
                              bottom: false,
                              child: PageView(
                                controller: _pageController,
                                onPageChanged: _onMobilePageChanged,
                                children: [
                                  _buildPage(
                                    AppTab.nearby,
                                    isDesktopShell: false,
                                  ),
                                  _buildPage(
                                    AppTab.activity,
                                    isDesktopShell: false,
                                  ),
                                  _buildPage(
                                    AppTab.browse,
                                    isDesktopShell: false,
                                  ),
                                  _buildPage(
                                    AppTab.settings,
                                    isDesktopShell: false,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (hasAudio)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: AudioMiniPlayerBar(
                                    engine: _browse,
                                    horizontalPadding: 16,
                                  ),
                                ),
                              _buildMobileBottomTabs(context),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          if (_showTour)
            AppTourOverlay(
              targets: _tourTargets,
              onStepTabChanged: (tabIdx) {
                if (tabIdx >= 0 && tabIdx < AppTab.values.length) {
                  _selectTab(AppTab.values[tabIdx]);
                }
              },
              onRadarScanDemo: () => _nearby.startScanning(clearExisting: false),
              onComplete: _completeTour,
            ),
          if (_isWindowDragging) _buildDragOverlay(context),
        ],
      ),
    );
  }

  Widget _buildPage(AppTab tab, {required bool isDesktopShell}) {
    switch (tab) {
      case AppTab.nearby:
        return NearbyScreen(
          engine: _nearby,
          settings: _settings,
          isDesktopShell: isDesktopShell,
          onOpenActivity: () => _selectTab(AppTab.activity),
          radarKey: _tourTargets.radarKey,
          sendDockKey: _tourTargets.sendDockKey,
          webShareKey: _tourTargets.webShareKey,
        );
      case AppTab.activity:
        return ActivityScreen(
          history: _history,
          nearbyEngine: _nearby,
          settings: _settings,
          isDesktopShell: isDesktopShell,
          filterBarKey: _tourTargets.activityFilterKey,
        );
      case AppTab.browse:
        return BrowseScreen(
          engine: _browse,
          settings: _settings,
          isDesktopShell: isDesktopShell,
          shareHeaderKey: _tourTargets.browseShareKey,
        );
      case AppTab.settings:
        return SettingsScreenView(
          settings: _settings,
          isDesktopShell: isDesktopShell,
          onReplayTour: _replayTour,
        );
    }
  }

  Widget _buildDesktopSidebar(BuildContext context) {
    final c = context.ss;
    const items = [
      (AppTab.nearby, 'Nearby', Icons.wifi_tethering_rounded),
      (AppTab.activity, 'Activity', Icons.swap_horiz_rounded),
      (AppTab.browse, 'Browse', Icons.folder_outlined),
      (AppTab.settings, 'Settings', Icons.settings_outlined),
    ];

    return Container(
      width: 212,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(right: BorderSide(color: c.line, width: 1)),
      ),
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: Image.asset(
                    'assets/icon.png',
                    width: 22,
                    height: 22,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        Icon(Icons.bolt_rounded, color: c.accent, size: 22),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'SpeedShare',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.35,
                      color: c.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (final item in items) ...[
            _SidebarNavButton(
              label: item.$2,
              icon: item.$3,
              selected: _activeTab == item.$1,
              onTap: () => _selectTab(item.$1),
            ),
            const SizedBox(height: 4),
          ],
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: c.surface2,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _deviceLabel(),
                  style: TextStyle(fontSize: 12, color: c.muted),
                ),
                const SizedBox(height: 2),
                Text(
                  _settings.deviceName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
                Text(
                  _settings.localIp.isNotEmpty
                      ? _settings.localIp
                      : 'No local network',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: c.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileBottomTabs(BuildContext context) {
    final c = context.ss;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomSafe = MediaQuery.paddingOf(context).bottom;
    const double topProtrusion = 22.0;
    const double barBodyHeight = 62.0;
    const double buttonSize = 52.0;
    final totalHeight = topProtrusion + barBodyHeight + bottomSafe;
    final queuedCount = _nearby.selectedFiles.length;
    final isTransferBusy = _nearby.isSending || _nearby.isConnecting;

    return SizedBox(
      height: totalHeight,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          // Curved notched bar surface + upward soft elevation + top hairline
          Positioned.fill(
            child: CustomPaint(
              painter: _NotchedBottomBarPainter(
                fillColor: c.surface,
                borderColor: c.line,
                shadowColor: isDark
                    ? Colors.black.withValues(alpha: 0.45)
                    : Colors.black.withValues(alpha: 0.10),
                topY: topProtrusion,
                centerButtonCenterY: buttonSize / 2,
                notchRadius: (buttonSize / 2) + 6.0,
              ),
              child: Padding(
                padding: EdgeInsets.only(
                  top: topProtrusion,
                  bottom: bottomSafe,
                  left: 6,
                  right: 6,
                ),
                child: Row(
                  children: [
                    _buildBottomTabItem(
                      context,
                      tab: AppTab.nearby,
                      label: 'Nearby',
                      icon: Icons.wifi_tethering_rounded,
                      activeIcon: Icons.wifi_tethering_rounded,
                    ),
                    _buildBottomTabItem(
                      context,
                      tab: AppTab.activity,
                      label: 'Activity',
                      icon: Icons.swap_horiz_rounded,
                      activeIcon: Icons.swap_horiz_rounded,
                    ),
                    const SizedBox(width: 74),
                    _buildBottomTabItem(
                      context,
                      tab: AppTab.browse,
                      label: 'Browse',
                      icon: Icons.folder_outlined,
                      activeIcon: Icons.folder_rounded,
                    ),
                    _buildBottomTabItem(
                      context,
                      tab: AppTab.settings,
                      label: 'Settings',
                      icon: Icons.settings_outlined,
                      activeIcon: Icons.settings_rounded,
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Center floating action button cradled by the notch
          Positioned(
            top: 0,
            child: Tooltip(
              message: queuedCount > 0 ? 'Send files ($queuedCount)' : 'Send files',
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: buttonSize,
                    height: buttonSize,
                    decoration: BoxDecoration(
                      color: c.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.line, width: 1),
                      boxShadow: [
                        BoxShadow(
                          color: isDark
                              ? Colors.black.withValues(alpha: 0.30)
                              : Colors.black.withValues(alpha: 0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _onCenterSendAction,
                        child: Center(
                          child: Icon(
                            isTransferBusy
                                ? Icons.bolt_rounded
                                : Icons.file_upload_outlined,
                            size: 24,
                            color: isTransferBusy ? c.ok : c.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (queuedCount > 0)
                    Positioned(
                      right: -2,
                      top: -2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: isTransferBusy ? c.ok : c.accent,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: c.surface, width: 1.5),
                        ),
                        child: Text(
                          queuedCount > 99 ? '99+' : '$queuedCount',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomTabItem(
    BuildContext context, {
    required AppTab tab,
    required String label,
    required IconData icon,
    required IconData activeIcon,
  }) {
    final c = context.ss;
    final selected = _activeTab == tab;

    return Expanded(
      child: InkWell(
        onTap: () => _selectTab(tab),
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: double.infinity,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedScale(
                scale: selected ? 1.06 : 1.0,
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOut,
                child: Icon(
                  selected ? activeIcon : icon,
                  size: 22,
                  color: selected ? c.accent : c.muted,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? c.accent : c.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDragOverlay(BuildContext context) {
    final c = context.ss;
    return Positioned.fill(
      child: Material(
        color: c.bg.withValues(alpha: 0.88),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            decoration: BoxDecoration(
              color: c.accentSoft,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: c.accent, width: 2),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.file_upload_outlined, size: 46, color: c.accent),
                  const SizedBox(height: 12),
                  Text(
                    'Drop to add files',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                    Text(
                      'Then pick a device to send them to',
                      style: TextStyle(fontSize: 14, color: c.accent),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarNavButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SidebarNavButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_SidebarNavButton> createState() => _SidebarNavButtonState();
}

class _SidebarNavButtonState extends State<_SidebarNavButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    final bg = widget.selected
        ? c.accentSoft
        : (_hovered ? c.surface2 : Colors.transparent);
    final fg = widget.selected ? c.accent : c.muted;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              children: [
                Icon(widget.icon, size: 19, color: fg),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          widget.selected ? FontWeight.w600 : FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NotchedBottomBarPainter extends CustomPainter {
  final Color fillColor;
  final Color borderColor;
  final Color shadowColor;
  final double topY;
  final double centerButtonCenterY;
  final double notchRadius;

  Path? _lastFillPath;

  _NotchedBottomBarPainter({
    required this.fillColor,
    required this.borderColor,
    required this.shadowColor,
    required this.topY,
    required this.centerButtonCenterY,
    required this.notchRadius,
  });

  (Path fill, Path topContour) _buildPaths(Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    const cornerR = 16.0;
    const s1 = 11.0;
    const s2 = 2.0;

    final a = -(notchRadius + s2);
    final b = topY - centerButtonCenterY;
    final a2b2 = a * a + b * b;
    final r2 = notchRadius * notchRadius;
    final disc = (b * b * r2 * (a2b2 - r2)).clamp(0.0, double.infinity);
    final n2 = math.sqrt(disc);

    final p2x = ((a * r2) - n2) / a2b2;
    final p2y = math.sqrt((r2 - p2x * p2x).clamp(0.0, r2));

    final p0x = (cx + a - s1).clamp(cornerR + 4.0, cx);
    final p1x = cx + a;
    final p2 = Offset(cx + p2x, centerButtonCenterY + p2y);
    final p3 = Offset(cx - p2x, centerButtonCenterY + p2y);
    final p4x = cx - a;
    final p5x = (cx - a + s1).clamp(cx, w - cornerR - 4.0);

    final topContour = Path()
      ..moveTo(0, topY + cornerR)
      ..quadraticBezierTo(0, topY, cornerR, topY)
      ..lineTo(p0x, topY)
      ..quadraticBezierTo(p1x, topY, p2.dx, p2.dy)
      ..arcToPoint(
        p3,
        radius: Radius.circular(notchRadius),
        clockwise: false,
      )
      ..quadraticBezierTo(p4x, topY, p5x, topY)
      ..lineTo(w - cornerR, topY)
      ..quadraticBezierTo(w, topY, w, topY + cornerR);

    final fill = Path.from(topContour)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    return (fill, topContour);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= topY) {
      _lastFillPath = null;
      return;
    }
    final (fillPath, topContour) = _buildPaths(size);
    _lastFillPath = fillPath;

    // Paint the notch contour shadow strictly outside the bar fill so the notch
    // cutout stays completely transparent over scrolling content.
    final outsideClip = Path.combine(
      PathOperation.difference,
      Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height)),
      fillPath,
    );
    canvas.save();
    canvas.clipPath(outsideClip);
    canvas.drawPath(
      topContour,
      Paint()
        ..color = shadowColor
        ..strokeWidth = 4.0
        ..style = PaintingStyle.stroke
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.restore();

    canvas.drawPath(
      fillPath,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );

    canvas.drawPath(
      topContour,
      Paint()
        ..color = borderColor
        ..strokeWidth = 1.0
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool? hitTest(Offset position) => _lastFillPath?.contains(position) ?? false;

  @override
  bool shouldRepaint(covariant _NotchedBottomBarPainter oldDelegate) {
    return oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.shadowColor != shadowColor ||
        oldDelegate.topY != topY ||
        oldDelegate.centerButtonCenterY != centerButtonCenterY ||
        oldDelegate.notchRadius != notchRadius;
  }
}
