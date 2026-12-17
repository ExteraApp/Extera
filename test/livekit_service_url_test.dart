import 'package:flutter_test/flutter_test.dart';

import 'package:extera_next/utils/matrix_live_kit_calls/livekit_service_url.dart';

void main() {
  group('normalizeLiveKitServiceUrl', () {
    test('accepts and canonicalizes HTTPS URLs', () {
      expect(
        normalizeLiveKitServiceUrl('https://RTC.Example.org/path///'),
        Uri.parse('https://rtc.example.org/path'),
      );
      expect(
        normalizeLiveKitServiceUrl('https://rtc.example.org:443/'),
        Uri.parse('https://rtc.example.org'),
      );
    });

    test('rejects unsafe URL components', () {
      for (final value in [
        '',
        '/relative',
        'http://rtc.example.org',
        'https:///missing-host',
        'https://user@rtc.example.org',
        'https://rtc.example.org?query=1',
        'https://rtc.example.org#fragment',
      ]) {
        expect(normalizeLiveKitServiceUrl(value), isNull, reason: value);
      }
    });
  });

  test('member URLs only reorder exact trusted URLs', () {
    final trusted = normalizeLiveKitServiceUrls([
      'https://rtc.example.org/service',
      'https://backup.example.org:8443/service',
    ]);
    final result = prioritizeTrustedLiveKitServiceUrls([
      'https://rtc.example.org.evil.test/service',
      'https://backup.example.org/service',
      'https://backup.example.org:8443/other',
      'https://backup.example.org:8443/service/',
      'https://rtc.example.org/service',
    ], trusted);

    expect(result, [trusted[1], trusted[0]]);
  });

  test('builds credentials endpoint from root and path bases', () {
    expect(
      liveKitCredentialsEndpoint(Uri.parse('https://rtc.example.org')),
      Uri.parse('https://rtc.example.org/sfu/get'),
    );
    expect(
      liveKitCredentialsEndpoint(Uri.parse('https://rtc.example.org/jwt/')),
      Uri.parse('https://rtc.example.org/jwt/sfu/get'),
    );
  });
}
