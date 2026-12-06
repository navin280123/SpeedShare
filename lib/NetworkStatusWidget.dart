import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:speedsharemob/NetworkHelper.dart';
import 'package:speedsharemob/NetworkSettingsHelper.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';
import 'package:speedsharemob/widgets/speedshare_components.dart';

enum NetworkWidgetMode {
  sender,
  receiver,
  sync,
  general,
}

class NetworkStatusWidget extends StatefulWidget {
  final NetworkWidgetMode mode;
  final VoidCallback? onRetry;

  const NetworkStatusWidget({
    super.key,
    this.mode = NetworkWidgetMode.general,
    this.onRetry,
  });

  static bool _isCellularInterface(String name) =>
      NetworkHelper.isCellularInterface(name);

  static Future<bool> hasLocalNetwork() async {
    try {
      final connectivityResults = await Connectivity().checkConnectivity();
      if (connectivityResults.contains(ConnectivityResult.wifi) ||
          connectivityResults.contains(ConnectivityResult.ethernet)) {
        return true;
      }

      final interfaces = await NetworkInterface.list();
      for (final interface in interfaces) {
        final ifaceName = interface.name.toLowerCase();
        if (ifaceName.contains('lo') ||
            ifaceName.contains('loopback') ||
            _isCellularInterface(ifaceName)) {
          continue;
        }
        for (final addr in interface.addresses) {
          if (addr.type == InternetAddressType.IPv4 &&
              !addr.address.startsWith('127.') &&
              !addr.address.startsWith('169.254.') &&
              !addr.address.startsWith('0.')) {
            return true;
          }
        }
      }
    } catch (_) {}
    return false;
  }

  @override
  State<NetworkStatusWidget> createState() => _NetworkStatusWidgetState();
}

class _NetworkStatusWidgetState extends State<NetworkStatusWidget> {
  bool _isConnected = true;
  Timer? _checkTimer;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  @override
  void initState() {
    super.initState();
    _checkNetwork();
    try {
      _connectivitySubscription = Connectivity().onConnectivityChanged.listen(
        (_) => _checkNetwork(),
        onError: (_) {},
      );
    } catch (_) {}
    _checkTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _checkNetwork();
    });
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    _checkTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkNetwork() async {
    final connected = await NetworkStatusWidget.hasLocalNetwork();
    if (mounted && connected != _isConnected) {
      setState(() => _isConnected = connected);
    }
  }

  void _showHotspotGuideDialog(BuildContext context) {
    showSsSheet(
      context: context,
      builder: (ctx) {
        final c = ctx.ss;
        const steps = [
          ('Turn on the hotspot on one device.', 'Open Personal or Mobile Hotspot in settings.'),
          ('Connect the other device to it.', 'Join the hotspot Wi-Fi from the second device.'),
          ('Open SpeedShare on both.', 'They find each other automatically with zero mobile data.'),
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
                    onPressed: () => Navigator.pop(ctx),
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
                  title: steps[i].$1,
                  subtitle: steps[i].$2,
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
                  Navigator.pop(ctx);
                  NetworkSettingsHelper.openHotspotSettings(context: context);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  String _getDescriptionText() {
    switch (widget.mode) {
      case NetworkWidgetMode.sender:
        return 'Turn on Mobile Hotspot or connect to the same Wi-Fi network as the receiver.';
      case NetworkWidgetMode.receiver:
        return 'Connect to the sender\'s Mobile Hotspot or the same Wi-Fi network to receive files.';
      case NetworkWidgetMode.sync:
      case NetworkWidgetMode.general:
        return 'Connect to a Wi-Fi network or turn on Mobile Hotspot to share and sync files offline.';
    }
  }

  Widget _buildActionButton() {
    switch (widget.mode) {
      case NetworkWidgetMode.sender:
        return SsButton(
          label: 'Turn On Hotspot',
          icon: Icons.wifi_tethering_rounded,
          variant: SsButtonVariant.primary,
          small: true,
          onPressed: () =>
              NetworkSettingsHelper.openHotspotSettings(context: context),
        );
      case NetworkWidgetMode.receiver:
        return SsButton(
          label: 'Connect to Wi-Fi',
          icon: Icons.wifi_rounded,
          variant: SsButtonVariant.primary,
          small: true,
          onPressed: () =>
              NetworkSettingsHelper.openWifiSettings(context: context),
        );
      case NetworkWidgetMode.sync:
      case NetworkWidgetMode.general:
        return SsButton(
          label: 'Network Settings',
          icon: Icons.settings_rounded,
          variant: SsButtonVariant.primary,
          small: true,
          onPressed: () =>
              NetworkSettingsHelper.openWifiSettings(context: context),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isConnected) {
      return const SizedBox.shrink();
    }
    final c = context.ss;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SsCard(
        backgroundColor: c.errorSoft,
        borderColor: c.error.withValues(alpha: 0.45),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SsIconBox(
                  icon: Icons.wifi_off_rounded,
                  backgroundColor: c.surface,
                  iconColor: c.error,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'No Local Network Connection',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: c.ink,
                        ),
                      ),
                      Text(
                        _getDescriptionText(),
                        style: TextStyle(fontSize: 12.5, color: c.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SsButton(
                  label: 'Hotspot Guide',
                  icon: Icons.help_outline_rounded,
                  small: true,
                  onPressed: () => _showHotspotGuideDialog(context),
                ),
                _buildActionButton(),
                if (widget.onRetry != null)
                  SsIconButton(
                    icon: Icons.refresh_rounded,
                    tooltip: 'Retry Connection',
                    backgroundColor: c.surface,
                    color: c.ink,
                    onPressed: () {
                      _checkNetwork();
                      widget.onRetry!();
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
