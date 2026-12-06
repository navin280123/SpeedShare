import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speedsharemob/main.dart';
import 'package:speedsharemob/models/browse_models.dart';
import 'package:speedsharemob/screens/browse_screen.dart';
import 'package:speedsharemob/services/browse_engine.dart';
import 'package:speedsharemob/services/nearby_engine.dart';
import 'package:speedsharemob/services/settings_controller.dart';
import 'package:speedsharemob/services/transfer_history_service.dart';
import 'package:speedsharemob/theme/speedshare_theme.dart';
import 'package:speedsharemob/widgets/app_tour_overlay.dart';
import 'package:speedsharemob/widgets/speedshare_components.dart';

void main() {
  testWidgets('Desktop responsive layout renders, switches theme & opens sheets', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({
      'darkMode': false,
      'deviceName': 'Test Desktop',
      'receiveFilesEnabled': false,
      kOnboardingCompletedKey: true,
    });

    await tester.pumpWidget(const MyApp(initialDarkMode: false));
    await tester.pump(const Duration(milliseconds: 500));

    // Sidebar brand & navigation items
    expect(find.text('SpeedShare'), findsOneWidget);
    expect(find.text('Nearby'), findsWidgets);
    expect(find.text('Activity'), findsOneWidget);
    expect(find.text('Browse'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    // Nearby desktop 2-col cards
    expect(find.text('Send files'), findsOneWidget);
    expect(find.text('Send to any browser'), findsOneWidget);
    expect(find.text('Connect by IP'), findsOneWidget);

    // Open Hotspot sheet via No Wi-Fi?
    await tester.tap(find.text('No Wi-Fi?'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('No Wi-Fi? Use a hotspot'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pump(const Duration(milliseconds: 250));

    // Navigate to Activity
    await tester.tap(find.text('Activity'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Sent'), findsOneWidget);
    expect(find.text('Received'), findsOneWidget);

    // Navigate to Browse
    await tester.tap(find.text('Browse'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Nearby devices'), findsOneWidget);
    expect(find.text('Share this device'), findsOneWidget);
    expect(find.text('Scan again'), findsNothing);

    // Navigate to Settings
    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Device name'), findsOneWidget);
    expect(find.text('Receive files'), findsOneWidget);
    expect(find.text('Dark theme'), findsOneWidget);
    expect(find.text('Transfer port'), findsOneWidget);

    // Toggle dark theme live
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is SsSwitch && w.semanticLabel == 'Dark theme',
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(darkModeNotifier.value, isTrue);

    // Open Permissions sheet
    await tester.tap(find.text('Review'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Why we ask for access'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(milliseconds: 250));

    // Open About developer sheet
    await tester.tap(find.text('View'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Navin Kumar Verma'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(milliseconds: 250));

    // Flush pending discovery timers cleanly
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Mobile narrow viewport (320x640) renders cleanly without overflow', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({
      'darkMode': false,
      'deviceName': 'Test Phone',
      'receiveFilesEnabled': false,
      kOnboardingCompletedKey: true,
    });

    await tester.pumpWidget(const MyApp(initialDarkMode: false));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Nearby'), findsWidgets);
    expect(find.text('Activity'), findsOneWidget);
    expect(find.text('Browse'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.byTooltip('Send files'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsNothing);

    // Slide horizontally left to switch from Nearby to Activity
    await tester.fling(find.byType(PageView), const Offset(-240, 0), 800);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Sent'), findsOneWidget);

    // Slide horizontally left to Browse
    await tester.fling(find.byType(PageView), const Offset(-240, 0), 800);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Share this device'), findsOneWidget);

    // Slide horizontally right back to Activity
    await tester.fling(find.byType(PageView), const Offset(240, 0), 800);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Sent'), findsOneWidget);

    // Tap Settings fourth bottom tab
    await tester.tap(find.text('Settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Device name'), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);

    // Switch back via Browse bottom tab
    await tester.tap(find.text('Browse').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Share this device'), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('Tablet/split window (760x800) stacks content cleanly with sidebar', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(760, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({
      'darkMode': true,
      'deviceName': 'Tablet Window',
      'receiveFilesEnabled': false,
      kOnboardingCompletedKey: true,
    });

    await tester.pumpWidget(const MyApp(initialDarkMode: true));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('SpeedShare'), findsOneWidget);
    expect(find.text('Send files'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  test('TransferHistoryService records and respects saveHistory setting', () async {
    SharedPreferences.setMockInitialValues({'saveHistory': true});
    final history = TransferHistoryService();
    await history.clearHistory();
    await history.load();

    await history.recordTransfer(
      name: 'Report.pdf',
      path: '/tmp/Report.pdf',
      size: 2048,
      direction: TransferDirection.outgoing,
      peerName: 'MacBook Air',
    );
    expect(history.entries.length, 1);
    expect(history.entries.first.name, 'Report.pdf');
    expect(history.entries.first.direction, TransferDirection.outgoing);

    await history.setSaveHistoryEnabled(false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('saveHistory', false);
    await history.recordTransfer(
      name: 'Ignored.txt',
      path: '/tmp/Ignored.txt',
      size: 128,
      direction: TransferDirection.incoming,
      peerName: 'Pixel 9',
    );
    expect(history.entries.length, 1);
  });

  test('NearbyEngine sends and receives file bit-for-bit over TCP loopback', () async {
    final tempRoot = await Directory.systemTemp.createTemp('ss_loopback_');
    final rxDir = Directory('${tempRoot.path}/rx');
    await rxDir.create(recursive: true);

    final testPort = 45000 + Random().nextInt(10000);
    SharedPreferences.setMockInitialValues({
      'deviceName': 'LoopbackPeer',
      'port': testPort,
      'downloadPath': rxDir.path,
      'saveHistory': true,
      'showNotifications': false,
      'receiveFilesEnabled': true,
    });

    final settings = SettingsController();
    await settings.load();
    await settings.setPort(testPort);
    await settings.setDownloadPath(rxDir.path);
    await TransferHistoryService().clearHistory();
    await TransferHistoryService().load(downloadPath: rxDir.path);

    final srcFile = File('${tempRoot.path}/hello_speedshare.txt');
    const payload = 'SpeedShare loopback transfer verification payload 1234567890!';
    await srcFile.writeAsString(payload);

    final rxEngine = NearbyEngine();
    final txEngine = NearbyEngine();
    rxEngine.downloadDirectoryPath = rxDir.path;

    try {
      await rxEngine.startReceiving(showToast: false);
      expect(rxEngine.isListening, isTrue);

      txEngine.loadFilesFromPaths([srcFile.path], append: false);
      expect(txEngine.selectedFiles.length, 1);

      await txEngine.connectAndSend('127.0.0.1', 'LoopbackPeer');

      final deadline = DateTime.now().add(const Duration(seconds: 6));
      while ((!txEngine.transferComplete || !rxEngine.rxBatchCompleted) &&
          DateTime.now().isBefore(deadline)) {
        await Future.delayed(const Duration(milliseconds: 50));
      }

      expect(txEngine.transferComplete, isTrue);
      expect(rxEngine.rxBatchCompleted, isTrue);

      final receivedFile = File('${rxDir.path}/hello_speedshare.txt');
      expect(await receivedFile.exists(), isTrue);
      expect(await receivedFile.readAsString(), payload);
    } finally {
      rxEngine.dispose();
      txEngine.dispose();
      await tempRoot.delete(recursive: true);
    }
  });

  testWidgets(
    'BrowseScreen keeps media stream link & QR accessible after closing QR sheet',
    (WidgetTester tester) async {
      const connectivityChannel =
          MethodChannel('dev.fluttercommunity.plus/connectivity');
      const connectivityStatusChannel =
          MethodChannel('dev.fluttercommunity.plus/connectivity_status');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(connectivityChannel, (call) async {
        if (call.method == 'check') return ['wifi'];
        return null;
      });
      messenger.setMockMethodCallHandler(
        connectivityStatusChannel,
        (call) async => null,
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(connectivityChannel, null);
        messenger.setMockMethodCallHandler(connectivityStatusChannel, null);
      });

      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final engine = BrowseEngine();
      Directory? tempRoot;
      try {
        late SettingsController settings;
        await tester.runAsync(() async {
          tempRoot = await Directory.systemTemp.createTemp('ss_stream_qr_');
          final sampleMp3 = File('${tempRoot!.path}/song.mp3');
          await sampleMp3.writeAsBytes(List<int>.generate(64, (i) => i));

          SharedPreferences.setMockInitialValues({
            'deviceName': 'StreamHost',
            'downloadPath': tempRoot!.path,
            'saveHistory': false,
          });

          settings = SettingsController();
          await settings.load();

          engine.hostedMediaList.add(
            StreamMediaItem(
              id: 'track_1',
              path: sampleMp3.path,
              name: 'song.mp3',
              type: StreamMediaType.audio,
              size: 64,
              extension: 'MP3',
            ),
          );
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: SpeedShareTheme.light(),
            home: Scaffold(
              body: ListenableBuilder(
                listenable: engine,
                builder: (_, __) => BrowseScreen(
                  engine: engine,
                  settings: settings,
                  isDesktopShell: false,
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        expect(engine.isSharing, isFalse);
        final startBtn = find.text('Start media stream');
        await tester.ensureVisible(startBtn);
        await tester.tap(startBtn);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        // Auto-opened QR modal shows Media stream player + stream URL
        expect(find.text('Media stream player'), findsOneWidget);
        expect(find.text(engine.streamShareUrl), findsWidgets);

        // User crosses (closes) the QR modal
        await tester.tap(find.byTooltip('Close'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Media stream player'), findsNothing);

        // Stream PIN, URL link, QR code button, and Show QR + Stop stream stay visible
        expect(find.text(engine.accessCode!), findsOneWidget);
        expect(find.text(engine.streamShareUrl), findsOneWidget);
        expect(find.text('QR code'), findsOneWidget);
        expect(find.text('Show QR'), findsOneWidget);
        expect(find.text('Stop stream'), findsOneWidget);

        // Re-opening QR via Show QR works
        final showQrBtn = find.text('Show QR');
        await tester.ensureVisible(showQrBtn);
        await tester.tap(showQrBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Media stream player'), findsOneWidget);

        await tester.tap(find.byTooltip('Close'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        // Re-opening QR via the URL box QR code button also works
        final qrBtn = find.text('QR code');
        await tester.ensureVisible(qrBtn);
        await tester.tap(qrBtn);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Media stream player'), findsOneWidget);

        await tester.tap(find.byTooltip('Close'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      } finally {
        await tester.runAsync(() async {
          await engine.stopStreamHosting(quiet: true);
          engine.dispose();
          if (tempRoot != null && await tempRoot!.exists()) {
            await tempRoot!.delete(recursive: true);
          }
        });
      }
    },
  );

  testWidgets(
    'First-run Welcome Tour shows on fresh open, steps across tabs, persists, and replays from Settings',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({
        'darkMode': false,
        'deviceName': 'New User Phone',
        'receiveFilesEnabled': false,
      });

      await tester.pumpWidget(const MyApp(initialDarkMode: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      // Step 1: Spotlight on Nearby Radar + interactive Scan now action
      expect(find.text('Tap a device to send'), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text('Tap a device to send'),
          matching: find.byType(Material),
        ),
        findsWidgets,
      );
      expect(find.text('1 of 5 · Nearby Radar'), findsOneWidget);
      await tester.tap(find.text('Scan now'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Scanning…'), findsOneWidget);

      // Step 2: Spotlight on Send Files dock
      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Queue photos, videos & docs'), findsOneWidget);

      // Interactive tap on the highlighted spotlight area advances to Step 3
      await tester.tap(find.byTooltip('Tap to continue'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Two-way browser sharing'), findsOneWidget);

      // Step 4: Switches live to Activity tab and spotlights segmented filter
      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('Track speed, ETA & history'), findsOneWidget);
      expect(find.text('Sent'), findsOneWidget);

      // Step 5: Switches live to Browse tab and spotlights Share this device
      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text('PIN-protected folders & media'), findsOneWidget);
      expect(find.text('Share this device'), findsOneWidget);

      // Finish tour & verify persistence + return to Nearby Home page
      await tester.tap(find.text('Finish'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('PIN-protected folders & media'), findsNothing);
      expect(find.text('Send files'), findsOneWidget);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(kOnboardingCompletedKey), isTrue);

      // Replay tour from Settings tab
      await tester.tap(find.text('Settings'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final startTourBtn = find.text('Start');
      await tester.ensureVisible(startTourBtn);
      await tester.tap(startTourBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Tap a device to send'), findsOneWidget);

      // Skip closes cleanly
      await tester.tap(find.text('Skip'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Tap a device to send'), findsNothing);

      await tester.pump(const Duration(seconds: 3));
    },
  );
}
