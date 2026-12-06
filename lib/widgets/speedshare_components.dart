import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';

/// Shared formatting and icon mapping utilities across all SpeedShare screens.
class SsFormatters {
  SsFormatters._();

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  static String formatSpeed(double bps) {
    if (bps <= 0) return '';
    if (bps < 1024) return '${bps.toStringAsFixed(0)} B/s';
    if (bps < 1024 * 1024) return '${(bps / 1024).toStringAsFixed(1)} KB/s';
    if (bps < 1024 * 1024 * 1024) {
      return '${(bps / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    return '${(bps / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB/s';
  }

  static String formatEta(int seconds) {
    if (seconds <= 0) return '';
    if (seconds < 60) return '${seconds}s left';
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '${m}m ${s}s left';
  }

  static String formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  static String formatRelativeTime(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${time.day}/${time.month}/${time.year}';
  }

  static IconData getDeviceIcon(String deviceName) {
    final lower = deviceName.toLowerCase();
    if (lower.contains('phone') ||
        lower.contains('mobile') ||
        lower.contains('android') ||
        lower.contains('iphone') ||
        lower.contains('pixel') ||
        lower.contains('samsung') ||
        lower.contains('oneplus') ||
        lower.contains('redmi') ||
        lower.contains('xiaomi') ||
        lower.contains('oppo') ||
        lower.contains('vivo')) {
      return Icons.smartphone_rounded;
    } else if (lower.contains('tablet') ||
        lower.contains('pad') ||
        lower.contains('ipad')) {
      return Icons.tablet_mac_rounded;
    } else if (lower.contains('mac') || lower.contains('macbook')) {
      return Icons.laptop_mac_rounded;
    } else if (lower.contains('laptop') || lower.contains('notebook')) {
      return Icons.laptop_rounded;
    }
    return Icons.desktop_windows_rounded;
  }

  static bool isImageName(String name, [String? mime]) {
    final l = name.toLowerCase();
    if (mime != null && mime.startsWith('image/')) return true;
    return l.endsWith('.jpg') ||
        l.endsWith('.jpeg') ||
        l.endsWith('.png') ||
        l.endsWith('.gif') ||
        l.endsWith('.webp') ||
        l.endsWith('.bmp') ||
        l.endsWith('.svg') ||
        l.endsWith('.heic');
  }

  static bool isVideoName(String name, [String? mime]) {
    final l = name.toLowerCase();
    if (mime != null && mime.startsWith('video/')) return true;
    return l.endsWith('.mp4') ||
        l.endsWith('.mkv') ||
        l.endsWith('.avi') ||
        l.endsWith('.mov') ||
        l.endsWith('.webm') ||
        l.endsWith('.flv') ||
        l.endsWith('.3gp') ||
        l.endsWith('.m4v') ||
        l.endsWith('.wmv');
  }

  static bool isAudioName(String name, [String? mime]) {
    final l = name.toLowerCase();
    if (mime != null && mime.startsWith('audio/')) return true;
    return l.endsWith('.mp3') ||
        l.endsWith('.wav') ||
        l.endsWith('.aac') ||
        l.endsWith('.flac') ||
        l.endsWith('.ogg') ||
        l.endsWith('.m4a') ||
        l.endsWith('.wma') ||
        l.endsWith('.opus');
  }

  static IconData getFileIcon(String fileName, [String? mime]) {
    if (isImageName(fileName, mime)) return Icons.image_outlined;
    if (isVideoName(fileName, mime)) return Icons.videocam_outlined;
    if (isAudioName(fileName, mime)) return Icons.music_note_rounded;
    final l = fileName.toLowerCase();
    if (l.endsWith('.pdf') || (mime?.contains('pdf') ?? false)) {
      return Icons.picture_as_pdf_outlined;
    }
    if (l.endsWith('.zip') ||
        l.endsWith('.rar') ||
        l.endsWith('.7z') ||
        (mime?.contains('zip') ?? false)) {
      return Icons.folder_zip_outlined;
    }
    if (l.endsWith('.apk') || l.endsWith('.dmg') || l.endsWith('.exe') || l.endsWith('.deb')) {
      return Icons.inventory_2_outlined;
    }
    return Icons.description_outlined;
  }
}

/// Hairline bordered card matching `.card`, `.req`, and `.rx` from the redesign.
class SsCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final Color? borderColor;
  final double borderRadius;

  const SsCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.backgroundColor,
    this.borderColor,
    this.borderRadius = 16,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor ?? c.surface,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: borderColor ?? c.line, width: 1),
      ),
      padding: padding,
      child: child,
    );
  }
}

