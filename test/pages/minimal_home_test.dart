import 'package:fl_clash/common/app_ports.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/home.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/dashboard.dart';
import 'package:fl_clash/views/dashboard/widgets/current_outbound_toggle.dart';
import 'package:fl_clash/views/dashboard/widgets/widgets.dart';
import 'package:fl_clash/views/minimal/minimal.dart';
import 'package:fl_clash/views/navigation.dart';
import 'package:fl_clash/views/proxies/proxies.dart';
import 'package:fl_clash/views/tools.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/misc.dart' show Override;

import '../helpers/glyph_finders.dart';
import '../helpers/mitm_fakes.dart';
import '../helpers/test_app.dart';

const _profile = Profile(
  id: 1,
  label: 'Demo',
  autoUpdateDuration: Duration.zero,
);

const _proxyGroup = Group(
  name: 'Proxy',
  type: GroupType.Selector,
  hidden: false,
  now: 'Tokyo',
  all: [
    Proxy(name: 'Tokyo', type: 'Shadowsocks'),
    Proxy(name: 'Singapore', type: 'Shadowsocks'),
  ],
);

const _globalGroup = Group(
  name: 'GLOBAL',
  type: GroupType.Selector,
  hidden: true,
  now: 'Proxy',
  all: [
    Proxy(name: 'Proxy', type: 'Selector'),
    Proxy(name: 'DIRECT', type: 'Direct'),
  ],
);

class _RecordingCommonAction extends CommonAction {
  int toggleCount = 0;

  @override
  void toggleRunning() {
    toggleCount++;
  }
}

class _RecordingProxiesAction extends ProxiesAction {
  final List<(String, String)> changes = [];

  @override
  void changeProxyDebounce(String groupName, String proxyName) {
    changes.add((groupName, proxyName));
    ref
        .read(profilesActionProvider.notifier)
        .updateCurrentSelectedMap(groupName, proxyName);
  }

  @override
  Future<void> changeProxy({
    required String groupName,
    required String proxyName,
    bool autoClose = true,
  }) async {
    changes.add((groupName, proxyName));
    ref
        .read(profilesActionProvider.notifier)
        .updateCurrentSelectedMap(groupName, proxyName);
  }
}

class _RecordingSetupAction extends SetupAction {
  final List<Mode> modes = [];
  int setRunningCalls = 0;

  @override
  Future<void> changeMode(Mode mode) async {
    modes.add(mode);
    ref
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: mode));
  }

  @override
  Future<bool> setRunning(bool value, {bool initialize = false}) async {
    setRunningCalls++;
    return value;
  }
}

List<Override> _baseOverrides({
  Size size = const Size(400, 800),
  AppSettingProps appSetting = const AppSettingProps(
    minimalMode: true,
    statusCardExitAddress: false,
  ),
  List<Profile> profiles = const [_profile],
  List<Group> groups = const [_proxyGroup, _globalGroup],
  Mode mode = Mode.rule,
  bool running = false,
  _RecordingCommonAction? commonAction,
  _RecordingProxiesAction? proxiesAction,
  _RecordingSetupAction? setupAction,
}) {
  return [
    viewSizeProvider.overrideWithValue(size),
    initProvider.overrideWithValue(true),
    isStartProvider.overrideWithValue(running),
    servicePausedProvider.overrideWithValue(false),
    rootAccessProvider.overrideWith((_) async => false),
    appSettingProvider.overrideWithBuild((_, _) => appSetting),
    profilesProvider.overrideWithBuild((_, _) => profiles),
    currentProfileIdProvider.overrideWithBuild(
      (_, _) => profiles.isEmpty ? null : profiles.first.id,
    ),
    patchClashConfigProvider.overrideWithBuild(
      (_, _) => PatchClashConfig(mode: mode),
    ),
    groupsProvider.overrideWithBuild((_, _) => groups),
    if (commonAction != null)
      commonActionProvider.overrideWith(() => commonAction),
    if (proxiesAction != null)
      proxiesActionProvider.overrideWith(() => proxiesAction),
    if (setupAction != null)
      setupActionProvider.overrideWith(() => setupAction),
  ];
}

