import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:speedsharemob/BackgroundService.dart';
import 'package:speedsharemob/FastFilePicker.dart';
import 'package:speedsharemob/NetworkHelper.dart';
import 'package:speedsharemob/NotificationService.dart';
import 'package:speedsharemob/SharedContentService.dart';
import 'package:speedsharemob/WebPortalHtml.dart';
import 'package:speedsharemob/services/settings_controller.dart';
import 'package:speedsharemob/services/transfer_history_service.dart';

class ReceiverDeviceItem {
  final String name;
  final String ip;
  final DateTime discoveredAt;

  ReceiverDeviceItem({
    required this.name,
    required this.ip,
    DateTime? discoveredAt,
  }) : discoveredAt = discoveredAt ?? DateTime.now();
}

class FileToSendItem {
  final File file;
  final String name;
  final int size;
  final String type;
  double progress;
  int bytesSent;
  String status; // 'Pending', 'Sending', 'Completed', 'Failed', 'Cancelled'

  FileToSendItem({
    required this.file,
    required this.name,
    required this.size,
    required this.type,
    this.progress = 0.0,
    this.bytesSent = 0,
    this.status = 'Pending',
  });
}

class NearbyToastEvent {
  final String message;
  final bool isError;
  final String? openFilePath;

  const NearbyToastEvent({
    required this.message,
    this.isError = false,
    this.openFilePath,
  });
}

/// Unified P2P discovery, sending, receiving, and Web Share engine.
/// Preserves wire compatibility with all SpeedShare versions.
class NearbyEngine extends ChangeNotifier {
  NearbyEngine();

  final SettingsController _settings = SettingsController();
  final TransferHistoryService _history = TransferHistoryService();

  bool _initialized = false;
  bool _disposed = false;

  // Event stream for non-blocking UI toast notifications
  final StreamController<NearbyToastEvent> _toastController =
      StreamController<NearbyToastEvent>.broadcast();
  Stream<NearbyToastEvent> get toasts => _toastController.stream;

  // ── Sender State ──────────────────────────────────────────────────────────
  List<FileToSendItem> selectedFiles = [];
  int totalFileSize = 0;
  int totalBytesSent = 0;
  int currentFileIndex = 0;
  double txProgress = 0.0;
  bool isSending = false;
  bool isConnecting = false;
  bool transferComplete = false;
  double txSpeedBps = 0.0;
  int txEtaSeconds = 0;
  DateTime _txSpeedSampleTime = DateTime.now();
  int _txSpeedSampleBytes = 0;
  String? txReceiverName;
  String? txReceiverIp;

  bool isPickingFiles = false;
  bool isPreparingFiles = false;

  List<ReceiverDeviceItem> availableReceivers = [];
  int selectedReceiverIndex = -1;
  bool isScanning = false;
  Socket? _txSocket;
  RawDatagramSocket? _txDiscoverySocket;
  Timer? _periodicDiscoveryTimer;
  Timer? _txFallbackTimer;
  StreamSubscription<List<String>>? _sharedFilesSub;

  // ── Web Share State (Port 8085) ───────────────────────────────────────────
  HttpServer? _webShareServer;
  int webSharePort = 8085;
  String? webShareIp;
  bool isWebSharing = false;
  int webShareDownloads = 0;
  int webShareUploads = 0;
  bool _activeWebUpload = false;
  bool _cancelWebUpload = false;

  String get webShareUrl =>
      'http://${webShareIp ?? (_settings.localIp.isNotEmpty ? _settings.localIp : "192.168.x.x")}:$webSharePort';

  // ── Receiver State (TCP port 8080, UDP 8081) ─────────────────────────────
  ServerSocket? _rxServerSocket;
  RawDatagramSocket? _rxDiscoverySocket;
  Timer? _rxAnnouncementTimer;
  bool isListening = false;
  String downloadDirectoryPath = '';

  String rxFileName = '';
  int rxFileSize = 0;
  int rxBytesReceived = 0;
  double rxProgress = 0.0;
  int rxTotalFilesInBatch = 0;
  int rxCurrentFileInBatch = 0;
  String rxSenderName = '';
  double rxSpeedBps = 0.0;
  int rxEtaSeconds = 0;
  DateTime _rxSampleTime = DateTime.now();
  int _rxSampleBytes = 0;

  bool rxBatchCompleted = false;
  int rxCompletedBatchCount = 0;
  int rxCompletedBatchBytes = 0;
  String rxCompletedFrom = '';
  String? rxLastSavedPath;

  IOSink? _activeSink;
  File? _activeTmpFile;
  String? _finalDestinationPath;
  int _activeWrittenBytes = 0;
  int _activeExpectedFileSize = 0;
  Socket? _activeClientSocket;