/// Square rounded icon badge matching `.ico` and `.ico.in`.
class SsIconBox extends StatelessWidget {
  final IconData icon;
  final double size;
  final double iconSize;
  final bool incoming;
  final Color? backgroundColor;
  final Color? iconColor;

  const SsIconBox({
    super.key,
    required this.icon,
    this.size = 38,
    this.iconSize = 19,
    this.incoming = false,
    this.backgroundColor,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor ?? (incoming ? c.okSoft : c.surface2),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        icon,
        size: iconSize,
        color: iconColor ?? (incoming ? c.ok : c.accent),
      ),
    );
  }
}

/// Interactive row card matching `.row`, `.row.sel`, and `button.row:hover`.
class SsRowTile extends StatefulWidget {
  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool selected;
  final Widget? bottom;
  final EdgeInsetsGeometry padding;

  const SsRowTile({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.selected = false,
    this.bottom,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  });

  @override
  State<SsRowTile> createState() => _SsRowTileState();
}

class _SsRowTileState extends State<SsRowTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    final isClickable = widget.onTap != null;
    final bgColor = widget.selected ? c.accentSoft : c.surface;
    final borderColor = (widget.selected || (_hovered && isClickable))
        ? c.accent
        : c.line;

    return MouseRegion(
      cursor: isClickable ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: borderColor, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: widget.padding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    widget.leading,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: c.ink,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (widget.subtitle != null &&
                              widget.subtitle!.isNotEmpty)
                            Text(
                              widget.subtitle!,
                              style: TextStyle(
                                fontSize: 13,
                                color: c.muted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    if (widget.trailing != null) ...[
                      const SizedBox(width: 8),
                      widget.trailing!,
                    ],
                  ],
                ),
                if (widget.bottom != null) ...[
                  const SizedBox(height: 8),
                  widget.bottom!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum SsButtonVariant { secondary, primary, ghost }

/// Button matching `.btn`, `.btn.pri`, `.btn.sm`, and `.btn.ghost`.
class SsButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final SsButtonVariant variant;
  final bool small;
  final bool expand;
  final bool loading;

  const SsButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.variant = SsButtonVariant.secondary,
    this.small = false,
    this.expand = false,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    final disabled = onPressed == null || loading;

    final Color bg;
    final Color fg;
    switch (variant) {
      case SsButtonVariant.primary:
        bg = disabled ? c.surface2 : c.accent;
        fg = disabled ? c.muted : c.onAccent;
      case SsButtonVariant.ghost:
        bg = c.surface2;
        fg = disabled ? c.muted : c.error;
      case SsButtonVariant.secondary:
        bg = c.surface2;
        fg = disabled ? c.muted : c.ink;
    }

    final pad = small
        ? const EdgeInsets.symmetric(horizontal: 11, vertical: 7)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 11);

    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading) ...[
          SizedBox(
            width: 15,
            height: 15,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          ),
          const SizedBox(width: 7),
        ] else if (icon != null) ...[
          Icon(icon, size: small ? 16 : 17, color: fg),
          const SizedBox(width: 7),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: small ? 13 : 14,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ),
      ],
    );

    final btn = Material(
      color: bg,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: disabled ? null : onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Padding(padding: pad, child: content),
      ),
    );

    return expand ? SizedBox(width: double.infinity, child: btn) : btn;
  }
}

/// Circular icon button matching `.ib`.
class SsIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? backgroundColor;
  final Color? color;
  final double size;
  final double iconSize;

  const SsIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.backgroundColor,
    this.color,
    this.size = 34,
    this.iconSize = 18,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    final btn = Material(
      color: backgroundColor ?? Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(
            icon,
            size: iconSize,
            color: color ?? c.muted,
          ),
        ),
      ),
    );
    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: btn);
    }
    return btn;
  }
}

