import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:open_file/open_file.dart';
import 'package:path/path.dart' as p;
import 'package:speedsharemob/DeviceAccessGuideModal.dart';
import 'package:speedsharemob/NetworkStatusWidget.dart';
import 'package:speedsharemob/StreamScreen.dart';
import 'package:speedsharemob/services/browse_engine.dart';
import 'package:speedsharemob/services/settings_controller.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';
import 'package:speedsharemob/widgets/speedshare_components.dart';

class BrowseScreen extends StatefulWidget {
  final BrowseEngine engine;
  final SettingsController settings;
  final VoidCallback? onOpenSettings;
  final bool isDesktopShell;
  final Key? shareHeaderKey;

  const BrowseScreen({
    super.key,
    required this.engine,
    required this.settings,
    this.onOpenSettings,
    required this.isDesktopShell,
    this.shareHeaderKey,
  });

  @override
  State<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends State<BrowseScreen> {
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _ipController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  String _dateChip = 'Any time';
  String _typeChip = 'All';
  String _searchQuery = '';
  bool _isConnectingIp = false;
  bool _showHostedMediaList = false;

  @override
  void dispose() {
    _pinController.dispose();
    _ipController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _toggleSharing(bool enable) async {
    final engine = widget.engine;
    if (!enable) {
      await engine.stopDeviceSharing();
      return;
    }
    final ok = await engine.startDeviceSharing();
    if (ok && mounted) {
      _openShareQr(
        url: engine.syncShareUrl,
        title: 'Open files in a browser',
        subtitle: 'Browse and download files from any device',
      );
    }
  }

  void _openShareQr({
    required String url,
    required String title,
    required String subtitle,
  }) {
    DeviceAccessGuideModal.show(
      context,
      url: url,
      pin: widget.engine.accessCode,
      title: title,
      subtitle: subtitle,
      icon: Icons.folder_shared_rounded,
    );
  }

  Future<void> _connectIp() async {
    if (_isConnectingIp) return;
    setState(() => _isConnectingIp = true);
    final ok = await widget.engine.connectByIp(_ipController.text);
    if (mounted) {
      setState(() => _isConnectingIp = false);
      if (ok) _ipController.clear();
    }
  }

  Future<void> _selectDateChip(String chip) async {
    final now = DateTime.now();
    if (chip == 'Any time') {
      setState(() => _dateChip = chip);
      await widget.engine.setClientDateRange(null);
    } else if (chip == 'Today') {
      setState(() => _dateChip = chip);
      await widget.engine.setClientDateRange(
        DateTimeRange(
          start: DateTime(now.year, now.month, now.day),
          end: DateTime(now.year, now.month, now.day, 23, 59, 59),
        ),
      );
    } else if (chip == 'Last 7 days') {
      setState(() => _dateChip = chip);
      await widget.engine.setClientDateRange(
        DateTimeRange(start: now.subtract(const Duration(days: 7)), end: now),
      );
    } else if (chip == 'Last 30 days') {
      setState(() => _dateChip = chip);
      await widget.engine.setClientDateRange(
        DateTimeRange(start: now.subtract(const Duration(days: 30)), end: now),
      );
    } else if (chip == 'Custom') {
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: DateTime.now().add(const Duration(days: 365)),
        initialDateRange: widget.engine.selectedDateRange ??
            DateTimeRange(
              start: now.subtract(const Duration(days: 7)),
              end: now,
            ),
      );
      if (picked != null && mounted) {
        setState(() => _dateChip = 'Custom');
        await widget.engine.setClientDateRange(picked);
      }
    }
  }

  Future<void> _showSharedFoldersSheet() async {
    await showSsSheet(
      context: context,
      maxWidth: 460,
      builder: (ctx) {
        final c = ctx.ss;
        return AnimatedBuilder(
          animation: widget.engine,
          builder: (ctx, _) {
            final paths = widget.engine.sharedPaths;
            return SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Shared folders',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      SsIconButton(
                        icon: Icons.close_rounded,
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Choose folders on this device that unlocked peers can browse.',
                    style: TextStyle(fontSize: 13, color: c.muted),
                  ),
                  const SizedBox(height: 14),
                  if (paths.isEmpty)
                    SsCard(
                      child: Center(
                        child: Text(
                          'No folders selected',
                          style: TextStyle(color: c.muted),
                        ),
                      ),
                    )
                  else
                    for (int i = 0; i < paths.length; i++) ...[
                      SsRowTile(
                        leading: const SsIconBox(icon: Icons.folder_outlined),
                        title: p.basename(paths[i]).isEmpty
                            ? paths[i]
                            : p.basename(paths[i]),
                        subtitle: paths[i],
                        trailing: SsIconButton(
                          icon: Icons.close_rounded,
                          tooltip: 'Remove folder',
                          onPressed: () => widget.engine.removeSharedFolder(i),
                        ),
                      ),
                      if (i < paths.length - 1) const SizedBox(height: 8),
                    ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: SsButton(
                          label: 'Add folder',
                          icon: Icons.create_new_folder_outlined,
                          variant: SsButtonVariant.primary,
                          onPressed: () async {
                            final picked =
                                await FilePicker.platform.getDirectoryPath();
                            if (picked != null) {
                              await widget.engine.addSharedFolder(picked);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showCameraPrivacySheet() async {
    final now = DateTime.now();
    await showSsSheet(
      context: context,
      builder: (ctx) {
        final c = ctx.ss;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Camera photos privacy',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                  SsIconButton(
                    icon: Icons.close_rounded,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Limit which camera photos connected devices can view.',
                style: TextStyle(fontSize: 13, color: c.muted),
              ),
              const SizedBox(height: 14),
              SsRowTile(
                leading: const SsIconBox(icon: Icons.all_inclusive_rounded),
                title: 'Share all photos',
                subtitle: 'No date restriction',
                onTap: () {
                  widget.engine.setHostCameraDateRange(null);
                  Navigator.of(ctx).pop();
                },
              ),
              const SizedBox(height: 8),
              SsRowTile(
                leading: const SsIconBox(icon: Icons.today_rounded),
                title: 'Today only',
                onTap: () {
                  widget.engine.setHostCameraDateRange(
                    DateTimeRange(
                      start: DateTime(now.year, now.month, now.day),
                      end: DateTime(now.year, now.month, now.day, 23, 59, 59),
                    ),
                  );
                  Navigator.of(ctx).pop();
                },
              ),
              const SizedBox(height: 8),
              SsRowTile(
                leading: const SsIconBox(icon: Icons.date_range_rounded),
                title: 'Last 7 days',
                onTap: () {
                  widget.engine.setHostCameraDateRange(
                    DateTimeRange(
                      start: now.subtract(const Duration(days: 7)),
                      end: now,
                    ),
                  );
                  Navigator.of(ctx).pop();
                },
              ),
              const SizedBox(height: 8),
              SsRowTile(
                leading: const SsIconBox(icon: Icons.calendar_month_rounded),
                title: 'Last 30 days',
                onTap: () {
                  widget.engine.setHostCameraDateRange(
                    DateTimeRange(
                      start: now.subtract(const Duration(days: 30)),
                      end: now,
                    ),
                  );
                  Navigator.of(ctx).pop();
                },
              ),
              const SizedBox(height: 12),
              SsButton(
                label: 'Custom date range…',
                variant: SsButtonVariant.primary,
                expand: true,
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  final picked = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                    initialDateRange: widget.engine.hostCameraDateRange ??
                        DateTimeRange(
                          start: now.subtract(const Duration(days: 7)),
                          end: now,
                        ),
                  );
                  if (picked != null) {
                    await widget.engine.setHostCameraDateRange(picked);
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _playRemoteFileAudio(RemoteFileInfo file) {
    final url = widget.engine.getRemoteSyncFileUrl(file, preview: true);
    final item = StreamMediaItem(
      id: file.path,
      path: file.path,
      name: file.name,
      type: StreamMediaType.audio,
      size: file.size,
      extension: p.extension(file.name).replaceAll('.', '').toUpperCase(),
    );
    widget.engine.playAudioStream(
      item,
      url,
      sourceName: widget.engine.selectedHost?.name ?? 'Remote device',
      isLocal: false,
    );
  }

  void _playRemoteFileVideo(RemoteFileInfo file) {
    final url = widget.engine.getRemoteSyncFileUrl(file, preview: true);
    final item = StreamMediaItem(
      id: file.path,
      path: file.path,
      name: file.name,
      type: StreamMediaType.video,
      size: file.size,
      extension: p.extension(file.name).replaceAll('.', '').toUpperCase(),
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VideoStreamPlayerModal(
          mediaItem: item,
          mediaUrl: url,
          isLocal: false,
        ),
      ),
    );
  }

  void _playStreamCatalogItem(
    StreamMediaItem item, {
    required bool isLocal,
  }) {
    final url =
        isLocal ? item.path : widget.engine.getRemoteStreamMediaUrl(item);
    if (item.type == StreamMediaType.audio) {
      widget.engine.playAudioStream(
        item,
        url,
        sourceName: isLocal
            ? widget.settings.deviceName
            : (widget.engine.selectedHost?.name ?? 'Stream host'),
        isLocal: isLocal,
      );
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VideoStreamPlayerModal(
            mediaItem: item,
            mediaUrl: url,
            isLocal: isLocal,
          ),
        ),
      );
    }
  }

  Future<void> _showFilePreviewDialog(RemoteFileInfo file) async {
    final previewUrl = widget.engine.getRemoteSyncFileUrl(file, preview: true);
    final isImage = SsFormatters.isImageName(file.name, file.type);
    final isVideo = SsFormatters.isVideoName(file.name, file.type);
    final isAudio = SsFormatters.isAudioName(file.name, file.type);
    final isText = file.type.startsWith('text/') ||
        const [
          '.txt', '.json', '.dart', '.js', '.ts', '.html', '.css', '.md', '.log', '.csv',
        ].any((ext) => file.name.toLowerCase().endsWith(ext));

    await showSsSheet(
      context: context,
      maxWidth: 580,
      builder: (ctx) {
        final c = ctx.ss;
        return AnimatedBuilder(
          animation: widget.engine,
          builder: (ctx, _) {
            final task = widget.engine.getDownloadTask(file.path);
            final isDl = task != null &&
                (task.status == 'Starting' || task.status == 'Receiving');
            final isDone = task != null && task.status == 'Completed';

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 12, 12),
                  child: Row(
                    children: [
                      SsIconBox(
                        icon: SsFormatters.getFileIcon(file.name, file.type),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              file.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: c.ink,
                              ),
                            ),
                            Text(
                              SsFormatters.formatBytes(file.size),
                              style: TextStyle(fontSize: 12.5, color: c.muted),
                            ),
                          ],
                        ),
                      ),
                      SsIconButton(
                        icon: Icons.close_rounded,
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: c.line),
                Flexible(
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 380),
                    color: c.bg,
                    child: isImage
                        ? InteractiveViewer(
                            minScale: 0.5,
                            maxScale: 4.0,
                            child: Center(
                              child: Image.network(
                                previewUrl,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => Center(
                                  child: Text(
                                    'Preview unavailable',
                                    style: TextStyle(color: c.muted),
                                  ),
                                ),
                              ),
                            ),
                          )
                        : (isText && file.size < 500000)
                            ? FutureBuilder<http.Response>(
                                future: http
                                    .get(Uri.parse(previewUrl))
                                    .timeout(const Duration(seconds: 5)),
                                builder: (_, snap) {
                                  if (snap.connectionState ==
                                      ConnectionState.waiting) {
                                    return Center(
                                      child: CircularProgressIndicator(
                                        color: c.accent,
                                      ),
                                    );
                                  }
                                  if (snap.hasData &&
                                      snap.data!.statusCode == 200) {
                                    return SingleChildScrollView(
                                      padding: const EdgeInsets.all(16),
                                      child: SelectableText(
                                        snap.data!.body,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 12.5,
                                          color: c.ink,
                                        ),
                                      ),
                                    );
                                  }
                                  return Center(
                                    child: Text(
                                      'Preview unavailable',
                                      style: TextStyle(color: c.muted),
                                    ),
                                  );
                                },
                              )
                            : Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(32),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SsIconBox(
                                        icon: SsFormatters.getFileIcon(
                                          file.name,
                                          file.type,
                                        ),
                                        size: 64,
                                        iconSize: 32,
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        file.name,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: c.ink,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                  ),
                ),
                Divider(height: 1, color: c.line),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isDl) ...[
                        SsProgressTrack(value: task.progress),
                        const SizedBox(height: 8),
                        Text(
                          '${SsFormatters.formatBytes(task.receivedBytes)} / ${SsFormatters.formatBytes(task.totalBytes)}',
                          style: TextStyle(fontSize: 12.5, color: c.muted),
                        ),
                      ] else
                        Row(
                          children: [
                            if (isVideo || isAudio) ...[
                              Expanded(
                                child: SsButton(
                                  label: 'Stream',
                                  icon: Icons.play_arrow_rounded,
                                  onPressed: () {
                                    Navigator.of(ctx).pop();
                                    if (isVideo) {
                                      _playRemoteFileVideo(file);
                                    } else {
                                      _playRemoteFileAudio(file);
                                    }
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: SsButton(
                                label: isDone ? 'Open file' : 'Download',
                                icon: isDone
                                    ? Icons.open_in_new_rounded
                                    : Icons.download_rounded,
                                variant: SsButtonVariant.primary,
                                onPressed: () {
                                  if (isDone) {
                                    OpenFile.open(task.savePath);
                                  } else {
                                    widget.engine.downloadRemoteFile(file);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SsPageHeader(
          title: 'Browse',
          subtitle: 'Open files and media on nearby devices',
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
              if (widget.engine.isUnlocked) {
                await widget.engine.loadRemoteFolder(
                  widget.engine.currentRemotePath,
                );
              } else {
                await widget.engine.refreshDiscovery();
              }
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: bodyPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  NetworkStatusWidget(
                    mode: NetworkWidgetMode.sync,
                    onRetry: widget.engine.refreshDiscovery,
                  ),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final twoCols = constraints.maxWidth >= 780;
                      if (twoCols) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: _buildLeftColumn(context)),
                            const SizedBox(width: 28),
                            SizedBox(
                              width: 360,
                              child: _buildShareThisDeviceCard(context),
                            ),
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildLeftColumn(context),
                          const SizedBox(height: 14),
                          _buildShareThisDeviceCard(context),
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
    );
  }

  Widget _buildLeftColumn(BuildContext context) {
    final engine = widget.engine;
    if (engine.isUnlocked && engine.selectedHost != null) {
      return _buildUnlockedBrowser(context);
    }
    if (engine.pendingUnlockHost != null) {
      return _buildUnlockCard(context, engine.pendingUnlockHost!);
    }
    return _buildHostDiscoveryList(context);
  }

  Widget _buildHostDiscoveryList(BuildContext context) {
    final c = context.ss;
    final engine = widget.engine;
    final hosts = engine.discoveredHosts;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Nearby devices',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (engine.isDiscovering)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: c.accent,
                      ),
                    ),
                  ),
                SsButton(
                  label: engine.isDiscovering ? 'Scanning' : 'Refresh',
                  icon: Icons.refresh_rounded,
                  small: true,
                  onPressed:
                      engine.isDiscovering ? null : engine.refreshDiscovery,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (hosts.isEmpty)
          SsCard(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 32),
            child: Column(
              children: [
                SsIconBox(
                  icon: Icons.devices_other_rounded,
                  size: 48,
                  iconSize: 24,
                ),
                const SizedBox(height: 12),
                Text(
                  'No shared devices found',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Turn on Share this device on the other phone or PC to browse its files and media.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: c.muted),
                ),
              ],
            ),
          )
        else
          for (int i = 0; i < hosts.length; i++) ...[
            _buildHostRow(context, hosts[i]),
            if (i < hosts.length - 1) const SizedBox(height: 8),
          ],

        const SizedBox(height: 12),
        SsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Connect by IP',
                style: TextStyle(fontWeight: FontWeight.w600, color: c.ink),
              ),
              const SizedBox(height: 8),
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
                        onSubmitted: (_) => _connectIp(),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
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
                      loading: _isConnectingIp,
                      onPressed: _connectIp,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHostRow(BuildContext context, BrowseHostDevice host) {
    final c = context.ss;
    final tags = <String>[];
    if (host.hasFiles) tags.add('Files');
    if (host.hasStream) {
      tags.add(
        host.mediaCount > 0 ? '${host.mediaCount} media' : 'Stream',
      );
    }
    return SsRowTile(
      leading: SsIconBox(
        icon: SsFormatters.getDeviceIcon(host.name),
        incoming: true,
      ),
      title: host.name,
      subtitle: '${host.ip} · ${tags.join(' & ')}',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (host.requiresPin)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Icon(Icons.lock_outline_rounded, size: 16, color: c.muted),
            ),
          Text(
            host.requiresPin ? 'Unlock' : 'Open',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: c.accent,
              fontSize: 13.5,
            ),
          ),
        ],
      ),
      onTap: () {
        _pinController.clear();
        widget.engine.selectHostForUnlock(host);
      },
    );
  }

  Widget _buildUnlockCard(BuildContext context, BrowseHostDevice host) {
    final c = context.ss;
    final engine = widget.engine;
    return SsCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Unlock ${host.name}',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
              ),
              SsButton(
                label: 'Back',
                small: true,
                onPressed: engine.cancelUnlock,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Ask the owner for the PIN shown under Share this device.',
            style: TextStyle(fontSize: 13, color: c.muted),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _pinController,
            textAlign: TextAlign.center,
            autofocus: true,
            maxLength: 6,
            onSubmitted: (v) => engine.unlockWithPin(host, v),
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: 8,
              color: c.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            decoration: InputDecoration(
              hintText: '••••',
              counterText: '',
              errorText: engine.unlockError,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
            ),
          ),
          const SizedBox(height: 14),
          SsButton(
            label: 'Unlock',
            variant: SsButtonVariant.primary,
            expand: true,
            loading: engine.isUnlocking,
            onPressed: () => engine.unlockWithPin(host, _pinController.text),
          ),
        ],
      ),
    );
  }

  Widget _buildUnlockedBrowser(BuildContext context) {
    final c = context.ss;
    final engine = widget.engine;
    final host = engine.selectedHost!;

    // Filter remote files
    final filteredFiles = engine.remoteFiles.where((f) {
      if (_searchQuery.isNotEmpty &&
          !f.name.toLowerCase().contains(_searchQuery.toLowerCase())) {
        return false;
      }
      if (f.isDirectory) return true;
      if (_typeChip == 'Photos' && !SsFormatters.isImageName(f.name, f.type)) {
        return false;
      }
      if (_typeChip == 'Music' && !SsFormatters.isAudioName(f.name, f.type)) {
        return false;
      }
      if (_typeChip == 'Video' && !SsFormatters.isVideoName(f.name, f.type)) {
        return false;
      }
      if (_typeChip == 'Files' &&
          (SsFormatters.isImageName(f.name, f.type) ||
              SsFormatters.isAudioName(f.name, f.type) ||
              SsFormatters.isVideoName(f.name, f.type))) {
        return false;
      }
      final range = engine.selectedDateRange;
      if (range != null) {
        final s = DateTime(range.start.year, range.start.month, range.start.day);
        final e = DateTime(
          range.end.year,
          range.end.month,
          range.end.day,
          23,
          59,
          59,
        );
        if (f.modified.isBefore(s) || f.modified.isAfter(e)) return false;
      }
      return true;
    }).toList();

    // Filter remote stream catalog (when at root '/')
    final showStreamSection =
        engine.currentRemotePath == '/' && engine.remoteStreamCatalog.isNotEmpty;
    final filteredStream = showStreamSection
        ? engine.remoteStreamCatalog.where((m) {
            if (_searchQuery.isNotEmpty &&
                !m.name.toLowerCase().contains(_searchQuery.toLowerCase())) {
              return false;
            }
            if (_typeChip == 'Photos' || _typeChip == 'Files') return false;
            if (_typeChip == 'Music' && m.type != StreamMediaType.audio) {
              return false;
            }
            if (_typeChip == 'Video' && m.type != StreamMediaType.video) {
              return false;
            }
            return true;
          }).toList()
        : <StreamMediaItem>[];

    final activeDl = engine.downloadQueue
        .where((t) => t.status == 'Starting' || t.status == 'Receiving')
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top device bar
        Row(
          children: [
            if (engine.currentRemotePath != '/')
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: SsIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Up',
                  backgroundColor: c.surface2,
                  color: c.ink,
                  onPressed: engine.navigateUp,
                ),
              ),
            Expanded(
              child: Text(
                host.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
            ),
            SsIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Refresh',
              onPressed: engine.isLoadingRemote
                  ? null
                  : () => engine.loadRemoteFolder(engine.currentRemotePath),
            ),
            const SizedBox(width: 4),
            SsButton(
              label: 'Lock',
              small: true,
              onPressed: engine.lockHost,
            ),
          ],
        ),
        const SizedBox(height: 6),

        // Breadcrumb path
        if (host.hasFiles) _buildBreadcrumbStrip(context),

        const SizedBox(height: 8),

        // Search box
        TextField(
          controller: _searchController,
          onChanged: (v) => setState(() => _searchQuery = v),
          decoration: InputDecoration(
            hintText: 'Search files and media…',
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded, size: 16),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
          ),
        ),
        const SizedBox(height: 10),

        // Date chips
        if (host.hasFiles) ...[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final chip in const [
                  'Any time',
                  'Today',
                  'Last 7 days',
                  'Last 30 days',
                  'Custom',
                ]) ...[
                  SsPillChip(
                    label: chip,
                    selected: _dateChip == chip,
                    onTap: () => _selectDateChip(chip),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],

        // Category chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final chip in const [
                'All',
                'Photos',
                'Music',
                'Video',
                'Files',
              ]) ...[
                SsPillChip(
                  label: chip,
                  selected: _typeChip == chip,
                  onTap: () => setState(() => _typeChip = chip),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (engine.isLoadingRemote)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 36),
            child: Center(child: CircularProgressIndicator(color: c.accent)),
          )
        else if (filteredFiles.isEmpty && filteredStream.isEmpty)
          SsCard(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
            child: Center(
              child: Text(
                'No files match your filters.',
                style: TextStyle(color: c.muted),
              ),
            ),
          )
        else ...[
          if (filteredStream.isNotEmpty) ...[
            Text(
              'Media stream (${filteredStream.length})',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: c.muted,
              ),
            ),
            const SizedBox(height: 8),
            for (final item in filteredStream) ...[
              _buildStreamItemRow(context, item, isLocal: false),
              const SizedBox(height: 8),
            ],
            if (filteredFiles.isNotEmpty) const SizedBox(height: 8),
          ],
          if (filteredFiles.isNotEmpty) ...[
            if (filteredStream.isNotEmpty) ...[
              Text(
                'Shared folders',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: c.muted,
                ),
              ),
              const SizedBox(height: 8),
            ],
            for (final file in filteredFiles) ...[
              _buildRemoteFileRow(context, file),
              const SizedBox(height: 8),
            ],
          ],
        ],

        if (activeDl.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildActiveDownloadCard(context, activeDl.last),
        ],
      ],
    );
  }

  Widget _buildBreadcrumbStrip(BuildContext context) {
    final c = context.ss;
    final path = widget.engine.currentRemotePath;
    final label = path == '/' ? 'Shared folders' : path;
    return Row(
      children: [
        InkWell(
          onTap: path == '/' ? null : () => widget.engine.loadRemoteFolder('/'),
          borderRadius: BorderRadius.circular(6),
          child: Text(
            'Root',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: path == '/' ? c.ink : c.accent,
            ),
          ),
        ),
        if (path != '/') ...[
          Text(' › ', style: TextStyle(color: c.muted, fontSize: 13)),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: c.muted),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStreamItemRow(
    BuildContext context,
    StreamMediaItem item, {
    required bool isLocal,
  }) {
    final c = context.ss;
    final isAudio = item.type == StreamMediaType.audio;
    final isPlayingThis = widget.engine.currentAudioItem?.id == item.id &&
        widget.engine.isAudioPlaying;

    return SsRowTile(
      selected: isPlayingThis,
      leading: SsIconBox(
        icon: isAudio ? Icons.music_note_rounded : Icons.videocam_outlined,
        incoming: !isAudio,
      ),
      title: item.name,
      subtitle: '${item.extension} · ${SsFormatters.formatBytes(item.size)}',
      onTap: () => _playStreamCatalogItem(item, isLocal: isLocal),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SsIconButton(
            icon: isPlayingThis
                ? Icons.pause_rounded
                : Icons.play_arrow_rounded,
            color: c.accent,
            tooltip: isPlayingThis ? 'Pause' : 'Play',
            onPressed: () => _playStreamCatalogItem(item, isLocal: isLocal),
          ),
          SsIconButton(
            icon: Icons.open_in_new_rounded,
            tooltip: 'Open in VLC',
            onPressed: () {
              final url = isLocal
                  ? item.path
                  : widget.engine.getRemoteStreamMediaUrl(item);
              VideoStreamPlayerModal.openMediaInExternalPlayer(
                context: context,
                mediaItem: item,
                mediaUrl: url,
                isLocal: isLocal,
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildRemoteFileRow(BuildContext context, RemoteFileInfo file) {
    final c = context.ss;
    if (file.isDirectory) {
      return SsRowTile(
        leading: const SsIconBox(icon: Icons.folder_outlined),
        title: file.name,
        subtitle: widget.engine.currentRemotePath == '/'
            ? 'Shared folder'
            : 'Folder',
        trailing: Icon(Icons.chevron_right_rounded, color: c.muted),
        onTap: () => widget.engine.loadRemoteFolder(file.path),
      );
    }

    final isImg = SsFormatters.isImageName(file.name, file.type);
    final isAud = SsFormatters.isAudioName(file.name, file.type);
    final isVid = SsFormatters.isVideoName(file.name, file.type);
    final task = widget.engine.getDownloadTask(file.path);
    final isDl = task != null &&
        (task.status == 'Starting' || task.status == 'Receiving');
    final isDone = task != null && task.status == 'Completed';
    final isPlayingThis = widget.engine.currentAudioItem?.id == file.path &&
        widget.engine.isAudioPlaying;

    Widget leading;
    if (isImg) {
      final url = widget.engine.getRemoteSyncFileUrl(file, preview: true);
      leading = ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 38,
          height: 38,
          color: c.surface2,
          child: Image.network(
            url,
            cacheWidth: 120,
            cacheHeight: 120,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) =>
                Icon(Icons.image_outlined, color: c.accent, size: 19),
          ),
        ),
      );
    } else {
      leading = SsIconBox(
        icon: SsFormatters.getFileIcon(file.name, file.type),
      );
    }

    return SsRowTile(
      selected: isPlayingThis,
      leading: leading,
      title: file.name,
      subtitle: isDl
          ? 'Downloading ${(task.progress * 100).toInt()}% · ${SsFormatters.formatBytes(task.receivedBytes)}'
          : SsFormatters.formatBytes(file.size),
      onTap: () => _showFilePreviewDialog(file),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isAud || isVid)
            SsIconButton(
              icon: isPlayingThis
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              color: c.accent,
              tooltip: isPlayingThis ? 'Pause' : 'Play',
              onPressed: () =>
                  isAud ? _playRemoteFileAudio(file) : _playRemoteFileVideo(file),
            ),
          if (isDl)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  value: task.progress > 0 ? task.progress : null,
                  color: c.accent,
                ),
              ),
            )
          else if (isDone)
            SsIconButton(
              icon: Icons.check_circle_rounded,
              color: c.ok,
              tooltip: 'Downloaded · Tap to open',
              onPressed: () => OpenFile.open(task.savePath),
            )
          else
            SsIconButton(
              icon: Icons.download_rounded,
              tooltip: 'Download ${file.name}',
              onPressed: () => widget.engine.downloadRemoteFile(file),
            ),
        ],
      ),
    );
  }

  Widget _buildActiveDownloadCard(BuildContext context, DownloadTask task) {
    final c = context.ss;
    final pct = (task.progress * 100).toInt();
    return SsCard(
      backgroundColor: c.accentSoft,
      borderColor: c.accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Downloading ${task.file.name}',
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
          const SizedBox(height: 8),
          SsProgressTrack(value: task.progress),
        ],
      ),
    );
  }

  // ── RIGHT COLUMN: SHARE THIS DEVICE ───────────────────────────────────────

  Widget _buildShareThisDeviceCard(BuildContext context) {
    final c = context.ss;
    final engine = widget.engine;
    final hasPhotoFolder =
        engine.sharedPaths.any(engine.isPhotoRelatedFolder);
    final syncClients = engine.connectedSyncClients.values.toList();
    final streamListeners = engine.connectedStreamListeners.values.toList();

    return SsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KeyedSubtree(
            key: widget.shareHeaderKey,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Share this device',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      Text(
                        'Files and media, protected by a PIN',
                        style: TextStyle(fontSize: 13, color: c.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                SsSwitch(
                  value: engine.isSharing,
                  semanticLabel: 'Share this device',
                  onChanged: _toggleSharing,
                ),
              ],
            ),
          ),

          if ((engine.isSharing || engine.isStreamHosting) &&
              engine.accessCode != null) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'PIN to unlock',
                    style: TextStyle(fontSize: 13, color: c.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: engine.accessCode!));
                    showSpeedShareToast(context, 'PIN copied');
                  },
                  child: Text(
                    engine.accessCode!,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 3.5,
                      color: c.accent,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            if (engine.isSharing) ...[
              const SizedBox(height: 10),
              if (engine.isStreamHosting)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    'Files & folders',
                    style: TextStyle(fontSize: 12, color: c.muted),
                  ),
                ),
              SsUrlBox(
                text: engine.syncShareUrl,
                actions: [
                  SsIconButton(
                    icon: Icons.copy_rounded,
                    tooltip: 'Copy URL',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: engine.syncShareUrl));
                      showSpeedShareToast(context, 'URL copied');
                    },
                  ),
                  const SizedBox(width: 4),
                  SsButton(
                    label: 'QR code',
                    icon: Icons.qr_code_2_rounded,
                    small: true,
                    onPressed: () => _openShareQr(
                      url: engine.syncShareUrl,
                      title: 'Open files in a browser',
                      subtitle: 'Browse and download files from any device',
                    ),
                  ),
                ],
              ),
            ],
            if (engine.isStreamHosting) ...[
              const SizedBox(height: 10),
              if (engine.isSharing)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    'Media stream',
                    style: TextStyle(fontSize: 12, color: c.muted),
                  ),
                ),
              SsUrlBox(
                text: engine.streamShareUrl,
                actions: [
                  SsIconButton(
                    icon: Icons.copy_rounded,
                    tooltip: 'Copy stream URL',
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: engine.streamShareUrl),
                      );
                      showSpeedShareToast(context, 'Stream URL copied');
                    },
                  ),
                  const SizedBox(width: 4),
                  SsButton(
                    label: 'QR code',
                    icon: Icons.qr_code_2_rounded,
                    small: true,
                    onPressed: () => _openShareQr(
                      url: engine.streamShareUrl,
                      title: 'Media stream player',
                      subtitle: 'Stream music & video in any browser',
                    ),
                  ),
                ],
              ),
            ],
            if ((engine.isSharing && syncClients.isNotEmpty) ||
                (engine.isStreamHosting && streamListeners.isNotEmpty)) ...[
              const SizedBox(height: 12),
              Text(
                'Connected now',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 8),
              if (engine.isSharing)
                for (final client in syncClients) ...[
                  SsRowTile(
                    leading: const SsIconBox(
                      icon: Icons.smartphone_rounded,
                      incoming: true,
                    ),
                    title: client.name,
                    subtitle:
                        '${client.lastAction} · ${client.requestCount} requests',
                  ),
                  const SizedBox(height: 6),
                ],
              if (engine.isStreamHosting)
                for (final listener in streamListeners) ...[
                  SsRowTile(
                    leading: const SsIconBox(
                      icon: Icons.headphones_rounded,
                      incoming: true,
                    ),
                    title: listener.name,
                    subtitle: 'Streaming ${listener.currentPlaying}',
                  ),
                  const SizedBox(height: 6),
                ],
            ],
          ],

          const SizedBox(height: 14),
          Divider(height: 1, color: c.line),
          const SizedBox(height: 12),

          // Shared folders row
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Shared folders',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                    Text(
                      '${engine.sharedPaths.length} folder${engine.sharedPaths.length == 1 ? '' : 's'}',
                      style: TextStyle(fontSize: 12.5, color: c.muted),
                    ),
                  ],
                ),
              ),
              SsButton(
                label: 'Configure',
                small: true,
                onPressed: _showSharedFoldersSheet,
              ),
            ],
          ),

          if (hasPhotoFolder) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Camera photos privacy',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      Text(
                        engine.hostCameraDateRange != null
                            ? '${engine.hostCameraDateRange!.start.day}/${engine.hostCameraDateRange!.start.month} – ${engine.hostCameraDateRange!.end.day}/${engine.hostCameraDateRange!.end.month}'
                            : 'All camera photos visible',
                        style: TextStyle(fontSize: 12.5, color: c.muted),
                      ),
                    ],
                  ),
                ),
                SsButton(
                  label:
                      engine.hostCameraDateRange != null ? 'Change' : 'Limit',
                  small: true,
                  onPressed: _showCameraPrivacySheet,
                ),
              ],
            ),
          ],

          const SizedBox(height: 12),
          Divider(height: 1, color: c.line),
          const SizedBox(height: 12),

          // Media stream playlist controls
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Media playlist',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                    Text(
                      engine.hostedMediaList.isEmpty
                          ? 'Host music & video for instant playback'
                          : '${engine.hostedMediaList.length} item${engine.hostedMediaList.length == 1 ? '' : 's'} queued',
                      style: TextStyle(fontSize: 12.5, color: c.muted),
                    ),
                  ],
                ),
              ),
              if (engine.hostedMediaList.isNotEmpty)
                SsIconButton(
                  icon: _showHostedMediaList
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  tooltip: 'Toggle playlist',
                  onPressed: () =>
                      setState(() => _showHostedMediaList = !_showHostedMediaList),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SsButton(
                  label: engine.isLoadingMedia ? 'Loading…' : 'Add files',
                  icon: Icons.add_rounded,
                  small: true,
                  onPressed:
                      engine.isLoadingMedia ? null : engine.pickMediaFiles,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SsButton(
                  label: 'Add folder',
                  icon: Icons.create_new_folder_outlined,
                  small: true,
                  onPressed:
                      engine.isLoadingMedia ? null : engine.pickMediaFolder,
                ),
              ),
            ],
          ),
          if (engine.hostedMediaList.isNotEmpty && !engine.isStreamHosting) ...[
            const SizedBox(height: 8),
            SsButton(
              label: 'Start media stream',
              icon: Icons.play_circle_outline_rounded,
              variant: SsButtonVariant.primary,
              small: true,
              expand: true,
              onPressed: () async {
                final ok = await engine.startStreamHosting();
                if (ok && mounted) {
                  _openShareQr(
                    url: engine.streamShareUrl,
                    title: 'Media stream player',
                    subtitle: 'Stream music & video in any browser',
                  );
                }
              },
            ),
          ] else if (engine.isStreamHosting) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SsButton(
                    label: 'Show QR',
                    icon: Icons.qr_code_2_rounded,
                    small: true,
                    onPressed: () => _openShareQr(
                      url: engine.streamShareUrl,
                      title: 'Media stream player',
                      subtitle: 'Stream music & video in any browser',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SsButton(
                    label: 'Stop stream',
                    variant: SsButtonVariant.ghost,
                    small: true,
                    onPressed: engine.stopStreamHosting,
                  ),
                ),
              ],
            ),
          ],

          if (_showHostedMediaList && engine.hostedMediaList.isNotEmpty) ...[
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: engine.hostedMediaList.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, idx) {
                  final item = engine.hostedMediaList[idx];
                  return SsRowTile(
                    leading: SsIconBox(
                      icon: item.type == StreamMediaType.audio
                          ? Icons.music_note_rounded
                          : Icons.videocam_outlined,
                    ),
                    title: item.name,
                    subtitle:
                        '${item.extension} · ${SsFormatters.formatBytes(item.size)}',
                    onTap: () => _playStreamCatalogItem(item, isLocal: true),
                    trailing: SsIconButton(
                      icon: Icons.close_rounded,
                      tooltip: 'Remove',
                      onPressed: () => engine.removeHostedMedia(item.id),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: engine.clearHostedMedia,
                child: Text('Clear all', style: TextStyle(color: c.error)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
