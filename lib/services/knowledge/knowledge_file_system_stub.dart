import 'knowledge_file_system.dart';

/// Web has no local file access: the feature is not available there.
KnowledgeFileSystem createKnowledgeFileSystem() =>
    const _UnsupportedKnowledgeFileSystem();

class _UnsupportedKnowledgeFileSystem implements KnowledgeFileSystem {
  const _UnsupportedKnowledgeFileSystem();

  @override
  bool get isSupported => false;

  @override
  String get separator => '/';

  @override
  Future<String?> resolveRealPath(String path) async => null;

  @override
  Stream<KnowledgeFileInfo> listFiles(String realRoot) =>
      const Stream<KnowledgeFileInfo>.empty();

  @override
  Future<List<int>?> readBytes(String realPath, {required int maxBytes}) async =>
      null;
}