/// Custom pill switch matching `.sw` (46x28 with smooth 150ms transition).
class SsSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  const SsSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    return Semantics(
      toggled: value,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: MouseRegion(
          cursor: onChanged != null
              ? SystemMouseCursors.click
              : MouseCursor.defer,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 46,
            height: 28,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: value ? c.accent : c.surface2,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: value ? c.accent : c.line,
                width: 1,
              ),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 150),
              curve: Curves.easeOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: value ? c.onAccent : c.muted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Segmented control matching `.seg` and `.seg.full`.
class SsSegmentedControl<T> extends StatelessWidget {
  final List<(T value, String label)> items;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool expand;

  const SsSegmentedControl({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: items.map((item) {
          final isSelected = item.$1 == selected;
          final child = GestureDetector(
            onTap: () => onChanged(item.$1),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: isSelected ? c.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.10),
                            blurRadius: 3,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  item.$2,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: isSelected ? c.ink : c.muted,
                  ),
                ),
              ),
            ),
          );
          return expand ? Expanded(child: child) : child;
        }).toList(),
      ),
    );
  }
}

/// Filter pill chip matching `.chip` and `.chip.on`.
class SsPillChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const SsPillChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    return Material(
      color: selected ? c.ink : c.surface,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? c.ink : c.line, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: selected ? c.bg : c.ink,
            ),
          ),
        ),
      ),
    );
  }
}

/// Linear progress track matching `.track` (`height: 8px`, rounded 4px).
class SsProgressTrack extends StatelessWidget {
  final double value;
  final bool success;
  final double height;

  const SsProgressTrack({
    super.key,
    required this.value,
    this.success = false,
    this.height = 8,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    final clamped = value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: Container(
        height: height,
        width: double.infinity,
        color: c.surface2,
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: clamped > 0 ? clamped : 0.0,
            child: Container(
              height: height,
              decoration: BoxDecoration(
                color: success ? c.ok : c.accent,
                borderRadius: BorderRadius.circular(height / 2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// URL pill container matching `.url` (`surface2` bg, tabular numerals).
class SsUrlBox extends StatelessWidget {
  final String text;
  final List<Widget> actions;

  const SsUrlBox({
    super.key,
    required this.text,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: SelectableText(
              text,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: c.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              maxLines: 1,
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// Page header matching `.head` (`h1` 28px + muted subtitle + optional trailing).
class SsPageHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  const SsPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 14),
  });

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 28,
                    height: 1.1,
                    letterSpacing: -0.8,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 13, color: c.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Responsive modal helper: centered `.sheet` dialog on desktop, bottom sheet on mobile.
Future<T?> showSsSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double maxWidth = 440,
}) {
  final width = MediaQuery.of(context).size.width;
  if (width >= 680) {
    return showDialog<T>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: maxWidth,
            maxHeight: MediaQuery.of(ctx).size.height * 0.88,
          ),
          child: builder(ctx),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final c = ctx.ss;
      return SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            left: 12,
            right: 12,
            bottom: math.max(12, MediaQuery.of(ctx).viewInsets.bottom + 12),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.88,
            ),
            child: Material(
              color: c.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: c.line, width: 1),
              ),
              clipBehavior: Clip.antiAlias,
              child: builder(ctx),
            ),
          ),
        ),
      );
    },
  );
}

/// Displays a sleek floating toast matching `.toast` from the redesign.
void showSpeedShareToast(
  BuildContext context,
  String message, {
  bool isError = false,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  if (!context.mounted) return;
  final c = context.ss;
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        message,
        style: TextStyle(
          color: isError ? Colors.white : c.bg,
          fontWeight: FontWeight.w500,
        ),
      ),
      backgroundColor: isError ? c.error : c.ink,
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      duration: Duration(seconds: isError ? 4 : 2),
      action: (actionLabel != null && onAction != null)
          ? SnackBarAction(
              label: actionLabel,
              textColor: isError ? Colors.white : c.accentSoft,
              onPressed: onAction,
            )
          : null,
    ),
  );
}
