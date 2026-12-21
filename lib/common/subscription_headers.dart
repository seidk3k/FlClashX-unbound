import 'device_identity.dart';

const subscriptionHeaderNames = <String>[
  'User-Agent',
  hwidHeader,
  deviceOsHeader,
  deviceOsVersionHeader,
  deviceModelHeader,
];

Map<String, String> parseHeaderLines(String input) {
  final result = <String, String>{};
  for (final raw in input.split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final split = line.indexOf(':');
    if (split <= 0) continue;
    final key = line.substring(0, split).trim();
    final value = line.substring(split + 1).trim();
    if (key.isEmpty || value.isEmpty || key.contains(RegExp(r'\s'))) continue;
    replaceHeader(result, key, value);
  }
  return result;
}

Map<String, String> applySubscriptionHeaderOverrides({
  required Map<String, String> defaults,
  required bool enabled,
  required String userAgent,
  required String hwid,
  required String deviceOs,
  required String verOs,
  required String deviceModel,
  required String extraHeaders,
}) {
  final result = <String, String>{};
  for (final entry in defaults.entries) {
    replaceHeader(result, entry.key, entry.value);
  }
  if (!enabled) return result;
  final replacements = <String, String>{
    'User-Agent': userAgent,
    hwidHeader: hwid,
    deviceOsHeader: deviceOs,
    deviceOsVersionHeader: verOs,
    deviceModelHeader: deviceModel,
  };
  for (final entry in replacements.entries) {
    if (entry.value.trim().isNotEmpty) {
      replaceHeader(result, entry.key, entry.value.trim());
    }
  }
  for (final entry in parseHeaderLines(extraHeaders).entries) {
    replaceHeader(result, entry.key, entry.value);
  }
  return result;
}

Map<String, Object> importHeaderDump(String input) {
  final fields = <String, String>{};
  final extra = <String, String>{};
  for (final entry in parseHeaderLines(input).entries) {
    switch (entry.key.toLowerCase()) {
      case 'user-agent':
        fields['userAgent'] = entry.value;
      case 'x-hwid':
        fields['hwid'] = entry.value;
      case 'x-device-os':
        fields['deviceOs'] = entry.value;
      case 'x-ver-os':
        fields['verOs'] = entry.value;
      case 'x-device-model':
        fields['deviceModel'] = entry.value;
      default:
        replaceHeader(extra, entry.key, entry.value);
    }
  }
  return {
    'fields': fields,
    'extraHeaders': extra.entries.map((e) => '${e.key}: ${e.value}').join('\n'),
  };
}

String formatHeaderDump(Map<String, String> headers) => subscriptionHeaderNames
    .map((name) => '$name: ${_getHeader(headers, name) ?? ''}')
    .join('\n');

String? _getHeader(Map<String, String> headers, String name) {
  for (final entry in headers.entries) {
    if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
  }
  return null;
}

void replaceHeader(Map<String, String> headers, String key, String value) {
  for (final old in headers.keys
      .where((item) => item.toLowerCase() == key.toLowerCase())
      .toList()) {
    headers.remove(old);
  }
  headers[key] = value;
}
