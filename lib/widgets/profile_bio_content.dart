import 'package:flutter/services.dart';

import 'package:flutter_linkify/flutter_linkify.dart';
import 'package:material_ui/material_ui.dart';

import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/pages/chat/events/html_message.dart';
import 'package:extera_next/utils/profile_bio.dart';
import 'package:extera_next/utils/url_launcher.dart';

class ProfileBioContent extends StatelessWidget {
  final ProfileBio bio;

  const ProfileBioContent({super.key, required this.bio});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return bio.html != null
        ? HtmlMessage(
            html: bio.html!,
            room: null,
            fontSize: theme.textTheme.bodyLarge?.fontSize ?? 16,
            textColor:
                theme.textTheme.bodyLarge?.color ?? theme.colorScheme.onSurface,
            linkStyle: TextStyle(
              color: theme.colorScheme.primary,
              decoration: TextDecoration.underline,
              decorationColor: theme.colorScheme.primary,
            ),
            onOpen: (element) => UrlLauncher(context, element.url).launchUrl(),
            onCopy: () {
              Clipboard.setData(ClipboardData(text: bio.text));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(L10n.of(context).copiedToClipboard)),
              );
            },
            selectable: true,
          )
        : Linkify(
            text: bio.text,
            textScaleFactor: MediaQuery.textScalerOf(context).scale(1),
            style: const TextStyle(fontSize: 16),
            options: const LinkifyOptions(humanize: false),
            linkStyle: TextStyle(
              color: theme.colorScheme.secondary,
              decoration: TextDecoration.underline,
              decorationColor: theme.colorScheme.secondary,
            ),
            onOpen: (link) =>
                UrlLauncher(context, link.url, link.text).launchUrl(),
          );
  }
}
