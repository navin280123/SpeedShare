import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:mime/mime.dart';
import 'package:open_file/open_file.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speedsharemob/BackgroundService.dart';
import 'package:speedsharemob/FastFilePicker.dart';
import 'package:speedsharemob/NetworkHelper.dart';
import 'package:speedsharemob/NotificationService.dart';
import 'package:speedsharemob/WebPortalHtml.dart';
import 'package:speedsharemob/models/browse_models.dart';
import 'package:speedsharemob/services/settings_controller.dart';
import 'package:speedsharemob/services/transfer_history_service.dart';
import 'package:speedsharemob/widgets/speedshare_components.dart';

class BrowseToastEvent {
  final String message;
  final bool isError;

  const BrowseToastEvent({required this.message, this.isError = false});
}

/// Unified Storage Sync (8082/8083) and Media Stream (8084/8085) engine.
/// Maintains 100% protocol parity with SyncScreen and StreamScreen.
class BrowseEngine extends ChangeNotifier {
  BrowseEngine();

  final SettingsController _settings = SettingsController();
  final TransferHistoryService _history = TransferHistoryService();

  bool _initialized = false;
  bool _disposed = false;

  final StreamController<BrowseToastEvent> _toastController =
      StreamController<BrowseToastEvent>.broadcast();
  Stream<BrowseToastEvent> get toasts => _toastController.stream;

  // ── Host Sharing State ────────────────────────────────────────────────────
  HttpServer? _storageServer;
  RawDatagramSocket? _syncDiscoverySocket;
  HttpServer? _streamServer;
  RawDatagramSocket? _streamDiscoverySocket;

  int syncServerPort = 8082;
  int streamServerPort = 8084;
  String? accessCode;
  bool isSharing = false;
  bool isStreamHosting = false;
  bool isLoadingMedia = false;
  String? hostIp;

  List<String> sharedPaths = [];
  DateTimeRange? hostCameraDateRange;
  final List<StreamMediaItem> hostedMediaList = [];
  final Map<String, ConnectedClient> connectedSyncClients = {};
  final Map<String, ConnectedStreamClient> connectedStreamListeners = {};

  // ── Remote Discovery & Browser State ──────────────────────────────────────
  final Map<String, BrowseHostDevice> _hostsByIp = {};
  List<BrowseHostDevice> get discoveredHosts {
    final list = _hostsByIp.values.toList();
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  bool isDiscovering = false;
  bool _isTcpStreamScanning = false;
  Timer? _discoveryTimer;

  BrowseHostDevice? pendingUnlockHost;
  BrowseHostDevice? selectedHost;
  bool isUnlocked = false;
  bool isUnlocking = false;
  String? unlockError;
  bool isLoadingRemote = false;
  String currentRemotePath = '/';
  List<RemoteFileInfo> remoteFiles = [];
  List<StreamMediaItem> remoteStreamCatalog = [];
  DateTimeRange? selectedDateRange;
  final List<DownloadTask> downloadQueue = [];
  final Map<String, String> _devicePins = {};

  // ── Persistent Audio Player State ─────────────────────────────────────────
  AudioPlayer? _audioPlayer;
  StreamMediaItem? currentAudioItem;
  String? currentAudioUrl;
  String currentAudioSourceName = '';
  bool currentAudioIsLocal = false;
  bool isAudioPlaying = false;
  Duration audioPosition = Duration.zero;
  Duration audioDuration = Duration.zero;
  double audioVolume = 1.0;
  bool isAudioLoop = false;
  bool isAudioShuffle = false;
  StreamSubscription? _audioPosSub;
  StreamSubscription? _audioDurSub;
  StreamSubscription? _audioStateSub;
  StreamSubscription? _audioCompleteSub;

  String get syncShareUrl =>
      'http://${hostIp ?? (_settings.localIp.isNotEmpty ? _settings.localIp : "192.168.x.x")}:$syncServerPort';

  String get streamShareUrl =>
      'http://${hostIp ?? (_settings.localIp.isNotEmpty ? _settings.localIp : "192.168.x.x")}:$streamServerPort';

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  void _emitToast(String message, {bool isError = false}) {
    if (!_disposed && !_toastController.isClosed) {
      _toastController.add(BrowseToastEvent(message: message, isError: isError));
    }
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    _initAudioPlayer();
    await _loadHostSettings();
    await _loadHostIp();
    await _initDiscoverySockets();
    _startPeriodicDiscovery();
    refreshDiscovery();
  }

  void _initAudioPlayer() {
    try {
      _audioPlayer = AudioPlayer();
      _audioPosSub = _audioPlayer!.onPositionChanged.listen((pos) {
        audioPosition = pos;
        _safeNotify();
      });
      _audioDurSub = _audioPlayer!.onDurationChanged.listen((dur) {
        audioDuration = dur;
        _safeNotify();
      });
      _audioStateSub = _audioPlayer!.onPlayerStateChanged.listen((state) {
        isAudioPlaying = state == PlayerState.playing;
        _safeNotify();
      });
      _audioCompleteSub = _audioPlayer!.onPlayerComplete.listen((_) {
        if (isAudioLoop) {
          _audioPlayer?.seek(Duration.zero);
          _audioPlayer?.resume();
        } else {
          playNextAudio();
        }
      });
    } catch (e) {
      debugPrint('AudioPlayer init skipped: $e');
    }
  }

  Future<void> _loadHostIp() async {
    try {
      final ip = await NetworkHelper.getLocalIpAddress();
      if (ip != null && ip.isNotEmpty) {
        hostIp = ip;
        _safeNotify();
      }
    } catch (_) {}
  }

  Future<void> _loadHostSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedPaths = prefs.getStringList('sync_shared_paths') ?? [];
      if (savedPaths.isEmpty) {
        final List<String> defaults = [];
        try {
          if (!kIsWeb && Platform.isAndroid) {
            defaults.add('/storage/emulated/0/Download');
            defaults.add('/storage/emulated/0/DCIM/Camera');
            defaults.add('/storage/emulated/0/Pictures');
          } else if (!kIsWeb &&
              (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
            final dl = await getDownloadsDirectory();
            if (dl != null) {
              defaults.add(dl.path);
            } else {
              final docs = await getApplicationDocumentsDirectory();
              defaults.add(docs.path);
            }
          } else {
            final docs = await getApplicationDocumentsDirectory();
            defaults.add(docs.path);
          }
        } catch (_) {}
        sharedPaths = defaults;
      } else {
        sharedPaths = List<String>.from(savedPaths);
      }

      final startStr = prefs.getString('sync_camera_start_date');
      final endStr = prefs.getString('sync_camera_end_date');
      if (startStr != null && endStr != null) {
        final start = DateTime.tryParse(startStr);
        final end = DateTime.tryParse(endStr);
        if (start != null && end != null) {
          hostCameraDateRange = DateTimeRange(start: start, end: end);
        }
      }
      _safeNotify();
    } catch (e) {
      debugPrint('Error loading browse settings: $e');
    }
  }