  void _emitToast(String message, {bool isError = false, String? openPath}) {
    if (!_disposed && !_toastController.isClosed) {
      _toastController.add(
        NearbyToastEvent(
          message: message,
          isError: isError,
          openFilePath: openPath,
        ),
      );
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    downloadDirectoryPath = _settings.downloadPath;
    await _ensureDownloadDir();

    // Register callbacks with SettingsController
    _settings.onReceiveToggleChanged = (enabled) async {
      if (enabled) {
        await startReceiving(showToast: true);
      } else {
        await stopReceiving(showToast: true);
      }
    };
    _settings.onPortChanged = (newPort) async {
      if (isListening) {
        await stopReceiving(showToast: false);
        await startReceiving(showToast: false);
      }
      startScanning();
    };
    _settings.onDownloadPathChanged = (newPath) async {
      downloadDirectoryPath = newPath;
      await _ensureDownloadDir();
      await _history.refreshFromDisk(downloadDirectoryPath);
    };

    BackgroundService.onCancelRequested = (key) {
      if (key == 'send') {
        cancelSend(notifyReceiver: true);
      } else if (key == 'receive') {
        if (_activeClientSocket != null || _activeTmpFile != null) {
          cancelActiveReceive(notifySender: true);
        } else {
          stopReceiving(showToast: false);
        }
      }
    };

    // Pending shared files from OS share intent / CLI
    final pending = SharedContentService().pendingFiles;
    if (pending.isNotEmpty) {
      loadFilesFromPaths(pending, append: true);
      SharedContentService().clearPendingFiles();
    }

    _sharedFilesSub = SharedContentService().onFilesReceived.listen((paths) {
      if (paths.isNotEmpty) {
        loadFilesFromPaths(paths, append: true);
      }
    });

    if (_settings.receiveEnabled) {
      await startReceiving(showToast: false);
    }
    startScanning();

    _periodicDiscoveryTimer?.cancel();
    _periodicDiscoveryTimer = Timer.periodic(
      const Duration(seconds: 25),
      (_) {
        if (!_disposed) startScanning();
      },
    );

    await _history.refreshFromDisk(downloadDirectoryPath);
  }

  Future<Directory> _getDefaultDownloadsDirectory() async {
    if (!kIsWeb && Platform.isAndroid) {
      return Directory('/storage/emulated/0/Download');
    } else if (!kIsWeb &&
        (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      final downloadsDir = await getDownloadsDirectory();
      return downloadsDir ?? await getApplicationDocumentsDirectory();
    } else {
      return await getApplicationDocumentsDirectory();
    }
  }

  Future<void> _ensureDownloadDir() async {
    try {
      String candidate = downloadDirectoryPath.trim();
      if (candidate.isEmpty) {
        final base = await _getDefaultDownloadsDirectory();
        candidate = '${base.path}/speedshare';
      }
      final dir = Directory(candidate);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      await dir.list().take(1).toList();
      downloadDirectoryPath = candidate;
    } catch (e) {
      debugPrint('Download directory inaccessible ($downloadDirectoryPath): $e');
      try {
        final fallback = await _getDefaultDownloadsDirectory();
        final safe = '${fallback.path}/speedshare';
        final safeDir = Directory(safe);
        if (!await safeDir.exists()) {
          await safeDir.create(recursive: true);
        }
        downloadDirectoryPath = safe;
      } catch (_) {}
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // SENDER: PICK FILES & DISCOVERY
  // ═══════════════════════════════════════════════════════════════════════════

  Future<bool> pickFiles({bool append = true}) async {
    if (isPickingFiles) return false;
    isPickingFiles = true;
    _safeNotify();
    try {
      final paths = await FastFilePicker.pickFiles(
        allowMultiple: true,
        dialogTitle: 'Select files to send',
      );
      if (paths.isNotEmpty) {
        isPickingFiles = false;
        isPreparingFiles = true;
        _safeNotify();
        loadFilesFromPaths(paths, append: append);
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Error picking files: $e');
      _emitToast('Could not pick files: $e', isError: true);
      return false;
    } finally {
      isPickingFiles = false;
      isPreparingFiles = false;
      _safeNotify();
    }
  }

  void loadFilesFromPaths(List<String> filePaths, {bool append = true}) {
    if (filePaths.isEmpty) return;

    if (transferComplete) {
      resetSendState(keepReceiver: true);
    }

    final existingPaths = selectedFiles.map((f) => f.file.path).toSet();
    final List<FileToSendItem> added = [];
    int addedSize = 0;

    void addFile(File f) {
      if (!f.existsSync()) return;
      if (append && existingPaths.contains(f.path)) return;
      final name = p.basename(f.path);
      final size = f.lengthSync();
      final mime = lookupMimeType(f.path) ?? 'application/octet-stream';
      added.add(FileToSendItem(file: f, name: name, size: size, type: mime));
      existingPaths.add(f.path);
      addedSize += size;
    }

    for (final path in filePaths) {
      try {
        final f = File(path);
        if (f.existsSync()) {
          addFile(f);
        } else {
          final dir = Directory(path);
          if (dir.existsSync()) {
            for (final entity in dir.listSync(recursive: true)) {
              if (entity is File) {
                addFile(entity);
              }
            }
          }
        }
      } catch (e) {
        debugPrint('Error loading file $path: $e');
      }
    }

    if (added.isNotEmpty) {
      if (append) {
        selectedFiles = [...selectedFiles, ...added];
        totalFileSize += addedSize;
      } else {
        selectedFiles = added;
        totalFileSize = addedSize;
      }
      totalBytesSent = 0;
      transferComplete = false;
      currentFileIndex = 0;
      _safeNotify();
      startScanning();
    }
  }

  void removeFile(int index) {
    if (index < 0 || index >= selectedFiles.length) return;
    totalFileSize -= selectedFiles[index].size;
    selectedFiles.removeAt(index);
    if (selectedFiles.isEmpty) {
      totalFileSize = 0;
      if (isWebSharing) {
        stopWebShare();
      }
    }
    _safeNotify();
  }

  void resetSendState({bool keepReceiver = false}) {
    selectedFiles = [];
    totalFileSize = 0;
    totalBytesSent = 0;
    currentFileIndex = 0;
    txProgress = 0.0;
    isSending = false;
    isConnecting = false;
    transferComplete = false;
    txSpeedBps = 0.0;
    txEtaSeconds = 0;
    if (!keepReceiver) {
      selectedReceiverIndex = -1;
      txReceiverName = null;
      txReceiverIp = null;
    }
    _safeNotify();
  }

  void prepareSendAgain() {
    transferComplete = false;
    txProgress = 0.0;
    totalBytesSent = 0;
    currentFileIndex = 0;
    txSpeedBps = 0.0;
    txEtaSeconds = 0;
    for (final f in selectedFiles) {
      f.progress = 0.0;
      f.bytesSent = 0;
      f.status = 'Pending';
    }
    _safeNotify();
  }

  void selectReceiver(int index) {
    if (index < 0 || index >= availableReceivers.length) return;
    selectedReceiverIndex = index;
    _safeNotify();
  }

  Future<void> startScanning({bool clearExisting = false}) async {
    if (_disposed) return;
    if (clearExisting) {
      availableReceivers.clear();
      selectedReceiverIndex = -1;
    }
    isScanning = true;
    _safeNotify();

    try {
      try {
        _txDiscoverySocket?.close();
      } catch (_) {}

      await _sendUdpDiscovery();
      await _checkDirectTcpConnections();
    } catch (e) {
      debugPrint('Discovery error: $e');
    } finally {
      isScanning = false;
      _safeNotify();
    }
  }

  Future<void> _sendUdpDiscovery() async {
    try {
      try {
        _txDiscoverySocket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          0,
          reuseAddress: true,
        );
      } catch (_) {
        _txDiscoverySocket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          0,
        );
      }
      _txDiscoverySocket?.broadcastEnabled = true;

      try {
        _txDiscoverySocket?.joinMulticast(InternetAddress('239.255.255.250'));
      } catch (_) {}

      final interfaces = await NetworkInterface.list();
      final localIps = interfaces
          .expand((i) => i.addresses)
          .map((a) => a.address)
          .toSet();
      localIps.addAll(['127.0.0.1', '::1']);

      final myName = _settings.deviceName;

      _txDiscoverySocket?.listen((event) {
        if (event == RawSocketEvent.read) {
          final datagram = _txDiscoverySocket?.receive();
          if (datagram != null) {
            final msg = utf8.decode(datagram.data, allowMalformed: true);
            if (msg.startsWith('SPEEDSHARE_RESPONSE:')) {
              final parts = msg.split(':');
              if (parts.length >= 3) {
                final devName = parts[1];
                final ip = datagram.address.address;
                if (localIps.contains(ip) || devName == myName) return;
                _upsertReceiver(devName, ip);
              }
            }
          }
        }
      }, onError: (e) {
        if (e is SocketException &&
            (e.osError?.errorCode == 65 || e.osError?.errorCode == 51)) {
          return;
        }
        debugPrint('UDP discovery error: $e');
      });

      final message = utf8.encode('SPEEDSHARE_DISCOVERY');
      try {
        _txDiscoverySocket?.send(
          message,
          InternetAddress('255.255.255.255'),
          8081,
        );
      } catch (_) {}
      try {
        _txDiscoverySocket?.send(
          message,
          InternetAddress('239.255.255.250'),
          8081,
        );
      } catch (_) {}

      for (final iface in interfaces) {
        if (iface.name.toLowerCase().contains('lo')) continue;
        for (final addr in iface.addresses) {
          if (addr.type == InternetAddressType.IPv4) {
            final parts = addr.address.split('.');
            if (parts.length == 4) {
              final subnet = parts.sublist(0, 3).join('.');
              try {
                _txDiscoverySocket?.send(
                  message,
                  InternetAddress('$subnet.255'),
                  8081,
                );
              } catch (_) {}
            }
          }
        }
      }
    } catch (e) {
      debugPrint('UDP send error: $e');
    }
  }

  void _upsertReceiver(String name, String ip) {
    final idx = availableReceivers.indexWhere((d) => d.ip == ip);
    if (idx == -1) {
      availableReceivers.add(ReceiverDeviceItem(name: name, ip: ip));
      _safeNotify();
    } else if (availableReceivers[idx].name != name) {
      availableReceivers[idx] = ReceiverDeviceItem(name: name, ip: ip);
      _safeNotify();
    }
  }

  Future<void> _checkDirectTcpConnections() async {
    try {
      final targetPort = _settings.port;
      final myName = _settings.deviceName;
      final interfaces = await NetworkInterface.list();
      final localIps = interfaces
          .expand((i) => i.addresses)
          .map((a) => a.address)
          .toSet();
      localIps.addAll(['127.0.0.1', '::1']);

      final candidates = interfaces.where((i) {
        final name = i.name.toLowerCase();
        return !name.contains('lo') &&
            !name.contains('loopback') &&
            !NetworkHelper.isVirtualOrVpnInterface(name) &&
            !NetworkHelper.isCellularInterface(name);
      }).toList();

      final toScan = candidates.isNotEmpty ? candidates : interfaces;

      for (final iface in toScan) {
        if (iface.name.toLowerCase().contains('lo')) continue;
        for (final addr in iface.addresses) {
          if (addr.type == InternetAddressType.IPv4 &&
              !addr.address.startsWith('127.') &&
              !addr.address.startsWith('169.254.')) {
            final parts = addr.address.split('.');
            if (parts.length != 4) continue;
            final prefix = parts.sublist(0, 3).join('.');
            final currentOctet = int.tryParse(parts[3]) ?? 1;

            final prioritySet = <int>{1};
            for (int delta = 1; delta <= 20; delta++) {
              if (currentOctet - delta >= 1) prioritySet.add(currentOctet - delta);
              if (currentOctet + delta <= 254) {
                prioritySet.add(currentOctet + delta);
              }
            }
            for (int i = 1; i <= 254; i++) {
              prioritySet.add(i);
            }

            final ips = prioritySet
                .map((i) => '$prefix.$i')
                .where((ip) => !localIps.contains(ip))
                .toList();

            const int chunkSize = 40;
            for (int j = 0; j < ips.length; j += chunkSize) {
              if (_disposed) break;
              final end = math.min(j + chunkSize, ips.length);
              final chunk = ips.sublist(j, end);
              await Future.wait(
                chunk.map((ip) => _probeReceiverTcp(ip, targetPort, myName)),
              );
            }
          }
        }
      }
    } catch (e) {
      debugPrint('TCP discovery error: $e');
    }
  }

  Future<void> _probeReceiverTcp(String ip, int targetPort, String myName) async {
    Socket? sock;
    try {
      sock = await Socket.connect(
        ip,
        targetPort,
        timeout: const Duration(milliseconds: 350),
      );
      final completer = Completer<String?>();
      final timeoutTimer = Timer(const Duration(milliseconds: 600), () {
        if (!completer.isCompleted) completer.complete(null);
      });

      sock.listen((data) {
        final msg = String.fromCharCodes(data);
        if (msg.startsWith('DEVICE_NAME:')) {
          final devName = msg.replaceFirst('DEVICE_NAME:', '').trim();
          if (!completer.isCompleted) completer.complete(devName);
        }
      }, onError: (_) {
        if (!completer.isCompleted) completer.complete(null);
      });

      sock.write('SPEEDSHARE_PING\n');
      await sock.flush();

      final devName = await completer.future;
      timeoutTimer.cancel();
      sock.destroy();

      if (devName != null && devName.isNotEmpty && devName != myName) {
        _upsertReceiver(devName, ip);
      }
    } catch (_) {
      sock?.destroy();
    }
  }

  Future<bool> connectManually(String ip) async {
    final trimmed = ip.trim();
    final ipRegex = RegExp(
      r'^((25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)$',
    );
    if (!ipRegex.hasMatch(trimmed)) {
      _emitToast('Enter a valid IP, like 192.168.1.20', isError: true);
      return false;
    }

    Socket? sock;
    try {
      sock = await Socket.connect(
        trimmed,
        _settings.port,
        timeout: const Duration(seconds: 3),
      );
      final completer = Completer<String?>();
      Timer(const Duration(seconds: 2), () {
        if (!completer.isCompleted) completer.complete(null);
      });

      sock.listen((data) {
        final msg = String.fromCharCodes(data);
        if (msg.startsWith('DEVICE_NAME:')) {
          final devName = msg.replaceFirst('DEVICE_NAME:', '').trim();
          if (!completer.isCompleted) completer.complete(devName);
        }
      }, onError: (_) {
        if (!completer.isCompleted) completer.complete(null);
      });

      sock.write('SPEEDSHARE_PING\n');
      await sock.flush();
      final devName = await completer.future;
      sock.destroy();

      if (devName != null && devName.isNotEmpty) {
        availableReceivers.removeWhere((d) => d.ip == trimmed);
        availableReceivers.insert(0, ReceiverDeviceItem(name: devName, ip: trimmed));
        selectedReceiverIndex = 0;
        _safeNotify();
        _emitToast('Connected to $devName ($trimmed)');
        return true;
      } else {
        _emitToast('Device did not respond. Make sure Receive files is on.', isError: true);
        return false;
      }
    } catch (_) {
      sock?.destroy();
      _emitToast('Could not connect to $trimmed', isError: true);
      return false;
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // SENDER: TRANSFER PROTOCOL
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> connectAndSend(String ip, [String? name]) async {
    if (selectedFiles.isEmpty) {
      _emitToast('Add files first, then tap a device', isError: true);
      return;
    }
    if (isSending || isConnecting) {
      _emitToast('Wait for the current transfer to finish');
      return;
    }

    // Reset statuses if re-sending
    if (transferComplete) {
      prepareSendAgain();
    }

    isConnecting = true;
    transferComplete = false;
    txReceiverIp = ip;
    txReceiverName = name;
    _safeNotify();

    try {
      final targetPort = _settings.port;
      _txSocket = await Socket.connect(
        ip,
        targetPort,
        timeout: const Duration(seconds: 5),
      );

      String deviceName = name ?? '';
      bool waitingForDeviceName = deviceName.isEmpty;
      Completer<String>? nameCompleter;
      if (waitingForDeviceName) {
        nameCompleter = Completer<String>();
      }

      _txSocket!.listen(
        (data) {
          final message = utf8.decode(data, allowMalformed: true);

          if (waitingForDeviceName && message.startsWith('DEVICE_NAME:')) {
            deviceName = message.replaceFirst('DEVICE_NAME:', '').trim();
            waitingForDeviceName = false;
            if (nameCompleter != null && !nameCompleter.isCompleted) {
              nameCompleter.complete(deviceName);
            }
            return;
          }

          if (message.contains('TRANSFER_CANCELLED')) {
            _handleTransferCancelledByReceiver();
            return;
          }

          if (message.contains('READY_FOR_FILE_DATA')) {
            _sendCurrentFileData();
          } else if (message.contains('TRANSFER_COMPLETE')) {
            _handleFileTransferComplete();
          }
        },
        onError: (error) {
          if (isSending && txProgress < 1.0) {
            _handleTransferCancelledByReceiver();
          } else {
            isSending = false;
            isConnecting = false;
            _safeNotify();
            _emitToast('Connection error: $error', isError: true);
          }
        },
        onDone: () {
          if (isSending && txProgress < 1.0) {
            _handleTransferCancelledByReceiver();
          }
        },
      );

      if (nameCompleter != null) {
        try {
          deviceName = await nameCompleter.future.timeout(
            const Duration(seconds: 2),
          );
        } catch (_) {
          deviceName = 'Nearby Device';
        }
      }

      isConnecting = false;
      txReceiverName = deviceName;
      _safeNotify();

      BackgroundService.start(
        key: 'send',
        title: 'SpeedShare — Sending',
        body: 'Sending files to $deviceName…',
        buttons: [BackgroundService.cancelSendButton],
      );
      _startFileTransfer();
    } catch (e) {
      isConnecting = false;
      isSending = false;
      _safeNotify();
      _emitToast('Failed to connect to ${name ?? ip}', isError: true);
    }
  }

  void _startFileTransfer() {
    if (selectedFiles.isEmpty || currentFileIndex >= selectedFiles.length) return;
    isSending = true;
    selectedFiles[currentFileIndex].progress = 0.0;
    selectedFiles[currentFileIndex].bytesSent = 0;
    selectedFiles[currentFileIndex].status = 'Sending';
    _safeNotify();
    _sendCurrentFileMetadata();
  }

  Future<void> _sendCurrentFileMetadata() async {
    if (_txSocket == null || currentFileIndex >= selectedFiles.length) return;
    final currentFile = selectedFiles[currentFileIndex];
    try {
      final metadata = {
        'fileName': currentFile.name,
        'fileSize': currentFile.size,
        'fileType': currentFile.type,
        'sender': _settings.deviceName,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'totalFiles': selectedFiles.length,
        'fileIndex': currentFileIndex,
      };
      final metadataBytes = utf8.encode(json.encode(metadata));
      final metadataSize = Uint8List(4);
      ByteData.view(metadataSize.buffer).setInt32(0, metadataBytes.length);
      _txSocket!.add(metadataSize);
      _txSocket!.add(metadataBytes);
      await _txSocket!.flush();
    } catch (e) {
      if (currentFileIndex < selectedFiles.length) {
        selectedFiles[currentFileIndex].status = 'Failed';
      }
      isSending = false;
      BackgroundService.stop(key: 'send');
      _safeNotify();
      _emitToast('Error sending file metadata: $e', isError: true);
    }
  }

  Future<void> _sendCurrentFileData() async {
    if (_txSocket == null || currentFileIndex >= selectedFiles.length) return;
    final sentFileIndex = currentFileIndex;
    final currentFile = selectedFiles[sentFileIndex];
    _txSpeedSampleTime = DateTime.now();
    _txSpeedSampleBytes = 0;

    try {
      final int bufferSize = currentFile.size > 500 * 1024 * 1024
          ? 128 * 1024
          : (currentFile.size > 50 * 1024 * 1024 ? 64 * 1024 : 16 * 1024);
      int bytesSent = 0;
      int lastProgressUpdate = 0;
      int bytesUnflushed = 0;
      DateTime lastStateUpdateTime = DateTime.now();
      DateTime lastNotificationUpdateTime = DateTime.now();
      final int updateThreshold =
          (currentFile.size / 100).round().clamp(1, math.max(1, currentFile.size));

      final fileStream = currentFile.file.openRead();

      await for (final chunk in fileStream) {
        if (_txSocket == null) throw Exception('Connection lost');
        if (BackgroundService.isCancelled('send')) {
          BackgroundService.clearCancel('send');
          try {
            _txSocket?.destroy();
          } catch (_) {}
          _txSocket = null;
          throw Exception('Transfer cancelled by user');
        }

        for (int i = 0; i < chunk.length; i += bufferSize) {
          final end = math.min(i + bufferSize, chunk.length);
          final subChunk = chunk.sublist(i, end);
          _txSocket!.add(subChunk);
          bytesSent += subChunk.length;
          totalBytesSent += subChunk.length;
          _txSpeedSampleBytes += subChunk.length;
          bytesUnflushed += subChunk.length;

          if (bytesUnflushed >= 256 * 1024) {
            await _txSocket!.flush();
            bytesUnflushed = 0;
          }
        }

        final now = DateTime.now();
        final elapsedMs = now.difference(_txSpeedSampleTime).inMilliseconds;

        if (bytesSent - lastProgressUpdate >= updateThreshold &&
            now.difference(lastStateUpdateTime).inMilliseconds >= 100) {
          double speed = 0.0;
          int eta = 0;
          if (elapsedMs >= 300 && _txSpeedSampleBytes > 0) {
            speed = _txSpeedSampleBytes / (elapsedMs / 1000.0);
            _txSpeedSampleTime = now;
            _txSpeedSampleBytes = 0;
            final remaining = currentFile.size - bytesSent;
            if (speed > 0) eta = (remaining / speed).round();
          }
          currentFile.progress = currentFile.size > 0
              ? (bytesSent / currentFile.size).clamp(0.0, 1.0)
              : 1.0;
          currentFile.bytesSent = bytesSent;
          txProgress = totalFileSize > 0
              ? (totalBytesSent / totalFileSize).clamp(0.0, 1.0)
              : 1.0;
          if (speed > 0) txSpeedBps = speed;
          if (eta > 0) txEtaSeconds = eta;
          lastProgressUpdate = bytesSent;
          lastStateUpdateTime = now;
          _safeNotify();
        }

        if (now.difference(lastNotificationUpdateTime).inMilliseconds >= 500) {
          lastNotificationUpdateTime = now;
          final pct = currentFile.size > 0
              ? (bytesSent / currentFile.size * 100).clamp(0, 100).toStringAsFixed(0)
              : '100';
          final counter = selectedFiles.length > 1
              ? ' (${sentFileIndex + 1}/${selectedFiles.length})'
              : '';
          BackgroundService.update(
            title: 'SpeedShare — Sending$counter',
            body: '${currentFile.name} · $pct%',
            buttons: [BackgroundService.cancelSendButton],
          );
        }
      }

      if (_txSocket != null && bytesUnflushed > 0) {
        await _txSocket!.flush();
      }

      currentFile.progress = 1.0;
      currentFile.bytesSent = currentFile.size;
      txProgress = totalFileSize > 0
          ? (totalBytesSent / totalFileSize).clamp(0.0, 1.0)
          : 1.0;
      _safeNotify();

      _txFallbackTimer?.cancel();
      _txFallbackTimer = Timer(const Duration(seconds: 15), () {
        if (isSending &&
            currentFileIndex == sentFileIndex &&
            currentFileIndex < selectedFiles.length &&
            selectedFiles[currentFileIndex].progress >= 0.99) {
          _handleFileTransferComplete();
        }
      });
    } catch (e) {
      if (sentFileIndex < selectedFiles.length) {
        selectedFiles[sentFileIndex].status = 'Failed';
      }
      isSending = false;
      BackgroundService.stop(key: 'send');
      _safeNotify();
      _emitToast('Error sending file: $e', isError: true);
    }
  }

  void _handleFileTransferComplete() {
    _txFallbackTimer?.cancel();
    if (currentFileIndex >= selectedFiles.length) return;

    final sentItem = selectedFiles[currentFileIndex];
    sentItem.status = 'Completed';
    sentItem.progress = 1.0;
    sentItem.bytesSent = sentItem.size;

    try {
      NotificationService().showTransferCompletedNotification(
        fileName: sentItem.name,
        isReceived: false,
        peerName: txReceiverName,
      );
    } catch (_) {}

    _history.recordTransfer(
      name: sentItem.name,
      path: sentItem.file.path,
      size: sentItem.size,
      direction: TransferDirection.outgoing,
      peerName: txReceiverName ?? 'Nearby device',
    );

    currentFileIndex++;
    if (currentFileIndex >= selectedFiles.length) {
      isSending = false;
      transferComplete = true;
      txProgress = 1.0;
      txSpeedBps = 0.0;
      txEtaSeconds = 0;
      BackgroundService.stop(key: 'send');
      try {
        _txSocket?.close();
      } catch (_) {}
      _txSocket = null;
      _emitToast(
        'Sent ${selectedFiles.length} file${selectedFiles.length > 1 ? "s" : ""} to ${txReceiverName ?? "device"}',
      );
    } else {
      selectedFiles[currentFileIndex].status = 'Sending';
      _sendCurrentFileMetadata();
    }
    _safeNotify();
  }

  Future<void> cancelSend({bool notifyReceiver = true}) async {
    _txFallbackTimer?.cancel();
    if (!isSending && !isConnecting && _txSocket == null) return;

    if (_txSocket != null) {
      if (notifyReceiver) {
        try {
          _txSocket!.write('TRANSFER_CANCELLED');
          await _txSocket!.flush();
        } catch (_) {}
      }
      try {
        _txSocket!.destroy();
      } catch (_) {}
      _txSocket = null;
    }

    BackgroundService.stop(key: 'send');
    await _clearTempCache();

    isSending = false;
    isConnecting = false;
    txSpeedBps = 0.0;
    txEtaSeconds = 0;
    for (int i = currentFileIndex; i < selectedFiles.length; i++) {
      if (selectedFiles[i].status == 'Pending' ||
          selectedFiles[i].status == 'Sending') {
        selectedFiles[i].status = 'Cancelled';
      }
    }
    _safeNotify();
    _emitToast('Transfer cancelled');
  }

  Future<void> _handleTransferCancelledByReceiver() async {
    _txFallbackTimer?.cancel();
    try {
      _txSocket?.destroy();
    } catch (_) {}
    _txSocket = null;
    BackgroundService.stop(key: 'send');
    await _clearTempCache();

    isSending = false;
    isConnecting = false;
    txSpeedBps = 0.0;
    txEtaSeconds = 0;
    for (int i = currentFileIndex; i < selectedFiles.length; i++) {
      if (selectedFiles[i].status == 'Pending' ||
          selectedFiles[i].status == 'Sending') {
        selectedFiles[i].status = 'Cancelled';
      }
    }
    _safeNotify();
    _emitToast('Transfer was cancelled by receiver', isError: true);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // WEB SHARE (PORT 8085)
  // ═══════════════════════════════════════════════════════════════════════════

  Future<bool> startWebShare() async {
    if (isWebSharing && _webShareServer != null) return true;

    try {
      await _ensureDownloadDir();
      webShareIp = await NetworkHelper.getLocalIpAddress();
      try {
        _webShareServer = await HttpServer.bind(InternetAddress.anyIPv4, 8085);
        webSharePort = 8085;
      } catch (_) {
        _webShareServer = await HttpServer.bind(InternetAddress.anyIPv4, 0);
        webSharePort = _webShareServer!.port;
      }

      _webShareServer!.listen(_handleWebShareRequest);
      isWebSharing = true;
      _safeNotify();
      return true;
    } catch (e) {
      _emitToast('Failed to start Web Share: $e', isError: true);
      return false;
    }
  }

  Future<void> stopWebShare() async {
    if (_activeWebUpload) {
      _cancelWebUpload = true;
    }
    await _webShareServer?.close(force: true);
    _webShareServer = null;
    isWebSharing = false;
    _safeNotify();
  }

  Future<(String fileName, String fullPath)> _resolveUniqueDownloadPath(
    String rawName,
  ) async {
    await _ensureDownloadDir();
    final normalized = rawName.replaceAll('\\', '/');
    var cleanName = _sanitizeFileName(p.basename(normalized)).trim();
    if (cleanName.isEmpty || cleanName == '.' || cleanName == '..') {
      cleanName = 'upload_${DateTime.now().millisecondsSinceEpoch}';
    }

    var finalPath = p.join(downloadDirectoryPath, cleanName);
    var targetFile = File(finalPath);
    if (await targetFile.exists()) {
      final nameNoExt = p.basenameWithoutExtension(cleanName);
      final ext = p.extension(cleanName);
      int count = 1;
      while (await targetFile.exists()) {
        cleanName = '$nameNoExt ($count)$ext';
        finalPath = p.join(downloadDirectoryPath, cleanName);
        targetFile = File(finalPath);
        count++;
      }
    }
    return (cleanName, finalPath);
  }

  Future<(bool success, String savedPath, String finalName)>
      _commitTempFileToDownloads(
    File tmpFile,
    String desiredPath,
    String fileName,
  ) async {
    String savedPath = desiredPath;
    String finalName = fileName;
    if (!await tmpFile.exists()) {
      return (false, savedPath, finalName);
    }
    try {
      await tmpFile.rename(savedPath);
      return (true, savedPath, finalName);
    } catch (_) {
      try {
        await tmpFile.copy(savedPath);
        await tmpFile.delete();
        return (true, savedPath, finalName);
      } catch (_) {
        try {
          final fallbackDir = await _getDefaultDownloadsDirectory();
          final safeDir = Directory('${fallbackDir.path}/speedshare');
          if (!await safeDir.exists()) await safeDir.create(recursive: true);
          final safePath = p.join(safeDir.path, finalName);
          await tmpFile.copy(safePath);
          await tmpFile.delete();
          return (true, safePath, p.basename(safePath));
        } catch (_) {
          return (false, savedPath, finalName);
        }
      }
    }
  }

  List<Map<String, dynamic>> _webShareFilesMeta() {
    return selectedFiles
        .asMap()
        .entries
        .map(
          (e) => {
            'index': e.key,
            'name': e.value.name,
            'size': e.value.size,
          },
        )
        .toList();
  }

  Future<void> _handleWebShareRequest(HttpRequest request) async {
    request.response.headers.add('Access-Control-Allow-Origin', '*');
    request.response.headers.add(
      'Access-Control-Allow-Methods',
      'GET, POST, HEAD, OPTIONS',
    );
    request.response.headers.add('Access-Control-Allow-Headers', '*');

    if (request.method == 'OPTIONS') {
      request.response.statusCode = 204;
      await request.response.close();
      return;
    }

    try {
      final uri = request.uri;
      if (uri.path == '/' || uri.path == '/index.html') {
        final html = WebPortalHtml.getWebShareHtml(
          hostDeviceName: _settings.deviceName,
          files: _webShareFilesMeta(),
        );
        request.response.headers.contentType = ContentType.html;
        request.response.write(html);
        await request.response.close();
        return;
      }

      if (uri.path == '/api/files' && request.method == 'GET') {
        request.response.headers.contentType = ContentType.json;
        request.response.write(json.encode(_webShareFilesMeta()));
        await request.response.close();
        return;
      }

      if (uri.path == '/upload' && request.method == 'POST') {
        await _handleWebShareUpload(request);
        return;
      }

      if (uri.path == '/download') {
        final index = int.tryParse(uri.queryParameters['index'] ?? '');
        if (index == null || index < 0 || index >= selectedFiles.length) {
          request.response.statusCode = 404;
          request.response.write('File not found');
          await request.response.close();
          return;
        }

        final fileItem = selectedFiles[index];
        final file = fileItem.file;
        if (!await file.exists()) {
          request.response.statusCode = 404;
          request.response.write('File does not exist on disk');
          await request.response.close();
          return;
        }

        webShareDownloads++;
        _safeNotify();

        final fileName = p.basename(fileItem.file.path);
        final mimeTypeStr =
            lookupMimeType(fileItem.file.path) ?? 'application/octet-stream';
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
          'attachment; filename="${Uri.encodeComponent(fileName)}"',
        );
        request.response.headers.add(
          'Content-Length',
          (await file.length()).toString(),
        );

        await request.response.addStream(file.openRead());
        await request.response.close();

        final clientIp =
            request.connectionInfo?.remoteAddress.address ?? 'Browser';
        _history.recordTransfer(
          name: fileItem.name,
          path: fileItem.file.path,
          size: fileItem.size,
          direction: TransferDirection.outgoing,
          peerName: 'Web ($clientIp)',
        );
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

  Future<void> _handleWebShareUpload(HttpRequest request) async {
    if (_activeWebUpload || _activeSink != null) {
      request.response.statusCode = 409;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        json.encode({'error': 'Another transfer is currently in progress'}),
      );
      await request.response.close();
      return;
    }

    _activeWebUpload = true;
    _cancelWebUpload = false;
    IOSink? sink;
    File? tmpFile;

    final clientIp = request.connectionInfo?.remoteAddress.address ?? 'Browser';
    final rawName = request.uri.queryParameters['name'] ??
        request.headers.value('x-file-name') ??
        '';
    final expectedLength = request.contentLength > 0 ? request.contentLength : 0;
    final totalFiles =
        (int.tryParse(request.uri.queryParameters['total'] ?? '') ?? 1)
            .clamp(1, 10000);
    final fileIndex =
        (int.tryParse(request.uri.queryParameters['index'] ?? '') ?? 0)
            .clamp(0, 9999);

    try {
      final (safeName, desiredPath) = await _resolveUniqueDownloadPath(rawName);
      final normalizedRoot = p.normalize(Directory(downloadDirectoryPath).absolute.path);
      final normalizedTarget = p.normalize(File(desiredPath).absolute.path);
      if (!p.isWithin(normalizedRoot, normalizedTarget)) {
        request.response.statusCode = 403;
        request.response.headers.contentType = ContentType.json;
        request.response.write(json.encode({'error': 'Invalid file name'}));
        await request.response.close();
        return;
      }

      tmpFile = File('$desiredPath.speedshare_tmp');
      if (await tmpFile.exists()) {
        await tmpFile.delete();
      }
      _activeTmpFile = tmpFile;
      sink = tmpFile.openWrite(mode: FileMode.write);
      _activeSink = sink;

      if (fileIndex == 0) {
        rxBatchCompleted = false;
        rxCompletedBatchCount = 0;
        rxCompletedBatchBytes = 0;
      }

      rxTotalFilesInBatch = totalFiles;
      rxCurrentFileInBatch = fileIndex + 1;
      rxSenderName = 'Web ($clientIp)';
      rxFileName = safeName;
      rxFileSize = expectedLength;
      rxBytesReceived = 0;
      rxProgress = 0.0;
      rxSpeedBps = 0.0;
      rxEtaSeconds = 0;
      _rxSampleTime = DateTime.now();
      _rxSampleBytes = 0;
      _safeNotify();

      int written = 0;
      int lastFlushBytes = 0;
      DateTime lastProgressTime = DateTime.now();

      await for (final chunk in request) {
        if (_cancelWebUpload || _disposed) {
          throw const HttpException('Upload cancelled');
        }
        sink.add(chunk);
        written += chunk.length;
        _rxSampleBytes += chunk.length;

        // Bound write buffer memory on large files.
        if (written - lastFlushBytes >= 4 * 1024 * 1024) {
          await sink.flush();
          lastFlushBytes = written;
        }

        final now = DateTime.now();
        if (now.difference(lastProgressTime).inMilliseconds >= 60) {
          final elapsedMs = now.difference(_rxSampleTime).inMilliseconds;
          if (elapsedMs >= 300 && _rxSampleBytes > 0) {
            final spd = _rxSampleBytes / (elapsedMs / 1000.0);
            if (spd > 0) rxSpeedBps = spd;
            if (expectedLength > written && spd > 0) {
              rxEtaSeconds = ((expectedLength - written) / spd).round();
            }
            _rxSampleTime = now;
            _rxSampleBytes = 0;
          }
          rxBytesReceived = written;
          if (expectedLength > 0) {
            rxProgress = (written / expectedLength).clamp(0.0, 0.999);
          }
          lastProgressTime = now;
          _safeNotify();
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;
      _activeSink = null;

      if (expectedLength > 0 && written < expectedLength) {
        await _cleanupActiveDownload(deleteTempFile: true);
        rxFileName = '';
        rxFileSize = 0;
        rxBytesReceived = 0;
        rxProgress = 0.0;
        _safeNotify();
        request.response.statusCode = 400;
        request.response.headers.contentType = ContentType.json;
        request.response.write(json.encode({'error': 'Upload incomplete'}));
        await request.response.close();
        return;
      }

      final (saveSuccess, savedPath, savedName) =
          await _commitTempFileToDownloads(tmpFile, desiredPath, safeName);
      _activeTmpFile = null;

      if (!saveSuccess) {
        _emitToast('Failed to save $safeName', isError: true);
        request.response.statusCode = 500;
        request.response.headers.contentType = ContentType.json;
        request.response.write(json.encode({'error': 'Failed to save file'}));
        await request.response.close();
        return;
      }

      webShareUploads++;
      await _history.recordTransfer(
        name: savedName,
        path: savedPath,
        size: written,
        direction: TransferDirection.incoming,
        peerName: 'Web ($clientIp)',
      );
      NotificationService().showTransferCompletedNotification(
        fileName: savedName,
        isReceived: true,
        peerName: 'Web ($clientIp)',
      );

      rxCompletedBatchCount++;
      rxCompletedBatchBytes += written;
      rxCompletedFrom = 'Web ($clientIp)';
      rxLastSavedPath = savedPath;
      if (rxCurrentFileInBatch >= rxTotalFilesInBatch) {
        rxBatchCompleted = true;
        _emitToast('Received $savedName from browser', openPath: savedPath);
      }

      rxFileName = '';
      rxFileSize = 0;
      rxBytesReceived = 0;
      rxProgress = 0.0;
      if (rxBatchCompleted) {
        rxTotalFilesInBatch = 0;
        rxCurrentFileInBatch = 0;
        rxSpeedBps = 0.0;
        rxEtaSeconds = 0;
      }
      _safeNotify();

      request.response.statusCode = 200;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        json.encode({'ok': true, 'name': savedName, 'size': written}),
      );
      await request.response.close();
    } catch (e) {
      try {
        await sink?.close();
      } catch (_) {}
      await _cleanupActiveDownload(deleteTempFile: true);
      rxFileName = '';
      rxFileSize = 0;
      rxBytesReceived = 0;
      rxProgress = 0.0;
      rxSpeedBps = 0.0;
      rxEtaSeconds = 0;
      _safeNotify();

      try {
        request.response.statusCode = _cancelWebUpload ? 499 : 500;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          json.encode({'error': _cancelWebUpload ? 'Upload cancelled' : '$e'}),
        );
        await request.response.close();
      } catch (_) {}
    } finally {
      _activeWebUpload = false;
      _cancelWebUpload = false;
    }
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // RECEIVER: TCP SERVER + UDP RESPONDER
  // ═══════════════════════════════════════════════════════════════════════════

  Future<void> startReceiving({bool showToast = false}) async {
    if (isListening && _rxServerSocket != null) return;
    try {
      await _ensureDownloadDir();
      final listenPort = _settings.port;

      try {
        await _rxServerSocket?.close();
      } catch (_) {}
      _rxServerSocket = await ServerSocket.bind(
        InternetAddress.anyIPv4,
        listenPort,
        shared: true,
      );

      try {
        _rxDiscoverySocket?.close();
      } catch (_) {}
      _rxDiscoverySocket = null;
      try {
        try {
          _rxDiscoverySocket = await RawDatagramSocket.bind(
            InternetAddress.anyIPv4,
            8081,
            reuseAddress: true,
          );
        } catch (_) {
          _rxDiscoverySocket = await RawDatagramSocket.bind(
            InternetAddress.anyIPv4,
            8081,
          );
        }
        _rxDiscoverySocket?.broadcastEnabled = true;

        try {
          _rxDiscoverySocket?.joinMulticast(InternetAddress('239.255.255.250'));
        } catch (_) {}

        final interfaces = await NetworkInterface.list();
        final localIps = interfaces
            .expand((i) => i.addresses)
            .map((a) => a.address)
            .toSet();
        localIps.addAll(['127.0.0.1', '::1']);

        _rxDiscoverySocket?.listen((event) {
          if (event == RawSocketEvent.read) {
            final datagram = _rxDiscoverySocket?.receive();
            if (datagram != null) {
              if (localIps.contains(datagram.address.address)) return;
              final msg = utf8.decode(datagram.data, allowMalformed: true);
              if (msg == 'SPEEDSHARE_DISCOVERY') {
                final resp = utf8.encode(
                  'SPEEDSHARE_RESPONSE:${_settings.deviceName}:READY',
                );
                try {
                  _rxDiscoverySocket?.send(resp, datagram.address, datagram.port);
                } catch (_) {}
                try {
                  _rxDiscoverySocket?.send(
                    resp,
                    InternetAddress('239.255.255.250'),
                    8081,
                  );
                } catch (_) {}
              }
            }
          }
        }, onError: (e) {
          if (e is SocketException &&
              (e.osError?.errorCode == 65 || e.osError?.errorCode == 51)) {
            return;
          }
          debugPrint('Receiver UDP error: $e');
        });
      } catch (e) {
        // Keep TCP transfer server running even if UDP discovery port 8081 is
        // already bound by another process or parallel isolate.
        debugPrint('Receiver UDP 8081 unavailable: $e');
        try {
          _rxDiscoverySocket?.close();
        } catch (_) {}
        _rxDiscoverySocket = null;
      }

      isListening = true;
      _startAnnouncing();
      _safeNotify();

      BackgroundService.start(
        key: 'receive',
        title: 'SpeedShare — Receiving',
        body: 'Waiting for incoming files…',
        buttons: [BackgroundService.cancelReceiveButton],
      );

      if (showToast) {
        _emitToast('Visible as ${_settings.deviceName}');
      }

      _rxServerSocket!.listen(
        _handleIncomingSocketClient,
        onError: (e) => debugPrint('Server socket error: $e'),
      );
    } catch (e) {
      try {
        await _rxServerSocket?.close();
      } catch (_) {}
      _rxServerSocket = null;
      isListening = false;
      _safeNotify();
      String errorMsg = 'Could not start receiver: $e';
      if (e is SocketException) {
        final code = e.osError?.errorCode;
        if (code == 10048 || code == 98 || code == 48) {
          errorMsg = 'Port ${_settings.port} is already in use.';
        }
      }
      if (showToast) {
        _emitToast(errorMsg, isError: true);
      }
    }
  }

  void _handleIncomingSocketClient(Socket client) {
    _activeClientSocket = client;

    bool receivingMetadata = true;
    int metadataSize = 0;
    List<int> incomingBuffer = [];
    int expectedFileSize = 0;
    String expectedFileName = '';
    int writtenFileBytes = 0;
    DateTime lastProgressTime = DateTime.now();
    DateTime lastNotificationUpdateTime = DateTime.now();

    late final StreamSubscription<Uint8List> sub;

    Future<void> finalizeReceivedFile() async {
      rxProgress = 1.0;
      rxBytesReceived = expectedFileSize;

      try {
        await _activeSink?.flush();
        await _activeSink?.close();
      } catch (_) {}
      _activeSink = null;

      String savedPath =
          _finalDestinationPath ?? p.join(downloadDirectoryPath, expectedFileName);
      bool saveSuccess = false;
      if (_activeTmpFile != null) {
        final (ok, resolvedPath, resolvedName) = await _commitTempFileToDownloads(
          _activeTmpFile!,
          savedPath,
          expectedFileName,
        );
        saveSuccess = ok;
        savedPath = resolvedPath;
        expectedFileName = resolvedName;
      }

      if (saveSuccess) {
        await _history.recordTransfer(
          name: expectedFileName,
          path: savedPath,
          size: expectedFileSize,
          direction: TransferDirection.incoming,
          peerName: rxSenderName.isNotEmpty ? rxSenderName : 'Nearby device',
        );

        NotificationService().showTransferCompletedNotification(
          fileName: expectedFileName,
          isReceived: true,
          peerName: rxSenderName,
        );

        rxCompletedBatchCount++;
        rxCompletedBatchBytes += expectedFileSize;
        rxCompletedFrom =
            rxSenderName.isNotEmpty ? rxSenderName : 'Nearby device';
        rxLastSavedPath = savedPath;

        if (rxCurrentFileInBatch >= rxTotalFilesInBatch) {
          rxBatchCompleted = true;
          _emitToast(
            'Received $expectedFileName',
            openPath: savedPath,
          );
        }
      } else {
        _emitToast('Failed to save $expectedFileName', isError: true);
      }

      try {
        client.write('TRANSFER_COMPLETE');
        await client.flush();
      } catch (_) {}

      receivingMetadata = true;
      metadataSize = 0;
      incomingBuffer.clear();
      expectedFileSize = 0;
      writtenFileBytes = 0;
      _activeTmpFile = null;
      _finalDestinationPath = null;
      _activeWrittenBytes = 0;
      _activeExpectedFileSize = 0;

      rxFileName = '';
      rxFileSize = 0;
      rxBytesReceived = 0;
      rxProgress = 0.0;
      if (rxBatchCompleted) {
        rxTotalFilesInBatch = 0;
        rxCurrentFileInBatch = 0;
        rxSpeedBps = 0.0;
        rxEtaSeconds = 0;
      }
      _safeNotify();
    }

    sub = client.listen(
      (data) async {
        sub.pause();
        try {
          // TCP discovery probe
          if (receivingMetadata &&
              data.length >= 15 &&
              data.length <= 64 &&
              String.fromCharCodes(data.sublist(0, 15))
                  .startsWith('SPEEDSHARE_PING')) {
            client.write('DEVICE_NAME:${_settings.deviceName}');
            await client.flush();
            client.destroy();
            if (_activeClientSocket == client) _activeClientSocket = null;
            return;
          }

          // Cancellation from sender
          if (data.length >= 18 &&
              data.length <= 64 &&
              utf8.decode(data, allowMalformed: true).contains('TRANSFER_CANCELLED')) {
            await _handleTransferCancelledBySender();
            return;
          }

          if (receivingMetadata) {
            incomingBuffer.addAll(data);

            if (metadataSize == 0 && incomingBuffer.length >= 4) {
              final byteData = ByteData.sublistView(
                Uint8List.fromList(incomingBuffer.sublist(0, 4)),
              );
              metadataSize = byteData.getInt32(0);
              if (metadataSize <= 0 || metadataSize > 65536) {
                client.destroy();
                return;
              }
            }

            if (metadataSize > 0 && incomingBuffer.length >= 4 + metadataSize) {
              final metadataJson = utf8.decode(
                incomingBuffer.sublist(4, 4 + metadataSize),
              );
              final metadata = json.decode(metadataJson) as Map<String, dynamic>;
              expectedFileName = _sanitizeFileName(
                p.basename(metadata['fileName'] as String),
              );
              expectedFileSize = metadata['fileSize'] as int;
              writtenFileBytes = 0;
              lastProgressTime = DateTime.now();
              lastNotificationUpdateTime = DateTime.now();
              _activeExpectedFileSize = expectedFileSize;
              _activeWrittenBytes = 0;

              final totalFiles = (metadata['totalFiles'] as int?) ?? 1;
              final fileIndex = (metadata['fileIndex'] as int?) ?? 0;
              final senderFromMeta = (metadata['sender'] as String?) ?? '';

              if (fileIndex == 0) {
                rxBatchCompleted = false;
                rxCompletedBatchCount = 0;
                rxCompletedBatchBytes = 0;
              }

              rxTotalFilesInBatch = totalFiles;
              rxCurrentFileInBatch = fileIndex + 1;
              rxSenderName = senderFromMeta;
              _rxSampleTime = DateTime.now();
              _rxSampleBytes = 0;
              rxSpeedBps = 0.0;
              rxEtaSeconds = 0;

              rxFileName = expectedFileName;
              rxFileSize = expectedFileSize;
              rxBytesReceived = 0;
              rxProgress = 0.0;
              _safeNotify();

              final batchInfo =
                  rxTotalFilesInBatch > 1 ? ' ($rxCurrentFileInBatch/$rxTotalFilesInBatch)' : '';
              BackgroundService.update(
                title: 'SpeedShare — Receiving$batchInfo',
                body: '$expectedFileName · 0%',
                buttons: [BackgroundService.cancelReceiveButton],
              );

              final resolvedPath =
                  await _resolveUniqueDownloadPath(expectedFileName);
              expectedFileName = resolvedPath.$1;
              String finalPath = resolvedPath.$2;
              _finalDestinationPath = finalPath;
              String tmpPath = '$finalPath.speedshare_tmp';
              _activeTmpFile = File(tmpPath);
              if (await _activeTmpFile!.exists()) {
                try {
                  await _activeTmpFile!.delete();
                } catch (_) {}
              }

              try {
                _activeSink = _activeTmpFile!.openWrite(mode: FileMode.write);
              } catch (_) {
                final fallbackDir = await _getDefaultDownloadsDirectory();
                final safeDir = Directory('${fallbackDir.path}/speedshare');
                if (!await safeDir.exists()) await safeDir.create(recursive: true);
                downloadDirectoryPath = safeDir.path;
                finalPath = p.join(downloadDirectoryPath, expectedFileName);
                tmpPath = '$finalPath.speedshare_tmp';
                _finalDestinationPath = finalPath;
                _activeTmpFile = File(tmpPath);
                _activeSink = _activeTmpFile!.openWrite(mode: FileMode.write);
              }

              receivingMetadata = false;
              client.write('READY_FOR_FILE_DATA');

              if (incomingBuffer.length > 4 + metadataSize) {
                final fileData = incomingBuffer.sublist(4 + metadataSize);
                _activeSink?.add(fileData);
                writtenFileBytes += fileData.length;
                _activeWrittenBytes = writtenFileBytes;
                rxBytesReceived = writtenFileBytes;
                rxProgress = expectedFileSize > 0
                    ? (writtenFileBytes / expectedFileSize).clamp(0.0, 0.999)
                    : 0.0;
                _safeNotify();
              }
              incomingBuffer.clear();

              if (writtenFileBytes >= expectedFileSize && expectedFileSize >= 0) {
                await finalizeReceivedFile();
              }
            }
          } else {
            if (BackgroundService.isCancelled('receive')) {
              BackgroundService.clearCancel('receive');
              await _cleanupActiveDownload(deleteTempFile: true);
              try {
                client.destroy();
              } catch (_) {}
              await stopReceiving(showToast: false);
              return;
            }

            _activeSink?.add(data);
            writtenFileBytes += data.length;
            _activeWrittenBytes = writtenFileBytes;
            _rxSampleBytes += data.length;

            final now = DateTime.now();
            if (writtenFileBytes < expectedFileSize) {
              final elapsedMs = now.difference(_rxSampleTime).inMilliseconds;
              if (now.difference(lastProgressTime).inMilliseconds >= 50) {
                double speed = 0.0;
                int eta = 0;
                if (elapsedMs >= 300 && _rxSampleBytes > 0) {
                  speed = _rxSampleBytes / (elapsedMs / 1000.0);
                  _rxSampleTime = now;
                  _rxSampleBytes = 0;
                  final remaining = expectedFileSize - writtenFileBytes;
                  if (speed > 0) eta = (remaining / speed).round();
                }
                rxBytesReceived = writtenFileBytes;
                rxProgress = expectedFileSize > 0
                    ? (writtenFileBytes / expectedFileSize).clamp(0.0, 0.999)
                    : 0.0;
                if (speed > 0) rxSpeedBps = speed;
                if (eta > 0) rxEtaSeconds = eta;
                lastProgressTime = now;
                _safeNotify();
              }

              if (now.difference(lastNotificationUpdateTime).inMilliseconds >= 500) {
                lastNotificationUpdateTime = now;
                final pct = expectedFileSize > 0
                    ? (writtenFileBytes / expectedFileSize * 100)
                        .clamp(0, 100)
                        .toStringAsFixed(0)
                    : '0';
                final batchInfo = rxTotalFilesInBatch > 1
                    ? ' ($rxCurrentFileInBatch/$rxTotalFilesInBatch)'
                    : '';
                BackgroundService.update(
                  title: 'SpeedShare — Receiving$batchInfo',
                  body: '$expectedFileName · $pct%',
                  buttons: [BackgroundService.cancelReceiveButton],
                );
              }
            }

            if (writtenFileBytes >= expectedFileSize && expectedFileSize >= 0) {
              await finalizeReceivedFile();
            }
          }
        } finally {
          if (_activeClientSocket == client) {
            sub.resume();
          }
        }
      },
      onError: (_) {
        if (writtenFileBytes < expectedFileSize && expectedFileSize > 0) {
          _handleTransferCancelledBySender();
        }
        try {
          client.close();
        } catch (_) {}
        if (_activeClientSocket == client) _activeClientSocket = null;
      },
      onDone: () {
        if (writtenFileBytes < expectedFileSize && expectedFileSize > 0) {
          _handleTransferCancelledBySender();
        }
        try {
          client.close();
        } catch (_) {}
        if (_activeClientSocket == client) _activeClientSocket = null;
      },
    );
  }

  void dismissCompletedRx() {
    rxBatchCompleted = false;
    rxCompletedBatchCount = 0;
    rxCompletedBatchBytes = 0;
    rxCompletedFrom = '';
    rxLastSavedPath = null;
    _safeNotify();
  }

  Future<void> stopReceiving({bool showToast = false}) async {
    await _cleanupActiveDownload(deleteTempFile: true);
    _rxAnnouncementTimer?.cancel();
    _rxAnnouncementTimer = null;
    try {
      await _rxServerSocket?.close();
    } catch (_) {}
    _rxServerSocket = null;
    try {
      _rxDiscoverySocket?.close();
    } catch (_) {}
    _rxDiscoverySocket = null;

    BackgroundService.stop(key: 'receive');
    isListening = false;
    rxFileName = '';
    rxFileSize = 0;
    rxBytesReceived = 0;
    rxProgress = 0.0;
    _safeNotify();

    if (showToast) {
      _emitToast('Hidden. Others cannot send files');
    }
  }

  Future<void> cancelActiveReceive({bool notifySender = true}) async {
    if (_activeWebUpload) {
      _cancelWebUpload = true;
    }
    if (_activeClientSocket != null) {
      if (notifySender) {
        try {
          _activeClientSocket!.write('TRANSFER_CANCELLED');
          await _activeClientSocket!.flush();
        } catch (_) {}
      }
      try {
        _activeClientSocket!.destroy();
      } catch (_) {}
      _activeClientSocket = null;
    }

    await _cleanupActiveDownload(deleteTempFile: true);
    await _clearTempCache();

    rxFileName = '';
    rxFileSize = 0;
    rxBytesReceived = 0;
    rxProgress = 0.0;
    rxTotalFilesInBatch = 0;
    rxCurrentFileInBatch = 0;
    rxSenderName = '';
    rxSpeedBps = 0.0;
    rxEtaSeconds = 0;
    _safeNotify();
    _emitToast('Receiving cancelled');

    if (isListening) {
      BackgroundService.update(
        title: 'SpeedShare — Receiving',
        body: 'Waiting for incoming files…',
        buttons: [BackgroundService.cancelReceiveButton],
      );
    }
  }

  Future<void> _handleTransferCancelledBySender() async {
    await _cleanupActiveDownload(deleteTempFile: true);
    await _clearTempCache();

    rxFileName = '';
    rxFileSize = 0;
    rxBytesReceived = 0;
    rxProgress = 0.0;
    rxTotalFilesInBatch = 0;
    rxCurrentFileInBatch = 0;
    rxSenderName = '';
    rxSpeedBps = 0.0;
    rxEtaSeconds = 0;
    _safeNotify();
    _emitToast('Transfer was cancelled by sender', isError: true);
  }

  void _startAnnouncing() {
    _rxAnnouncementTimer?.cancel();
    _rxAnnouncementTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (_rxDiscoverySocket == null || !isListening || _disposed) return;
      try {
        final msg = utf8.encode('SPEEDSHARE_RESPONSE:${_settings.deviceName}:READY');
        try {
          _rxDiscoverySocket!.send(msg, InternetAddress('255.255.255.255'), 8081);
        } catch (_) {}
        try {
          _rxDiscoverySocket!.send(msg, InternetAddress('239.255.255.250'), 8081);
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
                  _rxDiscoverySocket!.send(
                    msg,
                    InternetAddress('$subnet.255'),
                    8081,
                  );
                } catch (_) {}
              }
            }
          }
        }
      } catch (_) {}
    });
  }

  Future<void> _cleanupActiveDownload({bool deleteTempFile = true}) async {
    try {
      if (_activeSink != null) {
        await _activeSink?.close();
        _activeSink = null;
      }
      if (deleteTempFile && _activeTmpFile != null) {
        if (await _activeTmpFile!.exists()) {
          await _activeTmpFile!.delete();
        }
      }
    } catch (_) {
    } finally {
      _activeSink = null;
      _activeTmpFile = null;
      _finalDestinationPath = null;
      _activeWrittenBytes = 0;
      _activeExpectedFileSize = 0;
    }
  }

  Future<void> _clearTempCache() async {
    try {
      final tempDir = await getTemporaryDirectory();
      if (await tempDir.exists()) {
        await for (final entity in tempDir.list()) {
          try {
            final name = p.basename(entity.path);
            if (name.startsWith('shared_text_') ||
                name.endsWith('.speedshare_tmp') ||
                name == 'fast_picker' ||
                name == 'file_picker') {
              await entity.delete(recursive: true);
            }
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  String _sanitizeFileName(String name) =>
      name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

  void handleLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      if (_activeSink == null && isListening) {
        BackgroundService.stop(key: 'receive');
      }
    } else if (state == AppLifecycleState.resumed) {
      if (isListening) {
        BackgroundService.start(
          key: 'receive',
          title: 'SpeedShare — Receiving',
          body: 'Waiting for incoming files…',
          buttons: [BackgroundService.cancelReceiveButton],
        );
      }
    } else if (state == AppLifecycleState.detached) {
      if (_activeWrittenBytes < _activeExpectedFileSize) {
        _cleanupActiveDownload(deleteTempFile: true);
      }
      _periodicDiscoveryTimer?.cancel();
      _rxAnnouncementTimer?.cancel();
      _txDiscoverySocket?.close();
      _rxDiscoverySocket?.close();
      _txSocket?.close();
      _rxServerSocket?.close();
      _webShareServer?.close(force: true);
      BackgroundService.stop(key: 'send');
      BackgroundService.stop(key: 'receive');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _sharedFilesSub?.cancel();
    _periodicDiscoveryTimer?.cancel();
    _txFallbackTimer?.cancel();
    _rxAnnouncementTimer?.cancel();
    _txDiscoverySocket?.close();
    _rxDiscoverySocket?.close();
    _txSocket?.close();
    _rxServerSocket?.close();
    _webShareServer?.close(force: true);
    _toastController.close();
    super.dispose();
  }
}
