import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsProvider extends ChangeNotifier {
  static const String _downloadFolderKey = 'download_folder';

  String _downloadFolder = '';
  bool _isLoaded = false;

  String get downloadFolder => _downloadFolder;
  bool get isLoaded => _isLoaded;

  SettingsProvider() {
    _initializeAsync();
  }

  /// Initialize settings asynchronously - called from constructor
  void _initializeAsync() {
    _loadSettings().catchError((e) {
      debugPrint('[SettingsProvider] Error loading settings: $e');
      _downloadFolder = '';
      _isLoaded = false;
      notifyListeners();
    });
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _downloadFolder = prefs.getString(_downloadFolderKey) ?? '';

    if (_downloadFolder.isEmpty) {
      _downloadFolder = await _getDefaultDownloadFolder();
      await prefs.setString(_downloadFolderKey, _downloadFolder);
    }

    // Ensure the folder exists
    final dir = Directory(_downloadFolder);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    _isLoaded = true;
    notifyListeners();
  }

  Future<String> _getDefaultDownloadFolder() async {
    if (Platform.isAndroid) {
      // Use app-scoped external storage for reliable access
      final dir = await getExternalStorageDirectory();
      if (dir == null) {
        debugPrint(
          '[SettingsProvider] No external storage available, using documents directory',
        );
        final appDir = await getApplicationDocumentsDirectory();
        final downloadDir = Directory('${appDir.path}/MyDownloader');
        if (!await downloadDir.exists()) {
          await downloadDir.create(recursive: true);
        }
        return downloadDir.path;
      }
      final downloadDir = Directory('${dir.path}/MyDownloader');
      if (!await downloadDir.exists()) {
        await downloadDir.create(recursive: true);
      }
      return downloadDir.path;
    } else {
      // Windows / Linux - try Downloads first, fallback to Documents
      final downloadsDir = await getDownloadsDirectory();
      if (downloadsDir != null) {
        final downloadDir = Directory('${downloadsDir.path}/MyDownloader');
        try {
          if (!await downloadDir.exists()) {
            await downloadDir.create(recursive: true);
          }
          return downloadDir.path;
        } catch (e) {
          debugPrint(
            '[SettingsProvider] Error creating Downloads/MyDownloader: $e',
          );
        }
      }

      // Fallback to documents directory
      final appDir = await getApplicationDocumentsDirectory();
      final downloadDir = Directory('${appDir.path}/MyDownloader');
      if (!await downloadDir.exists()) {
        await downloadDir.create(recursive: true);
      }
      return downloadDir.path;
    }
  }

  Future<void> setDownloadFolder(String path) async {
    _downloadFolder = path;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_downloadFolderKey, path);
  }

  Future<void> clearCache() async {
    try {
      final cacheDir = await getTemporaryDirectory();
      if (await cacheDir.exists()) {
        await cacheDir.delete(recursive: true);
        await cacheDir.create();
        debugPrint('[SettingsProvider] Cache cleared successfully');
      }
    } catch (e) {
      debugPrint('[SettingsProvider] Error clearing cache: $e');
    }
    notifyListeners();
  }
}
