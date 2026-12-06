import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';
import 'package:speedsharemob/widgets/speedshare_components.dart';

/// SharedPreferences key storing whether the user has completed or skipped the first-run tour.
const String kOnboardingCompletedKey = 'onboarding_completed_v1';

/// Holds GlobalKeys for real UI widgets highlighted during the interactive tour.
class AppTourTargets {
  final GlobalKey radarKey = GlobalKey();
  final GlobalKey sendDockKey = GlobalKey();
  final GlobalKey webShareKey = GlobalKey();
  final GlobalKey activityFilterKey = GlobalKey();
  final GlobalKey browseShareKey = GlobalKey();
}

class _SpotlightStep {
  final int tabIndex;
  final GlobalKey targetKey;
  final String badge;
  final IconData icon;
  final String title;
  final String description;
  final double scrollAlignment;
  final String? actionLabel;
  final VoidCallback? onActionTap;

  const _SpotlightStep({
    required this.tabIndex,
    required this.targetKey,
    required this.badge,
    required this.icon,
    required this.title,
    required this.description,
    this.scrollAlignment = 0.25,
    this.actionLabel,
    this.onActionTap,
  });
}

/// Interactive spotlight coachmark tour that highlights real UI controls,
/// switches tabs live, scrolls targets into view, and points with a directional caret.
class AppTourOverlay extends StatefulWidget {
  final AppTourTargets targets;
  final ValueChanged<int> onStepTabChanged;
  final VoidCallback? onRadarScanDemo;
  final VoidCallback onComplete;

  const AppTourOverlay({
    super.key,
    required this.targets,
    required this.onStepTabChanged,
    this.onRadarScanDemo,
    required this.onComplete,
  });

  @override
  State<AppTourOverlay> createState() => _AppTourOverlayState();
}

