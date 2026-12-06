import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:speedsharemob/DeveloperDetailsScreen.dart';
import 'package:speedsharemob/NetworkSettingsHelper.dart';
import 'package:speedsharemob/PermissionManager.dart';
import 'package:speedsharemob/services/settings_controller.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';
import 'package:speedsharemob/widgets/speedshare_components.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsScreenView extends StatefulWidget {
  final SettingsController settings;
  final VoidCallback? onBack;
  final VoidCallback? onReplayTour;
  final bool isDesktopShell;

  const SettingsScreenView({
    super.key,
    required this.settings,
    this.onBack,
    this.onReplayTour,
    required this.isDesktopShell,
  });

  @override
  State<SettingsScreenView> createState() => _SettingsScreenViewState();
}

class _SettingsScreenViewState extends State<SettingsScreenView> {
  late TextEditingController _nameController;
  late TextEditingController _portController;
  final FocusNode _nameFocus = FocusNode();
  final FocusNode _portFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.settings.deviceName);
    _portController = TextEditingController(
      text: widget.settings.port.toString(),
    );
    widget.settings.addListener(_syncControllers);
  }

  void _syncControllers() {
    if (!mounted) return;
    if (!_nameFocus.hasFocus &&
        _nameController.text != widget.settings.deviceName) {
      _nameController.text = widget.settings.deviceName;
    }
    if (!_portFocus.hasFocus &&
        _portController.text != widget.settings.port.toString()) {
      _portController.text = widget.settings.port.toString();
    }
  }

  @override
  void dispose() {
    widget.settings.removeListener(_syncControllers);
    _nameController.dispose();
    _portController.dispose();
    _nameFocus.dispose();
    _portFocus.dispose();
    super.dispose();
  }

  Future<void> _browseDownloadFolder() async {
    try {
      final path = await FilePicker.platform.getDirectoryPath();
      if (path != null) {
        await widget.settings.setDownloadPath(path);
        if (mounted) {
          showSpeedShareToast(context, 'Download folder updated');
        }
      }
    } catch (e) {
      if (mounted) {
        showSpeedShareToast(context, 'Could not pick folder: $e', isError: true);
      }
    }
  }

  Future<void> _confirmReset() async {
    final c = context.ss;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset all settings?'),
        content: Text(
          'This resets your device name, port, theme, and preferences back to defaults.',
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
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.settings.resetAll();
      if (mounted) {
        _nameController.text = widget.settings.deviceName;
        _portController.text = widget.settings.port.toString();
        showSpeedShareToast(context, 'Settings reset');
      }
    }
  }

  void _showPermissionsSheet() {
    showSsSheet(
      context: context,
      builder: (ctx) {
        final c = ctx.ss;
        const items = [
          ('Nearby devices', 'Finds other devices on your network.'),
          ('Storage', 'Reads files you send and saves files you receive.'),
          (
            'Unrestricted battery',
            'Keeps transfers running when the screen locks.',
          ),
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
                      'Why we ask for access',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                  ),
                  SsIconButton(
                    icon: Icons.close_rounded,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              for (int i = 0; i < items.length; i++) ...[
                SsRowTile(
                  leading: SsIconBox(
                    icon: i == 0
                        ? Icons.wifi_find_rounded
                        : (i == 1
                            ? Icons.folder_open_rounded
                            : Icons.battery_charging_full_rounded),
                  ),
                  title: items[i].$1,
                  subtitle: items[i].$2,
                ),
                if (i < items.length - 1) const SizedBox(height: 10),
              ],
              const SizedBox(height: 12),
              Text(
                'Everything stays on your local network.',
                style: TextStyle(fontSize: 13, color: c.muted),
              ),
              if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) ...[
                const SizedBox(height: 14),
                SsButton(
                  label: 'Request permissions',
                  variant: SsButtonVariant.primary,
                  expand: true,
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    await PermissionManager().requestAppPermissions();
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  void _showAboutDeveloperSheet() {
    showSsSheet(
      context: context,
      builder: (ctx) {
        final c = ctx.ss;
        Future<void> open(String url) async {
          final uri = Uri.parse(url);
          if (await canLaunchUrl(uri)) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        }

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
                    'About developer',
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
              const SizedBox(height: 10),
              Text(
                'Navin Kumar Verma',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
              Text(
                'Flutter developer and creator of SpeedShare',
                style: TextStyle(fontSize: 13, color: c.muted),
              ),
              const SizedBox(height: 14),
              SsRowTile(
                leading: const SsIconBox(icon: Icons.email_outlined),
                title: 'Email',
                subtitle: 'kumarnavinverma7@gmail.com',
                onTap: () => open('mailto:kumarnavinverma7@gmail.com'),
              ),
              const SizedBox(height: 8),
              SsRowTile(
                leading: const SsIconBox(icon: Icons.code_rounded),
                title: 'GitHub',
                subtitle: '@navin280123',
                onTap: () => open('https://github.com/navin280123'),
              ),
              const SizedBox(height: 8),
              SsRowTile(
                leading: const SsIconBox(icon: Icons.work_outline_rounded),
                title: 'LinkedIn',
                subtitle: 'in/navin-kumar-verma',
                onTap: () =>
                    open('https://www.linkedin.com/in/navin-kumar-verma/'),
              ),
              const SizedBox(height: 8),
              SsRowTile(
                leading: const SsIconBox(icon: Icons.camera_alt_outlined),
                title: 'Instagram',
                subtitle: '@navin.2801',
                onTap: () => open('https://www.instagram.com/navin.2801/'),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: SsButton(
                      label: 'Privacy Policy',
                      small: true,
                      onPressed: () => _showLegalDialog(
                        'Privacy Policy',
                        'SpeedShare does not collect, store, or transmit personal information or files to external cloud servers. All file transfers occur directly between devices on your local network.',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SsButton(
                      label: 'Terms',
                      small: true,
                      onPressed: () => _showLegalDialog(
                        'Terms of Service',
                        'You are solely responsible for the files you share and receive. SpeedShare is provided "as is" without express or implied warranties.',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SsButton(
                label: 'Full Developer Profile',
                variant: SsButtonVariant.primary,
                expand: true,
                onPressed: () {
                  Navigator.of(ctx).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const DeveloperDetailsScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _showLegalDialog(String title, String content) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(content)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SsPageHeader(
          title: 'Settings',
          subtitle: 'This device',
          padding: headerPadding,
          trailing: !widget.isDesktopShell && widget.onBack != null
              ? SsIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Back',
                  backgroundColor: c.surface2,
                  color: c.ink,
                  size: 38,
                  iconSize: 20,
                  onPressed: widget.onBack,
                )
              : null,
        ),
        Expanded(
          child: settings.loading
              ? Center(child: CircularProgressIndicator(color: c.accent))
              : SingleChildScrollView(
                  padding: bodyPadding,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: SsCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        child: Column(
                          children: [
                            // Device name
                            _buildSetRow(
                              context,
                              title: 'Device name',
                              subtitle: 'How others see you',
                              stackOnNarrow: true,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 165,
                                      ),
                                      child: TextField(
                                        controller: _nameController,
                                        focusNode: _nameFocus,
                                        textAlign: TextAlign.right,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w500,
                                          color: c.ink,
                                        ),
                                        onChanged: settings.setDeviceName,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  SsButton(
                                    label: 'Shuffle',
                                    small: true,
                                    onPressed: () async {
                                      final next =
                                          await settings.shuffleDeviceName();
                                      if (mounted) {
                                        _nameController.text = next;
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),

                            // Receive files
                            _buildSetRow(
                              context,
                              title: 'Receive files',
                              subtitle: 'Stay visible so others can send',
                              trailing: SsSwitch(
                                value: settings.receiveEnabled,
                                semanticLabel: 'Receive files',
                                onChanged: settings.setReceiveEnabled,
                              ),
                            ),

                            // Dark theme
                            _buildSetRow(
                              context,
                              title: 'Dark theme',
                              trailing: SsSwitch(
                                value: settings.darkMode,
                                semanticLabel: 'Dark theme',
                                onChanged: settings.setDarkMode,
                              ),
                            ),

                            // Transfer alerts
                            _buildSetRow(
                              context,
                              title: 'Transfer alerts',
                              subtitle: 'Tell me when a transfer finishes',
                              trailing: SsSwitch(
                                value: settings.showNotifications,
                                semanticLabel: 'Transfer alerts',
                                onChanged: settings.setShowNotifications,
                              ),
                            ),

                            // Save to
                            _buildSetRow(
                              context,
                              title: 'Save to',
                              subtitle: settings.downloadPath.isNotEmpty
                                  ? settings.downloadPath
                                  : 'Downloads/speedshare',
                              trailing: SsButton(
                                label: 'Browse',
                                small: true,
                                onPressed: _browseDownloadFolder,
                              ),
                            ),

                            // Save transfer history
                            _buildSetRow(
                              context,
                              title: 'Save transfer history',
                              subtitle: 'Keep a list of sent and received files',
                              trailing: SsSwitch(
                                value: settings.saveHistory,
                                semanticLabel: 'Save transfer history',
                                onChanged: settings.setSaveHistory,
                              ),
                            ),

                            // Transfer port
                            _buildSetRow(
                              context,
                              title: 'Transfer port',
                              subtitle: 'Use the same port on both devices',
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 86,
                                    child: TextField(
                                      controller: _portController,
                                      focusNode: _portFocus,
                                      keyboardType: TextInputType.number,
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500,
                                        color: c.ink,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                      onChanged: (v) {
                                        final parsed = int.tryParse(v);
                                        if (parsed != null &&
                                            parsed > 1024 &&
                                            parsed < 65535) {
                                          settings.setPort(parsed);
                                        }
                                      },
                                    ),
                                  ),
                                  if (settings.port != 8080) ...[
                                    const SizedBox(width: 6),
                                    SsButton(
                                      label: '8080',
                                      small: true,
                                      onPressed: () {
                                        settings.setPort(8080);
                                        _portController.text = '8080';
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ),

                            // Battery (Android & iOS)
                            if (!kIsWeb &&
                                (Platform.isAndroid || Platform.isIOS))
                              _buildSetRow(
                                context,
                                title: 'Battery',
                                subtitle: settings.batteryOptimizationGranted
                                    ? 'Unrestricted. Transfers keep running when the screen locks'
                                    : 'Set to Unrestricted so transfers don’t pause',
                                trailing: settings.batteryOptimizationGranted
                                    ? Text(
                                        'Granted',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: c.ok,
                                        ),
                                      )
                                    : SsButton(
                                        label: 'Enable',
                                        small: true,
                                        onPressed: () async {
                                          await NetworkSettingsHelper
                                              .openBatteryOptimizationSettings(
                                            context: context,
                                          );
                                          await settings.refreshBatteryStatus();
                                        },
                                      ),
                              ),

                            // App Tour
                            if (widget.onReplayTour != null)
                              _buildSetRow(
                                context,
                                title: 'Welcome tour',
                                subtitle: 'Replay the quick walkthrough',
                                trailing: SsButton(
                                  label: 'Start',
                                  small: true,
                                  onPressed: widget.onReplayTour,
                                ),
                              ),

                            // Permissions
                            _buildSetRow(
                              context,
                              title: 'Permissions',
                              subtitle: 'Why SpeedShare asks for access',
                              trailing: SsButton(
                                label: 'Review',
                                small: true,
                                onPressed: _showPermissionsSheet,
                              ),
                            ),

                            // About developer
                            _buildSetRow(
                              context,
                              title: 'About developer',
                              subtitle:
                                  'SpeedShare v1.2.5 · Navin Kumar Verma',
                              trailing: SsButton(
                                label: 'View',
                                small: true,
                                onPressed: _showAboutDeveloperSheet,
                              ),
                            ),

                            // Reset all settings
                            _buildSetRow(
                              context,
                              title: 'Reset all settings',
                              subtitle: 'Back to defaults',
                              isLast: true,
                              trailing: SsButton(
                                label: 'Reset',
                                variant: SsButtonVariant.ghost,
                                small: true,
                                onPressed: _confirmReset,
                              ),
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

  Widget _buildSetRow(
    BuildContext context, {
    required String title,
    String? subtitle,
    required Widget trailing,
    bool isLast = false,
    bool stackOnNarrow = false,
  }) {
    final c = context.ss;
    return Container(
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: c.line, width: 1)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final labelCol = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
              if (subtitle != null && subtitle.isNotEmpty)
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: c.muted),
                ),
            ],
          );

          if (stackOnNarrow && constraints.maxWidth < 430) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                labelCol,
                const SizedBox(height: 10),
                trailing,
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: labelCol),
              const SizedBox(width: 12),
              trailing,
            ],
          );
        },
      ),
    );
  }
}
