import 'package:fl_clash/common/subscription_headers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const defaults = {
    'User-Agent': 'native',
    'x-hwid': 'native-id',
    'x-device-os': 'Windows',
    'x-ver-os': '11',
    'x-device-model': 'PC',
  };

  test('disabled returns defaults unchanged', () {
    expect(applySubscriptionHeaderOverrides(
      defaults: defaults, enabled: false, userAgent: 'x', hwid: 'x', deviceOs: 'x',
      verOs: 'x', deviceModel: 'x', extraHeaders: 'x-client: test',
    ), defaults);
  });

  test('overrides and extra headers are case-insensitive', () {
    final result = applySubscriptionHeaderOverrides(
      defaults: defaults, enabled: true, userAgent: 'custom', hwid: '', deviceOs: '',
      verOs: '', deviceModel: '',
      extraHeaders: 'X-HWID: changed\nx-app-version: 1\nx-device-locale: en\nx-client: panel',
    );
    expect(result['User-Agent'], 'custom');
    expect(result['X-HWID'], 'changed');
    expect(result.keys.where((key) => key.toLowerCase() == 'x-hwid'), hasLength(1));
    expect(result['x-device-os'], 'Windows');
    expect(result['x-app-version'], '1');
    expect(result['x-device-locale'], 'en');
    expect(result['x-client'], 'panel');
  });

  test('batch parser separates five known headers from additional headers', () {
    final parsed = importHeaderDump(
      'User-Agent: ua\nx-hwid: id\nx-device-os: Android\nx-ver-os: 15\n'
      'x-device-model: phone\nx-client: test',
    );
    expect(parsed['fields'], {
      'userAgent': 'ua', 'hwid': 'id', 'deviceOs': 'Android',
      'verOs': '15', 'deviceModel': 'phone',
    });
    expect(parsed['extraHeaders'], 'x-client: test');
  });

  test('dump formatter emits ordered Key: Value lines', () {
    expect(formatHeaderDump(defaults),
      'User-Agent: native\nx-hwid: native-id\nx-device-os: Windows\n'
      'x-ver-os: 11\nx-device-model: PC');
  });
}
