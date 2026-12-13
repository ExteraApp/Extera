import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter_linkify/flutter_linkify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'package:extera_next/config/app_config.dart';
import 'package:extera_next/config/app_settings.dart';
import 'package:extera_next/config/themes.dart';
import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/pages/chat/chat.dart';
import 'package:extera_next/pages/chat/chat_app_bar_list_tile.dart';
import 'package:extera_next/pages/chat/chat_app_bar_title.dart';
import 'package:extera_next/pages/chat/chat_event_list.dart';
import 'package:extera_next/pages/chat/encryption_button.dart';
import 'package:extera_next/pages/chat/pinned_events.dart';
import 'package:extera_next/pages/chat/reply_display.dart';
import 'package:extera_next/pages/dialer/back_to_livekit_call_button.dart';
import 'package:extera_next/pages/dialer/livekit_call_manager.dart';
import 'package:extera_next/utils/date_time_extension.dart';
import 'package:extera_next/utils/matrix_live_kit_calls/matrix_live_kit_call.dart';
import 'package:extera_next/utils/membership_extension.dart';
import 'package:extera_next/utils/stream_extension.dart';
import 'package:extera_next/utils/url_launcher.dart';
import 'package:extera_next/widgets/avatar.dart';
import 'package:extera_next/widgets/chat_settings_popup_menu.dart';
import 'package:extera_next/widgets/matrix.dart';
import 'package:extera_next/widgets/mini_audio_player.dart';
import 'package:extera_next/widgets/unread_rooms_badge.dart';
import 'chat_emoji_picker.dart';
import 'chat_input_row.dart';

enum _EventContextAction {
  info,
  recover,
  report,
  endPoll,
  copyLink,
  readReceipts,
}

class ChatView extends StatefulWidget {
  final ChatController controller;

  const ChatView(this.controller, {super.key});

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  // A shorthand so we don’t have to write `widget.controller` everywhere.
  ChatController get controller => widget.controller;
  int callMembers = 0;

  StreamSubscription? stateUpdateSubscription;

  @override
  void initState() {
    super.initState();
    callMembers = controller.room.getActiveMatrixRtcMembers().length;
    stateUpdateSubscription = controller.room.client.onRoomState.stream
        .where(
          (update) =>
              update.roomId == controller.roomId &&
              update.state.type == 'org.matrix.msc3401.call.member',
        )
        .rateLimit(const Duration(seconds: 1))
        .listen(stateUpdated);
  }

  @override
  void dispose() {
    super.dispose();
    stateUpdateSubscription?.cancel();
  }

  void stateUpdated(_) {
    setState(() {
      callMembers = controller.room.getActiveMatrixRtcMembers().length;
    });
  }

