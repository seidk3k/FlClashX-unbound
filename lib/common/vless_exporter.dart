import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fl_clash/common/constant.dart';
import 'package:fl_clash/common/path.dart';
import 'package:fl_clash/models/profile.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:yaml/yaml.dart';

const vlessDownloadsChannel = MethodChannel('com.follow.clashx/downloads');

final _windowsReservedNames = RegExp(
  r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\..*)?$',
  caseSensitive: false,
);

final _rawVlessPattern = RegExp(r'''vless://[^\s"'<>]+''', caseSensitive: false);

class VlessExportEntry {
  const VlessExportEntry({required this.name, required this.uri});

  final String name;
  final String uri;
}

class VlessExportResult {
  const VlessExportResult({
    required this.count,
    required this.fileName,
    this.savedPath,
  });

  final int count;
  final String fileName;
  final String? savedPath;
}

String sanitizeVlessFileName({
  String? label,
  String? url,
  required Object id,
}) {
  String raw = (label ?? '').trim();
  if (raw.isEmpty && url != null && url.trim().isNotEmpty) {
    raw = Uri.tryParse(url.trim())?.host.trim() ?? '';
  }
  if (raw.isEmpty) {
    raw = 'profile-$id';
  }

  // Replace Windows-forbidden characters and control chars.
  var cleaned = raw.replaceAll(RegExp(r'[\x00-\x1F\\/:*?"<>|]'), '_');
  cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
  cleaned = cleaned.replaceAll(RegExp(r'[. ]+$'), '');

  if (cleaned.isEmpty) {
    cleaned = 'profile-$id';
  }

  if (cleaned.toLowerCase().endsWith('.txt')) {
    cleaned = cleaned.substring(0, cleaned.length - 4);
    cleaned = cleaned.replaceAll(RegExp(r'[. ]+$'), '');
    if (cleaned.isEmpty) {
      cleaned = 'profile-$id';
    }
  }

  if (_windowsReservedNames.hasMatch(cleaned)) {
    cleaned = '_$cleaned';
  }

  return '$cleaned.txt';
}

String formatVlessExport(List<VlessExportEntry> entries) {
  if (entries.isEmpty) {
    return '';
  }
  final buffer = StringBuffer();
  for (var i = 0; i < entries.length; i++) {
    if (i > 0) {
      buffer.write('\n\n');
    }
    final entry = entries[i];
    final name = entry.name.trim().isEmpty ? 'VLESS' : entry.name.trim();
    buffer.write('$name\n\n${entry.uri}');
  }
  buffer.write('\n');
  return buffer.toString();
}

String _md5Hex(String input) => md5.convert(utf8.encode(input)).toString();

String _encodeQueryParam(String value) {
  return Uri.encodeQueryComponent(value).replaceAll('+', '%20');
}

String _asString(Object? value) {
  if (value == null) return '';
  if (value is String) return value.trim();
  return value.toString().trim();
}

int? _asPort(Object? value) {
  int? port;
  if (value is int) {
    port = value;
  } else if (value is String) {
    port = int.tryParse(value.trim());
  }
  if (port == null || port < 1 || port > 65535) {
    return null;
  }
  return port;
}

bool _asBool(Object? value) {
  if (value is bool) return value;
  if (value is String) return value.trim().toLowerCase() == 'true';
  return false;
}

String _firstString(Object? value) {
  if (value is List) {
    for (final item in value) {
      final s = _asString(item);
      if (s.isNotEmpty) return s;
    }
    return '';
  }
  return _asString(value);
}

String _joinList(Object? value) {
  if (value is List) {
    return value
        .map(_asString)
        .where((e) => e.isNotEmpty)
        .join(',');
  }
  return _asString(value);
}

String _lookupHeaderCaseInsensitive(Object? headers, String key) {
  if (headers is! Map) return '';
  final lowerKey = key.toLowerCase();
  for (final entry in headers.entries) {
    if (_asString(entry.key).toLowerCase() == lowerKey) {
      final value = _firstString(entry.value);
      if (value.isNotEmpty) return value;
    }
  }
  return '';
}

String _formatHost(String server) {
  if (server.contains(':') &&
      !(server.startsWith('[') && server.endsWith(']'))) {
    return '[$server]';
  }
  return server;
}

