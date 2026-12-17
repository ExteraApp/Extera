// SPDX-FileCopyrightText: 2026-Present Contributors to Extera
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:extera_next/utils/matrix_live_kit_calls/livekit_service_url.dart';
import 'package:extera_next/utils/matrix_live_kit_calls/matrix_live_kit_call_member.dart';

/// LiveKit services advertised by other active members that the local client
/// should subscribe to without publishing there.
///
/// The local homeserver's trusted service stays the only publisher target. A
/// remote service is only used for a subscribe-only connection, deduplicated
/// against the local publisher URLs and validated as a public HTTPS endpoint.
List<Uri> selectLiveKitSubscriberUrls({
  required Iterable<MatrixRtcCallMember> members,
  required Iterable<Uri> localUrls,
}) {
  final localKeys = localUrls
      .map(normalizeLiveKitServiceUrl)
      .whereType<Uri>()
      .map((url) => url.toString())
      .toSet();
  final result = <Uri>[];
  final seen = <String>{};

  for (final member in members) {
    for (final focus in member.fociPreferred) {
      if (focus.type != 'livekit') continue;
      final url = normalizeRemoteLiveKitServiceUrl(focus.livekitServiceUrl);
      if (url == null) continue;
      final key = url.toString();
      if (localKeys.contains(key) || !seen.add(key)) continue;
      result.add(url);
    }
  }
  return result;
}

/// MatrixRTC slot identifier for [membership], matching the `m.call#` form
/// used by the LiveKit JWT service.
String liveKitSlotId(MatrixRtcCallMember? membership) {
  final application = membership?.application ?? 'm.call';
  final callId = membership?.callId ?? '';
  return '$application#$callId';
}