  Future<void> _saveHostSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('sync_shared_paths', sharedPaths);
      if (hostCameraDateRange != null) {
        await prefs.setString(
          'sync_camera_start_date',
          hostCameraDateRange!.start.toIso8601String(),
        );
        await prefs.setString(
          'sync_camera_end_date',
          hostCameraDateRange!.end.toIso8601String(),
        );
      } else {
        await prefs.remove('sync_camera_start_date');
        await prefs.remove('sync_camera_end_date');
      }
    } catch (_) {}
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // DISCOVERY (UDP 8083 SYNC + UDP 8085 STREAM + HTTP FALLBACK)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> _initDiscoverySockets() async {
    // 1. Sync Discovery UDP 8083
    try {
      try {
        _syncDiscoverySocket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          8083,
          reuseAddress: true,
        );
      } catch (_) {
        _syncDiscoverySocket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          8083,
        );
      }
      _syncDiscoverySocket?.broadcastEnabled = true;
      try {
        _syncDiscoverySocket?.joinMulticast(InternetAddress('239.255.255.250'));
      } catch (_) {}
      _syncDiscoverySocket?.listen(
        (event) {
          if (event == RawSocketEvent.read) {
            final dg = _syncDiscoverySocket?.receive();
            if (dg != null) _handleSyncDatagram(dg);
          }
        },
        onError: (e) {
          if (e is SocketException &&
              (e.osError?.errorCode == 65 || e.osError?.errorCode == 51)) {
            return;
          }
        },
      );
    } catch (e) {
      debugPrint('Sync discovery socket init error: $e');
    }

    // 2. Stream Discovery UDP 8085
    try {
      try {
        _streamDiscoverySocket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          8085,
          reuseAddress: true,
        );
      } catch (_) {
        _streamDiscoverySocket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          8085,
        );
      }
      _streamDiscoverySocket?.broadcastEnabled = true;
      try {
        _streamDiscoverySocket?.joinMulticast(
          InternetAddress('239.255.255.250'),
        );
      } catch (_) {}
      _streamDiscoverySocket?.listen(
        (event) {
          if (event == RawSocketEvent.read) {
            final dg = _streamDiscoverySocket?.receive();
            if (dg != null) _handleStreamDatagram(dg);
          }
        },
        onError: (e) {
          if (e is SocketException &&
              (e.osError?.errorCode == 65 || e.osError?.errorCode == 51)) {
            return;
          }
        },
      );
    } catch (e) {
      debugPrint('Stream discovery socket init error: $e');
    }
  }

  Future<bool> _isSelfDevice(String incomingIp, String? incomingName) async {
    if (incomingIp == '127.0.0.1' || incomingIp == '::1') return true;
    try {
      if (incomingName != null &&
          incomingName.trim().isNotEmpty &&
          incomingName == _settings.deviceName) {
        return true;
      }
      final interfaces = await NetworkInterface.list();
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (addr.address == incomingIp) return true;
        }
      }
    } catch (_) {}
    return false;
  }

  void _handleSyncDatagram(Datagram dg) async {
    try {
      final data = json.decode(utf8.decode(dg.data)) as Map<String, dynamic>;
      final ip = dg.address.address;
      final name = data['deviceName'] as String?;
      if (await _isSelfDevice(ip, name)) return;

      final type = data['type'];
      if (type == 'SPEEDSHARE_SYNC_GOODBYE') {
        final existing = _hostsByIp[ip];
        if (existing != null) {
          if (!existing.hasStream) {
            _hostsByIp.remove(ip);
          } else {
            _hostsByIp[ip] = BrowseHostDevice(
              name: existing.name,
              ip: ip,
              streamPort: existing.streamPort,
              hasFiles: false,
              hasStream: true,
              streamHasAccessCode: existing.streamHasAccessCode,
              mediaCount: existing.mediaCount,
              audioCount: existing.audioCount,
              videoCount: existing.videoCount,
              lastSeen: existing.lastSeen,
            );
          }
          _safeNotify();
        }
      } else if (type == 'SPEEDSHARE_SYNC_PROBE') {
        if (isSharing) _sendSyncAnnouncement();
      } else if (type == 'SPEEDSHARE_SYNC_ANNOUNCE') {
        final existing = _hostsByIp[ip];
        _hostsByIp[ip] = BrowseHostDevice(
          name: name ?? existing?.name ?? 'Nearby Device',
          ip: ip,
          syncPort: data['storagePort'] ?? 8082,
          streamPort: existing?.streamPort ?? 8084,
          hasFiles: true,
          hasStream: existing?.hasStream ?? false,
          streamHasAccessCode: existing?.streamHasAccessCode ?? false,
          mediaCount: existing?.mediaCount ?? 0,
          audioCount: existing?.audioCount ?? 0,
          videoCount: existing?.videoCount ?? 0,
          lastSeen: DateTime.now(),
        );
        _safeNotify();
      }
    } catch (_) {}
  }

  void _handleStreamDatagram(Datagram dg) async {
    try {
      final data = json.decode(utf8.decode(dg.data)) as Map<String, dynamic>;
      final ip = dg.address.address;
      final name = data['deviceName'] as String?;
      if (await _isSelfDevice(ip, name)) return;

      final type = data['type'];
      if (type == 'SPEEDSHARE_STREAM_GOODBYE') {
        final existing = _hostsByIp[ip];
        if (existing != null) {
          if (!existing.hasFiles) {
            _hostsByIp.remove(ip);
          } else {
            _hostsByIp[ip] = BrowseHostDevice(
              name: existing.name,
              ip: ip,
              syncPort: existing.syncPort,
              hasFiles: true,
              hasStream: false,
              lastSeen: existing.lastSeen,
            );
          }
          _safeNotify();
        }
      } else if (type == 'SPEEDSHARE_STREAM_PROBE') {
        if (isStreamHosting) _sendStreamAnnouncement();
      } else if (type == 'SPEEDSHARE_STREAM_ANNOUNCE') {
        final existing = _hostsByIp[ip];
        _hostsByIp[ip] = BrowseHostDevice(
          name: name ?? existing?.name ?? 'Stream Host',
          ip: ip,
          syncPort: existing?.syncPort ?? 8082,
          streamPort: data['streamPort'] ?? 8084,
          hasFiles: existing?.hasFiles ?? false,
          hasStream: true,
          streamHasAccessCode: data['hasAccessCode'] ?? false,
          mediaCount: data['mediaCount'] ?? 0,
          audioCount: data['audioCount'] ?? 0,
          videoCount: data['videoCount'] ?? 0,
          lastSeen: DateTime.now(),
        );
        _safeNotify();
      }
    } catch (_) {}
  }

  void _startPeriodicDiscovery() {
    _discoveryTimer?.cancel();
    _discoveryTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (_disposed) return;
      if (isSharing) _sendSyncAnnouncement();
      if (isStreamHosting) _sendStreamAnnouncement();
      _sendUdpProbe(_syncDiscoverySocket, 8083, 'SPEEDSHARE_SYNC_PROBE');
      _sendUdpProbe(_streamDiscoverySocket, 8085, 'SPEEDSHARE_STREAM_PROBE');
      _cleanupStaleHosts();
    });
  }

  void _cleanupStaleHosts() {
    final cutoff = DateTime.now().subtract(const Duration(minutes: 2));
    final before = _hostsByIp.length;
    _hostsByIp.removeWhere((_, host) => host.lastSeen.isBefore(cutoff));
    if (_hostsByIp.length != before) _safeNotify();
  }

  Future<void> _sendUdpPacket(
    RawDatagramSocket? sock,
    int port,
    Map<String, dynamic> payload,
  ) async {
    if (sock == null) return;
    try {
      final bytes = utf8.encode(json.encode(payload));
      try {
        sock.send(bytes, InternetAddress('255.255.255.255'), port);
      } catch (_) {}
      try {
        sock.send(bytes, InternetAddress('239.255.255.250'), port);
      } catch (_) {}
      final interfaces = await NetworkInterface.list();
      for (final iface in interfaces) {
        if (iface.name.toLowerCase().contains('lo')) continue;
        for (final addr in iface.addresses) {
          if (addr.type == InternetAddressType.IPv4) {
            final parts = addr.address.split('.');
            if (parts.length == 4) {
              final subnet = parts.sublist(0, 3).join('.');
              try {
                sock.send(bytes, InternetAddress('$subnet.255'), port);
              } catch (_) {}
            }
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _sendUdpProbe(
    RawDatagramSocket? sock,
    int port,
    String type,
  ) async {
    await _sendUdpPacket(sock, port, {
      'type': type,
      'deviceName': _settings.deviceName,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> _sendSyncAnnouncement() async {
    if (!isSharing) return;
    await _sendUdpPacket(_syncDiscoverySocket, 8083, {
      'type': 'SPEEDSHARE_SYNC_ANNOUNCE',
      'deviceName': _settings.deviceName,
      'storagePort': syncServerPort,
      'accessCode': '',
      'capabilities': ['storage_share', 'storage_browse'],
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> _sendStreamAnnouncement() async {
    if (!isStreamHosting) return;
    final audioCount =
        hostedMediaList.where((m) => m.type == StreamMediaType.audio).length;
    final videoCount =
        hostedMediaList.where((m) => m.type == StreamMediaType.video).length;
    await _sendUdpPacket(_streamDiscoverySocket, 8085, {
      'type': 'SPEEDSHARE_STREAM_ANNOUNCE',
      'deviceName': _settings.deviceName,
      'streamPort': streamServerPort,
      'hasAccessCode': accessCode != null && accessCode!.isNotEmpty,
      'mediaCount': hostedMediaList.length,
      'audioCount': audioCount,
      'videoCount': videoCount,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> refreshDiscovery() async {
    if (isDiscovering) return;
    isDiscovering = true;
    _safeNotify();

    _cleanupStaleHosts();
    await _verifyExistingHosts();
    _sendUdpProbe(_syncDiscoverySocket, 8083, 'SPEEDSHARE_SYNC_PROBE');
    _sendUdpProbe(_streamDiscoverySocket, 8085, 'SPEEDSHARE_STREAM_PROBE');
    if (isSharing) _sendSyncAnnouncement();
    if (isStreamHosting) _sendStreamAnnouncement();

    unawaited(_scanSubnetHttp());

    await Future.delayed(const Duration(seconds: 2));
    isDiscovering = false;
    _safeNotify();
  }

  Future<void> _verifyExistingHosts() async {
    final ips = _hostsByIp.keys.toList();
    for (final ip in ips) {
      final host = _hostsByIp[ip];
      if (host == null) continue;
      bool alive = false;
      if (host.hasFiles) {
        try {
          final res = await http
              .get(Uri.parse('http://$ip:${host.syncPort}/api/info'))
              .timeout(const Duration(milliseconds: 450));
          if (res.statusCode == 200) alive = true;
        } catch (_) {}
      }
      if (!alive && host.hasStream) {
        try {
          final res = await http
              .get(Uri.parse('http://$ip:${host.streamPort}/api/stream/info'))
              .timeout(const Duration(milliseconds: 450));
          if (res.statusCode == 200) alive = true;
        } catch (_) {}
      }
      if (!alive) {
        _hostsByIp.remove(ip);
      }
    }
    _safeNotify();
  }

  Future<void> _scanSubnetHttp() async {
    if (_isTcpStreamScanning) return;
    _isTcpStreamScanning = true;
    try {
      final interfaces = await NetworkInterface.list();
      final localIps = interfaces
          .expand((i) => i.addresses)
          .map((a) => a.address)
          .toSet();
      localIps.addAll(['127.0.0.1', '::1']);

      for (final iface in interfaces) {
        if (iface.name.toLowerCase().contains('lo')) continue;
        for (final addr in iface.addresses) {
          if (addr.type == InternetAddressType.IPv4 &&
              !addr.address.startsWith('127.') &&
              !addr.address.startsWith('169.254.')) {
            final parts = addr.address.split('.');
            if (parts.length != 4) continue;
            final prefix = parts.sublist(0, 3).join('.');
            final ips = <String>[];
            for (int i = 1; i <= 254; i++) {
              final ip = '$prefix.$i';
              if (!localIps.contains(ip)) ips.add(ip);
            }

            const int chunkSize = 25;
            for (int j = 0; j < ips.length; j += chunkSize) {
              if (_disposed) break;
              final end = min(j + chunkSize, ips.length);
              final chunk = ips.sublist(j, end);
              await Future.wait(chunk.map(_probeBothHttpHosts));
            }
          }
        }
      }
    } catch (_) {
    } finally {
      _isTcpStreamScanning = false;
    }
  }

  Future<void> _probeBothHttpHosts(String ip) async {
    await Future.wait([
      _probeSyncHttpHost(ip, 8082),
      _probeStreamHttpHost(ip, 8084),
    ]);
  }

  Future<BrowseHostDevice?> _probeSyncHttpHost(String ip, int port) async {
    try {
      final res = await http
          .get(Uri.parse('http://$ip:$port/api/info'))
          .timeout(const Duration(milliseconds: 450));
      if (res.statusCode == 200) {
        final data = json.decode(res.body) as Map<String, dynamic>;
        final name = (data['deviceName'] as String?) ?? 'Nearby Device';
        if (name == _settings.deviceName) return null;
        final existing = _hostsByIp[ip];
        final updated = BrowseHostDevice(
          name: name,
          ip: ip,
          syncPort: data['storagePort'] ?? port,
          streamPort: existing?.streamPort ?? 8084,
          hasFiles: true,
          hasStream: existing?.hasStream ?? false,
          streamHasAccessCode: existing?.streamHasAccessCode ?? false,
          mediaCount: existing?.mediaCount ?? 0,
          audioCount: existing?.audioCount ?? 0,
          videoCount: existing?.videoCount ?? 0,
          lastSeen: DateTime.now(),
        );
        _hostsByIp[ip] = updated;
        _safeNotify();
        return updated;
      }
    } catch (_) {}
    return null;
  }

  Future<BrowseHostDevice?> _probeStreamHttpHost(String ip, int port) async {
    try {
      final res = await http
          .get(Uri.parse('http://$ip:$port/api/stream/info'))
          .timeout(const Duration(milliseconds: 450));
      if (res.statusCode == 200) {
        final data = json.decode(res.body) as Map<String, dynamic>;
        final name = (data['deviceName'] as String?) ?? 'Stream Host';
        if (name == _settings.deviceName) return null;
        final existing = _hostsByIp[ip];
        final updated = BrowseHostDevice(
          name: name,
          ip: ip,
          syncPort: existing?.syncPort ?? 8082,
          streamPort: port,
          hasFiles: existing?.hasFiles ?? false,
          hasStream: true,
          streamHasAccessCode: data['hasAccessCode'] ?? false,
          mediaCount: data['mediaCount'] ?? 0,
          audioCount: data['audioCount'] ?? 0,
          videoCount: data['videoCount'] ?? 0,
          lastSeen: DateTime.now(),
        );
        _hostsByIp[ip] = updated;
        _safeNotify();
        return updated;
      }
    } catch (_) {}
    return null;
  }

  Future<bool> connectByIp(String ip) async {
    final trimmed = ip.trim();
    final ipRegex = RegExp(
      r'^((25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)$',
    );
    if (!ipRegex.hasMatch(trimmed)) {
      _emitToast('Enter a valid IP, like 192.168.1.20', isError: true);
      return false;
    }

    await _probeBothHttpHosts(trimmed);
    final found = _hostsByIp[trimmed];
    if (found != null) {
      selectHostForUnlock(found);
      return true;
    }
    _emitToast('No shared device found at $trimmed', isError: true);
    return false;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // HOST SHARING (SYNC 8082 + STREAM 8084)
  // ═══════════════════════════════════════════════════════════════════════════

  String _generateNumericPin() {
    return (1000 + Random.secure().nextInt(9000)).toString();
  }

  Future<bool> startDeviceSharing() async {
    final hasPerms = await _checkStoragePermissions();
    if (!hasPerms) {
      _emitToast('Storage permissions required to share files', isError: true);
      return false;
    }
    if (sharedPaths.isEmpty && hostedMediaList.isEmpty) {
      _emitToast('Add at least one folder or media file to share', isError: true);
      return false;
    }

    try {
      await _loadHostIp();
      accessCode ??= _generateNumericPin();

      if (sharedPaths.isNotEmpty && _storageServer == null) {
        try {
          _storageServer = await HttpServer.bind(InternetAddress.anyIPv4, 8082);
          syncServerPort = 8082;
        } catch (_) {
          _storageServer = await HttpServer.bind(InternetAddress.anyIPv4, 0);
          syncServerPort = _storageServer!.port;
        }
        _storageServer!.listen(
          _handleStorageRequest,
          onError: (e) => debugPrint('Storage server error: $e'),
        );
      }

      isSharing = true;
      _sendSyncAnnouncement();

      if (hostedMediaList.isNotEmpty) {
        await startStreamHosting(openQuietly: true);
      }

      BackgroundService.start(
        key: 'sync',
        title: 'SpeedShare — Sharing Device',
        body: 'Files & media online · PIN: $accessCode',
        buttons: [BackgroundService.stopSyncButton],
      );

      _safeNotify();
      _emitToast('Sharing started · PIN $accessCode');
      return true;
    } catch (e) {
      _emitToast('Failed to start sharing: $e', isError: true);
      return false;
    }
  }

  Future<void> stopDeviceSharing() async {
    try {
      await _sendUdpPacket(_syncDiscoverySocket, 8083, {
        'type': 'SPEEDSHARE_SYNC_GOODBYE',
        'deviceName': _settings.deviceName,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
      await _storageServer?.close(force: true);
      _storageServer = null;
      connectedSyncClients.clear();
      isSharing = false;

      if (isStreamHosting) {
        await stopStreamHosting(quiet: true);
      }

      accessCode = null;
      BackgroundService.stop(key: 'sync');
      _safeNotify();
      _emitToast('Device sharing stopped');
    } catch (e) {
      _emitToast('Failed to stop sharing: $e', isError: true);
    }
  }

  Future<bool> startStreamHosting({bool openQuietly = false}) async {
    if (hostedMediaList.isEmpty) {
      if (!openQuietly) {
        _emitToast('Add music or video files first', isError: true);
      }
      return false;
    }
    if (isStreamHosting && _streamServer != null) return true;

    try {
      await _loadHostIp();
      accessCode ??= _generateNumericPin();

      try {
        _streamServer = await HttpServer.bind(InternetAddress.anyIPv4, 8084);
        streamServerPort = 8084;
      } catch (_) {
        _streamServer = await HttpServer.bind(InternetAddress.anyIPv4, 0);
        streamServerPort = _streamServer!.port;
      }
      _streamServer!.listen(
        _handleStreamRequest,
        onError: (e) => debugPrint('Stream server error: $e'),
      );

      isStreamHosting = true;
      _sendStreamAnnouncement();
      BackgroundService.start(
        key: 'stream',
        title: 'SpeedShare — Streaming',
        body: 'Media stream · PIN: $accessCode (Port $streamServerPort)',
        buttons: [BackgroundService.stopStreamButton],
      );
      _safeNotify();
      if (!openQuietly) {
        _emitToast('Media stream started · PIN $accessCode');
      }
      return true;
    } catch (e) {
      if (!openQuietly) {
        _emitToast('Failed to start stream server: $e', isError: true);
      }
      return false;
    }
  }

  Future<void> stopStreamHosting({bool quiet = false}) async {
    try {
      await _sendUdpPacket(_streamDiscoverySocket, 8085, {
        'type': 'SPEEDSHARE_STREAM_GOODBYE',
        'deviceName': _settings.deviceName,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
      await _streamServer?.close(force: true);
      _streamServer = null;
      connectedStreamListeners.clear();
      isStreamHosting = false;
      BackgroundService.stop(key: 'stream');
      _safeNotify();
      if (!quiet) _emitToast('Media stream stopped');
    } catch (_) {}
  }

  Future<bool> _checkStoragePermissions() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return true;
    if (Platform.isAndroid) {
      final perms = <Permission>[
        Permission.storage,
        Permission.photos,
        Permission.videos,
        Permission.audio,
      ];
      if (await Permission.manageExternalStorage.status ==
          PermissionStatus.denied) {
        perms.add(Permission.manageExternalStorage);
      }
      final results = await perms.request();
      return results.values.any((s) => s == PermissionStatus.granted);
    } else if (Platform.isIOS) {
      final results =
          await [Permission.photos, Permission.mediaLibrary].request();
      return results.values.any((s) => s == PermissionStatus.granted);
    }
    return true;
  }

  Future<void> addSharedFolder(String path) async {
    if (path.isEmpty || sharedPaths.contains(path)) return;
    sharedPaths.add(path);
    await _saveHostSettings();
    _safeNotify();
  }

  Future<void> removeSharedFolder(int index) async {
    if (index < 0 || index >= sharedPaths.length) return;
    sharedPaths.removeAt(index);
    await _saveHostSettings();
    _safeNotify();
  }

  Future<void> setHostCameraDateRange(DateTimeRange? range) async {
    hostCameraDateRange = range;
    await _saveHostSettings();
    _safeNotify();
  }

  Future<void> pickMediaFiles() async {
    if (isLoadingMedia) return;
    isLoadingMedia = true;
    _safeNotify();
    const allowedExts = [
      'mp3', 'wav', 'aac', 'm4a', 'flac', 'ogg', 'wma', 'opus',
      'mp4', 'mkv', 'webm', 'mov', 'avi', 'wmv', '3gp', 'm4v',
    ];
    try {
      final paths = await FastFilePicker.pickFiles(
        allowMultiple: true,
        allowedExtensions: allowedExts,
        dialogTitle: 'Select music or videos to stream',
      );
      if (paths.isNotEmpty) {
        for (final path in paths) {
          _addFileToHostedMedia(path);
        }
        if (isSharing && !isStreamHosting) {
          await startStreamHosting(openQuietly: true);
        } else if (isStreamHosting) {
          _sendStreamAnnouncement();
        }
      }
    } catch (e) {
      _emitToast('Error picking media: $e', isError: true);
    } finally {
      isLoadingMedia = false;
      _safeNotify();
    }
  }

  Future<void> pickMediaFolder() async {
    if (isLoadingMedia) return;
    isLoadingMedia = true;
    _safeNotify();
    try {
      final selectedDir = await FilePicker.platform.getDirectoryPath();
      if (selectedDir == null) return;
      const allowedExts = {
        '.mp3', '.wav', '.aac', '.m4a', '.flac', '.ogg', '.wma', '.opus',
        '.mp4', '.mkv', '.webm', '.mov', '.avi', '.wmv', '.3gp', '.m4v',
      };
      int added = 0;
      await for (final entity
          in Directory(selectedDir).list(recursive: true, followLinks: false)) {
        if (entity is File &&
            allowedExts.contains(p.extension(entity.path).toLowerCase())) {
          _addFileToHostedMedia(entity.path);
          added++;
        }
      }
      _emitToast('Added $added media items');
      if (added > 0 && isSharing && !isStreamHosting) {
        await startStreamHosting(openQuietly: true);
      } else if (isStreamHosting) {
        _sendStreamAnnouncement();
      }
    } catch (e) {
      _emitToast('Error picking folder: $e', isError: true);
    } finally {
      isLoadingMedia = false;
      _safeNotify();
    }
  }

  void _addFileToHostedMedia(String filePath) {
    if (hostedMediaList.any((m) => m.path == filePath)) return;
    final name = p.basename(filePath);
    final ext = p.extension(filePath).toLowerCase();
    const audioExts = {
      '.mp3', '.wav', '.aac', '.m4a', '.flac', '.ogg', '.wma', '.opus',
    };
    final isAudio = audioExts.contains(ext);
    final file = File(filePath);
    final size = file.existsSync() ? file.lengthSync() : 0;
    final id = (filePath.hashCode ^ DateTime.now().microsecondsSinceEpoch)
        .abs()
        .toString();

    hostedMediaList.add(
      StreamMediaItem(
        id: id,
        path: filePath,
        name: name,
        type: isAudio ? StreamMediaType.audio : StreamMediaType.video,
        size: size,
        extension: ext.replaceAll('.', '').toUpperCase(),
      ),
    );
  }

  void removeHostedMedia(String id) {
    hostedMediaList.removeWhere((m) => m.id == id);
    if (hostedMediaList.isEmpty && isStreamHosting) {
      stopStreamHosting(quiet: true);
    } else if (isStreamHosting) {
      _sendStreamAnnouncement();
    }
    _safeNotify();
  }

  void clearHostedMedia() {
    hostedMediaList.clear();
    if (isStreamHosting) {
      stopStreamHosting(quiet: true);
    }
    _safeNotify();
  }

  // ── Storage HTTP Handler (8082) ───────────────────────────────────────────

  void _recordSyncClient(String clientIp, String action) {
    if (connectedSyncClients.containsKey(clientIp)) {
      final c = connectedSyncClients[clientIp]!;
      c.lastActive = DateTime.now();
      c.lastAction = action;
      c.requestCount++;
    } else {
      connectedSyncClients[clientIp] = ConnectedClient(
        ip: clientIp,
        name: 'Device ($clientIp)',
        lastActive: DateTime.now(),
        lastAction: action,
      );
    }
    _safeNotify();
  }

  void _handleStorageRequest(HttpRequest request) async {
    request.response.headers.add('Access-Control-Allow-Origin', '*');
    request.response.headers.add(
      'Access-Control-Allow-Methods',
      'GET, HEAD, OPTIONS',
    );
    request.response.headers.add('Access-Control-Allow-Headers', '*');

    if (request.method == 'OPTIONS') {
      request.response.statusCode = 204;
      await request.response.close();
      return;
    }

    try {
      final uri = request.uri;
      final clientIp =
          request.connectionInfo?.remoteAddress.address ?? 'unknown';

      if (uri.path == '/' || uri.path == '/index.html') {
        final html = WebPortalHtml.getSyncWebHtml(
          hostDeviceName: _settings.deviceName,
          accessCode: accessCode,
        );
        request.response.headers.contentType = ContentType.html;
        request.response.write(html);
        await request.response.close();
        return;
      }

      if (uri.path == '/api/info' || uri.path == '/api/ping') {
        final info = json.encode({
          'type': 'SPEEDSHARE_SYNC_ANNOUNCE',
          'deviceName': _settings.deviceName,
          'storagePort': syncServerPort,
          'accessCode': '',
          'capabilities': ['storage_share', 'storage_browse'],
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        });
        request.response.headers.contentType = ContentType.json;
        request.response.write(info);
        await request.response.close();
        return;
      }

      final providedCode = uri.queryParameters['code']?.trim().toUpperCase();
      final expectedCode = accessCode?.trim().toUpperCase();
      if (providedCode == null || providedCode != expectedCode) {
        request.response.statusCode = 403;
        request.response.write('Invalid access code');
        await request.response.close();
        return;
      }

      if (uri.path.startsWith('/api/files')) {
        await _handleFileListRequest(request, clientIp);
      } else if (uri.path.startsWith('/api/download')) {
        await _handleFileDownloadRequest(request, clientIp);
      } else {
        request.response.statusCode = 404;
        await request.response.close();
      }
    } catch (_) {
      try {
        request.response.statusCode = 500;
        await request.response.close();
      } catch (_) {}
    }
  }

  bool isPhotoRelatedFolder(String folderPath) {
    final lower = folderPath.toLowerCase();
    return lower.contains('camera') ||
        lower.contains('dcim') ||
        lower.contains('picture') ||
        lower.contains('photo') ||
        lower.contains('image') ||
        lower.contains('gallery');
  }

  bool _isPathAllowed(String filePath) {
    try {
      final canonicalPath = p.canonicalize(filePath);
      final allowed = sharedPaths.any((sharedPath) {
        final canonicalShared = p.canonicalize(sharedPath);
        return canonicalPath == canonicalShared ||
            p.isWithin(canonicalShared, canonicalPath);
      });
      if (!allowed) return false;

      if (hostCameraDateRange != null && isPhotoRelatedFolder(canonicalPath)) {
        if (FileSystemEntity.isFileSync(canonicalPath)) {
          final file = File(canonicalPath);
          if (file.existsSync()) {
            final stat = file.statSync();
            final start = DateTime(
              hostCameraDateRange!.start.year,
              hostCameraDateRange!.start.month,
              hostCameraDateRange!.start.day,
            );
            final end = DateTime(
              hostCameraDateRange!.end.year,
              hostCameraDateRange!.end.month,
              hostCameraDateRange!.end.day,
              23,
              59,
              59,
            );
            if (stat.modified.isBefore(start) || stat.modified.isAfter(end)) {
              return false;
            }
          }
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _handleFileListRequest(
    HttpRequest request,
    String clientIp,
  ) async {
    final rawPath = request.uri.queryParameters['path'];
    final requestedPath =
        (rawPath == null || rawPath.trim().isEmpty) ? '/' : rawPath;
    final files = <Map<String, dynamic>>[];

    _recordSyncClient(
      clientIp,
      'Browsing ${requestedPath == "/" ? "Shared Folders" : p.basename(requestedPath)}',
    );

    DateTime? startDate = request.uri.queryParameters['startDate'] != null
        ? DateTime.tryParse(request.uri.queryParameters['startDate']!)
        : null;
    DateTime? endDate = request.uri.queryParameters['endDate'] != null
        ? DateTime.tryParse(request.uri.queryParameters['endDate']!)
        : null;
    if (startDate != null) {
      startDate = DateTime(startDate.year, startDate.month, startDate.day);
    }
    if (endDate != null) {
      endDate = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
    }

    if (isPhotoRelatedFolder(requestedPath) && hostCameraDateRange != null) {
      final hs = DateTime(
        hostCameraDateRange!.start.year,
        hostCameraDateRange!.start.month,
        hostCameraDateRange!.start.day,
      );
      final he = DateTime(
        hostCameraDateRange!.end.year,
        hostCameraDateRange!.end.month,
        hostCameraDateRange!.end.day,
        23,
        59,
        59,
      );
      startDate =
          startDate != null ? (startDate.isAfter(hs) ? startDate : hs) : hs;
      endDate = endDate != null ? (endDate.isBefore(he) ? endDate : he) : he;
    }

    try {
      if (requestedPath == '/') {
        for (final sharedPath in sharedPaths) {
          final dir = Directory(sharedPath);
          if (await dir.exists()) {
            try {
              final stat = await dir.stat();
              var folderName = p.basename(sharedPath);
              if (folderName.isEmpty) folderName = sharedPath;
              files.add({
                'name': folderName,
                'path': sharedPath,
                'isDirectory': true,
                'size': 0,
                'modified': stat.modified.toIso8601String(),
                'type': 'directory',
              });
            } catch (_) {}
          }
        }
      } else if (_isPathAllowed(requestedPath)) {
        final dir = Directory(requestedPath);
        if (await dir.exists()) {
          await for (final entity
              in dir.list(followLinks: false).handleError((_) {})) {
            try {
              final stat = await entity.stat();
              if (entity is File && (startDate != null || endDate != null)) {
                if (startDate != null && stat.modified.isBefore(startDate)) {
                  continue;
                }
                if (endDate != null && stat.modified.isAfter(endDate)) continue;
              }
              files.add({
                'name': p.basename(entity.path),
                'path': entity.path,
                'isDirectory': entity is Directory,
                'size': entity is File ? stat.size : 0,
                'modified': stat.modified.toIso8601String(),
                'type': entity is File
                    ? lookupMimeType(entity.path) ?? 'application/octet-stream'
                    : 'directory',
              });
            } catch (_) {}
          }
        } else {
          request.response.statusCode = 404;
          request.response.write('Directory not found');
          await request.response.close();
          return;
        }
      } else {
        request.response.statusCode = 403;
        request.response.write('Access denied');
        await request.response.close();
        return;
      }

      files.sort((a, b) {
        if (a['isDirectory'] && !b['isDirectory']) return -1;
        if (!a['isDirectory'] && b['isDirectory']) return 1;
        return (a['name'] as String)
            .toLowerCase()
            .compareTo((b['name'] as String).toLowerCase());
      });

      request.response.headers.contentType = ContentType.json;
      request.response.write(json.encode(files));
    } catch (e) {
      request.response.statusCode = 500;
      request.response.write('Error listing files: $e');
    }
    await request.response.close();
  }

  Future<void> _handleFileDownloadRequest(
    HttpRequest request,
    String clientIp,
  ) async {
    final filePath =
        request.uri.queryParameters['file'] ?? request.uri.queryParameters['path'];
    final isPreview = request.uri.queryParameters['preview'] == 'true';

    if (filePath == null || !_isPathAllowed(filePath)) {
      request.response.statusCode = 403;
      request.response.write('Access denied');
      await request.response.close();
      return;
    }

    _recordSyncClient(
      clientIp,
      isPreview
          ? 'Previewing ${p.basename(filePath)}'
          : 'Downloading ${p.basename(filePath)}',
    );

    try {
      final file = File(filePath);
      if (!await file.exists()) {
        request.response.statusCode = 404;
        request.response.write('File not found');
        await request.response.close();
        return;
      }

      final fileSize = await file.length();
      final mimeTypeStr =
          lookupMimeType(filePath) ?? 'application/octet-stream';
      ContentType contentType;
      try {
        final parts = mimeTypeStr.split('/');
        contentType = parts.length == 2
            ? ContentType(parts[0], parts[1])
            : ContentType.binary;
      } catch (_) {
        contentType = ContentType.binary;
      }

      request.response.headers.contentType = contentType;
      request.response.headers.add('Accept-Ranges', 'bytes');
      request.response.headers.add(
        'Content-Disposition',
        '${isPreview ? "inline" : "attachment"}; filename="${p.basename(filePath)}"',
      );

      final rangeHeader = request.headers.value('range');
      if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
        final match = RegExp(r'bytes=(\d+)-(\d+)?').firstMatch(rangeHeader);
        if (match != null) {
          final start = int.parse(match.group(1)!);
          final end = match.group(2) != null
              ? int.parse(match.group(2)!)
              : fileSize - 1;
          if (start < fileSize && end < fileSize && start <= end) {
            final length = end - start + 1;
            request.response.statusCode = HttpStatus.partialContent;
            request.response.headers.add(
              'Content-Range',
              'bytes $start-$end/$fileSize',
            );
            request.response.headers.add('Content-Length', length.toString());
            await file.openRead(start, end + 1).pipe(request.response);
            return;
          }
        }
      }

      request.response.headers.add('Content-Length', fileSize.toString());
      await file.openRead().pipe(request.response);
    } catch (_) {
      try {
        request.response.statusCode = 500;
        await request.response.close();
      } catch (_) {}
    }
  }

  // ── Stream HTTP Handler (8084) ────────────────────────────────────────────

  void _recordStreamListener(String clientIp, String action) {
    if (connectedStreamListeners.containsKey(clientIp)) {
      final l = connectedStreamListeners[clientIp]!;
      l.lastActive = DateTime.now();
      l.currentPlaying = action;
    } else {
      connectedStreamListeners[clientIp] = ConnectedStreamClient(
        ip: clientIp,
        name: 'Device ($clientIp)',
        lastActive: DateTime.now(),
        currentPlaying: action,
      );
    }
    _safeNotify();
  }

  void _handleStreamRequest(HttpRequest request) async {
    request.response.headers.add('Access-Control-Allow-Origin', '*');
    request.response.headers.add(
      'Access-Control-Allow-Methods',
      'GET, HEAD, OPTIONS',
    );
    request.response.headers.add('Access-Control-Allow-Headers', '*');

    if (request.method == 'OPTIONS') {
      request.response.statusCode = 204;
      await request.response.close();
      return;
    }

    try {
      final uri = request.uri;
      final clientIp =
          request.connectionInfo?.remoteAddress.address ?? 'unknown';

      if (uri.path == '/' || uri.path == '/index.html') {
        final html = WebPortalHtml.getStreamWebHtml(
          hostDeviceName: _settings.deviceName,
          accessCode: accessCode,
        );
        request.response.headers.contentType = ContentType.html;
        request.response.write(html);
        await request.response.close();
        return;
      }

      if (uri.path == '/api/stream/info') {
        final resp = json.encode({
          'deviceName': _settings.deviceName,
          'hasAccessCode': accessCode != null && accessCode!.isNotEmpty,
          'mediaCount': hostedMediaList.length,
        });
        request.response.headers.contentType = ContentType.json;
        request.response.write(resp);
        await request.response.close();
        return;
      }

      final providedCode = uri.queryParameters['code']?.trim().toUpperCase();
      final expectedCode = accessCode?.trim().toUpperCase();
      if (expectedCode != null &&
          expectedCode.isNotEmpty &&
          providedCode != expectedCode) {
        request.response.statusCode = 403;
        request.response.headers.contentType = ContentType.json;
        request.response.write(json.encode({'error': 'Invalid stream PIN'}));
        await request.response.close();
        return;
      }

      if (uri.path == '/api/stream/catalog') {
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          json.encode({
            'host': _settings.deviceName,
            'items': hostedMediaList.map((m) => m.toJson()).toList(),
          }),
        );
        await request.response.close();
        return;
      }

      if (uri.path == '/api/stream/playlist.m3u' ||
          uri.path == '/api/stream/playlist.m3u8') {
        final mediaId = uri.queryParameters['id'];
        final host = request.headers.host ?? 'localhost:$streamServerPort';
        final pinParam = (accessCode != null && accessCode!.isNotEmpty)
            ? '&code=${Uri.encodeComponent(accessCode!)}'
            : '';
        final buffer = StringBuffer('#EXTM3U\n');
        final items = mediaId != null
            ? hostedMediaList.where((m) => m.id == mediaId).toList()
            : hostedMediaList;
        for (final m in items) {
          buffer.writeln('#EXTINF:-1,${m.name}');
          buffer.writeln(
            'http://$host/api/stream/media?id=${Uri.encodeComponent(m.id)}$pinParam',
          );
        }
        request.response.headers.contentType = ContentType(
          'audio',
          'x-mpegurl',
          charset: 'utf-8',
        );
        request.response.headers.add(
          'Content-Disposition',
          'attachment; filename="speedshare_stream_playlist.m3u"',
        );
        request.response.write(buffer.toString());
        await request.response.close();
        return;
      }

      if (uri.path == '/api/stream/media' ||
          uri.path.startsWith('/api/stream/media/')) {
        final mediaId = uri.queryParameters['id'];
        final pathFileName = uri.path.startsWith('/api/stream/media/')
            ? Uri.decodeComponent(
                uri.path.substring('/api/stream/media/'.length),
              )
            : null;
        final item = hostedMediaList.firstWhere(
          (m) =>
              (mediaId != null && m.id == mediaId) ||
              (pathFileName != null && m.name == pathFileName),
          orElse: () => StreamMediaItem(
            id: '',
            path: '',
            name: '',
            type: StreamMediaType.audio,
            size: 0,
            extension: '',
          ),
        );

        if (item.id.isEmpty || !File(item.path).existsSync()) {
          request.response.statusCode = 404;
          request.response.write('Media item not found');
          await request.response.close();
          return;
        }

        _recordStreamListener(clientIp, item.name);

        final file = File(item.path);
        final fileSize = await file.length();
        final mimeTypeStr = lookupMimeType(item.path) ??
            (item.type == StreamMediaType.audio ? 'audio/mpeg' : 'video/mp4');
        ContentType contentType;
        try {
          final parts = mimeTypeStr.split('/');
          contentType = ContentType(parts[0], parts[1]);
        } catch (_) {
          contentType = ContentType.binary;
        }

        request.response.headers.contentType = contentType;
        request.response.headers.add('Accept-Ranges', 'bytes');
        request.response.headers.add(
          'Content-Disposition',
          'inline; filename="${p.basename(item.path)}"',
        );

        final rangeHeader = request.headers.value('range');
        if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
          final match = RegExp(r'bytes=(\d+)-(\d+)?').firstMatch(rangeHeader);
          if (match != null) {
            final start = int.parse(match.group(1)!);
            final end = match.group(2) != null
                ? int.parse(match.group(2)!)
                : fileSize - 1;
            if (start < fileSize && end < fileSize && start <= end) {
              final length = end - start + 1;
              request.response.statusCode = HttpStatus.partialContent;
              request.response.headers.add(
                'Content-Range',
                'bytes $start-$end/$fileSize',
              );
              request.response.headers.add('Content-Length', length.toString());
              await file.openRead(start, end + 1).pipe(request.response);
              return;
            }
          }
        }

        request.response.headers.add('Content-Length', fileSize.toString());
        await file.openRead().pipe(request.response);
        return;
      }

      request.response.statusCode = 404;
      await request.response.close();
    } catch (_) {
      try {
        request.response.statusCode = 500;
        await request.response.close();
      } catch (_) {}
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // CLIENT: UNLOCK, BROWSE, DOWNLOAD
  // ═══════════════════════════════════════════════════════════════════════════

  void selectHostForUnlock(BrowseHostDevice host) {
    unlockError = null;
    final savedPin = _devicePins[host.ip];
    if (!host.requiresPin) {
      unlockWithPin(host, '');
      return;
    }
    if (savedPin != null && savedPin.isNotEmpty) {
      unlockWithPin(host, savedPin);
      return;
    }
    pendingUnlockHost = host;
    selectedHost = null;
    isUnlocked = false;
    _safeNotify();
  }

  void cancelUnlock() {
    pendingUnlockHost = null;
    unlockError = null;
    _safeNotify();
  }

  Future<bool> unlockWithPin(BrowseHostDevice host, String pin) async {
    final cleanPin = pin.trim();
    isUnlocking = true;
    unlockError = null;
    _safeNotify();

    try {
      bool anySuccess = false;
      bool anyForbidden = false;
      List<RemoteFileInfo> loadedFiles = [];
      List<StreamMediaItem> loadedCatalog = [];

      if (host.hasFiles) {
        final url =
            'http://${host.ip}:${host.syncPort}/api/files?path=${Uri.encodeComponent("/")}&code=${Uri.encodeComponent(cleanPin)}';
        final res = await http.get(Uri.parse(url)).timeout(
              const Duration(seconds: 6),
            );
        if (res.statusCode == 200) {
          final List<dynamic> data = json.decode(res.body);
          loadedFiles = data
              .map((item) => RemoteFileInfo.fromJson(item as Map<String, dynamic>))
              .toList();
          anySuccess = true;
        } else if (res.statusCode == 403) {
          anyForbidden = true;
        }
      }

      if (host.hasStream) {
        final codeParam =
            cleanPin.isNotEmpty ? '?code=${Uri.encodeComponent(cleanPin)}' : '';
        final url =
            'http://${host.ip}:${host.streamPort}/api/stream/catalog$codeParam';
        final res = await http.get(Uri.parse(url)).timeout(
              const Duration(seconds: 6),
            );
        if (res.statusCode == 200) {
          final data = json.decode(res.body) as Map<String, dynamic>;
          loadedCatalog = ((data['items'] as List?) ?? [])
              .map((item) => StreamMediaItem.fromJson(item as Map<String, dynamic>))
              .toList();
          anySuccess = true;
        } else if (res.statusCode == 403) {
          anyForbidden = true;
        }
      }

      if (anySuccess) {
        if (cleanPin.isNotEmpty) {
          _devicePins[host.ip] = cleanPin;
        }
        selectedHost = host;
        pendingUnlockHost = null;
        isUnlocked = true;
        currentRemotePath = '/';
        remoteFiles = loadedFiles;
        remoteStreamCatalog = loadedCatalog;
        isUnlocking = false;
        _safeNotify();
        return true;
      }

      if (anyForbidden) {
        _devicePins.remove(host.ip);
        pendingUnlockHost = host;
        unlockError = 'Wrong PIN. Check the code shown on ${host.name}.';
      } else {
        unlockError = 'Could not connect to ${host.name}.';
      }
      isUnlocking = false;
      _safeNotify();
      return false;
    } catch (e) {
      unlockError = 'Connection timed out or refused.';
      isUnlocking = false;
      _safeNotify();
      return false;
    }
  }

  void lockHost() {
    selectedHost = null;
    pendingUnlockHost = null;
    isUnlocked = false;
    currentRemotePath = '/';
    remoteFiles = [];
    remoteStreamCatalog = [];
    selectedDateRange = null;
    unlockError = null;
    _safeNotify();
  }

  Future<void> loadRemoteFolder(String path) async {
    if (selectedHost == null) return;
    final host = selectedHost!;
    final pin = _devicePins[host.ip] ?? '';

    if (!isPhotoRelatedFolder(path) && path != '/') {
      selectedDateRange = null;
    }

    isLoadingRemote = true;
    _safeNotify();

    try {
      if (host.hasFiles) {
        String url =
            'http://${host.ip}:${host.syncPort}/api/files?path=${Uri.encodeComponent(path)}&code=${Uri.encodeComponent(pin)}';
        if (selectedDateRange != null && isPhotoRelatedFolder(path)) {
          url +=
              '&startDate=${selectedDateRange!.start.toIso8601String()}&endDate=${selectedDateRange!.end.toIso8601String()}';
        }
        final res = await http
            .get(Uri.parse(url), headers: {'Content-Type': 'application/json'})
            .timeout(const Duration(seconds: 10));

        if (res.statusCode == 200) {
          final List<dynamic> data = json.decode(res.body);
          remoteFiles = data
              .map((item) => RemoteFileInfo.fromJson(item as Map<String, dynamic>))
              .toList();
          currentRemotePath = path;
        } else if (res.statusCode == 403) {
          if (path != '/') {
            await loadRemoteFolder('/');
            return;
          }
          _devicePins.remove(host.ip);
          lockHost();
          _emitToast('Invalid PIN for ${host.name}', isError: true);
        }
      }

      if (host.hasStream && path == '/') {
        final codeParam =
            pin.isNotEmpty ? '?code=${Uri.encodeComponent(pin)}' : '';
        final res = await http
            .get(Uri.parse('http://${host.ip}:${host.streamPort}/api/stream/catalog$codeParam'))
            .timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          final data = json.decode(res.body) as Map<String, dynamic>;
          remoteStreamCatalog = ((data['items'] as List?) ?? [])
              .map((item) => StreamMediaItem.fromJson(item as Map<String, dynamic>))
              .toList();
        }
      }
    } catch (e) {
      _emitToast('Error loading files: $e', isError: true);
    } finally {
      isLoadingRemote = false;
      _safeNotify();
    }
  }

  void navigateUp() {
    if (currentRemotePath == '/' || currentRemotePath.isEmpty) {
      lockHost();
    } else {
      final parent = p.dirname(currentRemotePath);
      if (parent == '.' || parent == currentRemotePath) {
        loadRemoteFolder('/');
      } else {
        loadRemoteFolder(parent);
      }
    }
  }

  Future<void> setClientDateRange(DateTimeRange? range) async {
    selectedDateRange = range;
    _safeNotify();
    if (selectedHost != null && selectedHost!.hasFiles) {
      await loadRemoteFolder(currentRemotePath);
    }
  }

  String getRemoteSyncFileUrl(RemoteFileInfo file, {bool preview = false}) {
    if (selectedHost == null) return '';
    final pin = _devicePins[selectedHost!.ip] ?? '';
    return 'http://${selectedHost!.ip}:${selectedHost!.syncPort}/api/download?file=${Uri.encodeComponent(file.path)}&code=${Uri.encodeComponent(pin)}${preview ? '&preview=true' : ''}';
  }

  String getRemoteStreamMediaUrl(StreamMediaItem item) {
    if (selectedHost == null) return '';
    final pin = _devicePins[selectedHost!.ip] ?? '';
    final codeParam = pin.isNotEmpty ? '&code=${Uri.encodeComponent(pin)}' : '';
    return 'http://${selectedHost!.ip}:${selectedHost!.streamPort}/api/stream/media?id=${Uri.encodeComponent(item.id)}$codeParam';
  }

  DownloadTask? getDownloadTask(String filePath) {
    for (final task in downloadQueue.reversed) {
      if (task.file.path == filePath) return task;
    }
    return null;
  }

  Future<void> downloadRemoteFile(
    RemoteFileInfo file, {
    bool autoOpenOnComplete = false,
    VoidCallback? onProgress,
  }) async {
    if (selectedHost == null) return;
    final host = selectedHost!;
    final existing = getDownloadTask(file.path);

    if (existing != null && existing.status == 'Completed') {
      if (await File(existing.savePath).exists()) {
        if (autoOpenOnComplete) {
          await OpenFile.open(existing.savePath);
        } else {
          _emitToast('Already downloaded: ${file.name}');
        }
        return;
      }
    }
    if (existing != null &&
        (existing.status == 'Starting' || existing.status == 'Receiving')) {
      _emitToast('Already downloading ${file.name}');
      return;
    }

    try {
      String targetDir = _settings.downloadPath.trim();
      if (targetDir.isEmpty) {
        final fallback = !kIsWeb && Platform.isAndroid
            ? Directory('/storage/emulated/0/Download')
            : (await getDownloadsDirectory() ??
                await getApplicationDocumentsDirectory());
        targetDir = '${fallback.path}/speedshare';
      }
      final dir = Directory(targetDir);
      if (!await dir.exists()) await dir.create(recursive: true);

      final savePath = p.join(dir.path, file.name);
      final task = DownloadTask(
        file: file,
        savePath: savePath,
        progress: 0.0,
        status: 'Starting',
        receivedBytes: 0,
        totalBytes: file.size,
      );
      downloadQueue.removeWhere((t) => t.file.path == file.path);
      downloadQueue.add(task);
      _safeNotify();
      onProgress?.call();

      final pin = _devicePins[host.ip] ?? '';
      final url =
          'http://${host.ip}:${host.syncPort}/api/download?file=${Uri.encodeComponent(file.path)}&code=${Uri.encodeComponent(pin)}';
      final request = http.Request('GET', Uri.parse(url));
      final response = await http.Client().send(request);

      if (response.statusCode == 200) {
        final totalBytes = response.contentLength ?? file.size;
        int receivedBytes = 0;
        task.totalBytes = totalBytes;
        task.status = 'Receiving';
        onProgress?.call();

        final sink = File(savePath).openWrite();
        DateTime lastUi = DateTime.now();

        await response.stream.forEach((chunk) {
          sink.add(chunk);
          receivedBytes += chunk.length;
          task.receivedBytes = receivedBytes;
          task.progress =
              totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
          final now = DateTime.now();
          if (now.difference(lastUi).inMilliseconds > 70 || task.progress >= 1.0) {
            lastUi = now;
            _safeNotify();
            onProgress?.call();
          }
        });
        await sink.close();

        task.progress = 1.0;
        task.receivedBytes = totalBytes > 0 ? totalBytes : receivedBytes;
        task.status = 'Completed';
        _safeNotify();
        onProgress?.call();

        await _history.recordTransfer(
          name: file.name,
          path: savePath,
          size: task.receivedBytes,
          direction: TransferDirection.incoming,
          peerName: host.name,
        );
        try {
          NotificationService().showSyncCompletedNotification(
            fileName: file.name,
            sourceDevice: host.name,
          );
        } catch (_) {}

        _emitToast('Downloaded ${file.name}');
        if (autoOpenOnComplete) {
          await OpenFile.open(savePath);
        }
      } else {
        task.status = 'Failed';
        _safeNotify();
        onProgress?.call();
        _emitToast('Download failed (${response.statusCode})', isError: true);
      }
    } catch (e) {
      final task = getDownloadTask(file.path);
      if (task != null) task.status = 'Failed';
      _safeNotify();
      onProgress?.call();
      _emitToast('Error downloading: $e', isError: true);
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // PERSISTENT AUDIO PLAYER
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> playAudioStream(
    StreamMediaItem item,
    String urlOrPath, {
    required String sourceName,
    bool isLocal = false,
  }) async {
    if (_audioPlayer == null) return;
    try {
      // Toggle pause/resume if tapping same currently loaded track
      if (currentAudioItem?.id == item.id && currentAudioUrl == urlOrPath) {
        await togglePlayPause();
        return;
      }

      await _audioPlayer!.stop();
      currentAudioItem = item;
      currentAudioUrl = urlOrPath;
      currentAudioSourceName = sourceName;
      currentAudioIsLocal = isLocal;
      isAudioPlaying = false;
      audioPosition = Duration.zero;
      audioDuration = Duration.zero;
      _safeNotify();

      if (isLocal) {
        await _audioPlayer!.play(DeviceFileSource(urlOrPath));
      } else {
        await _audioPlayer!.play(UrlSource(urlOrPath));
      }
    } catch (e) {
      _emitToast('Could not play audio in-app: $e', isError: true);
    }
  }

  Future<void> togglePlayPause() async {
    if (_audioPlayer == null || currentAudioItem == null) return;
    if (isAudioPlaying) {
      await _audioPlayer!.pause();
    } else {
      await _audioPlayer!.resume();
    }
  }

  Future<void> seekAudio(Duration pos) async {
    await _audioPlayer?.seek(pos);
  }

  Future<void> setVolume(double v) async {
    audioVolume = v.clamp(0.0, 1.0);
    await _audioPlayer?.setVolume(audioVolume);
    _safeNotify();
  }

  void toggleLoop() {
    isAudioLoop = !isAudioLoop;
    _safeNotify();
  }

  void toggleShuffle() {
    isAudioShuffle = !isAudioShuffle;
    _safeNotify();
  }

  List<(StreamMediaItem item, String url, bool isLocal, String source)>
      _currentAudioPlaylist() {
    if (selectedHost != null) {
      final list = <(StreamMediaItem, String, bool, String)>[];
      for (final m in remoteStreamCatalog) {
        if (m.type == StreamMediaType.audio) {
          list.add((m, getRemoteStreamMediaUrl(m), false, selectedHost!.name));
        }
      }
      for (final f in remoteFiles) {
        if (!f.isDirectory && SsFormatters.isAudioName(f.name, f.type)) {
          final item = StreamMediaItem(
            id: f.path,
            path: f.path,
            name: f.name,
            type: StreamMediaType.audio,
            size: f.size,
            extension: p.extension(f.name).replaceAll('.', '').toUpperCase(),
          );
          list.add(
            (item, getRemoteSyncFileUrl(f, preview: true), false, selectedHost!.name),
          );
        }
      }
      return list;
    }
    return hostedMediaList
        .where((m) => m.type == StreamMediaType.audio)
        .map((m) => (m, m.path, true, _settings.deviceName))
        .toList();
  }

  Future<void> playNextAudio() async {
    final list = _currentAudioPlaylist();
    if (list.isEmpty || currentAudioItem == null) return;
    if (isAudioShuffle && list.length > 1) {
      int nextIdx;
      do {
        nextIdx = Random().nextInt(list.length);
      } while (list[nextIdx].$1.id == currentAudioItem!.id);
      final target = list[nextIdx];
      await playAudioStream(
        target.$1,
        target.$2,
        sourceName: target.$4,
        isLocal: target.$3,
      );
      return;
    }
    final idx = list.indexWhere((e) => e.$1.id == currentAudioItem!.id);
    final next = (idx >= 0 && idx + 1 < list.length) ? list[idx + 1] : list.first;
    await playAudioStream(
      next.$1,
      next.$2,
      sourceName: next.$4,
      isLocal: next.$3,
    );
  }

  Future<void> playPreviousAudio() async {
    final list = _currentAudioPlaylist();
    if (list.isEmpty || currentAudioItem == null) return;
    final idx = list.indexWhere((e) => e.$1.id == currentAudioItem!.id);
    if (idx > 0) {
      final prev = list[idx - 1];
      await playAudioStream(
        prev.$1,
        prev.$2,
        sourceName: prev.$4,
        isLocal: prev.$3,
      );
    }
  }

  Future<void> stopAudio() async {
    try {
      await _audioPlayer?.stop();
    } catch (_) {}
    currentAudioItem = null;
    currentAudioUrl = null;
    isAudioPlaying = false;
    audioPosition = Duration.zero;
    audioDuration = Duration.zero;
    _safeNotify();
  }

  @override
  void dispose() {
    _disposed = true;
    _discoveryTimer?.cancel();
    _audioPosSub?.cancel();
    _audioDurSub?.cancel();
    _audioStateSub?.cancel();
    _audioCompleteSub?.cancel();
    try {
      _audioPlayer?.dispose();
    } catch (_) {}
    _syncDiscoverySocket?.close();
    _streamDiscoverySocket?.close();
    _storageServer?.close(force: true);
    _streamServer?.close(force: true);
    _toastController.close();
    super.dispose();
  }
}
