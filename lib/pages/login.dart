import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/database/database.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../views/v2board/error.dart';

class V2boardGate extends ConsumerStatefulWidget {
  final Widget child;

  const V2boardGate({super.key, required this.child});

  @override
  ConsumerState<V2boardGate> createState() => _V2boardGateState();
}

class _V2boardGateState extends ConsumerState<V2boardGate> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(v2boardActionProvider.notifier).initialize(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(v2boardActionProvider);
    if (!state.initialized) {
      return ColoredBox(
        color: SurfaceLevel.page.colorOf(context.colorScheme),
        child: const Center(child: ActivityIndicator.page()),
      );
    }
    if (state.session != null || state.skipped) {
      return widget.child;
    }
    return V2boardLoginPage(state: state);
  }
}

class V2boardLoginPage extends ConsumerStatefulWidget {
  final V2boardAccountState state;

  const V2boardLoginPage({super.key, required this.state});

  @override
  ConsumerState<V2boardLoginPage> createState() => _V2boardLoginPageState();
}

class _V2boardLoginPageState extends ConsumerState<V2boardLoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _serverCodeController = TextEditingController();
  final _serverCodeFocusNode = FocusNode();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  Future<void> _submit() async {
    if (widget.state.loading || !_formKey.currentState!.validate()) {
      return;
    }
    final code = normalizeV2boardServiceCode(_serverCodeController.text);
    try {
      final baseUrl = resolveV2boardBaseUrl(code);
      await ref
          .read(v2boardActionProvider.notifier)
          .login(
            baseUrl: baseUrl,
            email: _emailController.text,
            password: _passwordController.text,
          );
      await database.v2boardServiceCodesDao.touch(code);
    } catch (_) {}
  }

  Future<void> _useCustom() async {
    if (widget.state.loading) {
      return;
    }
    await ref.read(v2boardActionProvider.notifier).skipLogin();
  }

  @override
  void dispose() {
    _serverCodeController.dispose();
    _serverCodeFocusNode.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final serviceCodeHistory =
        ref.watch(v2boardServiceCodeHistoryStreamProvider).value ??
        const <String>[];
    return ColoredBox(
      color: SurfaceLevel.page.colorOf(context.colorScheme),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: AutofillGroup(
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          child: Image.asset(
                            'assets/images/icon.png',
                            width: 72,
                            height: 72,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          appName,
                          textAlign: TextAlign.center,
                          style: AppTextStyle.title1.of(context),
                        ),
                        const SizedBox(height: 32),
                        RawAutocomplete<String>(
                          textEditingController: _serverCodeController,
                          focusNode: _serverCodeFocusNode,
                          optionsBuilder: (textEditingValue) {
                            final query = normalizeV2boardServiceCode(
                              textEditingValue.text,
                            );
                            if (query.isEmpty) {
                              return serviceCodeHistory;
                            }
                            return serviceCodeHistory.where(
                              (code) => code.contains(query),
                            );
                          },
                          onSelected: (selection) {
                            _serverCodeController.value = TextEditingValue(
                              text: selection,
                              selection: TextSelection.collapsed(
                                offset: selection.length,
                              ),
                            );
                          },
                          fieldViewBuilder:
                              (
                                context,
                                controller,
                                focusNode,
                                onFieldSubmitted,
                              ) {
                                return TextFormField(
                                  controller: controller,
                                  focusNode: focusNode,
                                  enabled: !widget.state.loading,
                                  keyboardType: TextInputType.text,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  textInputAction: TextInputAction.next,
                                  autocorrect: false,
                                  decoration: InputDecoration(
                                    prefixIcon: const GlyphIcon(AppGlyphs.key),
                                    hintText: appLocalizations.serviceCode,
                                  ),
                                  validator: (value) {
                                    try {
                                      resolveV2boardBaseUrl(value ?? '');
                                      return null;
                                    } catch (error) {
                                      return v2boardErrorText(context, error);
                                    }
                                  },
                                  onFieldSubmitted: (_) => onFieldSubmitted(),
                                );
                              },
                          optionsViewBuilder: (context, onSelected, options) {
                            return Align(
                              alignment: Alignment.topLeft,
                              child: Surface(
                                color: SurfaceLevel.floatingOf(
                                  context.colorScheme,
                                ).colorOf(context.colorScheme),
                                shape: AppShape.md,
                                clipBehavior: Clip.antiAlias,
                                elevation: 4,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxHeight: 220,
                                    maxWidth: 372,
                                  ),
                                  child: PrismListView(
                                    padding: EdgeInsets.zero,
                                    shrinkWrap: true,
                                    itemCount: options.length,
                                    itemBuilder: (context, index) {
                                      final option = options.elementAt(index);
                                      return ListItem(
                                        title: Text(option),
                                        onTap: () => onSelected(option),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _emailController,
                          enabled: !widget.state.loading,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.username],
                          decoration: InputDecoration(
                            prefixIcon: const GlyphIcon(AppGlyphs.account),
                            hintText: appLocalizations.email,
                          ),
                          validator: (value) {
                            if (value == null ||
                                value.isEmpty ||
                                !value.contains('@')) {
                              return appLocalizations.emailTip;
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _passwordController,
                          enabled: !widget.state.loading,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          onFieldSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            prefixIcon: const GlyphIcon(AppGlyphs.password),
                            suffixIcon: IconButton(
                              tooltip: _obscurePassword
                                  ? appLocalizations.show
                                  : appLocalizations.hide,
                              onPressed: widget.state.loading
                                  ? null
                                  : () {
                                      setState(() {
                                        _obscurePassword = !_obscurePassword;
                                      });
                                    },
                              icon: GlyphIcon(
                                _obscurePassword
                                    ? AppGlyphs.eye
                                    : AppGlyphs.eyeOff,
                              ),
                            ),
                            hintText: appLocalizations.password,
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return appLocalizations.emptyTip(
                                appLocalizations.password,
                              );
                            }
                            return null;
                          },
                        ),
                        if (widget.state.error != null) ...[
                          const SizedBox(height: 16),
                          Text(
                            v2boardErrorText(context, widget.state.error!),
                            style: AppTextStyle.subheadline
                                .of(context)
                                .copyWith(color: context.colorScheme.error),
                          ),
                        ],
                        const SizedBox(height: 24),
                        SizedBox(
                          height: 48,
                          child: FilledButton.icon(
                            onPressed: widget.state.loading ? null : _submit,
                            icon: widget.state.loading
                                ? const ActivityIndicator(size: 20)
                                : const GlyphIcon(AppGlyphs.lockOpen, fill: 1),
                            label: Text(appLocalizations.login),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: widget.state.loading ? null : _useCustom,
                          child: Text(appLocalizations.customSetup),
                        ),
                        Text(
                          appLocalizations.customSetupHint,
                          textAlign: TextAlign.center,
                          style: AppTextStyle.footnote
                              .of(context)
                              .copyWith(
                                color: context.colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
