import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';
import 'package:speedsharemob/widgets/speedshare_components.dart';
import 'package:url_launcher/url_launcher.dart';

class DeviceAccessGuideModal extends StatefulWidget {
  final String url;
  final String? pin;
  final String title;
  final String subtitle;
  final IconData icon;

  const DeviceAccessGuideModal({
    super.key,
    required this.url,
    this.pin,
    this.title = 'Open in a browser',
    this.subtitle = 'Access from any device without installing an app',
    this.icon = Icons.language_rounded,
  });

  static Future<void> show(
    BuildContext context, {
    required String url,
    String? pin,
    String title = 'Open in a browser',
    String subtitle = 'Access from any device without installing an app',
    IconData icon = Icons.language_rounded,
  }) {
    return showSsSheet(
      context: context,
      maxWidth: 440,
      builder: (_) => DeviceAccessGuideModal(
        url: url,
        pin: pin,
        title: title,
        subtitle: subtitle,
        icon: icon,
      ),
    );
  }

  @override
  State<DeviceAccessGuideModal> createState() => _DeviceAccessGuideModalState();
}

class _DeviceAccessGuideModalState extends State<DeviceAccessGuideModal> {
  int _selectedOs = 0;
  bool _showAppLinks = false;

  static const List<_OsGuideItem> _osList = [
    _OsGuideItem(
      os: 'iOS',
      summary: 'Open Safari, enter the address, then tap a file to save it to Files.',
      appUrl: null,
      appLabel: null,
    ),
    _OsGuideItem(
      os: 'Android',
      summary: 'Open Chrome, scan the QR code or enter the address.',
      appUrl:
          'https://play.google.com/store/apps/details?id=com.navnit.speedshare&hl=en_IN',
      appLabel: 'Get on Google Play',
    ),
    _OsGuideItem(
      os: 'Windows',
      summary: 'Open Edge or Chrome and paste the address.',
      appUrl: 'https://apps.microsoft.com/detail/9pfbqjvlrwng?hl=en-GB&gl=IN',
      appLabel: 'Get from Microsoft Store',
    ),
    _OsGuideItem(
      os: 'macOS',
      summary: 'Open Safari or Chrome. Media can also open in VLC.',
      appUrl:
          'https://github.com/navin280123/SpeedShare/blob/main/installers/Speed%20Share.dmg',
      appLabel: 'Download macOS (.dmg)',
    ),
    _OsGuideItem(
      os: 'Linux',
      summary: 'Open any browser, or use wget or curl.',
      appUrl:
          'https://github.com/navin280123/SpeedShare/blob/main/installers/speedshare_amd64.deb',
      appLabel: 'Download Linux (.deb)',
    ),
  ];

  Future<void> _openExternalUrl(String url) async {
    try {
      final uri = Uri.parse(url);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        await launchUrl(uri);
      }
    } catch (e) {
      if (mounted) {
        showSpeedShareToast(context, 'Could not open link: $e', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    final os = _osList[_selectedOs];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                    Text(
                      widget.subtitle,
                      style: TextStyle(fontSize: 12.5, color: c.muted),
                    ),
                  ],
                ),
              ),
              SsIconButton(
                icon: Icons.close_rounded,
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Crisp QR Code
          Center(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: c.line),
              ),
              child: QrImageView(
                data: widget.url,
                version: QrVersions.auto,
                size: 168,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Color(0xFF0E1726),
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Color(0xFF0E1726),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // URL box
          SsUrlBox(
            text: widget.url,
            actions: [
              SsButton(
                label: 'Copy',
                small: true,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: widget.url));
                  showSpeedShareToast(context, 'URL copied');
                },
              ),
            ],
          ),

          if (widget.pin != null && widget.pin!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: c.accentSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.accent.withValues(alpha: 0.35)),
              ),
              child: Row(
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
                  Text(
                    widget.pin!,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 3,
                      color: c.accent,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 4),
                  SsIconButton(
                    icon: Icons.copy_rounded,
                    color: c.accent,
                    tooltip: 'Copy PIN',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: widget.pin!));
                      showSpeedShareToast(context, 'PIN copied');
                    },
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),

          // OS pills
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (int i = 0; i < _osList.length; i++) ...[
                  SsPillChip(
                    label: _osList[i].os,
                    selected: _selectedOs == i,
                    onTap: () => setState(() => _selectedOs = i),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '${os.summary} Both devices need the same Wi-Fi or hotspot.',
            style: TextStyle(fontSize: 13, color: c.muted),
          ),

          if (os.appUrl != null) ...[
            const SizedBox(height: 10),
            SsButton(
              label: os.appLabel ?? 'Get app',
              icon: Icons.download_rounded,
              small: true,
              expand: true,
              onPressed: () => _openExternalUrl(os.appUrl!),
            ),
          ],

          const SizedBox(height: 8),
          TextButton(
            onPressed: () => setState(() => _showAppLinks = !_showAppLinks),
            child: Text(
              _showAppLinks
                  ? 'Hide app download links'
                  : 'Install native SpeedShare app',
            ),
          ),

          if (_showAppLinks) ...[
            const SizedBox(height: 4),
            for (final item in _osList.where((e) => e.appUrl != null)) ...[
              SsRowTile(
                leading: const SsIconBox(icon: Icons.download_rounded),
                title: item.os,
                subtitle: item.appLabel,
                onTap: () => _openExternalUrl(item.appUrl!),
              ),
              const SizedBox(height: 6),
            ],
          ],
        ],
      ),
    );
  }
}

class _OsGuideItem {
  final String os;
  final String summary;
  final String? appUrl;
  final String? appLabel;

  const _OsGuideItem({
    required this.os,
    required this.summary,
    required this.appUrl,
    required this.appLabel,
  });
}
