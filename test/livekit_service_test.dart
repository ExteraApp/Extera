import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:matrix/matrix.dart';

import 'package:extera_next/pages/dialer/livekit_service.dart';

void main() {
  test('posts credentials without following redirects', () async {
    var requestCount = 0;
    final client = MockClient((request) async {
      requestCount++;
      expect(request.url, Uri.parse('https://rtc.example.org/jwt/sfu/get'));
      expect(request.followRedirects, isFalse);
      expect(request.maxRedirects, 0);
      expect(jsonDecode(request.body), {
        'room': '!room:example.org',
        'openid_token': {
          'access_token': 'openid-token',
          'token_type': 'Bearer',
          'matrix_server_name': 'example.org',
          'expires_in': 300,
        },
        'device_id': 'DEVICE',
      });
      return http.Response(
        '',
        307,
        headers: {'location': 'https://attacker.example/sfu/get'},
      );
    });

    final future = LiveKitService.getCredentials(
      openId: OpenIdCredentials(
        accessToken: 'openid-token',
        tokenType: 'Bearer',
        matrixServerName: 'example.org',
        expiresIn: 300,
      ),
      roomId: '!room:example.org',
      deviceId: 'DEVICE',
      jwtServiceUrl: Uri.parse('https://rtc.example.org/jwt'),
      client: client,
    );

    await expectLater(future, throwsException);
    expect(requestCount, 1);
  });

  test('posts subscriber token request without following redirects', () async {
    var requestCount = 0;
    final client = MockClient((request) async {
      requestCount++;
      expect(request.url, Uri.parse('https://rtc.example.org/jwt/get_token'));
      expect(request.followRedirects, isFalse);
      expect(request.maxRedirects, 0);
      expect(jsonDecode(request.body), {
        'room_id': '!room:example.org',
        'slot_id': 'm.call#',
        'openid_token': {
          'access_token': 'openid-token',
          'token_type': 'Bearer',
          'matrix_server_name': 'example.org',
          'expires_in': 300,
        },
        'member': {
          'id': '@alice:example.org:DEVICE',
          'claimed_user_id': '@alice:example.org',
          'claimed_device_id': 'DEVICE',
        },
      });
      return http.Response(
        jsonEncode({'url': 'wss://rtc.example.org', 'jwt': 'subscriber-jwt'}),
        200,
      );
    });

    final credentials = await LiveKitService.getSubscriberCredentials(
      openId: OpenIdCredentials(
        accessToken: 'openid-token',
        tokenType: 'Bearer',
        matrixServerName: 'example.org',
        expiresIn: 300,
      ),
      roomId: '!room:example.org',
      slotId: 'm.call#',
      memberId: '@alice:example.org:DEVICE',
      userId: '@alice:example.org',
      deviceId: 'DEVICE',
      jwtServiceUrl: Uri.parse('https://rtc.example.org/jwt'),
      client: client,
    );

    expect(credentials.url, 'wss://rtc.example.org');
    expect(credentials.jwt, 'subscriber-jwt');
    expect(requestCount, 1);
  });
}
