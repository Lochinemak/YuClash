import 'dart:convert';

import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

T _roundTrip<T>(
  Map<String, Object?> Function() toJson,
  T Function(Map<String, Object?>) fromJson,
) {
  final decoded = jsonDecode(jsonEncode(toJson())) as Map<String, Object?>;
  return fromJson(decoded);
}

void main() {
  test('minimal mode defaults off, survives round-trip, and salvages '
      'corrupt values', () {
    const defaults = AppSettingProps();
    expect(defaults.minimalMode, isFalse);
    expect(defaults.minimalCards, defaultMinimalCards);

    final restored = _roundTrip(
      const AppSettingProps(
        minimalMode: true,
        minimalCards: [MinimalCard.currentNode],
      ).toJson,
      AppSettingProps.fromJson,
    );
    expect(restored.minimalMode, isTrue);
    expect(restored.minimalCards, [MinimalCard.currentNode]);

    final legacy = AppSettingProps.safeFromJson({'hideIp': true});
    expect(legacy.minimalMode, isFalse);
    expect(legacy.minimalCards, defaultMinimalCards);
    expect(legacy.hideIp, isTrue);

    final empty = AppSettingProps.fromJson({'minimalCards': <String>[]});
    expect(empty.minimalCards, isEmpty);

    final deduped = AppSettingProps.fromJson({
      'minimalCards': ['currentNode', 'unknown', 'currentNode', 42],
    });
    expect(deduped.minimalCards, [MinimalCard.currentNode]);

    final salvaged = AppSettingProps.safeFromJson({
      'minimalMode': 'yes',
      'hideIp': true,
    });
    expect(salvaged.minimalMode, isFalse);
    expect(salvaged.hideIp, isTrue);
  });
}
