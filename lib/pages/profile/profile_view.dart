import 'dart:async';

import 'package:flutter/services.dart';

import 'package:flutter_linkify/flutter_linkify.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:timezone/timezone.dart' as tz;

import 'package:extera_next/config/app_config.dart';
import 'package:extera_next/config/app_settings.dart';
import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/pages/chat_list/chat_list_item.dart';
import 'package:extera_next/pages/profile/profile.dart';
import 'package:extera_next/utils/date_time_extension.dart';
import 'package:extera_next/utils/matrix_sdk_extensions/msc4584_soft_ignore.dart';
import 'package:extera_next/utils/platform_infos.dart';
import 'package:extera_next/utils/stream_extension.dart';
import 'package:extera_next/utils/url_launcher.dart';
import 'package:extera_next/widgets/avatar.dart';
import 'package:extera_next/widgets/future_loading_dialog.dart';
import 'package:extera_next/widgets/layouts/max_width_body.dart';
import 'package:extera_next/widgets/list_divider.dart';
import 'package:extera_next/widgets/matrix.dart';
import 'package:extera_next/widgets/mxc_image.dart';
import 'package:extera_next/widgets/mxc_image_viewer.dart';
import 'package:extera_next/widgets/presence_builder.dart';
import 'package:extera_next/widgets/profile_bio_content.dart';
import 'package:extera_next/widgets/rich_presence_card.dart';

class ProfileView extends StatelessWidget {
  final ProfileController controller;

  const ProfileView(this.controller, {super.key});

