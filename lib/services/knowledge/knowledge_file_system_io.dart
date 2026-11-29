import 'dart:io';

import 'knowledge_file_system.dart';

KnowledgeFileSystem createKnowledgeFileSystem() => _IoKnowledgeFileSystem();

class _IoKnowledgeFileSystem implements KnowledgeFileSystem {
  @override
  bool get isSupported => true;

  @override
  String get separator => Platform.pathSeparator;

  @override
  Future<String?> resolveRealPath(String path) async {
    try {
      if (await FileSystemEntity.isDirectory(path)) {
        return await Directory(path).resolveSymbolicLinks();
      }
      return await File(path).resolveSymbolicLinks();
    } on FileSystemException {
      return null;
    }
  }

  @override
  Stream<KnowledgeFileInfo> listFiles(String realRoot) async* {
    final entries = Directory(realRoot)
        .list(recursive: true, followLinks: false)
        .handleError((Object _) {}, test: (e) => e is FileSystemException);
    await for (final entity in entries) {
      if (entity is! File) continue;
      try {
        final stat = await entity.stat();
        if (stat.type != FileSystemEntityType.file) continue;
        yield KnowledgeFileInfo(
          path: entity.path,
          size: stat.size,
          modifiedAt: stat.modified,
        );
      } on FileSystemException {
        continue;
      }
    }
  }

  @override
  Future<List<int>?> readBytes(String realPath, {required int maxBytes}) async {
    try {
      final file = File(realPath);
      if (await file.length() > maxBytes) return null;
      return await file.readAsBytes();
    } on FileSystemException {
      return null;
    }
  }
}
