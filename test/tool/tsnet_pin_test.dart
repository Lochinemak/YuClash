import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/release_asset.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../../tool/src/package/context.dart';
import '../../tool/src/package/steps.dart';
import '../../tool/src/package/tsnet_pin.dart';

PackageContext _context(Directory root, ReleaseOs os) {
  return PackageContext(
    root: root.path,
    os: os,
    arch: ReleaseArch.arm64,
    version: '1.0.0',
    channel: 'pre',
    commit: '1234567',
    pubspecVersion: '1.0.0+1',
    description: 'test',
    outputDirectory: p.join(root.path, 'dist'),
  );
}

void main() {
  test('a Core passes only with the SHA-256 of the library beside it', () {
    final library = utf8.encode('library');
    final pinned = utf8.encode('core ${sha256.convert(library)} core');

    expect(unpinnedHash(core: pinned, library: library), isNull);
    expect(
      unpinnedHash(core: pinned, library: utf8.encode('rebuilt')),
      sha256.convert(utf8.encode('rebuilt')).toString(),
    );
  });

  test(
    'verifyTsnetPin skips Android and checks every desktop bundle',
    () async {
      final root = Directory.systemTemp.createTempSync('tsnet_pin_test_');
      addTearDown(() => root.deleteSync(recursive: true));

      expect(verifyTsnetPin(_context(root, ReleaseOs.android)), isNull);

      final cases = [
        (
          os: ReleaseOs.linux,
          bundle: 'build/linux/arm64/release/bundle',
          core: 'YuClashCore',
          library: 'libconcord_tsnet.so',
          weft: 'libconcord_weft.so',
        ),
        (
          os: ReleaseOs.windows,
          bundle: 'build/windows/arm64/runner/Release',
          core: 'YuClashCore.exe',
          library: 'concord_tsnet.dll',
          weft: 'concord_weft.dll',
        ),
        (
          os: ReleaseOs.macos,
          bundle:
              'build/macos/Build/Products/Release/YuClash.app/Contents/MacOS',
          core: 'YuClashCore',
          library: 'libconcord_tsnet.dylib',
          weft: 'libconcord_weft.dylib',
        ),
      ];

      for (final item in cases) {
        final dir = Directory(p.join(root.path, item.bundle))
          ..createSync(recursive: true);
        final bytes = utf8.encode('lib-${item.os.name}');
        final weftBytes = utf8.encode('weft-${item.os.name}');
        final hash = sha256.convert(bytes).toString();
        final weftHash = sha256.convert(weftBytes).toString();
        File(p.join(dir.path, item.library)).writeAsBytesSync(bytes);
        File(p.join(dir.path, item.weft)).writeAsBytesSync(weftBytes);
        File(
          p.join(dir.path, item.core),
        ).writeAsStringSync('core $hash $weftHash');

        final task = verifyTsnetPin(_context(root, item.os))!;
        await task.run(verbose: false);

        File(p.join(dir.path, item.weft)).writeAsStringSync('tampered');
        await expectLater(
          task.run(verbose: false),
          throwsA(isA<PackageError>()),
        );
        File(p.join(dir.path, item.weft)).writeAsBytesSync(weftBytes);

        File(p.join(dir.path, item.library)).writeAsStringSync('tampered');
        await expectLater(
          task.run(verbose: false),
          throwsA(isA<PackageError>()),
        );
      }
    },
  );
}
