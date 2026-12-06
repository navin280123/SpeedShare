import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speedsharemob/services/nearby_engine.dart';
import 'package:speedsharemob/services/settings_controller.dart';
import 'package:speedsharemob/services/transfer_history_service.dart';

void main() {
  test(
    'NearbyEngine Web Share allows zero-file start and receives browser uploads',
    () async {
      final tempRoot = await Directory.systemTemp.createTemp('ss_web_upload_');
      final rxDir = Directory('${tempRoot.path}/rx');
      await rxDir.create(recursive: true);

      SharedPreferences.setMockInitialValues({
        'deviceName': 'Pixel Host',
        'downloadPath': rxDir.path,
        'saveHistory': true,
        'showNotifications': false,
        'receiveFilesEnabled': false,
      });

      final settings = SettingsController();
      await settings.load();
      await settings.setDeviceName('Pixel Host');
      await settings.setDownloadPath(rxDir.path);
      await TransferHistoryService().clearHistory();
      await TransferHistoryService().load(downloadPath: rxDir.path);

      final engine = NearbyEngine();
      engine.downloadDirectoryPath = rxDir.path;

      try {
        // 1. Starts even with zero queued files on host
        expect(engine.selectedFiles, isEmpty);
        final started = await engine.startWebShare();
        expect(started, isTrue);
        expect(engine.isWebSharing, isTrue);
        final baseUrl = 'http://127.0.0.1:${engine.webSharePort}';

        // 2. Web portal HTML exposes browser upload UI & API
        final pageRes = await http.get(Uri.parse('$baseUrl/'));
        expect(pageRes.statusCode, 200);
        expect(pageRes.body, contains('Send Files to Pixel Host'));
        expect(pageRes.body, contains('/upload?name='));

        // 3. Binary file upload streams cleanly into rxDir
        final payload = Uint8List.fromList(
          List<int>.generate(1024, (i) => i % 251),
        );
        final up1 = await http.post(
          Uri.parse('$baseUrl/upload?name=photo.bin&index=0&total=1'),
          body: payload,
        );
        expect(up1.statusCode, 200);
        final up1Json = json.decode(up1.body) as Map<String, dynamic>;
        expect(up1Json['ok'], isTrue);
        expect(up1Json['name'], 'photo.bin');
        expect(up1Json['size'], payload.length);
        expect(engine.webShareUploads, 1);
        expect(engine.rxBatchCompleted, isTrue);

        final saved1 = File('${rxDir.path}/photo.bin');
        expect(await saved1.exists(), isTrue);
        expect(await saved1.readAsBytes(), payload);

        // 4. Duplicate upload auto-renames instead of overwriting
        final payload2 = utf8.encode('Second copy from Windows browser');
        final up2 = await http.post(
          Uri.parse('$baseUrl/upload?name=photo.bin&index=0&total=1'),
          body: payload2,
        );
        expect(up2.statusCode, 200);
        final up2Json = json.decode(up2.body) as Map<String, dynamic>;
        expect(up2Json['name'], 'photo (1).bin');
        expect(await File('${rxDir.path}/photo (1).bin').readAsBytes(), payload2);
        expect(await saved1.readAsBytes(), payload);

        // 5. Path traversal attempt is sanitized strictly inside rxDir
        final travRes = await http.post(
          Uri.parse(
            '$baseUrl/upload?name=${Uri.encodeComponent("../../evil.txt")}&index=0&total=1',
          ),
          body: utf8.encode('safe inside rx'),
        );
        expect(travRes.statusCode, 200);
        final travJson = json.decode(travRes.body) as Map<String, dynamic>;
        expect(travJson['name'], 'evil.txt');
        expect(await File('${rxDir.path}/evil.txt').exists(), isTrue);

        // 6. Recorded in incoming TransferHistory
        final history = TransferHistoryService().entries;
        expect(
          history.any(
            (e) =>
                e.name == 'photo.bin' &&
                e.direction == TransferDirection.incoming,
          ),
          isTrue,
        );
      } finally {
        await engine.stopWebShare();
        engine.dispose();
        if (await tempRoot.exists()) {
          await tempRoot.delete(recursive: true);
        }
      }
    },
  );
}