  List<Widget> _appBarActions(BuildContext context) {
    if (controller.selectMode) {
      return [
        if (controller.canEditSelectedEvents)
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: L10n.of(context).edit,
            onPressed: controller.editSelectedEventAction,
          ),
        IconButton(
          icon: const Icon(Icons.copy_outlined),
          tooltip: L10n.of(context).copy,
          onPressed: controller.copyEventsAction,
        ),
        if (controller.selectedEvents.length > 1)
          IconButton(
            icon: const Icon(Icons.link),
            tooltip: L10n.of(context).copyLink,
            onPressed: controller.copyLinkAction,
          ),
        if (controller.canSaveSelectedEvent)
          Builder(
            builder: (context) => IconButton(
              icon: const Icon(Icons.download),
              tooltip: L10n.of(context).downloadFile,
              onPressed: () => controller.saveSelectedEvent(context),
            ),
          ),
        if (controller.canPinSelectedEvents)
          IconButton(
            icon: const Icon(Icons.push_pin_outlined),
            onPressed: controller.pinEvent,
            tooltip: L10n.of(context).pinMessage,
          ),
        if (controller.canRedactSelectedEvents)
          IconButton(
            icon: const Icon(Icons.delete_outlined),
            tooltip: L10n.of(context).redactMessage,
            onPressed: controller.redactEventsAction,
          ),
        if (controller.selectedEvents.length == 1)
          PopupMenuButton<_EventContextAction>(
            onSelected: (action) {
              switch (action) {
                case _EventContextAction.info:
                  controller.showEventInfo();
                  controller.clearSelectedEvents();
                  break;
                case _EventContextAction.report:
                  controller.reportEventAction();
                  break;
                case _EventContextAction.recover:
                  controller.recoverEventAction();
                  break;
                case _EventContextAction.copyLink:
                  controller.copyLinkAction();
                  break;
                case _EventContextAction.endPoll:
                  controller.endPollAction();
                  break;
                case _EventContextAction.readReceipts:
                  controller.showReadReceipts();
                  break;
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _EventContextAction.info,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.info_outlined),
                    SizedBox(width: 12),
                    Text(L10n.of(context).messageInfo),
                  ],
                ),
              ),
              PopupMenuItem(
                value: _EventContextAction.readReceipts,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.done_all),
                    SizedBox(width: 12),
                    Text(L10n.of(context).readReceipts),
                  ],
                ),
              ),
              PopupMenuItem(
                value: _EventContextAction.copyLink,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.link),
                    SizedBox(width: 12),
                    Text(L10n.of(context).copyLink),
                  ],
                ),
              ),
            ],
          ),
      ];
    } else if (!controller.room.isArchived) {
      return [
        if (AppSettings.experimentalLiveKit.value)
          if (callMembers > 0)
            FilledButton.tonal(
              onPressed: () => controller.onLiveKitCallButtonTap(),
              child: Row(
                mainAxisSize: .min,
                spacing: 2,
                children: [
                  const Icon(Icons.call_outlined),
                  Text(callMembers.toString()),
                ],
              ),
            )
          else
            IconButton(
              onPressed: () => controller.onLiveKitCallButtonTap(),
              icon: const Icon(Icons.call_outlined),
              tooltip: L10n.of(context).placeCall,
            ),
        EncryptionButton(controller.room),
        ChatSettingsPopupMenu(controller.room, true),
      ];
    }
    return [];
  }

  Widget _buildInviteView(BuildContext context) {
    final theme = Theme.of(context);
    final room = controller.room;
    final membershipEvent = room.getState(
      EventTypes.RoomMember,
      room.client.userID!,
    );
    final topic = room.topic;
    final reason = membershipEvent?.content.tryGet<String>('reason');
    final displayName = room.getLocalizedDisplayname();

    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.of(context).newInvitation),
        automaticallyImplyLeading: false,
        leading: FluffyThemes.isColumnMode(context)
            ? null
            : const Center(child: BackButton()),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 32),
                Avatar(
                  mxContent: AppSettings.hideAvatarsInInvites.value
                      ? null
                      : room.avatar,
                  name: displayName,
                  size: 96,
                  client: room.client,
                ),
                const SizedBox(height: 24),
                Text(
                  displayName,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                if (membershipEvent != null)
                  Text(
                    L10n.of(context).youInvitedBy(membershipEvent.senderId),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  )
                else if (room.directChatMatrixID != null)
                  Text(
                    L10n.of(context).newChatRequest,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  )
                else
                  Text(
                    L10n.of(context).inviteGroupChat,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                if (reason != null && reason.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Card.outlined(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.format_quote_outlined,
                            color: theme.colorScheme.onSurfaceVariant,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  L10n.of(context).reason,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(reason, style: theme.textTheme.bodyMedium),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (topic.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Card.outlined(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            L10n.of(context).chatDescription,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          SelectableLinkify(
                            text: topic,
                            options: const LinkifyOptions(humanize: false),
                            linkStyle: TextStyle(
                              color: theme.colorScheme.primary,
                              decorationColor: theme.colorScheme.primary,
                            ),
                            style: theme.textTheme.bodyMedium,
                            onOpen: (url) =>
                                UrlLauncher(context, url.url).launchUrl(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => controller.acceptInvite(),
                    icon: const Icon(Icons.check_circle_outline),
                    label: Text(L10n.of(context).accept),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () => controller.declineInvite(),
                    icon: const Icon(Icons.cancel_outlined),
                    label: Text(L10n.of(context).decline),
                    style: FilledButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                      backgroundColor: theme.colorScheme.errorContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => controller.ignoreInvite(),
                    icon: const Icon(Icons.block_outlined),
                    label: Text(L10n.of(context).block),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                      side: BorderSide(color: theme.colorScheme.error),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24.0),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double? screenWidth;
  double? screenHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Invite view?
    if (controller.room.membership == .invite) {
      return _buildInviteView(context);
    }

    final bottomSheetPadding = FluffyThemes.isColumnMode(context) ? 16.0 : 8.0;
    final scrollUpBannerEventId = controller.scrollUpBannerEventId;

    final wallpaperPath = AppSettings.wallpaperPath.value;

    final floatingInputBar = AppSettings.floatingInputBar.value;

    if (screenWidth == null || screenHeight == null) {
      final view = View.of(context);
      screenWidth ??= view.physicalSize.width / view.devicePixelRatio;
      screenHeight ??= view.physicalSize.height / view.devicePixelRatio;
    }

    return PopScope(
      canPop: controller.selectedEvents.isEmpty && !controller.showEmojiPicker,
      onPopInvokedWithResult: (pop, _) async {
        if (pop) return;
        if (controller.selectedEvents.isNotEmpty) {
          controller.clearSelectedEvents();
        } else if (controller.showEmojiPicker) {
          controller.emojiPickerAction();
        }
      },
      child: FutureBuilder(
        future: controller.loadTimelineFuture,
        builder: (BuildContext context, snapshot) {
          var appbarBottomHeight = 0.0;
          if (controller.room.pinnedEventIds.isNotEmpty) {
            appbarBottomHeight += ChatAppBarListTile.fixedHeight;
          }

          return Scaffold(
            extendBodyBehindAppBar: true,
            appBar: AppBar(
              backgroundColor: AppSettings.enableChatFrostedGlass.value
                  ? Colors.transparent
                  : null,
              elevation: AppSettings.enableChatFrostedGlass.value ? 0 : null,
              shape: FluffyThemes.isColumnMode(context)
                  ? Border(
                      bottom: BorderSide(color: theme.dividerColor, width: 1),
                    )
                  : null,
              scrolledUnderElevation: AppSettings.enableChatFrostedGlass.value
                  ? 0
                  : null,
              flexibleSpace: AppSettings.enableChatFrostedGlass.value
                  ? ClipRect(
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                        child: Container(
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface.withAlpha(
                              theme.brightness == Brightness.dark ? 180 : 200,
                            ),
                            border: Border(
                              bottom: BorderSide(
                                color: theme.colorScheme.outlineVariant
                                    .withAlpha(80),
                                width: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  : null,
              actionsIconTheme: IconThemeData(
                color: controller.selectedEvents.isEmpty
                    ? null
                    : theme.colorScheme.tertiary,
              ),
              automaticallyImplyLeading: false,
              centerTitle: AppSettings.enableAppBarCenterTitle.value,
              leading: controller.selectMode
                  ? IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: controller.clearSelectedEvents,
                      tooltip: L10n.of(context).close,
                      color: theme.colorScheme.tertiary,
                    )
                  : FluffyThemes.isColumnMode(context)
                  ? null
                  : StreamBuilder<Object>(
                      stream: Matrix.of(context).client.onSync.stream
                          .where((s) => s.hasRoomUpdate)
                          .rateLimit(const Duration(seconds: 1)),
                      builder: (context, _) => UnreadRoomsBadge(
                        filter: (r) => r.id != controller.roomId,
                        badgePosition: .topEnd(top: 4, end: 8),
                        child: const Center(child: BackButton()),
                      ),
                    ),
              titleSpacing: FluffyThemes.isColumnMode(context) ? 24 : 0,
              title: ChatAppBarTitle(controller),
              actions: _appBarActions(context),
              bottom: PreferredSize(
                preferredSize: Size.fromHeight(appbarBottomHeight),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [PinnedEvents(controller)],
                ),
              ),
            ),
            floatingActionButton: AnimatedBuilder(
              animation: Listenable.merge([
                controller.scrolledUpNotifier,
                controller.floatingDateNotifier,
              ]),
              builder: (context, _) {
                final scrolledUp = controller.scrolledUpNotifier.value;
                final show =
                    (scrolledUp ||
                        controller.timeline?.allowNewEvent == false ||
                        controller.eventsToScrollBackTo.isNotEmpty) &&
                    controller.selectedEvents.isEmpty;
                if (!show) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 56.0),
                  child: FloatingActionButton(
                    onPressed: controller.scrollDown,
                    heroTag: null,
                    mini: true,
                    backgroundColor: theme.colorScheme.surface,
                    foregroundColor: theme.colorScheme.onSurface,
                    child: const Icon(Icons.arrow_downward_outlined),
                  ),
                );
              },
            ),
            body: DropTarget(
              onDragDone: controller.onDragDone,
              onDragEntered: controller.onDragEntered,
              onDragExited: controller.onDragExited,
              child: Stack(
                children: <Widget>[
                  if (wallpaperPath.isNotEmpty)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black,
                        child: ClipRect(
                          child: OverflowBox(
                            alignment: Alignment.topCenter,
                            maxHeight: screenHeight,
                            maxWidth: screenWidth,
                            child: Opacity(
                              opacity: AppSettings.wallpaperOpacity.value,
                              child: ImageFiltered(
                                imageFilter: ui.ImageFilter.blur(
                                  sigmaX: AppSettings.wallpaperBlur.value,
                                  sigmaY: AppSettings.wallpaperBlur.value,
                                ),
                                child: Image.file(
                                  File(wallpaperPath),
                                  fit: BoxFit.cover,
                                  height: screenHeight,
                                  width: screenWidth,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: controller.clearSingleSelectedEvent,
                      child: ChatEventList(
                        controller: controller,
                        showThreadRoots: controller.showThreadRoots,
                      ),
                    ),
                  ),

                  if (floatingInputBar &&
                      controller.room.canSendDefaultMessages &&
                      controller.room.membership == Membership.join)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: IgnorePointer(
                        child: Container(
                          height: 50,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                theme.colorScheme.surface.withValues(alpha: 0),
                                theme.colorScheme.surface.withValues(
                                  alpha: 0.6,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: floatingInputBar ? 8 : 0,
                    child: _MeasureSize(
                      onChange: (size) {
                        final oldHeight = controller.inputBarHeight.value;
                        final newHeight = size.height;
                        if (oldHeight == newHeight) return;
                        controller.inputBarHeight.value =
                            newHeight + (floatingInputBar ? 8 : 0);

                        // Keep the list scrolled to the bottom if we were already
                        // there, otherwise the newly‑added input bar would cover a
                        // message.
                        final sc = controller.scrollController;
                        if (sc.hasClients && sc.offset <= 0.0) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (sc.hasClients) {
                              sc.jumpTo(sc.position.minScrollExtent);
                            }
                          });
                        }
                      },
                      child: Padding(
                        padding: floatingInputBar
                            ? EdgeInsets.symmetric(
                                horizontal: bottomSheetPadding,
                                vertical: bottomSheetPadding / 2,
                              )
                            : EdgeInsets.zero,
                        child: Align(
                          alignment: Alignment.center,
                          child: ConstrainedBox(
                            constraints: AppSettings.floatingInputBar.value
                                ? const BoxConstraints(
                                    maxWidth: FluffyThemes.columnWidth * 2.5,
                                  )
                                : const BoxConstraints(),
                            child: controller.room.isBanned
                                ? SafeArea(
                                    top: false,
                                    child:
                                        floatingInputBar &&
                                            AppSettings
                                                .enableChatFrostedGlass
                                                .value
                                        ? _FloatingInputShell(
                                            borderRadius: BorderRadius.circular(
                                              28,
                                            ),
                                            child: Padding(
                                              padding: const .symmetric(horizontal: 16.0, vertical: 12.0),
                                              child: Row(
                                              spacing: 12,
                                              children: [
                                                Icon(
                                                  Icons.block_outlined,
                                                  color:
                                                      theme.colorScheme.error,
                                                ),
                                                Expanded(
                                                  child: Text(
                                                    L10n.of(
                                                      context,
                                                    ).youHaveBeenBannedFromThisChat,
                                                  ),
                                                ),
                                                TextButton(
                                                  onPressed: controller
                                                      .forgetChatAction,
                                                  child: Text(
                                                    L10n.of(context).forgetChat,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            ),
                                          )
                                        : Padding(
                                          padding: const .symmetric(horizontal: 16.0, vertical: 12.0),
                                          child: Row(
                                            spacing: 12,
                                            children: [
                                              Icon(
                                                Icons.block_outlined,
                                                color: theme.colorScheme.error,
                                              ),
                                              Expanded(
                                                child: Text(
                                                  L10n.of(
                                                    context,
                                                  ).youHaveBeenBannedFromThisChat,
                                                ),
                                              ),
                                              TextButton(
                                                onPressed:
                                                    controller.forgetChatAction,
                                                child: Text(
                                                  L10n.of(context).forgetChat,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                  )
                                : controller.room.isExtinct &&
                                      !AppSettings.alwaysShowInputBar.value
                                ? SafeArea(
                                    top: false,
                                    child:
                                        floatingInputBar &&
                                            AppSettings
                                                .enableChatFrostedGlass
                                                .value
                                        ? _FloatingInputShell(
                                            borderRadius: BorderRadius.circular(
                                              28,
                                            ),
                                            child: ElevatedButton.icon(
                                              icon: const Icon(
                                                Icons.chevron_right,
                                              ),
                                              label: Text(
                                                L10n.of(context).enterNewChat,
                                              ),
                                              onPressed:
                                                  controller.goToNewRoomAction,
                                            ),
                                          )
                                        : ElevatedButton.icon(
                                            icon: const Icon(
                                              Icons.chevron_right,
                                            ),
                                            label: Text(
                                              L10n.of(context).enterNewChat,
                                            ),
                                            onPressed:
                                                controller.goToNewRoomAction,
                                          ),
                                  )
                                : (controller.room.canSendDefaultMessages &&
                                          controller.room.membership ==
                                              .join) ||
                                      AppSettings.alwaysShowInputBar.value
                                ? (() {
                                    final inputChild =
                                        controller.room.isAbandonedDMRoom &&
                                            !AppSettings
                                                .alwaysShowInputBar
                                                .value
                                        ? Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceEvenly,
                                            children: [
                                              TextButton.icon(
                                                style: TextButton.styleFrom(
                                                  padding: const EdgeInsets.all(
                                                    16,
                                                  ),
                                                  foregroundColor:
                                                      theme.colorScheme.error,
                                                ),
                                                icon: const Icon(
                                                  Icons.archive_outlined,
                                                ),
                                                onPressed: controller.leaveChat,
                                                label: Text(
                                                  L10n.of(context).leave,
                                                ),
                                              ),
                                              TextButton.icon(
                                                style: TextButton.styleFrom(
                                                  padding: const EdgeInsets.all(
                                                    16,
                                                  ),
                                                ),
                                                icon: const Icon(
                                                  Icons.forum_outlined,
                                                ),
                                                onPressed:
                                                    controller.recreateChat,
                                                label: Text(
                                                  L10n.of(context).reopenChat,
                                                ),
                                              ),
                                            ],
                                          )
                                        : Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              ReplyDisplay(controller),
                                              ChatInputRow(controller),
                                              ChatEmojiPicker(controller),
                                            ],
                                          );
                                    if (!floatingInputBar) {
                                      return AppSettings
                                              .enableChatFrostedGlass
                                              .value
                                          ? _FloatingInputShell(
                                              borderRadius: BorderRadius.zero,
                                              child: SafeArea(
                                                top: false,
                                                child: inputChild,
                                              ),
                                            )
                                          : Material(
                                              clipBehavior: Clip.hardEdge,
                                              color: theme
                                                  .colorScheme
                                                  .surfaceContainerHigh,
                                              shape: Border(
                                                top: BorderSide(
                                                  color: theme.dividerColor,
                                                ),
                                              ),
                                              child: SafeArea(
                                                top: false,
                                                child: inputChild,
                                              ),
                                            );
                                    }
                                    return AppSettings
                                            .enableChatFrostedGlass
                                            .value
                                        ? SafeArea(
                                            top: false,
                                            child: _FloatingInputShell(
                                              borderRadius:
                                                  BorderRadius.circular(28),
                                              child: inputChild,
                                            ),
                                          )
                                        : SafeArea(
                                            top: false,
                                            child: Material(
                                              clipBehavior: Clip.hardEdge,
                                              color: theme
                                                  .colorScheme
                                                  .surfaceContainerHigh,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(24),
                                                side: BorderSide(
                                                  color: theme.dividerColor,
                                                ),
                                              ),
                                              child: inputChild,
                                            ),
                                          );
                                  })()
                                : const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  ),

                  if (controller.dragging)
                    Container(
                      color: theme.scaffoldBackgroundColor.withAlpha(230),
                      alignment: Alignment.center,
                      child: const Icon(Icons.upload_outlined, size: 100),
                    ),

                  Positioned(
                    top:
                        MediaQuery.of(context).padding.top +
                        (AppBarTheme.of(context).toolbarHeight ??
                            kToolbarHeight) +
                        appbarBottomHeight +
                        8,
                    left: 0,
                    right: 0,
                    child: Align(
                      alignment: Alignment.center,
                      child: ValueListenableBuilder<DateTime?>(
                        valueListenable: controller.floatingDateNotifier,
                        builder: (context, date, _) => AnimatedSwitcher(
                          duration: FluffyThemes.animationDuration,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: SlideTransition(
                                  position:
                                      Tween<Offset>(
                                        begin: const Offset(0, -0.5),
                                        end: Offset.zero,
                                      ).animate(
                                        CurvedAnimation(
                                          parent: animation,
                                          curve: Curves.easeOutCubic,
                                        ),
                                      ),
                                  child: child,
                                ),
                              ),
                          child: date == null
                              ? const SizedBox.shrink()
                              : _FloatingDateChip(
                                  key: ValueKey(
                                    date.localizedMonthDay(context),
                                  ),
                                  date: date,
                                ),
                        ),
                      ),
                    ),
                  ),

                  Positioned(
                    top:
                        MediaQuery.of(context).padding.top +
                        (AppBarTheme.of(context).toolbarHeight ??
                            kToolbarHeight) +
                        appbarBottomHeight +
                        6,
                    left: 0,
                    right: 0,
                    child: Align(
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!FluffyThemes.isColumnMode(context))
                            ValueListenableBuilder<String?>(
                              valueListenable:
                                  LiveKitCallManager().currentCallRoomId,
                              builder: (context, roomId, _) {
                                if (roomId == null) {
                                  return const SizedBox.shrink();
                                }
                                return BackToLiveKitCallButton(roomId: roomId);
                              },
                            ),
                          const MiniAudioPlayer(),
                          if (scrollUpBannerEventId != null)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FilledButton(
                                  onPressed: () {
                                    controller.scrollToEventId(
                                      scrollUpBannerEventId,
                                      null,
                                    );
                                    controller.discardScrollUpBannerEventId();
                                  },
                                  style: FilledButton.styleFrom(
                                    shadowColor: Colors.black,
                                    elevation: 4,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(Icons.arrow_upward),
                                      SizedBox(width: 18),
                                      Text(
                                        L10n.of(context).jumpToLastReadMessage,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _FloatingDateChip extends StatelessWidget {
  final DateTime date;
  const _FloatingDateChip({super.key, required this.date});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      borderRadius: BorderRadius.circular(AppConfig.borderRadius * 2),
      color: theme.colorScheme.surface.withAlpha(180),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 4.0),
        child: Text(
          date.localizedMonthDay(context),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.secondary,
          ),
        ),
      ),
    );
  }
}

class _FloatingInputShell extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  const _FloatingInputShell({required this.child, required this.borderRadius});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PhysicalModel(
      color: Colors.transparent,
      borderRadius: borderRadius,
      clipBehavior: Clip.hardEdge,
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              color: theme.colorScheme.surfaceContainerHigh.withAlpha(
                theme.brightness == Brightness.dark ? 160 : 190,
              ),
              border: Border.all(
                color: theme.colorScheme.outlineVariant.withAlpha(60),
                width: 0.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(
                    theme.brightness == Brightness.dark ? 60 : 20,
                  ),
                  blurRadius: 24,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _MeasureSize extends SingleChildRenderObjectWidget {
  final ValueChanged<Size> onChange;

  const _MeasureSize({required this.onChange, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _MeasureSizeRenderObject(onChange);

  @override
  void updateRenderObject(
    BuildContext context,
    _MeasureSizeRenderObject renderObject,
  ) {
    renderObject.onChange = onChange;
  }
}

class _MeasureSizeRenderObject extends RenderProxyBox {
  ValueChanged<Size> onChange;
  Size? _oldSize;

  _MeasureSizeRenderObject(this.onChange);

  @override
  void performLayout() {
    super.performLayout();
    final newSize = size;
    if (newSize != _oldSize) {
      _oldSize = newSize;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        onChange(newSize);
      });
    }
  }
}
