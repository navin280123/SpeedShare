import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_file/open_file.dart';
import 'package:speedsharemob/DeviceAccessGuideModal.dart';
import 'package:speedsharemob/NetworkSettingsHelper.dart';
import 'package:speedsharemob/NetworkStatusWidget.dart';
import 'package:speedsharemob/services/nearby_engine.dart';
import 'package:speedsharemob/services/settings_controller.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';
import 'package:speedsharemob/widgets/nearby_radar.dart';
import 'package:speedsharemob/widgets/speedshare_components.dart';

class NearbyScreen extends StatefulWidget {
  final NearbyEngine engine;
  final SettingsController settings;
  final VoidCallback onOpenActivity;
  final VoidCallback? onOpenSettings;
  final bool isDesktopShell;
  final Key? radarKey;
  final Key? sendDockKey;
  final Key? webShareKey;

  const NearbyScreen({
    super.key,
    required this.engine,
    required this.settings,
    required this.onOpenActivity,
    this.onOpenSettings,
    required this.isDesktopShell,
    this.radarKey,
    this.sendDockKey,
    this.webShareKey,
  });

  @override
  State<NearbyScreen> createState() => _NearbyScreenState();
}

class _NearbyScreenState extends State<NearbyScreen> {
  final TextEditingController _ipController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  String _deviceSearch = '';
  bool _isConnectingManual = false;

