import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class SubscriptionHeadersView extends ConsumerWidget {
  const SubscriptionHeadersView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final setting = ref.watch(appSettingProvider);
    final defaults = ref.watch(_deviceHeadersProvider).value ?? const {};
    final l = context.appLocalizations;
    return BaseScaffold(
      title: l.subscriptionHeadersTitle,
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16).copyWith(
          top: context.sectionsTopPadding,
          bottom: 16 + context.bottomInset,
        ),
        children: [
          generateSection(
            title: l.deviceDefaultHeaders,
            items: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: SelectableText(formatHeaderDump(defaults)),
              ),
              ListItem(
                title: Text(l.copyHeaderDump),
                onTap: () async {
                  await Clipboard.setData(
                    ClipboardData(text: formatHeaderDump(defaults)),
                  );
                  if (context.mounted) {
                    context.showNotifier(l.copySuccess);
                  }
                },
              ),
              ListItem(
                title: Text(l.fillHeaderDefaults),
                onTap: () => ref.read(appSettingProvider.notifier).update(
                  (s) => s.copyWith(
                    headerOverrideUserAgent: defaults['User-Agent'] ?? '',
                    headerOverrideHwid: defaults[hwidHeader] ?? '',
                    headerOverrideDeviceOs: defaults[deviceOsHeader] ?? '',
                    headerOverrideVerOs: defaults[deviceOsVersionHeader] ?? '',
                    headerOverrideDeviceModel:
                        defaults[deviceModelHeader] ?? '',
                  ),
                ),
              ),
            ],
          ),
          generateSection(
            title: l.subscriptionHeaderOverrides,
            items: [
              ListItem.toggle(
                title: Text(l.enableHeaderOverrides),
                value: setting.headerOverrideEnabled,
                onChanged: (value) => ref
                    .read(appSettingProvider.notifier)
                    .update((s) => s.copyWith(headerOverrideEnabled: value)),
              ),
              for (final field in _fields)
                _HeaderInput(field: field, setting: setting),
              ListItem(
                title: Text(l.importHeaderBatch),
                onTap: () => _import(context, ref),
              ),
              ListItem(
                title: Text(l.resetHeaderOverrides),
                onTap: () => ref.read(appSettingProvider.notifier).update(
                  (s) => s.copyWith(
                    headerOverrideEnabled: false,
                    headerOverrideUserAgent: '',
                    headerOverrideHwid: '',
                    headerOverrideDeviceOs: '',
                    headerOverrideVerOs: '',
                    headerOverrideDeviceModel: '',
                    headerOverrideExtraHeaders: '',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final input = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.appLocalizations.importHeaderBatch),
        content: TextField(
          controller: controller,
          minLines: 8,
          maxLines: 16,
          decoration: const InputDecoration(hintText: 'Header: Value'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.appLocalizations.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(context.appLocalizations.importHeaderBatch),
          ),
        ],
      ),
    );
    controller.dispose();
    if (input == null) return;
    final parsed = importHeaderDump(input);
    final fields = parsed['fields']! as Map<String, String>;
    ref.read(appSettingProvider.notifier).update((s) => s.copyWith(
      headerOverrideEnabled: true,
      headerOverrideUserAgent: fields['userAgent'] ?? s.headerOverrideUserAgent,
      headerOverrideHwid: fields['hwid'] ?? s.headerOverrideHwid,
      headerOverrideDeviceOs: fields['deviceOs'] ?? s.headerOverrideDeviceOs,
      headerOverrideVerOs: fields['verOs'] ?? s.headerOverrideVerOs,
      headerOverrideDeviceModel:
          fields['deviceModel'] ?? s.headerOverrideDeviceModel,
      headerOverrideExtraHeaders: parsed['extraHeaders']! as String,
    ));
  }
}

class _Field {
  const _Field(this.label, this.id);
  final String label;
  final int id;
}

const _fields = [
  _Field('User-Agent', 0),
  _Field('x-hwid', 1),
  _Field('x-device-os', 2),
  _Field('x-ver-os', 3),
  _Field('x-device-model', 4),
  _Field('Additional headers (Key: Value)', 5),
];

class _HeaderInput extends ConsumerWidget {
  const _HeaderInput({required this.field, required this.setting});
  final _Field field;
  final AppSettingProps setting;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = switch (field.id) {
      0 => setting.headerOverrideUserAgent,
      1 => setting.headerOverrideHwid,
      2 => setting.headerOverrideDeviceOs,
      3 => setting.headerOverrideVerOs,
      4 => setting.headerOverrideDeviceModel,
      _ => setting.headerOverrideExtraHeaders,
    };
    void update(String? next) => ref.read(appSettingProvider.notifier).update(
      (s) => s.copyWith(
        headerOverrideUserAgent:
            field.id == 0 ? next ?? '' : s.headerOverrideUserAgent,
        headerOverrideHwid:
            field.id == 1 ? next ?? '' : s.headerOverrideHwid,
        headerOverrideDeviceOs:
            field.id == 2 ? next ?? '' : s.headerOverrideDeviceOs,
        headerOverrideVerOs:
            field.id == 3 ? next ?? '' : s.headerOverrideVerOs,
        headerOverrideDeviceModel:
            field.id == 4 ? next ?? '' : s.headerOverrideDeviceModel,
        headerOverrideExtraHeaders:
            field.id == 5 ? next ?? '' : s.headerOverrideExtraHeaders,
      ),
    );
    if (field.id == 5) {
      return ListItem(
        title: Text(field.label),
        subtitle: value.isEmpty
            ? null
            : Text(value, maxLines: 3, overflow: TextOverflow.ellipsis),
        onTap: () => _editMultiline(context, field.label, value, update),
      );
    }
    return ListItem.input(
      title: Text(field.label),
      subtitle: value.isEmpty
          ? null
          : Text(value, maxLines: 2, overflow: TextOverflow.ellipsis),
      dialogTitle: field.label,
      value: value,
      onChanged: update,
    );
  }

  Future<void> _editMultiline(
    BuildContext context,
    String title,
    String initialValue,
    ValueChanged<String?> onChanged,
  ) async {
    final controller = TextEditingController(text: initialValue);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          minLines: 5,
          maxLines: 12,
          decoration: const InputDecoration(hintText: 'Header: Value'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.appLocalizations.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(context.appLocalizations.save),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result != null) {
      onChanged(result);
    }
  }
}

final _deviceHeadersProvider = FutureProvider<Map<String, String>>(
  (ref) async => {
    'User-Agent': globalState.ua,
    ...await deviceIdentity.headers(),
  },
);
