import 'package:flutter_test/flutter_test.dart';

import 'package:extera_next/utils/matrix_live_kit_calls/livekit_service_url.dart';
import 'package:extera_next/utils/matrix_live_kit_calls/livekit_subscriber_transport.dart';
import 'package:extera_next/utils/matrix_live_kit_calls/matrix_live_kit_call_member.dart';

MatrixRtcCallMember _member(List<String> urls) => MatrixRtcCallMember.fromJson({
  'application': 'm.call',
  'call_id': '',
  'expires': 60000,
  'foci_preferred': [
    for (final url in urls)
      {'type': 'livekit', 'livekit_service_url': url, 'livekit_alias': ''},
  ],
  'membershipID': 'user:device',
});

void main() {
  group('isNonPublicLiveKitHost', () {
    test('rejects loopback, private and internal hosts', () {
      for (final host in [
        'localhost',
        'foo.localhost',
        'room.local',
        'service.internal',
        '127.0.0.1',
        '10.0.0.5',
        '172.16.0.1',
        '192.168.1.2',
        '169.254.1.1',
        '100.64.0.1',
        '0.0.0.0',
        '224.0.0.1',
        '::1',
        '::',
        'fc00::1',
        'fe80::1',
        '::ffff:127.0.0.1',
        '2130706433',
      ]) {
        expect(isNonPublicLiveKitHost(host), isTrue, reason: host);
      }
    });

    test('accepts public hosts and addresses', () {
      for (final host in [
        'rtc.example.org',
        'backup.example.org',
        '8.8.8.8',
        '2606:4700:4700::1111',
      ]) {
        expect(isNonPublicLiveKitHost(host), isFalse, reason: host);
      }
    });
  });

  test('remote URL policy requires public HTTPS endpoints', () {
    expect(
      normalizeRemoteLiveKitServiceUrl('https://rtc.example.org/jwt/'),
      Uri.parse('https://rtc.example.org/jwt'),
    );
    for (final value in [
      'http://rtc.example.org',
      'https://localhost/jwt',
      'https://127.0.0.1/jwt',
      'https://[::1]/jwt',
      'https://10.0.0.2/jwt',
      'https://user@rtc.example.org/jwt',
      'https://rtc.example.org/jwt?x=1',
    ]) {
      expect(normalizeRemoteLiveKitServiceUrl(value), isNull, reason: value);
    }
  });

  test('subscriber selection dedupes, validates and excludes local', () {
    final local = normalizeLiveKitServiceUrls([
      'https://local.example.org/jwt',
    ]);
    final result = selectLiveKitSubscriberUrls(
      members: [
        _member([
          'https://local.example.org/jwt',
          'https://remote.example.org/jwt/',
          'https://127.0.0.1/jwt',
          'https://remote.example.org/jwt',
        ]),
        _member([
          'https://backup.example.org/sfu',
          'http://insecure.example.org/jwt',
        ]),
      ],
      localUrls: local,
    );

    expect(result, [
      Uri.parse('https://remote.example.org/jwt'),
      Uri.parse('https://backup.example.org/sfu'),
    ]);
  });

  test('slot id derives from application and call id', () {
    expect(liveKitSlotId(_member([])), 'm.call#');
    expect(
      liveKitSlotId(
        MatrixRtcCallMember.fromJson({
          'application': 'm.call',
          'call_id': 'abc',
          'expires': 0,
        }),
      ),
      'm.call#abc',
    );
    expect(liveKitSlotId(null), 'm.call#');
  });

  test('subscriber token endpoint appends get_token', () {
    expect(
      liveKitSubscriberTokenEndpoint(Uri.parse('https://rtc.example.org/jwt')),
      Uri.parse('https://rtc.example.org/jwt/get_token'),
    );
  });
}
