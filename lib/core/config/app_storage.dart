import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class AppStorage {
  /// Resolves the safe, authorized app documents directory (no permissions required)
  static Future<Directory> _getAppDir() async {
    final baseDir = await getApplicationDocumentsDirectory();
    final appDir = Directory(p.join(baseDir.path, 'butterfly'));
    if (!await appDir.exists()) {
      await appDir.create(recursive: true);
    }
    return appDir;
  }

  /// Ensures the target directories exist and returns the full path for butterfly.db
  static Future<String> getDatabasePath() async {
    final dir = await _getAppDir();
    final primaryDbPath = p.join(dir.path, 'butterfly.db');

    // If new database does not exist yet, check if a previous db can be migrated
    if (!await File(primaryDbPath).exists()) {
      try {
        final extDir = await getExternalStorageDirectory();
        if (extDir != null) {
          final candidatePaths = [
            p.join(extDir.path, 'butterfly', 'butterfly.db'),
            p.join(extDir.path, 'Documents', 'butterfly.db'),
            p.join(extDir.path, 'Documents', 'Morpho', 'butterfly.db'),
            p.join(extDir.path, 'Documents', 'Butterfly', 'butterfly.db'),
            p.join(extDir.path, 'butterfly.db'),
          ];
          for (final candidate in candidatePaths) {
            final oldFile = File(candidate);
            if (await oldFile.exists()) {
              await oldFile.copy(primaryDbPath);
              break;
            }
          }
        }
      } catch (_) {
        // Fall through to empty/fresh database creation
      }
    }

    return primaryDbPath;
  }

  /// Ensures a receipts subfolder exists and returns a path to save a receipt photo
  static Future<String> getImagePath(String filename) async {
    final baseDir = await _getAppDir();
    final imagesDir = Directory(p.join(baseDir.path, 'receipts'));
    if (!await imagesDir.exists()) {
      await imagesDir.create(recursive: true);
    }
    return p.join(imagesDir.path, filename);
  }
}