VlessExportEntry? vlessEntryFromProxyMap(Map<Object?, Object?> proxy) {
  final type = _asString(proxy['type']).toLowerCase();
  if (type != 'vless') {
    return null;
  }

  final uuid = _asString(proxy['uuid']);
  final server = _asString(proxy['server']);
  final port = _asPort(proxy['port']);
  if (uuid.isEmpty ||
      server.isEmpty ||
      port == null ||
      RegExp(r'\s').hasMatch(uuid) ||
      RegExp(r'\s').hasMatch(server)) {
    return null;
  }

  final name = _asString(proxy['name']);
  final displayName = name.isNotEmpty ? name : '$server:$port';

  final params = <String, String>{};
  void put(String key, String value) {
    if (value.isNotEmpty) {
      params[key] = value;
    }
  }

  final encryption = _asString(proxy['encryption']);
  put('encryption', encryption.isNotEmpty ? encryption : 'none');

  put('flow', _asString(proxy['flow']));
  put('packetEncoding', _asString(proxy['packet-encoding']));

  final sni = _asString(proxy['servername']).isNotEmpty
      ? _asString(proxy['servername'])
      : _asString(proxy['sni']);
  final fp = _asString(proxy['client-fingerprint']);

  // CRITICAL: Check reality-opts (with non-empty public-key) BEFORE tls: true.
  final realityOpts = proxy['reality-opts'];
  final realityPublicKey = realityOpts is Map
      ? _asString(realityOpts['public-key'])
      : '';
  if (realityPublicKey.isNotEmpty) {
    put('security', 'reality');
    put('pbk', realityPublicKey);
    put('sid', _asString((realityOpts as Map)['short-id']));
    put('sni', sni);
    put('fp', fp);
    put('spx', _asString(realityOpts['spider-x']));
  } else if (_asBool(proxy['tls'])) {
    put('security', 'tls');
    put('sni', sni);
    put('fp', fp);
    put('alpn', _joinList(proxy['alpn']));
    if (_asBool(proxy['skip-cert-verify'])) {
      put('allowInsecure', '1');
    }
  } else {
    put('security', 'none');
  }

  final network = _asString(proxy['network']).toLowerCase();
  final transport = network.isEmpty ? 'tcp' : network;
  put('type', transport);

  switch (transport) {
    case 'tcp':
      final httpOpts = proxy['http-opts'];
      if (httpOpts is Map) {
        put('headerType', 'http');
        put('path', _firstString(httpOpts['path']));
        final host = _lookupHeaderCaseInsensitive(httpOpts['headers'], 'host');
        put('host', host);
      }
      break;
    case 'ws':
      final wsOpts = proxy['ws-opts'];
      if (wsOpts is Map) {
        put('path', _asString(wsOpts['path']));
        final host = _lookupHeaderCaseInsensitive(wsOpts['headers'], 'host');
        put('host', host);
      }
      break;
    case 'grpc':
      final grpcOpts = proxy['grpc-opts'];
      if (grpcOpts is Map) {
        put('serviceName', _asString(grpcOpts['grpc-service-name']));
        final mode = _asString(grpcOpts['mode']).isNotEmpty
            ? _asString(grpcOpts['mode'])
            : _asString(grpcOpts['grpc-mode']);
        put('mode', mode);
      }
      break;
    case 'h2':
      final h2Opts = proxy['h2-opts'];
      if (h2Opts is Map) {
        put('path', _asString(h2Opts['path']));
        put('host', _joinList(h2Opts['host']));
      }
      break;
    case 'httpupgrade':
      final opts = proxy['httpupgrade-opts'] is Map
          ? proxy['httpupgrade-opts'] as Map
          : (proxy['ws-opts'] is Map ? proxy['ws-opts'] as Map : null);
      if (opts != null) {
        put('path', _asString(opts['path']));
        final directHost = _asString(opts['host']);
        final headerHost = _lookupHeaderCaseInsensitive(opts['headers'], 'host');
        put('host', directHost.isNotEmpty ? directHost : headerHost);
      }
      break;
    case 'xhttp':
    case 'splithttp':
      final opts = proxy['xhttp-opts'] is Map
          ? proxy['xhttp-opts'] as Map
          : (proxy['splithttp-opts'] is Map
              ? proxy['splithttp-opts'] as Map
              : null);
      if (opts != null) {
        put('path', _asString(opts['path']));
        final directHost = _asString(opts['host']);
        final headerHost = _lookupHeaderCaseInsensitive(opts['headers'], 'host');
        put('host', directHost.isNotEmpty ? directHost : headerHost);
        put('mode', _asString(opts['mode']));
      }
      break;
  }

  final query = params.entries
      .map((e) => '${_encodeQueryParam(e.key)}=${_encodeQueryParam(e.value)}')
      .join('&');
  final host = _formatHost(server);
  final fragment = Uri.encodeComponent(displayName);
  final uri = 'vless://$uuid@$host:$port?$query#$fragment';
  return VlessExportEntry(name: displayName, uri: uri);
}

