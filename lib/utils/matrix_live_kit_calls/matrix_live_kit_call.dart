// SPDX-FileCopyrightText: 2019-Present Christian Kußowski
// SPDX-FileCopyrightText: 2019-Present Contributors to FluffyChat
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';

import 'package:extera_next/config/app_settings.dart';
import 'package:extera_next/utils/matrix_live_kit_calls/call_keys_event_content.dart';
import 'package:extera_next/utils/matrix_live_kit_calls/matrix_live_kit_call_member.dart';
import 'package:extera_next/utils/matrix_live_kit_calls/livekit_service_url.dart';

extension MatrixRtcClientExtension on Client {
  Future<List<Uri>> getLiveKitServiceUrls() async {
    if (AppSettings.customLiveKitInstance.value.isNotEmpty) {
      return normalizeLiveKitServiceUrls([
        AppSettings.customLiveKitInstance.value,
      ]);
    }
    final wellKnown = await getWellknown();
    final rtcFociMap = wellKnown.additionalProperties
        .tryGetMap<String, Object?>(
          'org.matrix.msc4143.rtc_foci',
          TryGet.silent,
        ); // Famedly style
    if (rtcFociMap != null) {
      final urls = normalizeLiveKitServiceUrls([
        rtcFociMap.tryGet<String>('livekit_service_url'),
      ]);
      if (urls.isNotEmpty) return urls;
    }

    // TODO: Also query /_matrix/client/unstable/org.matrix.msc4143/rtc/transports

    final advertisedUrls = normalizeLiveKitServiceUrls(
      wellKnown.additionalProperties
              .tryGetList<Map<String, Object?>>('org.matrix.msc4143.rtc_foci')
              ?.map((foci) => foci.tryGet<String>('livekit_service_url')) ??
          const [],
    );
    if (advertisedUrls.isNotEmpty) return advertisedUrls;

    final homeserverUrl = normalizeLiveKitServiceUrl(
      wellKnown.mHomeserver.baseUrl,
    );
    if (homeserverUrl == null) return [];
    return normalizeLiveKitServiceUrls([
      homeserverUrl.replace(path: '${homeserverUrl.path}/livekit-jwt-service'),
    ]);
  }

  Stream<CallKeysEvent> get onCallEncryptionKeys => onToDeviceEvent.stream
      .where((event) => event.type == CallKeysEventContent.eventType)
      .map(CallKeysEvent.fromToDeviceEvent);
}

extension MatrixRtcRoomExtension on Room {
  bool get hasActiveMatrixRtcCall => getActiveMatrixRtcMembers().isNotEmpty;

  bool get hasPermissionForMatrixRtcCall =>
      canChangeStateEvent(MatrixRtcCallMember.eventType);

  List<MatrixRtcCallMember> getActiveMatrixRtcMembers() {
    final states = this.states[MatrixRtcCallMember.eventType];
    if (states == null) return [];
    // Empty content {} means the member has left — filter those out
    final activeMemberStates = states.values.where((event) {
      if (event.content.isEmpty) return false;
      if (event is! Event) return false;
      try {
        final validContent = MatrixRtcCallMember.fromJson(event.content);
        if (validContent.application != 'm.call' ||
            validContent.scope != 'm.room' ||
            validContent.focusActive?.type != 'livekit') {
          return false;
        }
        final expiresAt = (validContent.createdAt ?? event.originServerTs).add(
          validContent.expires,
        );
        if (expiresAt.isBefore(DateTime.now())) return false;
        return true;
      } catch (e, s) {
        Logs().d('Invalid "org.matrix.msc3401.call.member" event!', e, s);
        return false;
      }
    });
    return activeMemberStates
        .map((state) => MatrixRtcCallMember.fromJson(state.content))
        .toList();
  }

  String get _ownMatrixRtcMembershipStateKey =>
      '_${client.userID}_${client.deviceID}_m.call';

