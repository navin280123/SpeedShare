import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

enum TransferDirection { incoming, outgoing }

class TransferHistoryEntry {
  final String id;
  final String name;
  final String path;
  final int size;
  final TransferDirection direction;
  final String peerName;
  final DateTime timestamp;

  const TransferHistoryEntry({
    required this.id,
    required this.name,
    required this.path,
    required this.size,
    required this.direction,
    required this.peerName,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'path': path,
    'size': size,
    'direction': direction == TransferDirection.incoming ? 'in' : 'out',
    'peerName': peerName,
    'timestamp': timestamp.toIso8601String(),
  };

  factory TransferHistoryEntry.fromJson(Map<String, dynamic> json) {
    return TransferHistoryEntry(
      id: (json['id'] as String?) ??
          '${json['name']}_${json['timestamp'] ?? ''}',
      name: (json['name'] as String?) ?? 'Unknown file',
      path: (json['path'] as String?) ?? '',
      size: (json['size'] as int?) ?? 0,
      direction: json['direction'] == 'out'
          ? TransferDirection.outgoing
          : TransferDirection.incoming,
      peerName: (json['peerName'] as String?) ?? 'Nearby device',
      timestamp: DateTime.tryParse((json['timestamp'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}

/// Manages persistent transfer history across Send, Receive, Web Share, and Browse downloads.
class TransferHistoryService extends ChangeNotifier {
  static final TransferHistoryService _instance =
      TransferHistoryService._internal();
  factory TransferHistoryService() => _instance;
  TransferHistoryService._internal();

  static const String _prefsKey = 'transferHistory';
  static const int _maxEntries = 250;

  List<TransferHistoryEntry> _entries = [];
  bool _saveHistory = true;
  bool _loaded = false;

  List<TransferHistoryEntry> get entries => List.unmodifiable(_entries);
  bool get saveHistoryEnabled => _saveHistory;
  bool get isLoaded => _loaded;

  Future<void> load({String? downloadPath}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _saveHistory = prefs.getBool('saveHistory') ?? true;
      final raw = prefs.getString(_prefsKey);
      final List<TransferHistoryEntry> parsed = [];
      if (raw != null && raw.isNotEmpty) {
        final list = json.decode(raw) as List<dynamic>;
        for (final item in list) {
          if (item is Map<String, dynamic>) {
            parsed.add(TransferHistoryEntry.fromJson(item));
          }
        }
      }
      _entries = parsed;
      if (downloadPath != null && downloadPath.isNotEmpty && _saveHistory) {
        await _mergeDiskFiles(downloadPath, persist: false);
      }
      _loaded = true;
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading transfer history: $e');
      _loaded = true;
      notifyListeners();
    }
  }

  Future<void> setSaveHistoryEnabled(bool enabled) async {
    _saveHistory = enabled;
    notifyListeners();
  }

  Future<void> recordTransfer({
    required String name,
    required String path,
    required int size,
    required TransferDirection direction,
    required String peerName,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _saveHistory = prefs.getBool('saveHistory') ?? true;
      if (!_saveHistory) {
        notifyListeners();
        return;
      }

      final entry = TransferHistoryEntry(
        id: '${DateTime.now().microsecondsSinceEpoch}_${name.hashCode}',
        name: name,
        path: path,
        size: size,
        direction: direction,
        peerName: peerName.isNotEmpty ? peerName : 'Nearby device',
        timestamp: DateTime.now(),
      );

      _entries.insert(0, entry);
      if (_entries.length > _maxEntries) {
        _entries = _entries.sublist(0, _maxEntries);
      }
      await _persist(prefs);
      notifyListeners();
    } catch (e) {
      debugPrint('Error recording transfer history: $e');
    }
  }

  Future<void> refreshFromDisk(String downloadPath) async {
    if (downloadPath.isEmpty || !_saveHistory) return;
    await _mergeDiskFiles(downloadPath, persist: true);
    notifyListeners();
  }

  Future<void> _mergeDiskFiles(
    String downloadPath, {
    required bool persist,
  }) async {
    try {
      final dir = Directory(downloadPath);
      if (!await dir.exists()) return;

      final existingPaths = _entries.map((e) => e.path).toSet();
      final List<TransferHistoryEntry> added = [];

      await for (final entity in dir.list()) {
        if (entity is File && !entity.path.endsWith('.speedshare_tmp')) {
          if (!existingPaths.contains(entity.path)) {
            final stat = await entity.stat();
            added.add(
              TransferHistoryEntry(
                id: 'disk_${entity.path.hashCode}_${stat.modified.millisecondsSinceEpoch}',
                name: p.basename(entity.path),
                path: entity.path,
                size: stat.size,
                direction: TransferDirection.incoming,
                peerName: 'Local storage',
                timestamp: stat.modified,
              ),
            );
          }
        }
      }

      if (added.isNotEmpty) {
        _entries.addAll(added);
        _entries.sort((a, b) => b.timestamp.compareTo(a.timestamp));
        if (_entries.length > _maxEntries) {
          _entries = _entries.sublist(0, _maxEntries);
        }
        if (persist) {
          final prefs = await SharedPreferences.getInstance();
          await _persist(prefs);
        }
      }
    } catch (e) {
      debugPrint('Error merging disk files into history: $e');
    }
  }

  Future<void> clearHistory() async {
    _entries = [];
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKey);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _persist(SharedPreferences prefs) async {
    final encoded = json.encode(_entries.map((e) => e.toJson()).toList());
    await prefs.setString(_prefsKey, encoded);
  }
}
