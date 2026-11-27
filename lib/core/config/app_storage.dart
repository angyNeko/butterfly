import 'dart:io';

import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Where Butterfly keeps its database and receipt photos.
///
/// On Android everything lives in a public, user-visible folder named after the
/// app's display name, e.g. `Documents/Red Cracker` (debug builds are labelled
/// "Red Cracker (Dev)", so test data never mixes with real data). That requires
/// [hasAccess] to be true — see [requestAccess]. The folder contains a `.nomedia`
/// file so receipt photos stay out of the gallery. Other platforms use the app's
/// private documents directory.
class AppStorage {
  static const _channel = MethodChannel('com.angyorg.butterfly/storage');

  static const _dbFileName = 'butterfly.db';
  static const _imagesFolderName = 'receipts';

  static Directory? _cachedAppDir;

  /// Whether the app may read and write the public Documents folder.
  static Future<bool> hasAccess() async {
    if (!Platform.isAndroid) return true;
    return await _channel.invokeMethod<bool>('hasStorageAccess') ?? false;
  }

  /// Asks the user for storage access. On Android 11+ this opens the system
  /// "All files access" screen; the future completes when the user returns.
  static Future<bool> requestAccess() async {
    if (!Platform.isAndroid) return true;
    return await _channel.invokeMethod<bool>('requestStorageAccess') ?? false;
  }

  /// Human-readable location shown in the UI, e.g. `Documents/Red Cracker`.
  static Future<String> displayLocation() async {
    if (!Platform.isAndroid) return (await _getAppDir()).path;
    return 'Documents/${await _folderName()}';
  }

  /// The app's display name, e.g. "Red Cracker" or "Red Cracker (Dev)".
  static Future<String> appName() async => (await PackageInfo.fromPlatform()).appName;

  /// Ensures the target directories exist and returns the full path for butterfly.db.
  /// Copies a database from a previous storage location the first time it runs.
  static Future<String> getDatabasePath() async {
    final dir = await _getAppDir();
    final dbPath = p.join(dir.path, _dbFileName);

    if (!await File(dbPath).exists()) {
      final legacy = await _findLegacyDatabase();
      if (legacy != null) {
        await legacy.copy(dbPath);
      }
    }
    return dbPath;
  }

  /// The folder that receipt photos are stored in (created if missing).
  static Future<Directory> getImagesDir() async {
    final imagesDir = Directory(p.join((await _getAppDir()).path, _imagesFolderName));
    if (!await imagesDir.exists()) {
      await imagesDir.create(recursive: true);
    }
    return imagesDir;
  }

  /// Copies a picked/captured photo into the receipts folder and returns the stored file.
  /// Photos are deliberately not added to the media index, so they stay out of the gallery.
  static Future<File> saveReceiptImage(String sourcePath, String fileName) async {
    final imagesDir = await getImagesDir();
    return File(sourcePath).copy(p.join(imagesDir.path, fileName));
  }

  static Future<Directory> _getAppDir() async {
    final cached = _cachedAppDir;
    if (cached != null) return cached;

    final Directory baseDir;
    if (Platform.isAndroid) {
      final documentsPath = await _channel.invokeMethod<String>('getPublicDocumentsPath');
      baseDir = Directory(p.join(documentsPath!, await _folderName()));
    } else {
      baseDir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'butterfly'));
    }

    if (!await baseDir.exists()) {
      await baseDir.create(recursive: true);
    }
    if (Platform.isAndroid) await _hideFromGallery(baseDir);
    return _cachedAppDir = baseDir;
  }

  /// Folder name = the app's display name ("Red Cracker" / "Red Cracker (Dev)").
  static Future<String> _folderName() async {
    final info = await PackageInfo.fromPlatform();
    final name = info.appName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '').trim();
    if (name.isNotEmpty) return name;
    return info.packageName.endsWith('.dev') ? 'Red Cracker (Dev)' : 'Red Cracker';
  }

  /// Drops a `.nomedia` marker so gallery apps skip everything in [dir], then asks
  /// the media scanner to re-check the folder so already-indexed photos disappear.
  static Future<void> _hideFromGallery(Directory dir) async {
    final marker = File(p.join(dir.path, '.nomedia'));
    if (await marker.exists()) return;
    await marker.create();
    try {
      await _channel.invokeMethod('scanFile', {'path': dir.path});
    } catch (_) {
      // Best-effort; the marker alone is honoured on the next media scan.
    }
  }

  /// Locations earlier versions of the app stored the database in, newest first.
  static Future<File?> _findLegacyDatabase() async {
    final candidates = <String>[];

    // Earlier builds of the public-folder version were named after the project.
    if (Platform.isAndroid) {
      final documentsPath = await _channel.invokeMethod<String>('getPublicDocumentsPath');
      final info = await PackageInfo.fromPlatform();
      final oldFolder = info.packageName.endsWith('.dev') ? 'Butterfly (Dev)' : 'Butterfly';
      candidates.add(p.join(documentsPath!, oldFolder, _dbFileName));
    }

    // Before that: private internal storage (invisible to file managers).
    final internalDocs = await getApplicationDocumentsDirectory();
    candidates.add(p.join(internalDocs.path, 'butterfly', _dbFileName));

    // Older versions: Android/data/<package>/files.
    if (Platform.isAndroid) {
      final extDir = await getExternalStorageDirectory();
      if (extDir != null) {
        candidates.addAll([
          p.join(extDir.path, 'butterfly', _dbFileName),
          p.join(extDir.path, 'Documents', _dbFileName),
          p.join(extDir.path, 'Documents', 'Morpho', _dbFileName),
          p.join(extDir.path, 'Documents', 'Butterfly', _dbFileName),
          p.join(extDir.path, _dbFileName),
        ]);
      }
    }

    for (final candidate in candidates) {
      final file = File(candidate);
      if (await file.exists()) return file;
    }
    return null;
  }
}
