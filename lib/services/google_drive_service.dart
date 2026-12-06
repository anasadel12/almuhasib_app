import 'dart:convert';
import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;

class DriveBackupFile {
  final String id;
  final String name;
  final DateTime? modifiedTime;
  final int sizeBytes;

  const DriveBackupFile({
    required this.id,
    required this.name,
    this.modifiedTime,
    required this.sizeBytes,
  });
}

class _GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _inner = http.Client();

  _GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _inner.send(request);
  }

  @override
  void close() {
    _inner.close();
  }
}

class GoogleDriveService {
  GoogleDriveService._();
  static final GoogleDriveService instance = GoogleDriveService._();

  static const String _backupFolderName = 'AlMuhasibPro_Backups';

  // Uses drive.file least-privilege scope: app only accesses files it creates.
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [drive.DriveApi.driveFileScope],
  );

  GoogleSignInAccount? get currentUser => _googleSignIn.currentUser;

  Future<GoogleSignInAccount?> signIn() async {
    return _googleSignIn.signIn();
  }

  Future<GoogleSignInAccount?> signInSilently() async {
    try {
      return await _googleSignIn.signInSilently();
    } catch (_) {
      return null;
    }
  }

  Future<void> signOut() async {
    await _googleSignIn.signOut();
  }

  Future<drive.DriveApi> _getDriveApi() async {
    final account = _googleSignIn.currentUser ?? await _googleSignIn.signIn();
    if (account == null) {
      throw Exception('تم إلغاء تسجيل الدخول إلى حساب Google');
    }
    final headers = await account.authHeaders;
    final client = _GoogleAuthClient(headers);
    return drive.DriveApi(client);
  }

  Future<String> _getOrCreateBackupFolderId(drive.DriveApi api) async {
    final found = await api.files.list(
      q: "name = '$_backupFolderName' and mimeType = 'application/vnd.google-apps.folder' and trashed = false",
      spaces: 'drive',
      $fields: 'files(id, name)',
    );
    if (found.files != null && found.files!.isNotEmpty) {
      return found.files!.first.id!;
    }

    final folder = drive.File()
      ..name = _backupFolderName
      ..mimeType = 'application/vnd.google-apps.folder';
    final created = await api.files.create(folder);
    return created.id!;
  }

  Future<DriveBackupFile> uploadBackup({
    required String fileName,
    required String content,
  }) async {
    final api = await _getDriveApi();
    final folderId = await _getOrCreateBackupFolderId(api);
    final bytes = utf8.encode(content);

    final driveFile = drive.File()
      ..name = fileName
      ..parents = [folderId];

    final media = drive.Media(
      Stream<List<int>>.value(bytes),
      bytes.length,
      contentType: 'application/json',
    );

    final uploaded = await api.files.create(
      driveFile,
      uploadMedia: media,
      $fields: 'id, name, modifiedTime, size',
    );

    return DriveBackupFile(
      id: uploaded.id!,
      name: uploaded.name ?? fileName,
      modifiedTime: uploaded.modifiedTime,
      sizeBytes: int.tryParse(uploaded.size ?? '') ?? bytes.length,
    );
  }

  Future<List<DriveBackupFile>> listBackups() async {
    final api = await _getDriveApi();
    final folderId = await _getOrCreateBackupFolderId(api);

    final res = await api.files.list(
      q: "'$folderId' in parents and trashed = false",
      orderBy: 'modifiedTime desc',
      spaces: 'drive',
      $fields: 'files(id, name, modifiedTime, size)',
    );

    return (res.files ?? [])
        .map((f) => DriveBackupFile(
              id: f.id!,
              name: f.name ?? 'backup.almbak',
              modifiedTime: f.modifiedTime,
              sizeBytes: int.tryParse(f.size ?? '') ?? 0,
            ))
        .toList();
  }

  Future<String> downloadBackupContent(String fileId) async {
    final api = await _getDriveApi();
    final media = await api.files.get(
      fileId,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;

    final chunks = <int>[];
    await for (final chunk in media.stream) {
      chunks.addAll(chunk);
    }
    return utf8.decode(chunks);
  }

  Future<void> deleteBackup(String fileId) async {
    final api = await _getDriveApi();
    await api.files.delete(fileId);
  }

  /// Checks whether device currently has DNS/Internet reachability before Drive operations.
  static Future<bool> hasInternetConnection() async {
    try {
      final result = await InternetAddress.lookup('www.googleapis.com')
          .timeout(const Duration(seconds: 4));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }
}
