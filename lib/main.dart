import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player_win/video_player_win_plugin.dart';

import 'package:speedsharemob/MainScreen.dart';
import 'package:speedsharemob/NotificationService.dart';
import 'package:speedsharemob/SharedContentService.dart';
import 'package:speedsharemob/BackgroundService.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';

final ValueNotifier<bool> darkModeNotifier = ValueNotifier<bool>(false);

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && Platform.isWindows) {
    WindowsVideoPlayer.registerWith();
  }
  BackgroundService.initialize(); // Register foreground service notification channel
  await NotificationService().initialize();
  await SharedContentService().initialize(initialArgs: args);
  // Load settings
  final prefs = await SharedPreferences.getInstance();
  final bool darkMode = prefs.getBool('darkMode') ?? false;
  darkModeNotifier.value = darkMode;

  // Bug 2: Clean up orphaned .speedshare_tmp files from any previous force-close
  await _cleanOrphanedTempFiles(prefs);

  runApp(const MyApp());
}

/// Deletes any leftover .speedshare_tmp partial-download files.
/// Called at startup so force-killed sessions never leave ghost files.
Future<void> _cleanOrphanedTempFiles(SharedPreferences prefs) async {
  try {
    final String? savedPath = prefs.getString('downloadPath');
    Directory dir;
    if (savedPath != null && savedPath.trim().isNotEmpty) {
      dir = Directory(savedPath.trim());
    } else if (Platform.isAndroid) {
      dir = Directory('/storage/emulated/0/Download/speedshare');
    } else {
      final base = await getApplicationDocumentsDirectory();
      dir = Directory('${base.path}/speedshare');
    }
    if (await dir.exists()) {
      await for (final entity in dir.list()) {
        if (entity is File && entity.path.endsWith('.speedshare_tmp')) {
          try { await entity.delete(); } catch (_) {}
        }
      }
    }
  } catch (_) {}
}

class MyApp extends StatelessWidget {
  final bool? initialDarkMode;

  const MyApp({super.key, this.initialDarkMode});

  /// Convenience method to update dark mode instantly from anywhere (e.g., SettingsScreen)
  static void updateDarkMode(bool isDark) {
    darkModeNotifier.value = isDark;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: darkModeNotifier,
      builder: (context, isDarkMode, _) {
        return MaterialApp(
          title: 'SpeedShare',
          theme: SpeedShareTheme.light(),
          darkTheme: SpeedShareTheme.dark(),
          themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
          home: const MainScreen(),
          debugShowCheckedModeBanner: false,
        );
      },
    );
  }
}
