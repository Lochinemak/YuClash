import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/edit.dart';
import 'package:fl_clash/views/dashboard/layout.dart';
import 'package:fl_clash/views/dashboard/status_settings.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/dashboard/widgets/card.dart';
import 'package:fl_clash/views/dashboard/widgets/widgets.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _maxContentWidth = 560.0;

extension _MinimalCardView on MinimalCard {
  Glyph get glyph => switch (this) {
    MinimalCard.outboundMode => AppGlyphs.split,
    MinimalCard.currentNode => AppGlyphs.proxies,
  };

  String label(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return switch (this) {
      MinimalCard.outboundMode => appLocalizations.outboundMode,
      MinimalCard.currentNode => appLocalizations.currentNode,
    };
  }

  Widget get card => switch (this) {
    MinimalCard.outboundMode => const OutboundModeCard(),
    MinimalCard.currentNode => const _PrimaryNodeCard(),
  };
}

class MinimalHomePage extends ConsumerStatefulWidget {
  const MinimalHomePage({super.key});

  @override
  ConsumerState<MinimalHomePage> createState() => _MinimalHomePageState();
}

class _MinimalHomePageState extends ConsumerState<MinimalHomePage> {
  bool _editing = false;

  void _exitMinimalMode() {
    ref
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(minimalMode: false));
  }

  void _removeCard(MinimalCard card) {
    ref.read(appSettingProvider.notifier).update((state) {
      final next = [...state.minimalCards]..remove(card);
      return state.copyWith(minimalCards: next);
    });
  }

  void _addCard(MinimalCard card) {
    ref.read(appSettingProvider.notifier).update((state) {
      if (state.minimalCards.contains(card)) {
        return state;
      }
      return state.copyWith(minimalCards: [...state.minimalCards, card]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final hasProfiles = ref.watch(
      profilesProvider.select((profiles) => profiles.isNotEmpty),
    );
    final title = appTitle(developerBuild: ref.watch(isDeveloperBuildProvider));
    final editing = _editing && hasProfiles;
    return Scaffold(
      backgroundColor: DashboardColors.of(context).page,
      title: title,
      confirmationAction: editing
          ? IconButtonData(
              glyph: AppGlyphs.check,
              tooltip: appLocalizations.done,
              onPressed: () => setState(() => _editing = false),
            )
          : null,
      iconActions: [
        if (!editing && hasProfiles)
          IconButtonData(
            glyph: AppGlyphs.edit,
            tooltip: appLocalizations.edit,
            onPressed: () => setState(() => _editing = true),
          ),
        IconButtonData(
          glyph: AppGlyphs.dashboard,
          tooltip: appLocalizations.exitMinimalMode,
          onPressed: _exitMinimalMode,
        ),
      ],
      body: !hasProfiles
          ? NullStatus(
              illustration: NullStatusIllustration.profile,
              label: appLocalizations.nullTip(appLocalizations.profile),
              action: FilledButton(
                onPressed: _exitMinimalMode,
                child: Text(appLocalizations.backToDefaultModeToAddProfile),
              ),
            )
          : _MinimalBody(
              editing: editing,
              onRemove: _removeCard,
              onAdd: _addCard,
            ),
    );
  }
}

class _MinimalBody extends ConsumerWidget {
  const _MinimalBody({
    required this.editing,
    required this.onRemove,
    required this.onAdd,
  });

  final bool editing;
  final ValueChanged<MinimalCard> onRemove;
  final ValueChanged<MinimalCard> onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final cards = ref.watch(
      appSettingProvider.select((state) => state.minimalCards),
    );
    final gap = cardSpacingOf(context, ref.watch(viewModeProvider));
    final scale = math.max(1.0, MediaQuery.textScalerOf(context).scale(1));
    final hidden = [
      for (final card in MinimalCard.values)
        if (!cards.contains(card)) card,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.biggest / scale;
        final horizontal = room.width > _maxContentWidth ? 24.0 : 16.0;
        final padding = EdgeInsetsDirectional.fromSTEB(
          horizontal,
          context.contentTopPadding,
          horizontal,
          24 + MediaQuery.paddingOf(context).bottom,
        );
        return DashboardDensityScope(
          density: DashboardDensity.mobile,
          scale: scale,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: editing
                ? padding.subtract(DashboardEditBadge.room)
                : padding,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxContentWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: editing
                      ? math.max(0, gap - DashboardEditBadge.overhang)
                      : gap,
                  children: [
                    if (editing)
                      const _EditableCard(
                        badge: StatusSettingsBadge(),
                        child: StatusCard(),
                      )
                    else
                      const StatusCard(),
                    for (final card in cards)
                      if (editing)
                        _EditableCard(
                          badge: DashboardEditBadge(
                            glyph: AppGlyphs.remove,
                            tooltip:
                                '${appLocalizations.remove} ${card.label(context)}',
                            color: context.colorScheme.destructive,
                            onPressed: () => onRemove(card),
                          ),
                          child: card.card,
                        )
                      else
                        card.card,
                    if (editing && hidden.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: DashboardEditRow.gap,
                          children: [
                            DashboardEditSectionLabel(appLocalizations.add),
                            for (final card in hidden)
                              _MinimalAddRow(
                                card: card,
                                onAdd: () => onAdd(card),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _EditableCard extends StatelessWidget {
  const _EditableCard({required this.badge, required this.child});

  final Widget badge;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Padding(
          padding: DashboardEditBadge.room,
          child: AbsorbPointer(child: child),
        ),
        PositionedDirectional(top: 0, end: 0, child: badge),
      ],
    );
  }
}

class _MinimalAddRow extends StatelessWidget {
  const _MinimalAddRow({required this.card, required this.onAdd});

  final MinimalCard card;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final colors = DashboardColors.of(context);
    final label = card.label(context);
    return Semantics(
      button: true,
      label: '${context.appLocalizations.add} $label',
      onTap: onAdd,
      excludeSemantics: true,
      child: PressSurface(
        fill: colors.card,
        shape: AppShape.all(DashboardCorner.mobileBlock),
        minimum: const BoxConstraints(minHeight: DashboardEditRow.height),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        onPressed: onAdd,
        child: Row(
          spacing: 12,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: ShapeDecoration(
                color: colors.tone,
                shape: AppShape.all(DashboardCorner.badge),
              ),
              child: Center(
                child: GlyphIcon(
                  card.glyph,
                  size: 20,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.subheadline.of(context, emphasized: true),
              ),
            ),
            Container(
              width: 32,
              height: 32,
              decoration: ShapeDecoration(
                color: colors.tone,
                shape: AppShape.circle,
              ),
              child: Center(
                child: GlyphIcon(
                  AppGlyphs.add,
                  size: 16,
                  color: colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrimaryNodeCard extends ConsumerWidget {
  const _PrimaryNodeCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final mode = ref.watch(
      patchClashConfigProvider.select((state) => state.mode),
    );
    final isInit = ref.watch(initProvider);
    final groups = isInit ? ref.watch(visibleGroupsStateProvider).value : null;
    final primaryGroup = groups == null || groups.isEmpty
        ? null
        : mode == Mode.global
        ? groups.firstWhere(
            (group) => group.name == GroupName.GLOBAL.name,
            orElse: () => groups.first,
          )
        : groups.first;

    if (mode == Mode.direct) {
      return DashboardCard(
        semanticLabel: appLocalizations.currentNode,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            DashboardCardHeader(
              glyph: AppGlyphs.proxies,
              title: appLocalizations.currentNode,
            ),
            Text(
              appLocalizations.directModeNoNode,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.body
                  .of(context)
                  .copyWith(color: context.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    if (primaryGroup == null) {
      return DashboardCard(
        semanticLabel: appLocalizations.currentNode,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            DashboardCardHeader(
              glyph: AppGlyphs.proxies,
              title: appLocalizations.currentNode,
            ),
            Text(
              appLocalizations.noNodeToSelect,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.body
                  .of(context)
                  .copyWith(color: context.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    return _PrimaryGroupTile(group: primaryGroup);
  }
}

class _PrimaryGroupTile extends ConsumerWidget {
  const _PrimaryGroupTile({required this.group});

  final Group group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final selectedName = ref.watch(selectedProxyNameProvider(group.name)) ?? '';
    final delay = selectedName.isEmpty
        ? null
        : ref.watch(
            delayProvider(proxyName: selectedName, testUrl: group.testUrl),
          );
    final delayColor = context.colorScheme.delayColor(delay);
    final displayName = selectedName.isEmpty ? '—' : selectedName;
    final semantic = '${group.name} $displayName';
    return DashboardCard(
      semanticLabel: semantic,
      onTap: () => showProxiesSheet(context, groupName: group.name),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          DashboardCardHeader(
            glyph: AppGlyphs.proxies,
            title: appLocalizations.currentNode,
            chevron: true,
          ),
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    EmojiText(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.headline.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                    EmojiText(
                      group.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DashboardText.label(context),
                    ),
                  ],
                ),
              ),
              if (delay != null)
                Text(
                  delay < 0 ? appLocalizations.timeout : '$delay ms',
                  maxLines: 1,
                  style: AppTextStyle.footnote
                      .of(context, emphasized: true)
                      .copyWith(color: delayColor),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