  @override
  void dispose() {
    _ipController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onRadarDeviceTap(int index) {
    final engine = widget.engine;
    if (index < 0 || index >= engine.availableReceivers.length) return;
    if (engine.isSending || engine.isConnecting) {
      showSpeedShareToast(context, 'Wait for the current transfer to finish');
      return;
    }
    engine.selectReceiver(index);
    if (engine.selectedFiles.isEmpty) {
      showSpeedShareToast(context, 'Add files first, then tap a device');
    } else {
      final target = engine.availableReceivers[index];
      engine.connectAndSend(target.ip, target.name);
    }
  }

  Future<void> _onToggleWebShare(bool enable) async {
    final engine = widget.engine;
    if (!enable) {
      await engine.stopWebShare();
      return;
    }
    final ok = await engine.startWebShare();
    if (ok && mounted) {
      _openWebShareQr();
    }
  }

  void _openWebShareQr() {
    DeviceAccessGuideModal.show(
      context,
      url: widget.engine.webShareUrl,
      title: 'Open in a browser',
      subtitle: 'Send files to or download files from any browser',
      icon: Icons.language_rounded,
    );
  }

  Future<void> _connectByIp() async {
    if (_isConnectingManual) return;
    setState(() => _isConnectingManual = true);
    final ok = await widget.engine.connectManually(_ipController.text);
    if (mounted) {
      setState(() => _isConnectingManual = false);
      if (ok) _ipController.clear();
    }
  }

  void _showHotspotGuide() {
    showSsSheet(
      context: context,
      builder: (ctx) {
        final c = ctx.ss;
        const steps = [
          'Turn on the hotspot on one device.',
          'Connect the other device to it.',
          'Open SpeedShare on both. They find each other automatically.',
        ];
        return SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'No Wi-Fi? Use a hotspot',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                  ),
                  SsIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              for (int i = 0; i < steps.length; i++) ...[
                SsRowTile(
                  leading: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: c.surface2,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: c.accent,
                        ),
                      ),
                    ),
                  ),
                  title: steps[i],
                ),
                if (i < steps.length - 1) const SizedBox(height: 10),
              ],
              const SizedBox(height: 12),
              Text(
                'Hotspot transfers don’t use mobile data.',
                style: TextStyle(fontSize: 13, color: c.muted),
              ),
              const SizedBox(height: 14),
              SsButton(
                label: 'Open hotspot settings',
                variant: SsButtonVariant.primary,
                expand: true,
                onPressed: () {
                  Navigator.of(ctx).pop();
                  NetworkSettingsHelper.openHotspotSettings(context: context);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    final engine = widget.engine;
    final settings = widget.settings;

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

    final subtitle = engine.isListening
        ? 'Visible as ${settings.deviceName}'
        : 'Hidden. Others can’t find you';

    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SsPageHeader(
              title: 'Nearby',
              subtitle: subtitle,
              padding: headerPadding,
              trailing: !widget.isDesktopShell && widget.onOpenSettings != null
                  ? SsIconButton(
                      icon: Icons.settings_outlined,
                      tooltip: 'Settings',
                      backgroundColor: c.surface2,
                      color: c.ink,
                      size: 38,
                      iconSize: 20,
                      onPressed: widget.onOpenSettings,
                    )
                  : null,
            ),
            Expanded(
              child: RefreshIndicator(
                color: c.accent,
                onRefresh: () async {
                  await settings.refreshLocalIp();
                  await engine.startScanning();
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: bodyPadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      NetworkStatusWidget(
                        mode: NetworkWidgetMode.sender,
                        onRetry: () async {
                          await settings.refreshLocalIp();
                          await engine.startScanning();
                        },
                      ),
                      if (engine.rxFileName.isNotEmpty || engine.rxBatchCompleted)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _buildRxBanner(context),
                        ),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final twoCols = constraints.maxWidth >= 780;
                          if (twoCols) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _buildRadarSection(),
                                      const SizedBox(height: 10),
                                      _buildNetworkRow(context),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 28),
                                SizedBox(
                                  width: 360,
                                  child: _buildRightColumn(context),
                                ),
                              ],
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildRadarSection(),
                              const SizedBox(height: 10),
                              _buildNetworkRow(context),
                              const SizedBox(height: 14),
                              _buildRightColumn(context),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),

        // File picking / metadata preparation overlay
        if (engine.isPickingFiles || engine.isPreparingFiles)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.45),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: SsCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 22,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: c.accent),
                        const SizedBox(height: 16),
                        Text(
                          engine.isPreparingFiles
                              ? 'Preparing files…'
                              : 'Processing selection…',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: c.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          engine.isPreparingFiles
                              ? 'Reading file info, please wait'
                              : 'Receiving files from picker',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: c.muted),
                        ),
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

  Widget _buildRadarSection() {
    final engine = widget.engine;
    return KeyedSubtree(
      key: widget.radarKey,
      child: NearbyRadarWidget(
        devices: engine.availableReceivers,
        selectedIndex: engine.selectedReceiverIndex,
        isScanning: engine.isScanning,
        isVisible: engine.isListening,
        hasFilesToSend: engine.selectedFiles.isNotEmpty,
        onDeviceTap: _onRadarDeviceTap,
        onScanTap: () => engine.startScanning(clearExisting: false),
      ),
    );
  }

  Widget _buildNetworkRow(BuildContext context) {
    final c = context.ss;
    final ip = widget.settings.localIp;
    final hasIp = ip.isNotEmpty && ip != 'Not Connected';

    return SsRowTile(
      leading: SsIconBox(
        icon: Icons.wifi_tethering_rounded,
        incoming: hasIp,
        backgroundColor: hasIp ? c.okSoft : c.errorSoft,
        iconColor: hasIp ? c.ok : c.error,
      ),
      title: hasIp ? 'Wi-Fi connected' : 'Waiting for local network',
      subtitle: hasIp
          ? '$ip · port ${widget.settings.port}'
          : 'Connect to Wi-Fi or a mobile hotspot',
      onTap: hasIp
          ? () {
              Clipboard.setData(ClipboardData(text: ip));
              showSpeedShareToast(context, 'IP address copied');
            }
          : null,
      trailing: SsButton(
        label: 'No Wi-Fi?',
        small: true,
        onPressed: _showHotspotGuide,
      ),
    );
  }

  Widget _buildRxBanner(BuildContext context) {
    final c = context.ss;
    final engine = widget.engine;
    final done = engine.rxBatchCompleted && engine.rxFileName.isEmpty;

    if (done) {
      final count = engine.rxCompletedBatchCount;
      final from = engine.rxCompletedFrom;
      return SsCard(
        backgroundColor: c.okSoft,
        borderColor: c.ok,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Received $count file${count == 1 ? '' : 's'}${from.isNotEmpty ? ' from $from' : ''}',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                ),
                Text(
                  '100%',
                  style: TextStyle(fontWeight: FontWeight.w600, color: c.ink),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const SsProgressTrack(value: 1.0, success: true),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Saved to ${engine.downloadDirectoryPath}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: c.muted),
                  ),
                ),
                const SizedBox(width: 8),
                Text('Done', style: TextStyle(fontSize: 13, color: c.muted)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: SsButton(
                    label: 'Dismiss',
                    onPressed: engine.dismissCompletedRx,
                  ),
                ),
                const SizedBox(width: 8),
                if (count == 1 && engine.rxLastSavedPath != null)
                  Expanded(
                    child: SsButton(
                      label: 'Open',
                      variant: SsButtonVariant.primary,
                      onPressed: () {
                        final path = engine.rxLastSavedPath!;
                        engine.dismissCompletedRx();
                        OpenFile.open(path);
                      },
                    ),
                  )
                else
                  Expanded(
                    child: SsButton(
                      label: 'View in Activity',
                      variant: SsButtonVariant.primary,
                      onPressed: () {
                        engine.dismissCompletedRx();
                        widget.onOpenActivity();
                      },
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }

    // Active incoming transfer
    final pct = (engine.rxProgress * 100).clamp(0, 100).toStringAsFixed(0);
    final batchText = engine.rxTotalFilesInBatch > 1
        ? ' · file ${engine.rxCurrentFileInBatch} of ${engine.rxTotalFilesInBatch}'
        : '';
    final speedStr = SsFormatters.formatSpeed(engine.rxSpeedBps);
    final etaStr = SsFormatters.formatEta(engine.rxEtaSeconds);
    final rightMeta = [speedStr, etaStr].where((s) => s.isNotEmpty).join(' · ');

    return SsCard(
      backgroundColor: c.okSoft,
      borderColor: c.ok,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  engine.rxSenderName.isNotEmpty
                      ? 'Receiving from ${engine.rxSenderName}'
                      : 'Receiving file',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w600, color: c.ink),
                ),
              ),
              Text(
                '$pct%',
                style: TextStyle(fontWeight: FontWeight.w600, color: c.ink),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SsProgressTrack(value: engine.rxProgress, success: true),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '${engine.rxFileName}$batchText',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: c.muted),
                ),
              ),
              if (rightMeta.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  rightMeta,
                  style: TextStyle(fontSize: 13, color: c.muted),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          SsButton(
            label: 'Cancel',
            variant: SsButtonVariant.ghost,
            expand: true,
            onPressed: () => engine.cancelActiveReceive(notifySender: true),
          ),
        ],
      ),
    );
  }

  Widget _buildRightColumn(BuildContext context) {
    final c = context.ss;
    final engine = widget.engine;

    final filteredReceivers = _deviceSearch.isEmpty
        ? engine.availableReceivers
        : engine.availableReceivers
            .where((d) =>
                d.name.toLowerCase().contains(_deviceSearch.toLowerCase()) ||
                d.ip.contains(_deviceSearch))
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KeyedSubtree(
          key: widget.sendDockKey,
          child: _buildSendDock(context),
        ),
        const SizedBox(height: 12),

        // Devices header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 2),
              child: Text(
                'Devices',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (engine.isScanning)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: c.accent,
                      ),
                    ),
                  ),
                SsIconButton(
                  icon: Icons.refresh_rounded,
                  tooltip: 'Scan for devices',
                  onPressed: engine.isScanning
                      ? null
                      : () => engine.startScanning(clearExisting: true),
                ),
              ],
            ),
          ],
        ),

        if (engine.availableReceivers.length > 4) ...[
          const SizedBox(height: 6),
          TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _deviceSearch = v),
            decoration: InputDecoration(
              hintText: 'Search devices…',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              suffixIcon: _deviceSearch.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 16),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _deviceSearch = '');
                      },
                    )
                  : null,
            ),
          ),
        ],

        const SizedBox(height: 6),
        if (filteredReceivers.isEmpty)
          SsCard(
            child: Column(
              children: [
                Text(
                  engine.isScanning
                      ? 'Scanning for nearby devices…'
                      : 'No devices found yet',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Make sure SpeedShare is open on the same Wi-Fi or hotspot.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: c.muted),
                ),
              ],
            ),
          )
        else
          for (int i = 0; i < filteredReceivers.length; i++) ...[
            _buildDeviceRow(context, filteredReceivers[i]),
            if (i < filteredReceivers.length - 1) const SizedBox(height: 8),
          ],

        const SizedBox(height: 12),
        KeyedSubtree(
          key: widget.webShareKey,
          child: _buildWebShareCard(context),
        ),
        const SizedBox(height: 12),
        _buildManualIpCard(context),
      ],
    );
  }

  Widget _buildSendDock(BuildContext context) {
    final c = context.ss;
    final engine = widget.engine;
    final files = engine.selectedFiles;

    if (engine.isConnecting || engine.isSending || engine.transferComplete) {
      final done = engine.transferComplete;
      final pct = (engine.txProgress * 100).clamp(0, 100).toStringAsFixed(0);
      final target = engine.txReceiverName ?? 'device';
      final curIdx = engine.currentFileIndex.clamp(
        0,
        files.isEmpty ? 0 : files.length - 1,
      );
      final curName = files.isNotEmpty ? files[curIdx].name : '';
      final speed = SsFormatters.formatSpeed(engine.txSpeedBps);
      final eta = SsFormatters.formatEta(engine.txEtaSeconds);
      final rightStats = [speed, eta].where((s) => s.isNotEmpty).join(' · ');

      return SsCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    done
                        ? 'Sent to $target'
                        : (engine.isConnecting
                            ? 'Connecting to $target…'
                            : 'Sending to $target'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w600, color: c.ink),
                  ),
                ),
                Text(
                  '$pct%',
                  style: TextStyle(fontWeight: FontWeight.w600, color: c.ink),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SsProgressTrack(value: engine.txProgress, success: done),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    done
                        ? '${files.length} file${files.length > 1 ? 's' : ''} · ${SsFormatters.formatBytes(engine.totalFileSize)}'
                        : '$curName · ${curIdx + 1} of ${files.length}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: c.muted),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  done ? 'Done' : rightStats,
                  style: TextStyle(fontSize: 13, color: c.muted),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (done)
              Row(
                children: [
                  Expanded(
                    child: SsButton(
                      label: 'Send again',
                      icon: Icons.send_rounded,
                      onPressed: () {
                        if (engine.txReceiverIp != null) {
                          engine.connectAndSend(
                            engine.txReceiverIp!,
                            engine.txReceiverName,
                          );
                        } else {
                          engine.prepareSendAgain();
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SsButton(
                      label: 'Send more',
                      icon: Icons.add_rounded,
                      variant: SsButtonVariant.primary,
                      onPressed: () async {
                        engine.resetSendState(keepReceiver: true);
                        await engine.pickFiles(append: false);
                      },
                    ),
                  ),
                ],
              )
            else
              SsButton(
                label: 'Cancel',
                variant: SsButtonVariant.ghost,
                expand: true,
                onPressed: () => engine.cancelSend(notifyReceiver: true),
              ),
          ],
        ),
      );
    }

    // Idle or queued files state
    final selIdx = engine.selectedReceiverIndex;
    final hasValidSel =
        selIdx >= 0 && selIdx < engine.availableReceivers.length;
    final selectedDevice =
        hasValidSel ? engine.availableReceivers[selIdx] : null;

    return SsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (files.isEmpty) ...[
            Text(
              'Send files',
              style: TextStyle(fontWeight: FontWeight.w600, color: c.ink),
            ),
            const SizedBox(height: 4),
            Text(
              'Add files, then tap a device to send them.',
              style: TextStyle(fontSize: 13, color: c.muted),
            ),
          ] else ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: files.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final f = files[index];
                  return SsRowTile(
                    leading: SsIconBox(
                      icon: SsFormatters.getFileIcon(f.name, f.type),
                    ),
                    title: f.name,
                    subtitle: SsFormatters.formatBytes(f.size),
                    trailing: SsIconButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Remove ${f.name}',
                      onPressed: () => engine.removeFile(index),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '${files.length} file${files.length > 1 ? 's' : ''} · ${SsFormatters.formatBytes(engine.totalFileSize)}.${selectedDevice == null ? ' Tap a device to send.' : ''}',
              style: TextStyle(fontSize: 13, color: c.muted),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SsButton(
                  label: 'Add files',
                  icon: Icons.add_rounded,
                  onPressed: () => engine.pickFiles(append: true),
                ),
              ),
              if (files.isNotEmpty && selectedDevice != null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: SsButton(
                    label: 'Send to ${selectedDevice.name}',
                    icon: Icons.send_rounded,
                    variant: SsButtonVariant.primary,
                    onPressed: () => engine.connectAndSend(
                      selectedDevice.ip,
                      selectedDevice.name,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceRow(BuildContext context, ReceiverDeviceItem device) {
    final c = context.ss;
    final engine = widget.engine;
    final realIndex = engine.availableReceivers.indexOf(device);
    final isSelected = engine.selectedReceiverIndex == realIndex;

    return SsRowTile(
      selected: isSelected,
      leading: SsIconBox(icon: SsFormatters.getDeviceIcon(device.name)),
      title: device.name,
      subtitle: device.ip,
      trailing: engine.selectedFiles.isNotEmpty
          ? Text(
              'Send',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: c.accent,
                fontSize: 13.5,
              ),
            )
          : (isSelected
              ? Icon(Icons.check_rounded, color: c.accent, size: 18)
              : null),
      onTap: () {
        if (realIndex < 0) return;
        engine.selectReceiver(realIndex);
        if (engine.selectedFiles.isNotEmpty) {
          engine.connectAndSend(device.ip, device.name);
        }
      },
    );
  }

  Widget _buildWebShareCard(BuildContext context) {
    final c = context.ss;
    final engine = widget.engine;
    final statusParts = <String>[
      if (engine.webShareDownloads > 0)
        '${engine.webShareDownloads} sent',
      if (engine.webShareUploads > 0)
        '${engine.webShareUploads} received',
    ];
    final webSubtitle = (engine.isWebSharing && statusParts.isNotEmpty)
        ? 'Active · ${statusParts.join(' · ')}'
        : 'Download or upload files from any browser';

    return SsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Send to any browser',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                    Text(
                      webSubtitle,
                      style: TextStyle(fontSize: 13, color: c.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SsSwitch(
                value: engine.isWebSharing,
                semanticLabel: 'Browser sharing',
                onChanged: _onToggleWebShare,
              ),
            ],
          ),
          if (engine.isWebSharing) ...[
            const SizedBox(height: 12),
            SsUrlBox(
              text: engine.webShareUrl,
              actions: [
                SsIconButton(
                  icon: Icons.copy_rounded,
                  tooltip: 'Copy URL',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: engine.webShareUrl));
                    showSpeedShareToast(context, 'Web URL copied');
                  },
                ),
                const SizedBox(width: 4),
                SsButton(
                  label: 'QR code',
                  icon: Icons.qr_code_2_rounded,
                  small: true,
                  onPressed: _openWebShareQr,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildManualIpCard(BuildContext context) {
    final c = context.ss;
    return SsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Connect by IP',
            style: TextStyle(fontWeight: FontWeight.w600, color: c.ink),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
            decoration: BoxDecoration(
              color: c.surface2,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ipController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onSubmitted: (_) => _connectByIp(),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    decoration: InputDecoration(
                      hintText: '192.168.1.20',
                      hintStyle: TextStyle(color: c.muted),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SsButton(
                  label: 'Connect',
                  variant: SsButtonVariant.primary,
                  small: true,
                  loading: _isConnectingManual,
                  onPressed: _connectByIp,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