  Widget _buildActionButton({
    required BuildContext context,
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    bool destructive = false,
  }) {
    var style = ElevatedButton.styleFrom(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConfig.borderRadius - 4),
      ),
      padding: const EdgeInsets.symmetric(vertical: 12),
    );

    if (destructive) {
      style = style.copyWith(
        backgroundColor: WidgetStateProperty.all(
          Theme.of(context).colorScheme.errorContainer,
        ),
        foregroundColor: WidgetStateProperty.all(
          Theme.of(context).colorScheme.onErrorContainer,
        ),
      );
    }

    return Expanded(
      child: ElevatedButton(
        onPressed: onPressed,
        style: style,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon),
            const SizedBox(height: 4),
            Text(label, textScaler: const TextScaler.linear(0.8)),
          ],
        ),
      ),
    );
  }

  Widget _buildMutualChatList({
    required BuildContext context,
    required String userId,
  }) {
    final client = Matrix.of(context).client;

    return StreamBuilder(
      key: ValueKey(userId),
      stream: client.onSync.stream
          .where((s) => s.hasRoomUpdate)
          .rateLimit(const Duration(seconds: 1)),
      builder: (context, _) {
        return ListView.builder(
          physics: const NeverScrollableScrollPhysics(),
          scrollDirection: Axis.vertical,
          shrinkWrap: true,
          itemCount: controller.mutualRooms.length,
          itemBuilder: (BuildContext context, int i) {
            final room = controller.mutualRooms[i];
            return ChatListItem(
              room,
              key: Key('mutual_chat_list_item_${room.id}'),
              // filter: filter,
              onTap: () => controller.onChatTap(room),
            );
          },
        );
      },
    );
  }

  Widget _buildBannerPlaceholder(BuildContext context) {
    return Container(
      height: 120,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConfig.borderRadius),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = controller.widget.profile;
    final client = Matrix.of(context).client;
    final useSoftIgnores = AppSettings.useSoftIgnores.value;
    final isSoftIgnored = client.softIgnoredUsers.contains(profile.userId);
    final borderRadius = BorderRadius.circular(AppConfig.borderRadius);
    final displayname =
        profile.displayName ??
        profile.userId.localpart ??
        L10n.of(context).user;
    final theme = Theme.of(context);
    final isProfileRestricted = controller.isProfileRestricted;
    final avatar = isProfileRestricted ? null : profile.avatarUrl;
    final bio = isProfileRestricted ? null : controller.bio;
    final bannerUrl = isProfileRestricted ? null : controller.bannerUrl;

    return Scaffold(
      appBar: AppBar(
        leading: Center(
          child: BackButton(onPressed: Navigator.of(context).pop),
        ),
        title: Text(displayname),
      ),
      body: MaxWidthBody(
        withoutVerticalPadding: true,
        withoutVisibleBorder: true,
        child: Column(
          mainAxisSize: MainAxisSize.max,
          children: [
            Padding(
              padding: const .all(8),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Banner image (background layer) - fills entire Stack height
                  if (bannerUrl != null)
                    Positioned.fill(
                      child: MxcImage(
                        uri: bannerUrl,
                        fit: BoxFit.cover,
                        isThumbnail: false,
                        borderRadius: BorderRadius.circular(
                          AppConfig.borderRadius,
                        ),
                        placeholder: _buildBannerPlaceholder,
                      ),
                    )
                  else
                    Positioned.fill(child: _buildBannerPlaceholder(context)),

                  Padding(
                    padding: const .all(8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PresenceBuilder(
                          userId: profile.userId,
                          client: Matrix.of(context).client,
                          builder: (context, presence) {
                            if (presence == null) {
                              return const SizedBox.shrink();
                            }
                            final statusMsg = presence.statusMsg;
                            final lastActiveTimestamp =
                                presence.lastActiveTimestamp;
                            final presenceText =
                                presence.currentlyActive == true
                                ? L10n.of(context).currentlyActive
                                : lastActiveTimestamp != null
                                ? L10n.of(context).lastActiveAgo(
                                    lastActiveTimestamp.localizedTimeShort(
                                      context,
                                    ),
                                  )
                                : null;
                            return SingleChildScrollView(
                              child: Column(
                                spacing: 4,
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Center(
                                    child: Avatar(
                                      mxContent: avatar,
                                      name: displayname,
                                      size: Avatar.defaultSize * 2,
                                      onTap: avatar != null
                                          ? () => showDialog(
                                              context: context,
                                              useRootNavigator: false,
                                              builder: (_) =>
                                                  MxcImageViewer(avatar),
                                            )
                                          : null,
                                    ),
                                  ),
                                  Center(
                                    child: Material(
                                      color: bannerUrl != null
                                          ? theme.colorScheme.surface.withAlpha(
                                              127,
                                            )
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(24),
                                      clipBehavior: Clip.hardEdge,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 4,
                                        ),
                                        child: Text(
                                          displayname,
                                          textAlign: TextAlign.center,
                                          textScaler: const TextScaler.linear(
                                            1.67,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (presenceText != null)
                                    Center(
                                      child: Material(
                                        color: bannerUrl != null
                                            ? theme.colorScheme.surface
                                                  .withAlpha(127)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(24),
                                        clipBehavior: Clip.hardEdge,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 2,
                                          ),
                                          child: Text(
                                            presenceText,
                                            style: const TextStyle(
                                              fontSize: 10,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (statusMsg != null)
                                    Center(
                                      child: Material(
                                        color: bannerUrl != null
                                            ? theme.colorScheme.surface
                                                  .withAlpha(127)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(24),
                                        clipBehavior: Clip.hardEdge,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 2,
                                          ),
                                          child: SelectableLinkify(
                                            text: statusMsg,
                                            textScaleFactor:
                                                MediaQuery.textScalerOf(
                                                  context,
                                                ).scale(1),
                                            textAlign: TextAlign.center,
                                            options: const LinkifyOptions(
                                              humanize: false,
                                            ),
                                            style: Theme.of(
                                              context,
                                            ).textTheme.bodyMedium,
                                            linkStyle: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                  color: Theme.of(
                                                    context,
                                                  ).colorScheme.primary,
                                                  decorationColor: Theme.of(
                                                    context,
                                                  ).colorScheme.primary,
                                                ),
                                            onOpen: (url) => UrlLauncher(
                                              context,
                                              url.url,
                                            ).launchUrl(),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            return ConstrainedBox(
                              constraints: constraints,
                              child: Row(
                                mainAxisSize: MainAxisSize.max,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                spacing: 5,
                                children: [
                                  if (client.userID != profile.userId) ...[
                                    _buildActionButton(
                                      context: context,
                                      icon: Icons.chat_bubble_outline,
                                      label: L10n.of(context).chat,
                                      onPressed: () async {
                                        final router = GoRouter.of(context);
                                        final roomIdResult =
                                            await showFutureLoadingDialog(
                                              context: context,
                                              future: () =>
                                                  client.startDirectChat(
                                                    profile.userId,
                                                  ),
                                            );
                                        final roomId = roomIdResult.result;
                                        if (roomId == null) return;
                                        if (context.mounted) {
                                          Navigator.of(context).pop();
                                        }
                                        router.go('/rooms/$roomId');
                                      },
                                    ),
                                    if (controller.showCallButton)
                                      _buildActionButton(
                                        context: context,
                                        icon: Icons.call,
                                        label: L10n.of(context).callAction,
                                        onPressed: () {
                                          controller.onCallTap();
                                        },
                                      ),
                                    if (useSoftIgnores)
                                      _buildActionButton(
                                        context: context,
                                        icon: isSoftIgnored
                                            ? Icons.check_circle_outlined
                                            : Icons.block,
                                        label: isSoftIgnored
                                            ? L10n.of(context).unignoreUser
                                            : L10n.of(context).ignoreUser,
                                        destructive: true,
                                        onPressed: () async {
                                          if (isSoftIgnored) {
                                            await showFutureLoadingDialog(
                                              context: context,
                                              future: () =>
                                                  client.removeSoftIgnoreUser(
                                                    profile.userId,
                                                  ),
                                            );
                                          } else {
                                            await showFutureLoadingDialog(
                                              context: context,
                                              future: () =>
                                                  client.addSoftIgnoreUser(
                                                    profile.userId,
                                                  ),
                                            );
                                          }
                                          if (context.mounted) {
                                            Navigator.of(context).pop();
                                          }
                                        },
                                      )
                                    else
                                      _buildActionButton(
                                        context: context,
                                        icon: Icons.block,
                                        label: L10n.of(context).ignoreUser,
                                        destructive: true,
                                        onPressed: () async {
                                          final router = GoRouter.of(context);
                                          if (context.mounted) {
                                            Navigator.of(context).pop();
                                          }
                                          router.go(
                                            '/rooms/settings/security/ignorelist',
                                            extra: profile.userId,
                                          );
                                        },
                                      ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  Positioned(
                    right: 0,
                    top: 0,
                    child: PopupMenuButton(
                      icon: const Icon(Icons.more_vert),
                      onSelected: (value) {
                        switch (value) {
                          case 'show_profile_source':
                            controller.showProfileData();
                            break;
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'show_profile_source',
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.code),
                              const SizedBox(width: 12),
                              Text(L10n.of(context).showProfileSource),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Padding(
              padding: const .symmetric(horizontal: 8),
              child: Column(
                mainAxisSize: .max,
                children: [
                  if (isProfileRestricted) ...[
                    Material(
                      clipBehavior: .hardEdge,
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: borderRadius,
                      child: ListTile(
                        leading: Icon(
                          Icons.warning_outlined,
                          color: theme.colorScheme.error,
                        ),
                        title: Text(
                          L10n.of(context).profileInfoNotLoaded,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (bio != null) ...[
                    Material(
                      clipBehavior: .hardEdge,
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: borderRadius,
                      child: Column(
                        children: [
                          ListTile(
                            title: Text(
                              L10n.of(context).aboutUser,
                              style: TextStyle(
                                color: theme.colorScheme.secondary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const .fromLTRB(16, 0, 16, 16),
                            child: SizedBox(
                              width: double.infinity,
                              child: ProfileBioContent(bio: bio),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (!isProfileRestricted &&
                      (controller.richPresences?.isNotEmpty ?? false)) ...[
                    RichPresenceContent(presences: controller.richPresences!),
                    const SizedBox(height: 8),
                  ],
                  Material(
                    clipBehavior: .hardEdge,
                    color: theme.colorScheme.surfaceContainerHigh,
                    borderRadius: borderRadius,
                    child: Column(
                      children: [
                        ListTile(
                          leading: CircleAvatar(
                            backgroundColor: theme.colorScheme.primary,
                            child: Icon(
                              Icons.alternate_email,
                              color: theme.colorScheme.onPrimary,
                            ),
                          ),
                          trailing: const Icon(Icons.copy),
                          title: Text(profile.userId),
                          subtitle: Text(L10n.of(context).matrixId),
                          onTap: () {
                            Clipboard.setData(
                              ClipboardData(text: profile.userId),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  L10n.of(context).copiedToClipboard,
                                ),
                              ),
                            );
                          },
                        ),
                        if (controller.tz != null &&
                            controller.tz!.isNotEmpty) ...[
                          const ListDivider(),
                          ListTile(
                            leading: CircleAvatar(
                              backgroundColor: theme.colorScheme.tertiary,
                              child: Icon(
                                Icons.access_time,
                                color: theme.colorScheme.onTertiary,
                              ),
                            ),
                            title: Text(controller.tz!),
                            subtitle: Text(L10n.of(context).timezone),
                            trailing: _TimezoneClock(timezone: controller.tz!),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (profile.userId != client.userID) ...[
                    Material(
                      clipBehavior: .hardEdge,
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: borderRadius,
                      child: Column(
                        children: [
                          ListTile(
                            title: Text(
                              L10n.of(context).userNote,
                              style: TextStyle(
                                color: theme.colorScheme.secondary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const .fromLTRB(16, 0, 16, 16),
                            child: Material(
                              clipBehavior: .hardEdge,
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(12),
                              child: TextField(
                                controller: controller.noteController,
                                spellCheckConfiguration:
                                    PlatformInfos.supportsSpellCheck
                                    ? const SpellCheckConfiguration()
                                    : null,
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(59989),
                                ],
                                keyboardType: .text,
                                maxLines: null,
                                decoration: InputDecoration(
                                  contentPadding: const EdgeInsets.only(
                                    left: 16.0,
                                    right: 16.0,
                                    bottom: 10.0,
                                    top: 10.0,
                                  ),
                                  counter: const SizedBox.shrink(),
                                  hintText: L10n.of(context).userNoteHint,
                                  hintMaxLines: 1,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  filled: false,
                                ),
                                onSubmitted: controller.saveNote,
                                onEditingComplete: () =>
                                    controller.saveNote(null),
                                onTapOutside: (_) => controller.saveNote(null),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (profile.userId != client.userID &&
                      !controller.isQueryingMutualRooms &&
                      controller.mutualRooms.isNotEmpty) ...[
                    Material(
                      clipBehavior: .hardEdge,
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: borderRadius,
                      child: Column(
                        children: [
                          ListTile(
                            title: Text(
                              L10n.of(context).mutualRooms,
                              style: TextStyle(
                                color: theme.colorScheme.secondary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          _buildMutualChatList(
                            context: context,
                            userId: profile.userId,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimezoneClock extends StatefulWidget {
  final String timezone;

  const _TimezoneClock({required this.timezone});

  @override
  State<_TimezoneClock> createState() => _TimezoneClockState();
}

class _TimezoneClockState extends State<_TimezoneClock> {
  Timer? _timer;
  DateTime _now = DateTime.now().toUtc();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      setState(() {
        _now = DateTime.now().toUtc();
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatUtcOffset(Duration offset) {
    final totalMinutes = offset.inMinutes;
    final hours = totalMinutes ~/ 60;
    final minutes = (totalMinutes % 60).abs();
    final sign = hours >= 0 ? '+' : '';
    if (minutes == 0) {
      return 'UTC$sign$hours';
    }
    return 'UTC$sign$hours:${minutes.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final tz.Location location;
    try {
      location = tz.getLocation(widget.timezone);
    } catch (e) {
      Logs().e("Failed to get timezone ${widget.timezone}", e);
      return const SizedBox.shrink();
    }

    final userTime = tz.TZDateTime.from(_now, location);
    final offset = userTime.timeZoneOffset;
    final utcLabel = _formatUtcOffset(offset);

    return Text(
      '${userTime.localizedTimeOfDay(context)} ($utcLabel)',
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}