  MatrixRtcCallMember? get ownMatrixRtcMembership {
    final state = getState(
      MatrixRtcCallMember.eventType,
      _ownMatrixRtcMembershipStateKey,
    );
    if (state == null || state.content.isEmpty) return null;
    try {
      return MatrixRtcCallMember.fromJson(state.content);
    } catch (e, s) {
      Logs().d(
        'Unknown format for ${MatrixRtcCallMember.eventType} event',
        e,
        s,
      );
      return null;
    }
  }

  Future<void> setMatrixRtcMembershipState(
    final List<MatrixRtcFocusPreferred> fociPreferred, {
    MatrixRtcCallIntent intent = MatrixRtcCallIntent.video,
  }) => client.setRoomStateWithKey(
    id,
    MatrixRtcCallMember.eventType,
    _ownMatrixRtcMembershipStateKey,
    MatrixRtcCallMember(
      application: 'm.call',
      callId: '',
      deviceId: client.deviceID,
      expires: Duration(hours: 4),
      createdAt: DateTime.now(),
      fociPreferred: fociPreferred,
      focusActive: MatrixRtcFocusActive(
        focusSelection: 'oldest_membership',
        type: 'livekit',
      ),
      callIntent: intent.name,
      membershipId: '${client.userID}:${client.deviceID}',
      scope: 'm.room',
    ).toJson(),
  );

  bool participantRaisedHandInMatrixRtcCall(
    String matrixId,
    Timeline timeline,
  ) {
    final stateEvent =
        states[MatrixRtcCallMember.eventType]?.entries
                .lastWhereOrNull(
                  (entry) =>
                      entry.key.startsWith('_${matrixId}_') &&
                      entry.key.endsWith('_m.call'),
                )
                ?.value
            as Event?;
    if (stateEvent == null) return false;
    final aggregatedEvents = timeline
        .aggregatedEvents[stateEvent.eventId]?['m.annotation']
        ?.where(
          (event) =>
              event.senderId == matrixId &&
              event.content
                      .tryGetMap<String, Object?>('m.relates_to')
                      ?.tryGet<String>('key') ==
                  '🖐️',
        );
    if (aggregatedEvents == null || aggregatedEvents.isEmpty) return false;

    return true;
  }

  Future<String?> raiseHandInMatrixRtcCall() async {
    final ownMemberStateEvent =
        states[MatrixRtcCallMember.eventType]?[_ownMatrixRtcMembershipStateKey]
            as Event?;
    if (ownMemberStateEvent == null) return null;
    return await sendReaction(ownMemberStateEvent.eventId, '🖐️');
  }

  Future<String?> lowerHandInMatrixRtcCall(Timeline timeline) async {
    final ownMemberStateEvent =
        states[MatrixRtcCallMember.eventType]?[_ownMatrixRtcMembershipStateKey]
            as Event?;
    if (ownMemberStateEvent == null) return null;
    final reaction = timeline.events.firstWhereOrNull(
      (event) =>
          event.type == EventTypes.Reaction &&
          event.relationshipEventId == ownMemberStateEvent.eventId &&
          event.senderId == client.userID &&
          event.status.isSent &&
          event.content
                  .tryGetMap<String, Object?>('m.relates_to')
                  ?.tryGet<String>('key') ==
              '🖐️',
    );
    if (reaction == null) {
      throw Exception('Hand raise reaction event not found!');
    }
    return await reaction.redactEvent();
  }

