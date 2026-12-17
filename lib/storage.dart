import 'dart:io';

import 'package:flutter/services.dart';

import 'data.dart';

const MethodChannel _storageChannel = MethodChannel('mycar/storage');

Future<Directory> appDataDir() async {
  if (Platform.isAndroid) {
    final path = await _storageChannel.invokeMethod<String>('appDir');
    if (path == null || path.isEmpty) {
      throw StateError('appDir not available');
    }
    return Directory(path);
  }
  // Desktop fallback for local development.
  final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
  if (home != null && home.isNotEmpty) {
    return Directory('$home/.mycar');
  }
  return Directory.current;
}

DataStore? _store;

Future<DataStore> dataStore() async {
  _store ??= DataStore(await appDataDir());
  return _store!;
}

Future<bool> exportDataFile(String json, String name) async {
  if (Platform.isAndroid) {
    final ok = await _storageChannel.invokeMethod<bool>('exportData', <String, dynamic>{
      'json': json,
      'name': name,
    });
    return ok ?? false;
  }
  final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
  final dir = Directory(home != null && home.isNotEmpty ? home : '.');
  final file = File('${dir.path}/$name');
  await file.writeAsString(json, flush: true);
  return true;
}

Future<String?> importDataFile() async {
  if (Platform.isAndroid) {
    return await _storageChannel.invokeMethod<String?>('importData');
  }
  return null;
}
