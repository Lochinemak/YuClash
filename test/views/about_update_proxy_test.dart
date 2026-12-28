import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/release_asset.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/about.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:prism_ui/prism_ui.dart';

import '../helpers/app_paths.dart';
import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';

class _FeedAdapter implements HttpClientAdapter {
  _FeedAdapter(this.tag);

  final String tag;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode({'tag_name': tag, 'body': '- Notes'}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _DownloadAdapter implements HttpClientAdapter {
  _DownloadAdapter({
    required this.checksumsName,
    required this.sums,
    required this.bytes,
  });

  final String checksumsName;
  final String sums;
  final List<int> bytes;
  final List<Uri> uris = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    uris.add(options.uri);
    if (options.uri.path.endsWith('/$checksumsName')) {
      return ResponseBody.fromString(sums, 200);
    }
    return ResponseBody.fromBytes(bytes, 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUpAll(() {
    globalState.packageInfo = PackageInfo(
      appName: 'YuClash',
      packageName: 'com.follow.clash',
      version: '0.8.95',
      buildNumber: '1',
    );
  });

  test('AppSettingProps defaults and serializes GitHub proxy fields', () {
    expect(defaultAppSettingProps.githubProxyEnable, isFalse);
    expect(defaultAppSettingProps.githubProxyUrl, isEmpty);

    final fromLegacy = AppSettingProps.fromJson(const {});
    expect(fromLegacy.githubProxyEnable, isFalse);
    expect(fromLegacy.githubProxyUrl, isEmpty);

    const configured = AppSettingProps(
      githubProxyEnable: true,
      githubProxyUrl: 'https://ghproxy.io/',
    );
    final roundTripped = AppSettingProps.fromJson(
      jsonDecode(jsonEncode(configured.toJson())) as Map<String, Object?>,
    );
    expect(roundTripped.githubProxyEnable, isTrue);
    expect(roundTripped.githubProxyUrl, 'https://ghproxy.io/');
  });

  group('AboutView GitHub proxy settings', () {
    Future<ProviderContainer> pumpAbout(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      globalState.container = container;
      container.listen(appSettingProvider, (_, _) {}, fireImmediately: true);
      container.read(viewSizeProvider.notifier).value = const Size(1400, 2000);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: AboutView()),
        ),
      );
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets(
      'hides proxy URL by default and reveals editable URL when enabled',
      (tester) async {
        final container = await pumpAbout(tester);
        final l = currentAppLocalizations;

        expect(find.text(l.githubProxy), findsOneWidget);
        expect(find.text(l.githubProxyUrl), findsNothing);
        expect(find.text(l.githubProxyDesc), findsNothing);

        await tester.tap(find.text(l.githubProxy));
        await tester.pumpAndSettle();

        expect(container.read(appSettingProvider).githubProxyEnable, isTrue);
        expect(find.text(l.githubProxyUrl), findsOneWidget);
        expect(find.text(l.notSet), findsOneWidget);
        expect(find.text(l.githubProxyDesc), findsOneWidget);

        await tester.tap(find.text(l.githubProxyUrl));
        await tester.pumpAndSettle();

        expect(
          tester.widget<InputDialog>(find.byType(InputDialog)).hintText,
          'https://ghproxy.io/',
        );
        await tester.enterText(find.byType(TextFormField), 'ghproxy.io');
        await tester.tap(find.text(l.submit));
        await tester.pumpAndSettle();
        expect(find.text(l.urlTip(l.githubProxyUrl)), findsOneWidget);
        expect(container.read(appSettingProvider).githubProxyUrl, isEmpty);

        await tester.enterText(
          find.byType(TextFormField),
          '  https://ghproxy.io/  ',
        );
        await tester.tap(find.text(l.submit));
        await tester.pumpAndSettle();

        expect(
          container.read(appSettingProvider).githubProxyUrl,
          'https://ghproxy.io/',
        );
        expect(find.text('https://ghproxy.io/'), findsOneWidget);

        await tester.tap(find.text(l.githubProxy));
        await tester.pumpAndSettle();
        expect(container.read(appSettingProvider).githubProxyEnable, isFalse);
        expect(find.text(l.githubProxyUrl), findsNothing);
        expect(
          container.read(appSettingProvider).githubProxyUrl,
          'https://ghproxy.io/',
        );
      },
    );
  });

  group('UpdateAction download with GitHub proxy', () {
    const tag = 'v0.8.96';
    const asset = 'YuClash-0.8.96-android-arm64.apk';
    final package = utf8.encode('package');
    final digest = sha256.convert(package).toString();
    late Directory home;
    late SelfUpdateAsset? Function() previousResolveAsset;
    late HttpClientAdapter previousDioAdapter;
    late HttpClientAdapter previousReleaseAdapter;

    setUp(() async {
      home = await Directory.systemTemp.createTemp('about_update_proxy');
      await useAppPaths(home);
      previousResolveAsset = resolveSelfUpdateAsset;
      previousDioAdapter = request.dio.httpClientAdapter;
      previousReleaseAdapter = request.releaseDio.httpClientAdapter;
      resolveSelfUpdateAsset = () => (
        os: ReleaseOs.android,
        arch: ReleaseArch.arm64,
        form: null,
        extension: 'apk',
      );
    });

    tearDown(() async {
      resolveSelfUpdateAsset = previousResolveAsset;
      request.dio.httpClientAdapter = previousDioAdapter;
      request.releaseDio.httpClientAdapter = previousReleaseAdapter;
      await home.delete(recursive: true);
    });

    Future<List<Uri>> runDownload(
      WidgetTester tester, {
      required bool enable,
      required String url,
    }) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      globalState.container = container;
      container.listen(appSettingProvider, (_, _) {}, fireImmediately: true);
      container
          .read(appSettingProvider.notifier)
          .update(
            (state) =>
                state.copyWith(githubProxyEnable: enable, githubProxyUrl: url),
          );
      container
          .read(viewSizeProvider.notifier)
          .update((_) => const Size(1200, 800));

      final downloadAdapter = _DownloadAdapter(
        checksumsName: updateChecksumsName(tag),
        sums: '$digest  $asset\n',
        bytes: package,
      );
      request.dio.httpClientAdapter = _FeedAdapter(tag);
      request.releaseDio.httpClientAdapter = downloadAdapter;

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: HostScaffold(body: SizedBox.shrink())),
        ),
      );
      await tester.pump();

