import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'data.dart';

const MethodChannel _storageChannel = MethodChannel('mycar/storage');

const int maxBackupFileBytes = 1024 * 1024;

class BackupTooLargeException implements Exception {
  const BackupTooLargeException();
}

/// Refuses a backup payload larger than the shared 1 MiB bridge limit.
void ensureBackupPayloadWithinLimit(String json) {
  if (utf8.encode(json).length > maxBackupFileBytes) {
    throw const BackupTooLargeException();
  }
}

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

Future<DataStore>? _storeFuture;

Future<DataStore> dataStore() {
  final pending = _storeFuture;
  if (pending != null) return pending;
  final future = _createDataStore();
  _storeFuture = future;
  return future;
}

Future<DataStore> _createDataStore() async {
  try {
    return DataStore(await appDataDir());
  } catch (_) {
    // Allow a later retry instead of caching a failed initialization forever.
    _storeFuture = null;
    rethrow;
  }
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

/// Maps backup bridge failures to short, user-safe messages.
String backupFailureMessage(Object error, {required bool exporting}) {
  if (error is BackupTooLargeException) {
    return exporting
        ? 'The backup is too large to save. The maximum size is 1 MiB.'
        : 'The backup file is too large. The maximum size is 1 MiB. Nothing was changed.';
  }
  if (error is PlatformException) {
    if (error.code == 'FILE_TOO_LARGE') {
      return exporting
          ? 'The backup is too large to save. The maximum size is 1 MiB.'
          : 'The backup file is too large. The maximum size is 1 MiB. Nothing was changed.';
    }
    if (error.code == 'INVALID_UTF8') {
      return exporting
          ? 'Could not save the backup. Please try again.'
          : 'The backup file is not valid UTF-8. Nothing was changed. Please try again.';
    }
    if (error.code == 'IO_ERROR') {
      return exporting
          ? 'Could not save the backup. Please try again.'
          : 'Could not read the backup file. Nothing was changed. Please try again.';
    }
  }
  return exporting
      ? 'Could not save the backup. Please try again.'
      : 'Could not restore the backup. Nothing was changed. Please try again.';
}
