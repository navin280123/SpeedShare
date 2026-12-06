import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_file/open_file.dart';
import 'package:speedsharemob/services/nearby_engine.dart';
import 'package:speedsharemob/services/settings_controller.dart';
import 'package:speedsharemob/services/transfer_history_service.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';
import 'package:speedsharemob/widgets/speedshare_components.dart';

enum ActivityFilter { all, sent, received }

class ActivityScreen extends StatefulWidget {
  final TransferHistoryService history;
  final NearbyEngine nearbyEngine;
  final SettingsController settings;
  final VoidCallback? onOpenSettings;
  final bool isDesktopShell;
  final Key? filterBarKey;

  const ActivityScreen({
    super.key,
    required this.history,
    required this.nearbyEngine,
    required this.settings,
    this.onOpenSettings,
    required this.isDesktopShell,
    this.filterBarKey,
  });

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  ActivityFilter _filter = ActivityFilter.all;

  Future<void> _openEntry(TransferHistoryEntry entry) async {
    if (entry.path.isEmpty) {
      showSpeedShareToast(context, 'File path unavailable', isError: true);
      return;
    }
    if (!await File(entry.path).exists()) {
      if (mounted) {
        showSpeedShareToast(
          context,
          '${entry.name} is no longer at that location',
          isError: true,
        );
      }
      return;
    }
    try {
      final result = await OpenFile.open(entry.path);
      if (result.type != ResultType.done && mounted) {
        showSpeedShareToast(
          context,
          'Could not open ${entry.name}: ${result.message}',
          isError: true,
        );
      }
    } catch (e) {
      if (mounted) {
        showSpeedShareToast(context, 'Error opening file: $e', isError: true);
      }
    }
  }

  Future<void> _openDownloadsFolder() async {
    final path = widget.nearbyEngine.downloadDirectoryPath.isNotEmpty
        ? widget.nearbyEngine.downloadDirectoryPath
        : widget.settings.downloadPath;
    try {
      final dir = Directory(path);
      if (!dir.existsSync()) await dir.create(recursive: true);

      if (Platform.isWindows) {
        await Process.run('explorer.exe', [path]);
      } else if (Platform.isMacOS) {
        await Process.run('open', [path]);
      } else if (Platform.isLinux) {
        await Process.run('xdg-open', [path]);
      } else {
        final res = await OpenFile.open(path);
        if (!mounted) return;
        if (res.type != ResultType.done) {
          await Clipboard.setData(ClipboardData(text: path));
          if (mounted) {
            showSpeedShareToast(context, 'Folder path copied: $path');
          }
        }
      }
    } catch (e) {
      if (mounted) {
        showSpeedShareToast(context, 'Could not open folder: $e', isError: true);
      }
    }
  }