VlessExportEntry? _parseRawVlessLine(String raw) {
  final trimmed = raw.trim();
  if (!trimmed.toLowerCase().startsWith('vless://')) {
    return null;
  }
  final parsed = Uri.tryParse(trimmed);
  if (parsed == null || parsed.userInfo.isEmpty || parsed.host.isEmpty) {
    return null;
  }
  final port = parsed.hasPort ? parsed.port : 0;
  if (port < 1 || port > 65535) {
    return null;
  }
  String name = '';
  final hashIndex = trimmed.indexOf('#');
  if (hashIndex != -1 && hashIndex + 1 < trimmed.length) {
    final encodedFragment = trimmed.substring(hashIndex + 1);
    try {
      name = Uri.decodeComponent(encodedFragment).trim();
    } catch (_) {
      name = encodedFragment.trim();
    }
  }
  if (name.isEmpty) {
    name = '${parsed.host}:$port';
  }
  return VlessExportEntry(name: name, uri: trimmed);
}

void _extractRawVlessFromText(
  String text,
  List<VlessExportEntry> out,
  Set<String> seen,
) {
  for (final line in const LineSplitter().convert(text)) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) {
      continue;
    }
    for (final match in _rawVlessPattern.allMatches(trimmed)) {
      final candidate = match.group(0);
      if (candidate == null) continue;
      final entry = _parseRawVlessLine(candidate);
      if (entry != null && seen.add(entry.uri)) {
        out.add(entry);
      }
    }
  }
}

void _extractProxiesFromYamlDoc(
  Object? doc,
  List<VlessExportEntry> out,
  Set<String> seen,
) {
  if (doc is! Map) return;
  final proxies = doc['proxies'];
  if (proxies is! List) return;
  for (final item in proxies) {
    if (item is Map) {
      final entry = vlessEntryFromProxyMap(item);
      if (entry != null && seen.add(entry.uri)) {
        out.add(entry);
      }
    } else if (item is String) {
      final entry = _parseRawVlessLine(item);
      if (entry != null && seen.add(entry.uri)) {
        out.add(entry);
      }
    }
  }
}

List<String> _candidateProviderPaths({
  required String providerName,
  required Map<Object?, Object?> provider,
  required String profileDirPath,
  required String? profileId,
  String? profilesRootPath,
}) {
  final candidates = <String>[];
  void addPath(String path) {
    if (path.isNotEmpty && !candidates.contains(path)) {
      candidates.add(path);
    }
  }

  final rawPath = _asString(provider['path']);
  if (rawPath.isNotEmpty) {
    if (p.isAbsolute(rawPath)) {
      addPath(rawPath);
    } else {
      addPath(p.normalize(p.join(profileDirPath, rawPath)));
      if (profilesRootPath != null && profilesRootPath.isNotEmpty) {
        addPath(p.normalize(p.join(profilesRootPath, rawPath)));
      }
      if (profileId != null && profileId.isNotEmpty && profilesRootPath != null) {
        addPath(
          p.normalize(
            p.join(profilesRootPath, providersDirectoryName, profileId, rawPath),
          ),
        );
      }
    }
  }

  // Also check FlClashX's confined provider cache layout (see lib/common/task.dart).
  if (profileId != null && profileId.isNotEmpty) {
    final root = profilesRootPath ?? profileDirPath;
    final providerDir = p.join(
      root,
      providersDirectoryName,
      profileId,
      proxiesProviderDirectoryName,
    );
    final url = _asString(provider['url']);
    if (url.isNotEmpty) {
      addPath(p.join(providerDir, _md5Hex('$providerName@$url')));
      addPath(p.join(providerDir, _md5Hex(url)));
    }
    addPath(p.join(providerDir, _md5Hex('proxy-providers/$providerName')));
  }

  return candidates;
}

Future<List<VlessExportEntry>> extractVlessEntriesFromFile(
  File profileFile, {
  String? profileId,
  String? profilesRootPath,
}) async {
  if (!await profileFile.exists()) {
    throw FileSystemException('Profile file not found', profileFile.path);
  }
  final content = await profileFile.readAsString();
  return extractVlessEntriesFromContent(
    content,
    baseDirPath: profileFile.parent.path,
    profileId: profileId,
    profilesRootPath: profilesRootPath,
  );
}

