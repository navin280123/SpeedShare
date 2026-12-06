import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speedsharemob/DeviceNameManager.dart';
import 'package:speedsharemob/NetworkHelper.dart';
import 'package:speedsharemob/main.dart';
import 'package:speedsharemob/services/transfer_history_service.dart';

/// Centralized persisted settings state shared across Nearby, Activity, Browse, and Settings.
class SettingsController extends ChangeNotifier {
  static final SettingsController _instance = SettingsController._internal();
  factory SettingsController() => _instance;
  SettingsController._internal();

  String deviceName = 'SpeedShare Device';
  bool darkMode = false;
  bool receiveEnabled = true;
  bool showNotifications = true;
  String downloadPath = '';
  bool saveHistory = true;
  int port = 8080;
  String localIp = '';
  bool batteryOptimizationGranted = false;
  bool loading = false;
  bool _loadedOnce = false;

  /// Optional callbacks registered by engines so live port / receive / name edits take effect immediately.
  Future<void> Function(bool enabled)? onReceiveToggleChanged;
  Future<void> Function(int newPort)? onPortChanged;
  Future<void> Function(String newPath)? onDownloadPathChanged;

  Future<void> load() async {
    if (!_loadedOnce) {
      loading = true;
      notifyListeners();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final loadedName = await DeviceNameManager.getDeviceName();
      final resolvedPath = await _resolveDownloadPath(prefs);

      bool batteryGranted = false;
      if (!kIsWeb && Platform.isAndroid) {
        try {
          batteryGranted = await Permission.ignoreBatteryOptimizations.isGranted
              .timeout(const Duration(milliseconds: 300));
        } catch (_) {}
      }

      deviceName = loadedName;
      darkMode = prefs.getBool('darkMode') ?? false;
      receiveEnabled = prefs.getBool('receiveFilesEnabled') ?? true;
      showNotifications = prefs.getBool('showNotifications') ?? true;
      port = prefs.getInt('port') ?? 8080;
      downloadPath = resolvedPath;
      saveHistory = prefs.getBool('saveHistory') ?? true;
      batteryOptimizationGranted = batteryGranted;
      _loadedOnce = true;
      loading = false;

      MyApp.updateDarkMode(darkMode);
      await TransferHistoryService().setSaveHistoryEnabled(saveHistory);
      notifyListeners();
    } catch (e) {
      debugPrint('SettingsController.load error: $e');
      _loadedOnce = true;
      loading = false;
      notifyListeners();
    }
    await refreshLocalIp();
  }

  Future<String> _resolveDownloadPath(SharedPreferences prefs) async {
    final saved = prefs.getString('downloadPath');
    if (saved != null && saved.trim().isNotEmpty) {
      return saved.trim();
    }
    try {
      if (!kIsWeb && Platform.isAndroid) {
        return '/storage/emulated/0/Download/speedshare';
      }
      if (!kIsWeb &&
          (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
        final downloads = await getDownloadsDirectory()
            .timeout(const Duration(milliseconds: 350));
        if (downloads != null) {
          return '${downloads.path}${Platform.pathSeparator}speedshare';
        }
      }
      final docs = await getApplicationDocumentsDirectory()
          .timeout(const Duration(milliseconds: 350));
      return '${docs.path}/speedshare';
    } catch (_) {
      return 'Downloads/speedshare';
    }
  }

  Future<void> refreshLocalIp() async {
    try {
      final ip = await NetworkHelper.getLocalIpAddress();
      localIp = ip ?? '';
    } catch (_) {
      localIp = '';
    }
    notifyListeners();
  }

  Future<void> setDeviceName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    deviceName = trimmed;
    await DeviceNameManager.setDeviceName(trimmed);
    notifyListeners();
  }

  Future<String> shuffleDeviceName() async {
    final next = DeviceNameManager.generateRandomName();
    await setDeviceName(next);
    return next;
  }

  Future<void> setDarkMode(bool value) async {
    darkMode = value;
    MyApp.updateDarkMode(value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('darkMode', value);
    notifyListeners();
  }

  Future<void> setReceiveEnabled(bool value) async {
    receiveEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('receiveFilesEnabled', value);
    notifyListeners();
    if (onReceiveToggleChanged != null) {
      await onReceiveToggleChanged!(value);
    }
  }

  Future<void> setShowNotifications(bool value) async {
    showNotifications = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('showNotifications', value);
    notifyListeners();
  }

  Future<void> setSaveHistory(bool value) async {
    saveHistory = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('saveHistory', value);
    await TransferHistoryService().setSaveHistoryEnabled(value);
    notifyListeners();
  }

  Future<void> setDownloadPath(String path) async {
    downloadPath = path.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('downloadPath', downloadPath);
    notifyListeners();
    if (onDownloadPathChanged != null) {
      await onDownloadPathChanged!(downloadPath);
    }
  }

  Future<void> setPort(int newPort) async {
    if (newPort <= 1024 || newPort >= 65535) return;
    if (port == newPort) return;
    port = newPort;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('port', newPort);
    notifyListeners();
    if (onPortChanged != null) {
      await onPortChanged!(newPort);
    }
  }

  Future<void> refreshBatteryStatus() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        batteryOptimizationGranted =
            await Permission.ignoreBatteryOptimizations.isGranted;
        notifyListeners();
      } catch (_) {}
    }
  }

  Future<void> resetAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await load();
    if (onReceiveToggleChanged != null) {
      await onReceiveToggleChanged!(receiveEnabled);
    }
    if (onPortChanged != null) {
      await onPortChanged!(port);
    }
  }
}
