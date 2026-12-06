import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:speedsharemob/services/nearby_engine.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';
import 'package:speedsharemob/widgets/speedshare_components.dart';

/// Animated concentric nearby-device radar matching `.radar` in the redesign.
class NearbyRadarWidget extends StatefulWidget {
  final List<ReceiverDeviceItem> devices;
  final int selectedIndex;
  final bool isScanning;
  final bool isVisible;
  final bool hasFilesToSend;
  final ValueChanged<int> onDeviceTap;
  final VoidCallback onScanTap;

  const NearbyRadarWidget({
    super.key,
    required this.devices,
    required this.selectedIndex,
    required this.isScanning,
    required this.isVisible,
    required this.hasFilesToSend,
    required this.onDeviceTap,
    required this.onScanTap,
  });

  @override
  State<NearbyRadarWidget> createState() => _NearbyRadarWidgetState();
}

class _NearbyRadarWidgetState extends State<NearbyRadarWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _pingController;

  static const List<(double r, double angle)> _slots = [
    (0.42, -0.7),
    (0.64, 2.35),
    (0.84, 0.78),
    (0.56, -2.35),
    (0.76, -1.55),
    (0.70, 1.55),
  ];

  @override
  void initState() {
    super.initState();
    _pingController = AnimationController(
      duration: const Duration(milliseconds: 3400),
      vsync: this,
    );
    if (widget.isVisible || widget.isScanning) {
      _pingController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant NearbyRadarWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shouldAnimate = widget.isVisible || widget.isScanning;
    if (shouldAnimate && !_pingController.isAnimating) {
      _pingController.repeat();
    } else if (!shouldAnimate && _pingController.isAnimating) {
      _pingController.stop();
    }
  }

  @override
  void dispose() {
    _pingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final visibleDevices = widget.devices.take(_slots.length).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: AspectRatio(
          aspectRatio: 1,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest.shortestSide;
              final center = size / 2;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Rings + animated ping painter
                  Positioned.fill(
                    child: AnimatedBuilder(
                      animation: _pingController,
                      builder: (context, _) {
                        return CustomPaint(
                          painter: _RadarPainter(
                            lineColor: c.line,
                            accentColor: c.accent,
                            progress: disableAnimations ? 0.0 : _pingController.value,
                            animatePing:
                                !disableAnimations && (widget.isVisible || widget.isScanning),
                          ),
                        );
                      },
                    ),
                  ),

                  // Center "You" dot
                  Positioned(
                    left: center - 14,
                    top: center - 14,
                    child: Tooltip(
                      message: 'You',
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: c.accentSoft,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Container(
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              color: c.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Discovered device nodes positioned around the rings
                  for (int i = 0; i < visibleDevices.length; i++)
                    _buildDeviceNode(
                      context,
                      device: visibleDevices[i],
                      index: i,
                      size: size,
                    ),

                  // Top-right scan / refresh action
                  Positioned(
                    right: 4,
                    top: 4,
                    child: SsButton(
                      label: widget.isScanning ? 'Scanning' : 'Scan',
                      icon: widget.isScanning
                          ? Icons.radar_rounded
                          : Icons.refresh_rounded,
                      small: true,
                      onPressed: widget.isScanning ? null : widget.onScanTap,
                    ),
                  ),

                  // Subtle empty hint near bottom inside radar if no devices yet
                  if (visibleDevices.isEmpty)
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: size * 0.14,
                      child: Text(
                        widget.isScanning
                            ? 'Looking for nearby devices…'
                            : 'No nearby devices found yet',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: c.muted,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDeviceNode(
    BuildContext context, {
    required ReceiverDeviceItem device,
    required int index,
    required double size,
  }) {
    final c = context.ss;
    final slot = _slots[index];
    final radius = size * 0.45 * slot.$1;
    final cx = size / 2 + radius * math.cos(slot.$2);
    final cy = size / 2 + radius * math.sin(slot.$2);
    final isSelected = widget.selectedIndex == index;

    return Positioned(
      left: cx - 50,
      top: cy - 24,
      width: 100,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: isSelected ? c.accentSoft : c.surface,
            shape: CircleBorder(
              side: BorderSide(
                color: isSelected ? c.accent : c.line,
                width: 1.5,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => widget.onDeviceTap(index),
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  SsFormatters.getDeviceIcon(device.name),
                  size: 21,
                  color: isSelected ? c.accent : c.ink,
                ),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: c.bg.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              device.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color: isSelected ? c.accent : c.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  final Color lineColor;
  final Color accentColor;
  final double progress;
  final bool animatePing;

  _RadarPainter({
    required this.lineColor,
    required this.accentColor,
    required this.progress,
    required this.animatePing,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.shortestSide / 2;

    final ringPaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (final factor in const [1.0, 0.68, 0.36]) {
      canvas.drawCircle(center, maxR * factor, ringPaint);
    }

    if (animatePing) {
      final scale = 0.08 + (0.92 * progress);
      final alpha = (1.0 - progress) * 0.45;
      final pingPaint = Paint()
        ..color = accentColor.withValues(alpha: alpha.clamp(0.0, 1.0))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawCircle(center, maxR * scale, pingPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.animatePing != animatePing;
  }
}
