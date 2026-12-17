import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';

import 'package:extera_next/utils/matrix_live_kit_calls/livekit_service_url.dart';

class LiveKitCredentials {
  final String url;
  final String jwt;

  LiveKitCredentials({required this.url, required this.jwt});

  factory LiveKitCredentials.fromJson(Map<String, dynamic> json) {
    return LiveKitCredentials(
      url: json['url'] as String,
      jwt: json['jwt'] as String,
    );
  }
}

class LiveKitService {
  static Future<LiveKitCredentials> getCredentials({
    required OpenIdCredentials openId,
    required String roomId,
    required String deviceId,
    required Uri jwtServiceUrl,
    required http.Client client,
  }) async {
    final body = {
      'room': roomId,
      'openid_token': {
        'access_token': openId.accessToken,
        'token_type': openId.tokenType,
        'matrix_server_name': openId.matrixServerName,
        'expires_in': openId.expiresIn,
      },
      'device_id': deviceId,
    };

    final request =
        http.Request('POST', liveKitCredentialsEndpoint(jwtServiceUrl))
          ..followRedirects = false
          ..maxRedirects = 0
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode(body);
    final response = await http.Response.fromStream(await client.send(request));

    if (response.statusCode != 200) {
      final msg = response.body.isNotEmpty
          ? response.body
          : response.reasonPhrase ?? 'unknown error';
      throw Exception('lk-jwt-service error (${response.statusCode}): $msg');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return LiveKitCredentials.fromJson(data);
  }

  /// Requests a subscribe-only token for a remote LiveKit service advertised by
  /// another call member. Uses `/get_token`, which assigns a hashed identity and
  /// never a publishing identity.
  static Future<LiveKitCredentials> getSubscriberCredentials({
    required OpenIdCredentials openId,
    required String roomId,
    required String slotId,
    required String memberId,
    required String userId,
    required String deviceId,
    required Uri jwtServiceUrl,
    required http.Client client,
  }) async {
    final body = {
      'room_id': roomId,
      'slot_id': slotId,
      'openid_token': {
        'access_token': openId.accessToken,
        'token_type': openId.tokenType,
        'matrix_server_name': openId.matrixServerName,
        'expires_in': openId.expiresIn,
      },
      'member': {
        'id': memberId,
        'claimed_user_id': userId,
        'claimed_device_id': deviceId,
      },
    };

    final request =
        http.Request('POST', liveKitSubscriberTokenEndpoint(jwtServiceUrl))
          ..followRedirects = false
          ..maxRedirects = 0
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode(body);
    final response = await http.Response.fromStream(await client.send(request));

    if (response.statusCode != 200) {
      final msg = response.body.isNotEmpty
          ? response.body
          : response.reasonPhrase ?? 'unknown error';
      throw Exception(
        'lk-jwt-service subscriber error (${response.statusCode}): $msg',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    return LiveKitCredentials.fromJson(data);
  }
}
