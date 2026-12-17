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
}