      final check = container
          .read(updateActionProvider.notifier)
          .checkUpdate(user: true);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Update'));
      await tester.pump();
      await check;

      for (var i = 0; i < 50; i++) {
        if (container.read(appUpdateStateProvider) is UpdateReady) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(container.read(appUpdateStateProvider), isA<UpdateReady>());
      await tester.runAsync(
        container.read(updateActionProvider.notifier).discard,
      );
      await tester.pump(const Duration(seconds: 10));
      return downloadAdapter.uris;
    }

    testWidgets('uses configured GitHub proxy when enabled', (tester) async {
      final uris = await runDownload(
        tester,
        enable: true,
        url: 'https://ghproxy.io/',
      );

      expect(uris, hasLength(2));
      expect(uris.every((uri) => uri.host == 'ghproxy.io'), isTrue);
      expect(
        uris.last.toString(),
        'https://ghproxy.io/https://github.com/$repository/releases/download/$tag/$asset',
      );
    });

    testWidgets('uses github.com directly when proxy is disabled', (
      tester,
    ) async {
      final uris = await runDownload(
        tester,
        enable: false,
        url: 'https://ghproxy.io/',
      );

      expect(uris, hasLength(2));
      expect(uris.every((uri) => uri.host == 'github.com'), isTrue);
    });
  });
}