Future<ProviderContainer> _pumpHome(
  WidgetTester tester, {
  Size size = const Size(400, 800),
  List<Override> overrides = const [],
  Widget child = const HomePage(),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final container = ProviderContainer(overrides: overrides);
  addTearDown(container.dispose);
  globalState.container = container;

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TestApp(child: child),
    ),
  );
  await tester.pump();
  return container;
}

void main() {
  setUp(() {
    navigationPort = navigation;
    addTearDown(() => navigationPort = null);
  });

  testWidgets('minimalMode false shows default shell without minimal page', (
    tester,
  ) async {
    await _pumpHome(
      tester,
      overrides: _baseOverrides(
        appSetting: const AppSettingProps(
          minimalMode: false,
          statusCardExitAddress: false,
        ),
      ),
    );
    expect(find.byType(MinimalHomePage), findsNothing);
    expect(find.byType(NavigationDock), findsOneWidget);
  });

  testWidgets(
    'minimalMode true hides navigation chrome on mobile and desktop',
    (tester) async {
      await _pumpHome(tester, overrides: _baseOverrides());
      expect(find.byType(MinimalHomePage), findsOneWidget);
      expect(find.byType(NavigationDock), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(NavigationSidebar), findsNothing);
      expect(find.byType(StatusCard), findsOneWidget);
      expect(find.byType(OutboundModeCard), findsOneWidget);

      await _pumpHome(
        tester,
        size: const Size(1200, 800),
        overrides: _baseOverrides(size: const Size(1200, 800)),
      );
      expect(find.byType(MinimalHomePage), findsOneWidget);
      expect(find.byType(NavigationSidebar), findsNothing);
    },
  );

  testWidgets('status card toggle calls toggleRunning', (tester) async {
    final common = _RecordingCommonAction();
    await _pumpHome(tester, overrides: _baseOverrides(commonAction: common));

    await tester.tap(find.byType(BloomStartToggle));
    await tester.pump();
    expect(common.toggleCount, 1);
  });

  testWidgets('outbound mode card switches mode in minimal mode', (
    tester,
  ) async {
    final setup = _RecordingSetupAction();
    final container = await _pumpHome(
      tester,
      overrides: _baseOverrides(setupAction: setup),
    );

    await tester.tap(find.text('Global'));
    await tester.pump();
    expect(setup.modes, [Mode.global]);
    expect(container.read(patchClashConfigProvider).mode, Mode.global);
    expect(find.text('GLOBAL', findRichText: true), findsOneWidget);
  });

  testWidgets('primary node card opens proxies sheet and changes proxy', (
    tester,
  ) async {
    final proxies = _RecordingProxiesAction();
    final container = await _pumpHome(
      tester,
      overrides: [
        ..._baseOverrides(proxiesAction: proxies),
        proxiesStyleSettingProvider.overrideWithBuild(
          (_, _) => const ProxiesStyleProps(type: ProxiesType.tab),
        ),
        delayDataSourceProvider.overrideWithBuild(
          (_, _) => {
            defaultTestUrl: {'Tokyo': 42},
          },
        ),
      ],
    );

    expect(find.text('Proxy', findRichText: true), findsOneWidget);
    expect(find.text('Tokyo', findRichText: true), findsOneWidget);
    expect(find.text('42 ms'), findsOneWidget);

    await tester.tap(find.text('Tokyo', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.byType(ProxiesView), findsOneWidget);

    await tester.tap(find.text('Singapore', findRichText: true));
    await tester.pump();
    expect(proxies.changes, [('Proxy', 'Singapore')]);
    expect(container.read(selectedProxyNameProvider('Proxy')), 'Singapore');
  });

  testWidgets('direct mode and empty groups show non-tappable hint', (
    tester,
  ) async {
    await _pumpHome(tester, overrides: _baseOverrides(mode: Mode.direct));
    expect(
      find.text('Node selection is unavailable in direct mode'),
      findsOneWidget,
    );

    await _pumpHome(tester, overrides: _baseOverrides(groups: const []));
    expect(find.text('No node available'), findsOneWidget);
  });

  testWidgets('no profiles shows empty state that exits minimal mode', (
    tester,
  ) async {
    final container = await _pumpHome(
      tester,
      overrides: _baseOverrides(profiles: const []),
    );
    expect(find.byType(NullStatus), findsOneWidget);
    expect(
      find.text('Return to default mode to add a profile'),
      findsOneWidget,
    );

    await tester.tap(find.text('Return to default mode to add a profile'));
    await tester.pump();
    expect(container.read(appSettingProvider).minimalMode, isFalse);
  });

  testWidgets('edit mode removes and restores optional cards', (tester) async {
    final container = await _pumpHome(tester, overrides: _baseOverrides());
    expect(find.byType(OutboundModeCard), findsOneWidget);

    await tester.tap(find.byGlyph(AppGlyphs.edit));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Remove Outbound mode'));
    await tester.pumpAndSettle();
    expect(find.byType(OutboundModeCard), findsNothing);
    expect(container.read(appSettingProvider).minimalCards, [
      MinimalCard.currentNode,
    ]);

    await tester.tap(find.bySemanticsLabel('Add Outbound mode'));
    await tester.pumpAndSettle();
    expect(find.byType(OutboundModeCard), findsOneWidget);
    expect(container.read(appSettingProvider).minimalCards, [
      MinimalCard.currentNode,
      MinimalCard.outboundMode,
    ]);

    await tester.tap(find.byGlyph(AppGlyphs.check));
    await tester.pumpAndSettle();
    expect(find.byGlyph(AppGlyphs.edit), findsOneWidget);
  });

  testWidgets('exit button returns to default mode and preserves tray target', (
    tester,
  ) async {
    final setup = _RecordingSetupAction();
    final container = await _pumpHome(
      tester,
      overrides: _baseOverrides(running: true, setupAction: setup),
    );

    await tester.tap(find.byTooltip('Exit minimal mode'));
    await tester.pumpAndSettle();
    expect(container.read(appSettingProvider).minimalMode, isFalse);
    expect(container.read(currentPageLabelProvider), PageLabel.dashboard);
    expect(setup.setRunningCalls, 0);

    container
        .read(appSettingProvider.notifier)
        .update((s) => s.copyWith(minimalMode: true));
    await tester.pumpAndSettle();
    container.read(currentPageLabelProvider.notifier).toPage(PageLabel.proxies);

    await tester.tap(find.byTooltip('Exit minimal mode'));
    await tester.pumpAndSettle();
    expect(container.read(appSettingProvider).minimalMode, isFalse);
    expect(container.read(currentPageLabelProvider), PageLabel.proxies);
  });

  testWidgets('tools toggle enters minimal mode', (tester) async {
    final container = await _pumpHome(
      tester,
      size: const Size(400, 1400),
      overrides: [
        ..._baseOverrides(
          size: const Size(400, 1400),
          appSetting: const AppSettingProps(
            minimalMode: false,
            statusCardExitAddress: false,
          ),
        ),
        noMitmCertificate,
      ],
      child: const ToolsView(),
    );
    await tester.tap(find.text('Minimal mode'));
    await tester.pump();
    expect(container.read(appSettingProvider).minimalMode, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('dashboard menu enters minimal mode', (tester) async {
    final container = await _pumpHome(
      tester,
      overrides: _baseOverrides(
        appSetting: const AppSettingProps(
          minimalMode: false,
          statusCardExitAddress: false,
          dashboardWidgets: [DashboardWidget.currentOutbound],
        ),
      ),
      child: const DashboardView(platform: SupportPlatform.Android),
    );
    await tester.tap(find.byGlyph(AppGlyphs.more));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Minimal mode'));
    await tester.pumpAndSettle();
    expect(container.read(appSettingProvider).minimalMode, isTrue);
  });

  testWidgets('rapid mode toggling and large text scale stay stable', (
    tester,
  ) async {
    final container = await _pumpHome(
      tester,
      size: const Size(360, 640),
      overrides: _baseOverrides(size: const Size(360, 640)),
    );

    for (var i = 0; i < 6; i++) {
      container
          .read(appSettingProvider.notifier)
          .update((s) => s.copyWith(minimalMode: i.isEven));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(container.read(appSettingProvider).minimalMode, isFalse);

    container
        .read(appSettingProvider.notifier)
        .update((s) => s.copyWith(minimalMode: true));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(1.4)),
          child: TestApp(child: MinimalHomePage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
