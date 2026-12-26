import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/release_asset.dart';
import 'package:path/path.dart' as p;

import 'context.dart';
import 'linux.dart';
import 'macos.dart';
import 'steps.dart';
import 'windows.dart';

const tsnetLibraries = {
  ReleaseOs.linux: 'libconcord_tsnet.so',
  ReleaseOs.windows: 'concord_tsnet.dll',
  ReleaseOs.macos: 'libconcord_tsnet.dylib',
};

const weftLibraries = {
  ReleaseOs.linux: 'libconcord_weft.so',
  ReleaseOs.windows: 'concord_weft.dll',
  ReleaseOs.macos: 'libconcord_weft.dylib',
};

Task? verifyTsnetPin(PackageContext context) {
  final library = tsnetLibraries[context.os];
  final weft = weftLibraries[context.os];
  if (library == null || weft == null) return null;
  final core = '$coreFileName${context.os == ReleaseOs.windows ? '.exe' : ''}';
  return Task('check that $core pins $library and $weft beside it', () async {
    final bundle = switch (context.os) {
      ReleaseOs.windows => windowsBundlePath(context),
      ReleaseOs.macos => p.join(macosAppPath(context), 'Contents', 'MacOS'),
      ReleaseOs.linux => linuxBundlePath(context),
      ReleaseOs.android => throw StateError(
        'Android packages do not pin tsnet',
      ),
    };
    final coreBytes = File(p.join(bundle, core)).readAsBytesSync();
    for (final name in [library, weft]) {
      final file = File(p.join(bundle, name));
      if (!file.existsSync()) {
        throw PackageError('$bundle is missing $name');
      }
      final hash = unpinnedHash(
        core: coreBytes,
        library: file.readAsBytesSync(),
      );
      if (hash != null) {
        throw PackageError(
          '$core in $bundle does not pin $name (sha256 $hash); '
          'the library was rebuilt or re-signed after the Core',
        );
      }
    }
  });
}

/// The library's SHA-256 when [core] does not carry it, else null.
String? unpinnedHash({required List<int> core, required List<int> library}) {
  final hash = sha256.convert(library).toString();
  return latin1.decode(core).contains(hash) ? null : hash;
}
