import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mycar/data.dart';
import 'package:mycar/storage.dart';

void main() {
  test('concurrent dataStore calls return the same store instance', () async {
    final results = await Future.wait(
      List<Future<DataStore>>.generate(16, (_) => dataStore()),
    );
    final first = results.first;
    for (final store in results) {
      expect(identical(store, first), isTrue);
    }
    expect(await dataStore(), same(first));
  });

  group('backupFailureMessage maps bridge errors to safe text', () {
    test('oversized file reports the 1 MiB limit for restore and export', () {
      final error = PlatformException(
        code: 'FILE_TOO_LARGE',
        message: 'raw provider detail C:\\secret\\file',
      );
      final restore = backupFailureMessage(error, exporting: false);
      final export = backupFailureMessage(error, exporting: true);
      expect(restore, contains('1 MiB'));
      expect(restore, contains('Nothing was changed'));
      expect(export, contains('1 MiB'));
      expect(restore, isNot(contains('secret')));
      expect(export, isNot(contains('secret')));
    });

    test('IO error differs from cancellation-safe export and restore text', () {
      final error = PlatformException(
        code: 'IO_ERROR',
        message: 'NullPointerException at android.content.ContentResolver',
      );
      final restore = backupFailureMessage(error, exporting: false);
      final export = backupFailureMessage(error, exporting: true);
      expect(restore, 'Could not read the backup file. Nothing was changed. Please try again.');
      expect(export, 'Could not save the backup. Please try again.');
      expect(restore, isNot(contains('ContentResolver')));
      expect(export, isNot(contains('ContentResolver')));
    });

    test('unknown failures use generic safe text', () {
      final restore = backupFailureMessage(StateError('internal path'), exporting: false);
      final export = backupFailureMessage(StateError('internal path'), exporting: true);
      expect(restore, 'Could not restore the backup. Nothing was changed. Please try again.');
      expect(export, 'Could not save the backup. Please try again.');
      expect(restore, isNot(contains('internal path')));
      expect(export, isNot(contains('internal path')));
    });
  });
}
