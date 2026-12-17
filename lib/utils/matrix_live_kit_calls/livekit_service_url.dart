// SPDX-FileCopyrightText: 2026-Present Contributors to Extera
//
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

Uri? normalizeLiveKitServiceUrl(Object? value) {
  final uri = switch (value) {
    final Uri uri => uri,
    final String stringValue => Uri.tryParse(stringValue),
    _ => null,
  };
  if (uri == null ||
      uri.scheme.toLowerCase() != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }

  final normalizedPath = uri.path.replaceFirst(RegExp(r'/+$'), '');
  return Uri(
    scheme: 'https',
    host: uri.host.toLowerCase(),
    port: uri.hasPort && uri.port != 443 ? uri.port : null,
    path: normalizedPath,
  );
}

List<Uri> normalizeLiveKitServiceUrls(Iterable<Object?> values) {
  final urls = <Uri>[];
  final seen = <String>{};
  for (final value in values) {
    final url = normalizeLiveKitServiceUrl(value);
    if (url != null && seen.add(url.toString())) urls.add(url);
  }
  return urls;
}

List<Uri> prioritizeTrustedLiveKitServiceUrls(
  Iterable<Object?> preferred,
  Iterable<Uri> trusted,
) {
  final trustedUrls = normalizeLiveKitServiceUrls(trusted);
  final trustedByValue = {for (final url in trustedUrls) url.toString(): url};
  final result = <Uri>[];
  final seen = <String>{};

  for (final value in preferred) {
    final preferredUrl = normalizeLiveKitServiceUrl(value);
    final trustedUrl = preferredUrl == null
        ? null
        : trustedByValue[preferredUrl.toString()];
    if (trustedUrl != null && seen.add(trustedUrl.toString())) {
      result.add(trustedUrl);
    }
  }
  for (final url in trustedUrls) {
    if (seen.add(url.toString())) result.add(url);
  }
  return result;
}

Uri liveKitCredentialsEndpoint(Uri serviceUrl) {
  final normalized = normalizeLiveKitServiceUrl(serviceUrl);
  if (normalized == null) {
    throw ArgumentError.value(serviceUrl, 'serviceUrl', 'Invalid LiveKit URL');
  }
  return normalized.replace(path: '${normalized.path}/sfu/get');
}

Uri liveKitSubscriberTokenEndpoint(Uri serviceUrl) {
  final normalized = normalizeLiveKitServiceUrl(serviceUrl);
  if (normalized == null) {
    throw ArgumentError.value(serviceUrl, 'serviceUrl', 'Invalid LiveKit URL');
  }
  return normalized.replace(path: '${normalized.path}/get_token');
}

/// Whether [host] can be reached on the public internet.
///
/// Room membership can advertise arbitrary LiveKit services. Before sending
/// subscriber credentials there, reject loopback, private, link-local,
/// multicast and other special-use addresses so a room cannot turn the client
/// into a local network request primitive.
bool isNonPublicLiveKitHost(String host) {
  var normalized = host.toLowerCase();
  if (normalized.isEmpty) return true;
  if (normalized.startsWith('[') && normalized.endsWith(']')) {
    normalized = normalized.substring(1, normalized.length - 1);
  }
  if (normalized == 'localhost') return true;

  final literal = InternetAddress.tryParse(normalized);
  if (literal != null) return _isNonPublicAddress(literal);

  // Single-label hosts are internal names or numeric IP shorthands such as
  // `2130706433`, which some resolvers map to loopback.
  if (!normalized.contains('.')) return true;

  return normalized.endsWith('.localhost') ||
      normalized.endsWith('.local') ||
      normalized.endsWith('.internal') ||
      normalized.endsWith('.home.arpa');
}

bool _isNonPublicAddress(InternetAddress address) {
  final bytes = address.rawAddress;
  if (bytes.length == 4) return _isNonPublicIpv4(bytes);
  if (bytes.length == 16) {
    final isIpv4Mapped =
        bytes.take(10).every((byte) => byte == 0) &&
        bytes[10] == 0xff &&
        bytes[11] == 0xff;
    if (isIpv4Mapped) return _isNonPublicIpv4(bytes.sublist(12));
    if (bytes.take(15).every((byte) => byte == 0) && bytes[15] <= 1) {
      return true;
    }
    if ((bytes[0] & 0xfe) == 0xfc) return true;
    if (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80) return true;
    return bytes[0] == 0xff;
  }
  return true;
}

bool _isNonPublicIpv4(List<int> bytes) {
  final first = bytes[0];
  final second = bytes[1];
  if (first == 0 || first == 10 || first == 127) return true;
  if (first == 100 && second >= 64 && second <= 127) return true;
  if (first == 169 && second == 254) return true;
  if (first == 172 && second >= 16 && second <= 31) return true;
  if (first == 192 && second == 168) return true;
  if (first == 192 && second == 0) return true;
  if (first == 198 && (second == 18 || second == 19)) return true;
  return first >= 224;
}

Uri? normalizeRemoteLiveKitServiceUrl(Object? value) {
  final url = normalizeLiveKitServiceUrl(value);
  if (url == null || isNonPublicLiveKitHost(url.host)) return null;
  return url;
}
