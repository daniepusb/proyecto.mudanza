import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('release source prevents transitive audio, broad storage and required camera', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android.hardware.camera.any'));
    expect(
      manifest,
      matches(
        RegExp(r'android.hardware.camera.any"\s+android:required="false"'),
      ),
    );
    for (final permission in [
      'RECORD_AUDIO',
      'WRITE_EXTERNAL_STORAGE',
      'READ_EXTERNAL_STORAGE',
    ]) {
      expect(
        manifest,
        matches(
          RegExp('android.permission.$permission"\\s+tools:node="remove"'),
        ),
      );
    }
    expect(manifest, isNot(contains('android.permission.INTERNET')));
    expect(manifest, contains('android:allowBackup="false"'));
  });
}