Future<List<VlessExportEntry>> extractVlessEntriesFromContent(
  String content, {
  required String baseDirPath,
  String? profileId,
  String? profilesRootPath,
}) async {
  final out = <VlessExportEntry>[];
  final seen = <String>{};
  final visitedFiles = <String>{};

  Object? doc;
  try {
    doc = loadYaml(content);
  } catch (_) {
    doc = null;
  }

  if (doc is Map) {
    _extractProxiesFromYamlDoc(doc, out, seen);

    final providers = doc['proxy-providers'];
    if (providers is Map) {
      for (final entry in providers.entries) {
        final providerName = _asString(entry.key);
        final provider = entry.value;
        if (provider is! Map) continue;

        final inlinePayload = provider['payload'];
        if (inlinePayload is List) {
          for (final item in inlinePayload) {
            if (item is Map) {
              final vless = vlessEntryFromProxyMap(item);
              if (vless != null && seen.add(vless.uri)) {
                out.add(vless);
              }
            } else if (item is String) {
              final vless = _parseRawVlessLine(item);
              if (vless != null && seen.add(vless.uri)) {
                out.add(vless);
              }
            }
          }
        }

        final paths = _candidateProviderPaths(
          providerName: providerName,
          provider: provider,
          profileDirPath: baseDirPath,
          profileId: profileId,
          profilesRootPath: profilesRootPath,
        );

        for (final path in paths) {
          final normalized = p.normalize(path);
          if (visitedFiles.contains(normalized)) continue;
          final file = File(normalized);
          if (!await file.exists()) continue;
          visitedFiles.add(normalized);
          try {
            final providerText = await file.readAsString();
            Object? providerDoc;
            try {
              providerDoc = loadYaml(providerText);
            } catch (_) {
              providerDoc = null;
            }
            if (providerDoc is Map) {
              _extractProxiesFromYamlDoc(providerDoc, out, seen);
            }
            _extractRawVlessFromText(providerText, out, seen);
          } catch (_) {
            // Skip unreadable provider cache files without failing the export.
          }
          break;
        }
      }
    }
  }

  _extractRawVlessFromText(content, out, seen);
  return out;
}

Future<String?> _resolveDesktopDownloadsDir() async {
  try {
    final dir = await getDownloadsDirectory();
    if (dir != null) return dir.path;
  } catch (_) {}

  if (Platform.isWindows) {
    final userProfile = Platform.environment['USERPROFILE'];
    if (userProfile != null && userProfile.isNotEmpty) {
      return p.join(userProfile, 'Downloads');
    }
  }

  final home = Platform.environment['HOME'];
  if (home != null && home.isNotEmpty) {
    return p.join(home, 'Downloads');
  }
  return null;
}

Future<VlessExportResult> saveTextToDownloads({
  required String fileName,
  required String content,
  required int count,
}) async {
  if (Platform.isAndroid) {
    final savedName = await vlessDownloadsChannel.invokeMethod<String>(
      'saveTextToDownloads',
      <String, String>{
        'fileName': fileName,
        'content': content,
        'mimeType': 'text/plain',
      },
    );
    final actualName = (savedName != null && savedName.trim().isNotEmpty)
        ? savedName.trim()
        : fileName;
    return VlessExportResult(count: count, fileName: actualName);
  }

  final downloadsDir = await _resolveDesktopDownloadsDir();
  if (downloadsDir == null || downloadsDir.isEmpty) {
    throw const FileSystemException('Downloads directory is unavailable');
  }

  final dir = Directory(downloadsDir);
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }

  final targetFile = File(p.join(dir.path, fileName));
  await targetFile.writeAsString(content, encoding: utf8, flush: true);
  return VlessExportResult(
    count: count,
    fileName: fileName,
    savedPath: targetFile.path,
  );
}

Future<VlessExportResult> exportProfileVless(Profile profile) async {
  final profileFile = await profile.file;
  final profilesRoot = await appPath.profilesPath;
  final entries = await extractVlessEntriesFromFile(
    profileFile,
    profileId: profile.id.toString(),
    profilesRootPath: profilesRoot,
  );
  final fileName = sanitizeVlessFileName(
    label: profile.label,
    url: profile.url,
    id: profile.id,
  );
  if (entries.isEmpty) {
    return VlessExportResult(count: 0, fileName: fileName);
  }
  final formatted = formatVlessExport(entries);
  return saveTextToDownloads(
    fileName: fileName,
    content: formatted,
    count: entries.length,
  );
}
