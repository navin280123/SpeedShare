import 'package:flutter/material.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';
import 'package:speedsharemob/widgets/speedshare_components.dart';
import 'package:url_launcher/url_launcher.dart';

class DeveloperDetailsScreen extends StatelessWidget {
  const DeveloperDetailsScreen({super.key});

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ss;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Column(
          children: [
            SsPageHeader(
              title: 'About developer',
              subtitle: 'Creator of SpeedShare',
              trailing: SsIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: 'Back',
                backgroundColor: c.surface2,
                color: c.ink,
                size: 38,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SsCard(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              Container(
                                width: 88,
                                height: 88,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: c.line, width: 1.5),
                                  color: c.surface2,
                                ),
                                child: ClipOval(
                                  child: Image.network(
                                    'https://avatars.githubusercontent.com/u/103583078?s=400&u=80572f8430b374171aaa46ee2d9c67c3b62c3b65&v=4',
                                    width: 88,
                                    height: 88,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Icon(
                                      Icons.person_rounded,
                                      size: 44,
                                      color: c.accent,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'Navin Kumar Verma',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  color: c.ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Flutter developer and creator of SpeedShare',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 13.5, color: c.muted),
                              ),
                              const SizedBox(height: 16),
                              SsRowTile(
                                leading: const SsIconBox(
                                  icon: Icons.email_outlined,
                                ),
                                title: 'Email',
                                subtitle: 'kumarnavinverma7@gmail.com',
                                trailing: Icon(
                                  Icons.open_in_new_rounded,
                                  size: 16,
                                  color: c.muted,
                                ),
                                onTap: () => _launchUrl(
                                  'mailto:kumarnavinverma7@gmail.com',
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Links',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: c.ink,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SsRowTile(
                          leading: const SsIconBox(icon: Icons.code_rounded),
                          title: 'GitHub',
                          subtitle: '@navin280123',
                          trailing: Icon(
                            Icons.open_in_new_rounded,
                            size: 16,
                            color: c.muted,
                          ),
                          onTap: () => _launchUrl('https://github.com/navin280123'),
                        ),
                        const SizedBox(height: 8),
                        SsRowTile(
                          leading: const SsIconBox(
                            icon: Icons.work_outline_rounded,
                          ),
                          title: 'LinkedIn',
                          subtitle: 'in/navin-kumar-verma',
                          trailing: Icon(
                            Icons.open_in_new_rounded,
                            size: 16,
                            color: c.muted,
                          ),
                          onTap: () => _launchUrl(
                            'https://www.linkedin.com/in/navin-kumar-verma/',
                          ),
                        ),
                        const SizedBox(height: 8),
                        SsRowTile(
                          leading: const SsIconBox(
                            icon: Icons.camera_alt_outlined,
                          ),
                          title: 'Instagram',
                          subtitle: '@navin.2801',
                          trailing: Icon(
                            Icons.open_in_new_rounded,
                            size: 16,
                            color: c.muted,
                          ),
                          onTap: () => _launchUrl(
                            'https://www.instagram.com/navin.2801/',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