class _AppTourOverlayState extends State<AppTourOverlay>
    with SingleTickerProviderStateMixin {
  final GlobalKey _overlayKey = GlobalKey();
  late final AnimationController _pulseController;

  int _index = 0;
  Rect? _targetRect;
  bool _actionTriggeredThisStep = false;
  Timer? _resolveTimer;

  List<_SpotlightStep> _buildSteps(bool isMobilePlatform) => [
        _SpotlightStep(
          tabIndex: 0,
          targetKey: widget.targets.radarKey,
          badge: 'Nearby Radar',
          icon: Icons.wifi_tethering_rounded,
          title: 'Tap a device to send',
          description:
              'Phones and PCs on the same Wi-Fi or hotspot appear around you. Tap any device on the radar to start transferring.',
          scrollAlignment: 0.1,
          actionLabel: 'Scan now',
          onActionTap: widget.onRadarScanDemo,
        ),
        _SpotlightStep(
          tabIndex: 0,
          targetKey: widget.targets.sendDockKey,
          badge: 'Send Files',
          icon: Icons.upload_file_rounded,
          title: 'Queue photos, videos & docs',
          description:
              'Tap Add files or drag and drop anywhere onto the app. Everything transfers directly over Wi-Fi with no mobile data.',
          scrollAlignment: 0.25,
        ),
        _SpotlightStep(
          tabIndex: 0,
          targetKey: widget.targets.webShareKey,
          badge: 'Any Browser',
          icon: Icons.language_rounded,
          title: 'Two-way browser sharing',
          description:
              'No SpeedShare app on the other Windows PC or phone? Toggle this on for a QR & link—browsers can download AND upload files back.',
          scrollAlignment: 0.65,
        ),
        _SpotlightStep(
          tabIndex: 1,
          targetKey: widget.targets.activityFilterKey,
          badge: 'Activity',
          icon: Icons.swap_horiz_rounded,
          title: 'Track speed, ETA & history',
          description:
              'Filter Sent or Received transfers, watch live progress, and tap completed files to open them or jump to downloads.',
          scrollAlignment: 0.15,
        ),
        _SpotlightStep(
          tabIndex: 2,
          targetKey: widget.targets.browseShareKey,
          badge: 'Browse & Stream',
          icon: Icons.folder_outlined,
          title: 'PIN-protected folders & media',
          description: isMobilePlatform
              ? 'Share folders behind a 4-digit PIN or stream music & video. Tap Finish, then allow local network & storage access on the Home screen.'
              : 'Turn on Share this device to share folders behind a 4-digit PIN, or host audio & video playlists in any browser.',
          scrollAlignment: 0.45,
        ),
      ];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!MediaQuery.of(context).disableAnimations) {
        _pulseController.repeat(reverse: true);
      }
      _resolveCurrentTarget(delayMs: 30);
    });
  }

  @override
  void dispose() {
    _resolveTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  void _goToStep(int next) {
    final isMobilePlatform = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    final steps = _buildSteps(isMobilePlatform);
    final clamped = next.clamp(0, steps.length - 1);
    final oldTab = steps[_index].tabIndex;
    final newTab = steps[clamped].tabIndex;

    setState(() {
      _index = clamped;
      _actionTriggeredThisStep = false;
      if (oldTab != newTab) {
        _targetRect = null;
      }
    });

    if (oldTab != newTab) {
      widget.onStepTabChanged(newTab);
      _resolveCurrentTarget(delayMs: 280);
    } else {
      _resolveCurrentTarget(delayMs: 24);
    }
  }

  void _resolveCurrentTarget({required int delayMs}) {
    _resolveTimer?.cancel();
    _resolveTimer = Timer(Duration(milliseconds: delayMs), () async {
      if (!mounted) return;
      final isMobilePlatform = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
      final steps = _buildSteps(isMobilePlatform);
      final step = steps[_index];

      var targetCtx = step.targetKey.currentContext;
      if (targetCtx != null) {
        try {
          await Scrollable.ensureVisible(
            targetCtx,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: step.scrollAlignment,
          );
        } catch (_) {}
      }

      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctx = step.targetKey.currentContext;
        final overlayBox =
            _overlayKey.currentContext?.findRenderObject() as RenderBox?;
        final targetBox = ctx?.findRenderObject() as RenderBox?;
        if (overlayBox == null ||
            targetBox == null ||
            !overlayBox.hasSize ||
            !targetBox.hasSize) {
          setState(() => _targetRect = null);
          return;
        }
        final topLeft =
            targetBox.localToGlobal(Offset.zero, ancestor: overlayBox);
        final rawRect = topLeft & targetBox.size;
        final padded = rawRect.inflate(6);
        final maxW = overlayBox.size.width;
        final maxH = overlayBox.size.height;
        final clamped = Rect.fromLTRB(
          padded.left.clamp(6.0, math.max(6.0, maxW - 12.0)),
          padded.top.clamp(6.0, math.max(6.0, maxH - 40.0)),
          padded.right.clamp(12.0, maxW - 6.0),
          padded.bottom.clamp(12.0, maxH - 6.0),
        );
        setState(() => _targetRect = clamped);
      });
    });
  }

  void _triggerStepAction(_SpotlightStep step) {
    step.onActionTap?.call();
    setState(() => _actionTriggeredThisStep = true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final isMobilePlatform = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    final steps = _buildSteps(isMobilePlatform);
    final step = steps[_index];
    final isFirst = _index == 0;
    final isLast = _index == steps.length - 1;

    return Positioned.fill(
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          key: _overlayKey,
          builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          final safeTop = MediaQuery.paddingOf(context).top + 8;
          final safeBottom = MediaQuery.paddingOf(context).bottom + 12;

          final cardWidth = math.min(360.0, w - 24.0);
          final target = _targetRect;

          bool placeBelow = true;
          double cardLeft = (w - cardWidth) / 2;
          double maxCardHeight = h - safeTop - safeBottom;
          double anchorX = w / 2;
          double cardTop = safeTop;
          double? cardBottom;
          bool showArrow = false;

          if (target != null) {
            final availAbove = (target.top - 12 - safeTop).clamp(0.0, h);
            final availBelow = (h - safeBottom - (target.bottom + 12)).clamp(0.0, h);
            const minBubbleHeight = 200.0;

            placeBelow = availBelow >= availAbove;
            anchorX = target.center.dx.clamp(28.0, w - 28.0);
            cardLeft = (anchorX - cardWidth / 2)
                .clamp(12.0, math.max(12.0, w - cardWidth - 12.0));

            if (placeBelow) {
              final maxTop = math.max(safeTop, h - safeBottom - minBubbleHeight);
              cardTop = (target.bottom + 12).clamp(safeTop, maxTop);
              maxCardHeight = (h - safeBottom - cardTop).clamp(140.0, h);
              showArrow = availBelow >= 170;
            } else {
              final maxBot = math.max(safeBottom, h - safeTop - minBubbleHeight);
              cardBottom = (h - target.top + 12).clamp(safeBottom, maxBot);
              maxCardHeight = (h - safeTop - cardBottom).clamp(140.0, h);
              showArrow = availAbove >= 170;
            }
          } else {
            maxCardHeight = (h - safeTop - safeBottom).clamp(180.0, 420.0);
            cardTop = ((h - math.min(240.0, maxCardHeight)) / 2)
                .clamp(safeTop, math.max(safeTop, h - safeBottom - 200.0));
          }

          final tooltipBubble = _buildCoachmarkCard(
            context,
            step: step,
            totalSteps: steps.length,
            isFirst: isFirst,
            isLast: isLast,
            maxHeight: maxCardHeight,
            showTopArrow: showArrow && placeBelow,
            showBottomArrow: showArrow && !placeBelow,
            arrowOffsetX: (anchorX - cardLeft).clamp(24.0, cardWidth - 24.0),
          );

          return Stack(
            children: [
              // Dimmed backdrop with smooth cutout window & glowing accent frame
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: AnimatedBuilder(
                    animation: _pulseController,
                    builder: (context, _) {
                      return CustomPaint(
                        painter: _SpotlightBackdropPainter(
                          targetRect: target,
                          backdropColor: Colors.black.withValues(alpha: 0.62),
                          ringColor: c.accent,
                          pulse: disableAnimations ? 0.35 : _pulseController.value,
                        ),
                      );
                    },
                  ),
                ),
              ),

              // Interactive tap zone right over the spotlighted UI control
              if (target != null)
                Positioned.fromRect(
                  rect: target,
                  child: Tooltip(
                    message: step.onActionTap != null
                        ? 'Try it or tap to continue'
                        : 'Tap to continue',
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () {
                          if (step.onActionTap != null &&
                              !_actionTriggeredThisStep) {
                            _triggerStepAction(step);
                          } else if (isLast) {
                            widget.onComplete();
                          } else {
                            _goToStep(_index + 1);
                          }
                        },
                      ),
                    ),
                  ),
                ),

              // Anchored directional coachmark bubble
              if (cardBottom != null)
                Positioned(
                  left: cardLeft,
                  bottom: cardBottom,
                  width: cardWidth,
                  child: tooltipBubble,
                )
              else
                Positioned(
                  left: cardLeft,
                  top: cardTop,
                  width: cardWidth,
                  child: tooltipBubble,
                ),
            ],
          );
        },
        ),
      ),
    );
  }

  Widget _buildCoachmarkCard(
    BuildContext context, {
    required _SpotlightStep step,
    required int totalSteps,
    required bool isFirst,
    required bool isLast,
    required double maxHeight,
    required bool showTopArrow,
    required bool showBottomArrow,
    required double arrowOffsetX,
  }) {
    final c = context.ss;
    const arrowHeight = 9.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTopArrow)
          SizedBox(
            height: arrowHeight,
            child: CustomPaint(
              painter: _ArrowCaretPainter(
                offsetX: arrowOffsetX,
                pointUp: true,
                fillColor: c.surface,
                borderColor: c.line,
              ),
            ),
          ),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: (maxHeight - ((showTopArrow || showBottomArrow) ? arrowHeight : 0))
                .clamp(140.0, 500.0),
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.line, width: 1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.24),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: c.accentSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${_index + 1} of $totalSteps · ${step.badge}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: c.accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: widget.onComplete,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(44, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Skip',
                        style: TextStyle(
                          color: c.muted,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            SsIconBox(
                              icon: step.icon,
                              size: 34,
                              iconSize: 17,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                step.title,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                  color: c.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          step.description,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.38,
                            color: c.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Progress dots
                Row(
                  children: [
                    for (int i = 0; i < totalSteps; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        margin: const EdgeInsets.only(right: 4),
                        width: i == _index ? 16 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: i == _index ? c.accent : c.line,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (!isFirst) ...[
                      SsButton(
                        label: 'Back',
                        variant: SsButtonVariant.ghost,
                        small: true,
                        onPressed: () => _goToStep(_index - 1),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (step.actionLabel != null && step.onActionTap != null) ...[
                      SsButton(
                        label: _actionTriggeredThisStep
                            ? 'Scanning…'
                            : step.actionLabel!,
                        icon: Icons.radar_rounded,
                        small: true,
                        onPressed: _actionTriggeredThisStep
                            ? null
                            : () => _triggerStepAction(step),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: SsButton(
                        label: isLast ? 'Finish' : 'Next',
                        variant: SsButtonVariant.primary,
                        small: true,
                        onPressed: isLast
                            ? widget.onComplete
                            : () => _goToStep(_index + 1),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (showBottomArrow)
          SizedBox(
            height: arrowHeight,
            child: CustomPaint(
              painter: _ArrowCaretPainter(
                offsetX: arrowOffsetX,
                pointUp: false,
                fillColor: c.surface,
                borderColor: c.line,
              ),
            ),
          ),
      ],
    );
  }
}

class _SpotlightBackdropPainter extends CustomPainter {
  final Rect? targetRect;
  final Color backdropColor;
  final Color ringColor;
  final double pulse;

  const _SpotlightBackdropPainter({
    required this.targetRect,
    required this.backdropColor,
    required this.ringColor,
    required this.pulse,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    if (targetRect == null) {
      canvas.drawPath(full, Paint()..color = backdropColor);
      return;
    }

    final cutoutRRect = RRect.fromRectAndRadius(
      targetRect!,
      const Radius.circular(14),
    );
    final hole = Path()..addRRect(cutoutRRect);
    final dimmed = Path.combine(PathOperation.difference, full, hole);
    canvas.drawPath(dimmed, Paint()..color = backdropColor);

    // Subtle animated outer halo
    final haloRRect = RRect.fromRectAndRadius(
      targetRect!.inflate(2 + pulse * 5),
      const Radius.circular(16),
    );
    canvas.drawRRect(
      haloRRect,
      Paint()
        ..color = ringColor.withValues(alpha: (0.42 - pulse * 0.25).clamp(0.1, 0.5))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    // Crisp focus ring hugging target
    canvas.drawRRect(
      cutoutRRect,
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _SpotlightBackdropPainter oldDelegate) {
    return oldDelegate.targetRect != targetRect ||
        oldDelegate.backdropColor != backdropColor ||
        oldDelegate.ringColor != ringColor ||
        oldDelegate.pulse != pulse;
  }
}

class _ArrowCaretPainter extends CustomPainter {
  final double offsetX;
  final bool pointUp;
  final Color fillColor;
  final Color borderColor;

  const _ArrowCaretPainter({
    required this.offsetX,
    required this.pointUp,
    required this.fillColor,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const halfWidth = 8.0;
    final x = offsetX.clamp(halfWidth + 4, size.width - halfWidth - 4);
    final path = Path();
    if (pointUp) {
      path
        ..moveTo(x - halfWidth, size.height)
        ..lineTo(x, 0)
        ..lineTo(x + halfWidth, size.height)
        ..close();
    } else {
      path
        ..moveTo(x - halfWidth, 0)
        ..lineTo(x, size.height)
        ..lineTo(x + halfWidth, 0)
        ..close();
    }
    canvas.drawPath(path, Paint()..color = fillColor);

    final border = Path();
    if (pointUp) {
      border
        ..moveTo(x - halfWidth, size.height)
        ..lineTo(x, 0)
        ..lineTo(x + halfWidth, size.height);
    } else {
      border
        ..moveTo(x - halfWidth, 0)
        ..lineTo(x, size.height)
        ..lineTo(x + halfWidth, 0);
    }
    canvas.drawPath(
      border,
      Paint()
        ..color = borderColor
        ..strokeWidth = 1.0
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _ArrowCaretPainter oldDelegate) {
    return oldDelegate.offsetX != offsetX ||
        oldDelegate.pointUp != pointUp ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.borderColor != borderColor;
  }
}
