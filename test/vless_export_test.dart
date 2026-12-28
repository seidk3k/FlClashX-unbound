import 'dart:io';

import 'package:fl_clash/common/vless_exporter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('reality takes priority over tls: true with all fields', () async {
    const yaml = '''
proxies:
  - name: "Швеция Reality"
    type: vless
    server: s1.example.com
    port: 443
    uuid: 11111111-2222-3333-4444-555555555555
    tls: true
    servername: sni.example.com
    client-fingerprint: chrome
    flow: xtls-rprx-vision
    packet-encoding: xudp
    reality-opts:
      public-key: pub-key+abc/123=
      short-id: 01ab23cd
      spider-x: /my path
''';
    final entries = await extractVlessEntriesFromContent(
      yaml,
      baseDirPath: Directory.systemTemp.path,
    );
    expect(entries, hasLength(1));
    final uri = entries.single.uri;
    expect(uri, startsWith('vless://11111111-2222-3333-4444-555555555555@s1.example.com:443?'));
    expect(uri, contains('security=reality'));
    expect(uri, isNot(contains('security=tls')));
    expect(uri, contains('pbk=pub-key%2Babc%2F123%3D'));
    expect(uri, contains('sid=01ab23cd'));
    expect(uri, contains('sni=sni.example.com'));
    expect(uri, contains('fp=chrome'));
    expect(uri, contains('spx=%2Fmy%20path'));
    expect(uri, contains('flow=xtls-rprx-vision'));
    expect(uri, contains('packetEncoding=xudp'));
    expect(uri, contains('encryption=none'));
    expect(uri, endsWith('#${Uri.encodeComponent('Швеция Reality')}'));
    expect(uri, isNot(contains('+')));
  });

  test('tls ws with mixed-case Host, alpn, skip-cert-verify', () async {
    const yaml = '''
proxies:
  - name: "Польша WS"
    type: vless
    server: ws.example.com
    port: 8443
    uuid: aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee
    tls: true
    sni: ws-sni.example.com
    client-fingerprint: firefox
    skip-cert-verify: true
    alpn:
      - h2
      - http/1.1
    network: ws
    ws-opts:
      path: /ws path
      headers:
        hOsT: cdn.example.com
''';
    final entries = await extractVlessEntriesFromContent(
      yaml,
      baseDirPath: Directory.systemTemp.path,
    );
    expect(entries, hasLength(1));
    final uri = entries.single.uri;
    expect(uri, contains('security=tls'));
    expect(uri, contains('sni=ws-sni.example.com'));
    expect(uri, contains('fp=firefox'));
    expect(uri, contains('alpn=h2%2Chttp%2F1.1'));
    expect(uri, contains('allowInsecure=1'));
    expect(uri, contains('type=ws'));
    expect(uri, contains('path=%2Fws%20path'));
    expect(uri, contains('host=cdn.example.com'));
    expect(uri, isNot(contains('+')));
  });

  test('grpc, httpupgrade, xhttp, encryption passthrough, IPv6', () async {
    const yaml = '''
proxies:
  - name: "gRPC IPv6"
    type: vless
    server: 2001:db8::1
    port: 443
    uuid: 11111111-1111-1111-1111-111111111111
    encryption: mlkem768x25519plus.native.0rtt
    network: grpc
    tls: true
    grpc-opts:
      grpc-service-name: my.grpc.service
      mode: multi
  - name: "HTTPUpgrade Node"
    type: vless
    server: hu.example.com
    port: 80
    uuid: 22222222-2222-2222-2222-222222222222
    network: httpupgrade
    httpupgrade-opts:
      path: /upgrade
      host: hu-host.example.com
  - name: "XHTTP Node"
    type: vless
    server: xh.example.com
    port: 443
    uuid: 33333333-3333-3333-3333-333333333333
    network: xhttp
    tls: true
    xhttp-opts:
      path: /xhttp
      headers:
        Host: xh-host.example.com
      mode: packet-up
''';
    final entries = await extractVlessEntriesFromContent(
      yaml,
      baseDirPath: Directory.systemTemp.path,
    );
    expect(entries, hasLength(3));

    final grpc = entries[0].uri;
    expect(grpc, startsWith('vless://11111111-1111-1111-1111-111111111111@[2001:db8::1]:443?'));
    expect(grpc, contains('encryption=mlkem768x25519plus.native.0rtt'));
    expect(grpc, contains('type=grpc'));
    expect(grpc, contains('serviceName=my.grpc.service'));
    expect(grpc, contains('mode=multi'));

    final hu = entries[1].uri;
    expect(hu, contains('security=none'));
    expect(hu, contains('type=httpupgrade'));
    expect(hu, contains('path=%2Fupgrade'));
    expect(hu, contains('host=hu-host.example.com'));

    final xhttp = entries[2].uri;
    expect(xhttp, contains('security=tls'));
    expect(xhttp, contains('type=xhttp'));
    expect(xhttp, contains('path=%2Fxhttp'));
    expect(xhttp, contains('host=xh-host.example.com'));
    expect(xhttp, contains('mode=packet-up'));
  });

  test('resolves local proxy-providers YAML and deduplicates raw links', () async {
    final tempDir = await Directory.systemTemp.createTemp('vless_export_test_');
    try {
      final providerFile = File(p.join(tempDir.path, 'provider.yaml'));
      await providerFile.writeAsString('''
proxies:
  - name: "Provider Node"
    type: vless
    server: prov.example.com
    port: 443
    uuid: 44444444-4444-4444-4444-444444444444
    tls: true
  - name: "Ignored VMess"
    type: vmess
    server: v.example.com
    port: 443
    uuid: 55555555-5555-5555-5555-555555555555
''');
      const rawLine = 'vless://66666666-6666-6666-6666-666666666666@raw.example.com:443?encryption=none&security=none&type=tcp#Raw%20Node';
      const profileContent = '''
proxy-providers:
  main:
    type: file
    path: provider.yaml
proxies:
  - name: "Raw Node"
    type: vless
    server: raw.example.com
    port: 443
    uuid: 66666666-6666-6666-6666-666666666666
    network: tcp
  - "$rawLine"
  - "$rawLine"
''';
      final entries = await extractVlessEntriesFromContent(
        profileContent,
        baseDirPath: tempDir.path,
      );
      expect(entries, hasLength(2));
      expect(entries.map((e) => e.name), ['Raw Node', 'Provider Node']);
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('ignores non-VLESS and invalid nodes', () async {
    const yaml = '''
proxies:
  - name: "VMess"
    type: vmess
    server: a.example.com
    port: 443
    uuid: 11111111-1111-1111-1111-111111111111
  - name: "SS"
    type: ss
    server: b.example.com
    port: 443
    cipher: aes-128-gcm
    password: secret
  - name: "Trojan"
    type: trojan
    server: c.example.com
    port: 443
    password: secret
  - name: "Hysteria2"
    type: hysteria2
    server: d.example.com
    port: 443
    password: secret
  - name: "Bad Port"
    type: vless
    server: e.example.com
    port: 70000
    uuid: 11111111-1111-1111-1111-111111111111
  - name: "Empty UUID"
    type: vless
    server: f.example.com
    port: 443
    uuid: ""
  - name: "Empty Server"
    type: vless
    server: ""
    port: 443
    uuid: 11111111-1111-1111-1111-111111111111
''';
    final entries = await extractVlessEntriesFromContent(
      yaml,
      baseDirPath: Directory.systemTemp.path,
    );
    expect(entries, isEmpty);
  });

  test('sanitizes provider filename and formats output exactly', () {
    expect(
      sanitizeVlessFileName(label: 'My:Sub/Name*?. ', id: 1),
      'My_Sub_Name__.txt',
    );
    expect(
      sanitizeVlessFileName(label: 'CON', id: 2),
      '_CON.txt',
    );
    expect(
      sanitizeVlessFileName(label: '   ', url: 'https://sub.example.com/path', id: 3),
      'sub.example.com.txt',
    );
    expect(
      sanitizeVlessFileName(label: '', url: '', id: 42),
      'profile-42.txt',
    );

    final formatted = formatVlessExport(const [
      VlessExportEntry(name: 'Швеция', uri: 'vless://a@b:443?security=none#SE'),
      VlessExportEntry(name: 'Польша', uri: 'vless://c@d:443?security=none#PL'),
    ]);
    expect(
      formatted,
      'Швеция\n\nvless://a@b:443?security=none#SE\n\nПольша\n\nvless://c@d:443?security=none#PL\n',
    );
  });
}
