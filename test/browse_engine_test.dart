import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speedsharemob/services/browse_engine.dart';
import 'package:speedsharemob/services/settings_controller.dart';

void main() {
  test('BrowseEngine serves Sync (403/200/206) and Stream catalog over HTTP', () async {
    final tempRoot = await Directory.systemTemp.createTemp('ss_browse_');
    final sharedDir = Directory('${tempRoot.path}/shared');
    await sharedDir.create(recursive: true);

    final sampleTxt = File('${sharedDir.path}/notes.txt');
    await sampleTxt.writeAsString('Hello SpeedShare Sync & Stream!');
    final sampleMp3 = File('${sharedDir.path}/track.mp3');
    await sampleMp3.writeAsBytes(List<int>.generate(64, (i) => i));

    SharedPreferences.setMockInitialValues({
      'deviceName': 'BrowseHost',
      'sync_shared_paths': [sharedDir.path],
      'downloadPath': tempRoot.path,
      'saveHistory': true,
    });

    final settings = SettingsController();
    await settings.load();

    final host = BrowseEngine();
    host.sharedPaths = [sharedDir.path];

    try {
      final started = await host.startDeviceSharing();
      expect(started, isTrue);
      expect(host.isSharing, isTrue);
      expect(host.accessCode, isNotNull);
      final pin = host.accessCode!;
      final port = host.syncServerPort;

      // 1. /api/info without PIN
      final infoRes = await http.get(Uri.parse('http://127.0.0.1:$port/api/info'));
      expect(infoRes.statusCode, 200);
      final infoJson = json.decode(infoRes.body) as Map<String, dynamic>;
      expect(infoJson['deviceName'], 'BrowseHost');

      // 2. Wrong PIN rejected with 403
      final badPinRes = await http.get(
        Uri.parse('http://127.0.0.1:$port/api/files?path=/&code=0000'),
      );
      expect(badPinRes.statusCode, 403);

      // 3. Valid PIN lists shared root
      final rootRes = await http.get(
        Uri.parse('http://127.0.0.1:$port/api/files?path=/&code=$pin'),
      );
      expect(rootRes.statusCode, 200);
      final rootList = json.decode(rootRes.body) as List<dynamic>;
      expect(rootList.length, 1);
      expect(rootList.first['name'], 'shared');

      // 4. Range request returns 206 Partial Content
      final rangeRes = await http.get(
        Uri.parse(
          'http://127.0.0.1:$port/api/download?file=${Uri.encodeComponent(sampleTxt.path)}&code=$pin&preview=true',
        ),
        headers: {'Range': 'bytes=0-4'},
      );
      expect(rangeRes.statusCode, 206);
      expect(rangeRes.body, 'Hello');

      // 5. Path traversal outside shared root blocked with 403
      final traversalRes = await http.get(
        Uri.parse(
          'http://127.0.0.1:$port/api/download?file=${Uri.encodeComponent("/etc/passwd")}&code=$pin',
        ),
      );
      expect(traversalRes.statusCode, 403);
    } finally {
      await host.stopDeviceSharing();
      host.dispose();
      await tempRoot.delete(recursive: true);
    }
  });
}
