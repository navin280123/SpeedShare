enum SyncTabMode { connect, sync }

enum StreamTabMode { connect, stream }

enum StreamMediaType { audio, video }

class ConnectedClient {
  final String ip;
  final String name;
  DateTime lastActive;
  String lastAction;
  int requestCount;

  ConnectedClient({
    required this.ip,
    required this.name,
    required this.lastActive,
    required this.lastAction,
    this.requestCount = 1,
  });
}

class SyncDevice {
  final String name;
  final String ip;
  final int port;
  final String accessCode;
  final List<String> capabilities;
  final DateTime lastSeen;

  SyncDevice({
    required this.name,
    required this.ip,
    required this.port,
    required this.accessCode,
    required this.capabilities,
    required this.lastSeen,
  });
}

class RemoteFileInfo {
  final String name;
  final String path;
  final bool isDirectory;
  final int size;
  final DateTime modified;
  final String type;

  RemoteFileInfo({
    required this.name,
    required this.path,
    required this.isDirectory,
    required this.size,
    required this.modified,
    required this.type,
  });

  factory RemoteFileInfo.fromJson(Map<String, dynamic> json) {
    return RemoteFileInfo(
      name: json['name'] ?? '',
      path: json['path'] ?? '',
      isDirectory: json['isDirectory'] ?? false,
      size: json['size'] ?? 0,
      modified: DateTime.tryParse(json['modified'] ?? '') ?? DateTime.now(),
      type: json['type'] ?? 'application/octet-stream',
    );
  }
}

class DownloadTask {
  final RemoteFileInfo file;
  final String savePath;
  double progress;
  String status; // 'Starting', 'Receiving', 'Completed', 'Failed'
  int receivedBytes;
  int totalBytes;

  DownloadTask({
    required this.file,
    required this.savePath,
    required this.progress,
    required this.status,
    this.receivedBytes = 0,
    this.totalBytes = 0,
  });
}

class StreamMediaItem {
  final String id;
  final String path;
  final String name;
  final StreamMediaType type;
  final int size;
  final String extension;
  final String? artist;
  final String? album;

  StreamMediaItem({
    required this.id,
    required this.path,
    required this.name,
    required this.type,
    required this.size,
    required this.extension,
    this.artist,
    this.album,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type == StreamMediaType.audio ? 'audio' : 'video',
    'size': size,
    'extension': extension,
    'artist': artist ?? '',
    'album': album ?? '',
  };

  factory StreamMediaItem.fromJson(Map<String, dynamic> json) =>
      StreamMediaItem(
        id: json['id'] ?? '',
        path: '',
        name: json['name'] ?? 'Unknown Media',
        type: json['type'] == 'audio'
            ? StreamMediaType.audio
            : StreamMediaType.video,
        size: json['size'] ?? 0,
        extension: json['extension'] ?? '',
        artist: json['artist'],
        album: json['album'],
      );
}

class StreamDevice {
  final String name;
  final String ip;
  final int port;
  final bool hasAccessCode;
  final int mediaCount;
  final int audioCount;
  final int videoCount;
  DateTime lastSeen;

  StreamDevice({
    required this.name,
    required this.ip,
    required this.port,
    required this.hasAccessCode,
    this.mediaCount = 0,
    this.audioCount = 0,
    this.videoCount = 0,
    required this.lastSeen,
  });
}

class ConnectedStreamClient {
  final String ip;
  final String name;
  DateTime lastActive;
  String currentPlaying;

  ConnectedStreamClient({
    required this.ip,
    required this.name,
    required this.lastActive,
    required this.currentPlaying,
  });
}

/// Unified remote host combining Storage Sync (8082) and Media Stream (8084) capabilities.
class BrowseHostDevice {
  final String name;
  final String ip;
  final int syncPort;
  final int streamPort;
  final bool hasFiles;
  final bool hasStream;
  final bool streamHasAccessCode;
  final int mediaCount;
  final int audioCount;
  final int videoCount;
  DateTime lastSeen;

  BrowseHostDevice({
    required this.name,
    required this.ip,
    this.syncPort = 8082,
    this.streamPort = 8084,
    this.hasFiles = false,
    this.hasStream = false,
    this.streamHasAccessCode = false,
    this.mediaCount = 0,
    this.audioCount = 0,
    this.videoCount = 0,
    DateTime? lastSeen,
  }) : lastSeen = lastSeen ?? DateTime.now();

  bool get requiresPin => hasFiles || streamHasAccessCode;
}
