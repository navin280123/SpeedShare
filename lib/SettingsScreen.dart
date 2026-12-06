import 'package:flutter/material.dart';
import 'package:speedsharemob/screens/settings_screen_view.dart';
import 'package:speedsharemob/services/settings_controller.dart';

/// Standalone SettingsScreen wrapper preserving external constructor compatibility.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final SettingsController _settings = SettingsController();

  @override
  void initState() {
    super.initState();
    _settings.load();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _settings,
      builder: (context, _) {
        return Scaffold(
          body: SafeArea(
            child: SettingsScreenView(
              settings: _settings,
              isDesktopShell: MediaQuery.of(context).size.width >= 720,
              onBack: Navigator.canPop(context)
                  ? () => Navigator.of(context).pop()
                  : null,
            ),
          ),
        );
      },
    );
  }
}