  Future<void> _confirmClearHistory() async {
    final c = context.ss;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear transfer history?'),
        content: Text(
          'This removes the list of past transfers from SpeedShare. Your saved files stay on disk.',
          style: TextStyle(color: c.muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: c.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.history.clearHistory();
      if (mounted) showSpeedShareToast(context, 'History cleared');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    final entries = widget.history.saveHistoryEnabled
        ? widget.history.entries.where((e) {
            if (_filter == ActivityFilter.sent) {
              return e.direction == TransferDirection.outgoing;
            }
            if (_filter == ActivityFilter.received) {
              return e.direction == TransferDirection.incoming;
            }
            return true;
          }).toList()
        : <TransferHistoryEntry>[];

    final headerPadding = widget.isDesktopShell
        ? const EdgeInsets.fromLTRB(28, 22, 28, 14)
        : const EdgeInsets.fromLTRB(20, 12, 20, 14);
    final bodyPadding = widget.isDesktopShell
        ? const EdgeInsets.fromLTRB(28, 0, 28, 24)
        : EdgeInsets.fromLTRB(
            16,
            0,
            16,
            16 + MediaQuery.paddingOf(context).bottom,
          );

    final showActiveRx = widget.nearbyEngine.rxFileName.isNotEmpty &&
        _filter != ActivityFilter.sent;
    final showActiveTx =
        widget.nearbyEngine.isSending && _filter != ActivityFilter.received;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SsPageHeader(
          title: 'Activity',
          subtitle: 'Everything you’ve sent and received',
          padding: headerPadding,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SsIconButton(
                icon: Icons.folder_open_rounded,
                tooltip: 'Open downloads folder',
                backgroundColor: c.surface2,
                color: c.ink,
                size: 36,
                onPressed: _openDownloadsFolder,
              ),
              if (widget.history.entries.isNotEmpty) ...[
                const SizedBox(width: 6),
                SsIconButton(
                  icon: Icons.delete_sweep_outlined,
                  tooltip: 'Clear history',
                  backgroundColor: c.surface2,
                  color: c.muted,
                  size: 36,
                  onPressed: _confirmClearHistory,
                ),
              ],
              if (!widget.isDesktopShell && widget.onOpenSettings != null) ...[
                const SizedBox(width: 6),
                SsIconButton(
                  icon: Icons.settings_outlined,
                  tooltip: 'Settings',
                  backgroundColor: c.surface2,
                  color: c.ink,
                  size: 38,
                  iconSize: 20,
                  onPressed: widget.onOpenSettings,
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: c.accent,
            onRefresh: () => widget.history.refreshFromDisk(
              widget.nearbyEngine.downloadDirectoryPath,
            ),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: bodyPadding,
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      KeyedSubtree(
                        key: widget.filterBarKey,
                        child: SsSegmentedControl<ActivityFilter>(
                          items: const [
                            (ActivityFilter.all, 'All'),
                            (ActivityFilter.sent, 'Sent'),
                            (ActivityFilter.received, 'Received'),
                          ],
                          selected: _filter,
                          onChanged: (val) => setState(() => _filter = val),
                        ),
                      ),
                      const SizedBox(height: 12),

                      if (showActiveRx) ...[
                        _buildLiveRxRow(context),
                        const SizedBox(height: 10),
                      ],
                      if (showActiveTx) ...[
                        _buildLiveTxRow(context),
                        const SizedBox(height: 10),
                      ],

                      if (entries.isEmpty && !showActiveRx && !showActiveTx)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 42,
                            horizontal: 16,
                          ),
                          child: Text(
                            widget.history.saveHistoryEnabled
                                ? 'Nothing here yet. Files you ${_filter == ActivityFilter.sent ? "send" : _filter == ActivityFilter.received ? "receive" : "send or receive"} will show up here.'
                                : 'History is off. Turn on Save transfer history in Settings.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 14, color: c.muted),
                          ),
                        )
                      else
                        for (int i = 0; i < entries.length; i++) ...[
                          _buildHistoryRow(context, entries[i]),
                          if (i < entries.length - 1) const SizedBox(height: 10),
                        ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLiveRxRow(BuildContext context) {
    final c = context.ss;
    final engine = widget.nearbyEngine;
    final pct = (engine.rxProgress * 100).clamp(0, 100).toStringAsFixed(0);
    return SsRowTile(
      leading: const SsIconBox(
        icon: Icons.south_rounded,
        incoming: true,
      ),
      title: 'Receiving ${engine.rxFileName}',
      subtitle: engine.rxSenderName.isNotEmpty
          ? 'From ${engine.rxSenderName}'
          : 'Receiving now',
      trailing: Text(
        '$pct%',
        style: TextStyle(fontWeight: FontWeight.w600, color: c.ink),
      ),
      bottom: SsProgressTrack(value: engine.rxProgress, success: true),
    );
  }

  Widget _buildLiveTxRow(BuildContext context) {
    final c = context.ss;
    final engine = widget.nearbyEngine;
    final pct = (engine.txProgress * 100).clamp(0, 100).toStringAsFixed(0);
    return SsRowTile(
      leading: const SsIconBox(icon: Icons.north_rounded),
      title: 'Sending ${engine.selectedFiles.length} file${engine.selectedFiles.length > 1 ? 's' : ''}',
      subtitle: 'To ${engine.txReceiverName ?? 'device'}',
      trailing: Text(
        '$pct%',
        style: TextStyle(fontWeight: FontWeight.w600, color: c.ink),
      ),
      bottom: SsProgressTrack(value: engine.txProgress),
    );
  }

  Widget _buildHistoryRow(BuildContext context, TransferHistoryEntry entry) {
    final c = context.ss;
    final isIncoming = entry.direction == TransferDirection.incoming;
    return SsRowTile(
      leading: SsIconBox(
        icon: isIncoming ? Icons.south_rounded : Icons.north_rounded,
        incoming: isIncoming,
      ),
      title: entry.name,
      subtitle:
          '${isIncoming ? 'From' : 'To'} ${entry.peerName} · ${SsFormatters.formatRelativeTime(entry.timestamp)}',
      trailing: Text(
        SsFormatters.formatBytes(entry.size),
        style: TextStyle(fontSize: 13, color: c.muted),
      ),
      onTap: () => _openEntry(entry),
    );
  }
}
