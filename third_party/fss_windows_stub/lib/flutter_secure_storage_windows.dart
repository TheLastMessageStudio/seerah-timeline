import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:path_provider/path_provider.dart';

/// Stores values in one JSON file in the app's support folder. Replaces the
/// official Windows plugin, whose C++ code needs Visual Studio's ATL.
class FlutterSecureStorageWindows extends FlutterSecureStoragePlatform {
  static void registerWith() {
    FlutterSecureStoragePlatform.instance = FlutterSecureStorageWindows();
  }

  Map<String, String>? _cache;

  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return File('${dir.path}${Platform.pathSeparator}secure_store.json');
  }

  Future<Map<String, String>> _load() async {
    if (_cache != null) return _cache!;
    final f = await _file();
    if (await f.exists()) {
      try {
        final raw = utf8.decode(base64.decode(await f.readAsString()));
        _cache = Map<String, String>.from(jsonDecode(raw) as Map);
      } catch (_) {
        _cache = {};
      }
    } else {
      _cache = {};
    }
    return _cache!;
  }

  Future<void> _save() async {
    final f = await _file();
    await f.writeAsString(base64.encode(utf8.encode(jsonEncode(_cache ?? {}))));
  }

  @override
  Future<bool> containsKey({required String key, required Map<String, String> options}) async =>
      (await _load()).containsKey(key);

  @override
  Future<void> delete({required String key, required Map<String, String> options}) async {
    (await _load()).remove(key);
    await _save();
  }

  @override
  Future<void> deleteAll({required Map<String, String> options}) async {
    (await _load()).clear();
    await _save();
  }

  @override
  Future<String?> read({required String key, required Map<String, String> options}) async =>
      (await _load())[key];

  @override
  Future<Map<String, String>> readAll({required Map<String, String> options}) async =>
      Map<String, String>.from(await _load());

  @override
  Future<void> write({required String key, required String value, required Map<String, String> options}) async {
    (await _load())[key] = value;
    await _save();
  }
}
