import 'knowledge_file_system_stub.dart'
    if (dart.library.io) 'knowledge_file_system_io.dart' as platform;

/// One regular file found while walking a permitted folder.
class KnowledgeFileInfo {
  const KnowledgeFileInfo({
    required this.path,
    required this.size,
    required this.modifiedAt,
  });

  final String path;
  final int size;
  final DateTime modifiedAt;
}

/// File access for the business knowledge index. The dart:io implementation
/// is only compiled on platforms that have it; on web [isSupported] is false.
abstract class KnowledgeFileSystem {
  bool get isSupported;

  /// Path separator of this platform.
  String get separator;

  /// Fully resolved path (symlinks followed), or null when it does not exist.
  Future<String?> resolveRealPath(String path);

  /// Regular files below [realRoot]. Symbolic links are not followed and are
  /// not listed; unreadable entries are skipped.
  Stream<KnowledgeFileInfo> listFiles(String realRoot);

  /// Bytes of at most [maxBytes] from [realPath]; null if the file is larger
  /// or cannot be read.
  Future<List<int>?> readBytes(String realPath, {required int maxBytes});

  static KnowledgeFileSystem create() => platform.createKnowledgeFileSystem();
}
