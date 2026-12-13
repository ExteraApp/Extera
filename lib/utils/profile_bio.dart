import 'package:html_unescape/html_unescape.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/markdown.dart';

import 'package:extera_next/config/app_config.dart';
import 'package:extera_next/utils/image_packs_extension.dart';

/// A parsed user profile biography (MSC4440 + legacy fields).
class ProfileBio {
  /// Plain text representation, always present.
  final String text;

  /// Optional HTML representation, preferred for rendering when set.
  final String? html;

  const ProfileBio(this.text, {this.html});

  /// Bios longer than this fall back to truncated plain text so that
  /// oversized or malicious biographies cannot lag the UI.
  static const maxDisplayLength = 4096;

  /// Composes the profile values for writing [text]: the MSC4440 extensible
  /// value (used for both m.biography and the unstable field) and the legacy
  /// message-like commet value.
  static ({Map<String, Object?> extensible, Map<String, Object?> commet})
  buildFields(String text, Client client) {
    final html = markdown(
      text,
      getEmotePacks: () =>
          client.getGlobalImagePacksFlat(ImagePackUsage.emoticon),
      convertLinebreaks: client.convertLinebreaksInFormatting,
      enableLatex: client.enableLatexMarkdown,
    );
    // Same test as Room.sendTextEvent: skip the html representation when the
    // unescaped round trip equals the plain body.
    final hasHtml =
        HtmlUnescape().convert(html.replaceAll(RegExp(r'<br />\n?'), '\n')) !=
        text;
    return (
      extensible: {
        'm.text': [
          if (hasHtml) {'body': html, 'mimetype': 'text/html'},
          {'body': text},
        ],
      },
      commet: {
        'body': text,
        if (hasHtml) ...{
          'format': 'org.matrix.custom.html',
          'formatted_body': html,
        },
      },
    );
  }

  static ProfileBio? _parseExtensible(Object? value) {
    // m.biography / gay.fomx.biography: MSC1767 extensible m.text array
    if (value is! Map) return null;
    final mText = value['m.text'];
    if (mText is! List) return null;
    String? plain;
    String? html;
    for (final entry in mText.whereType<Map>()) {
      final body = entry['body'];
      if (body is! String || body.isEmpty) continue;
      if (entry['mimetype'] == 'text/html') {
        html ??= body;
      } else {
        plain ??= body;
      }
    }
    plain ??= html;
    if (plain == null) return null;
    return ProfileBio(plain, html: html);
  }

  static ProfileBio? _parseCommet(Object? value) {
    // chat.commet.profile_bio: content shaped like an m.room.message
    if (value is! Map) return null;
    final body = value['body'];
    if (body is! String || body.isEmpty) return null;
    final html = value['format'] == 'org.matrix.custom.html'
        ? value['formatted_body']
        : null;
    return ProfileBio(body, html: html is String ? html : null);
  }

  static ProfileBio? _parseExtera(Object? value) {
    // xyz.extera.about: plain string
    if (value is! String || value.isEmpty) return null;
    return ProfileBio(value);
  }

  /// Extracts the biography from a profile's additionalProperties,
  /// preferring the standardized MSC4440 field over legacy ones.
  static ProfileBio? fromAdditionalProperties(Map<String, Object?> props) {
    final bio =
        _parseExtensible(props[AppConfig.biographyProfileField]) ??
        _parseExtensible(props[AppConfig.unstableBiographyProfileField]) ??
        _parseCommet(props[AppConfig.commetBioProfileField]) ??
        _parseExtera(props[AppConfig.aboutProfileField]);
    if (bio == null) return null;
    // Never render oversized HTML; fall back to truncated plain text.
    if (bio.html != null && bio.html!.length > maxDisplayLength) {
      return ProfileBio(_truncate(bio.text));
    }
    if (bio.text.length > maxDisplayLength) {
      return ProfileBio(_truncate(bio.text), html: bio.html);
    }
    return bio;
  }

  static String _truncate(String value) => value.length <= maxDisplayLength
      ? value
      : value.substring(0, maxDisplayLength);
}