  Future<void> shareMatrixRtcCallKey({
    required Uint8List key,
    required int index,
    required String memberId,
    required List<DeviceKeys> deviceKeys,
  }) async {
    if (deviceKeys.isEmpty) {
      Logs().d('No devices to share call keys with');
      return;
    }
    Logs().d(
      'Share call keys with',
      deviceKeys.map((key) => '${key.userId}:${key.deviceId}'),
    );

    await client.sendToDeviceEncrypted(
      deviceKeys,
      CallKeysEventContent.eventType,
      CallKeysEventContent(
        keys: CallKeysEntry(index: index, key: base64Encode(key)),
        member: CallKeysMember(id: memberId, claimedDeviceId: client.deviceID!),
        roomId: id,
        sentTs: DateTime.now().millisecondsSinceEpoch,
        session: CallKeysSession(
          application: 'm.call',
          callId: '',
          scope: 'm.room',
        ),
      ).toJson(),
    );
  }

  Future<MatrixRtcCredentials> joinMatrixRtcCall({
    MatrixRtcCallIntent intent = MatrixRtcCallIntent.video,
  }) async {
    await postLoad();
    if (ownMatrixRtcMembership != null) {
      Logs().w(
        'User has already an active rtc membership state in this room. Resetting it now...',
      );
    }
    Logs().d('[Join MatrixRtc Call] (1/5) Get LiveKit Backend Urls...');
    final trustedUrls = await client.getLiveKitServiceUrls();
    final memberUrls = getActiveMatrixRtcMembers().expand(
      (member) => member.fociPreferred
          .where((focus) => focus.type == 'livekit')
          .map((focus) => focus.livekitServiceUrl),
    );
    final urls = prioritizeTrustedLiveKitServiceUrls(memberUrls, trustedUrls);
    if (urls.isEmpty) {
      throw Exception('This server does not support livekit calls!');
    }

    Logs().d(
      '[Join MatrixRtc Call] (2/5) Set "${MatrixRtcCallMember.eventType}" State event...',
    );
    await setMatrixRtcMembershipState(
      urls
          .map(
            (url) => MatrixRtcFocusPreferred(
              type: 'livekit',
              livekitServiceUrl: url.toString(),
              livekitAlias: id,
            ),
          )
          .toList(),
      intent: intent,
    );

    final dmUserId = directChatMatrixID;
    if (dmUserId != null) {
      await sendRtcNotification(type: .ring, userIds: [dmUserId]);
    } else {
      await sendRtcNotification(type: .notification, mentionRoom: true);
    }

    Logs().v('[Join MatrixRtc Call] (3/5) Request OpenId Token...');
    final openIdCredentials = await client.requestOpenIdToken(
      client.userID!,
      {},
    );

    for (final url in urls) {
      try {
        Logs().d(
          '[Join MatrixRtc Call] (4/5) Try authenticate to LiveKit instance $url...',
        );
        final request = http.Request('POST', liveKitCredentialsEndpoint(url))
          ..followRedirects = false
          ..maxRedirects = 0
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode({
            'room': id,
            'openid_token': openIdCredentials.toJson(),
            'device_id': client.deviceID,
          });
        final response = await http.Response.fromStream(
          await client.httpClient.send(request),
        );
        if (response.statusCode != 200) {
          throw Exception(response.reasonPhrase ?? response.body);
        }
        final json =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, Object?>;
        return MatrixRtcCredentials.fromJson(json);
      } catch (e) {
        Logs().v(
          '[Join MatrixRtc Call] (4/4) Unable to authenticate to $url',
          e,
        );
      }
    }
    throw Exception(
      'Unable to authenticate to any of the visible LiveKit instances!',
    );
  }

  Future<void> leaveMatrixRtcCall() async {
    await client.setRoomStateWithKey(
      id,
      MatrixRtcCallMember.eventType,
      _ownMatrixRtcMembershipStateKey,
      {},
    );
  }
}

class MatrixRtcCredentials {
  final String url, jwt;
  const MatrixRtcCredentials({required this.url, required this.jwt});
  factory MatrixRtcCredentials.fromJson(Map<String, Object?> json) =>
      MatrixRtcCredentials(
        url: json['url'] as String,
        jwt: json['jwt'] as String,
      );
}

enum MatrixRtcCallIntent { audio, video }
