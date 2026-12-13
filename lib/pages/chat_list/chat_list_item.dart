import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'package:extera_next/config/app_config.dart';
import 'package:extera_next/config/app_settings.dart';
import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/pages/chat_list/chat_call_indicator.dart';
import 'package:extera_next/pages/chat_list/unread_bubble.dart';
import 'package:extera_next/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:extera_next/utils/membership_extension.dart';
import 'package:extera_next/utils/room_status_extension.dart';
import 'package:extera_next/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:extera_next/widgets/future_loading_dialog.dart';
import 'package:extera_next/widgets/hover_builder.dart';
import 'package:extera_next/widgets/matrix.dart';
import '../../config/themes.dart';
import '../../utils/date_time_extension.dart';
import '../../widgets/avatar.dart';

// Laying out a huge lastEvent body costs hundreds of ms per frame; cap the preview.
String _truncateLastEventPreview(String text) {
  const maxPreviewCharacters = 200;
  final characters = text.characters;
  if (characters.length <= maxPreviewCharacters) return text;
  return '${characters.take(maxPreviewCharacters)}...';
}

enum ArchivedRoomAction { delete, rejoin }

class ChatListItem extends StatefulWidget {
  final Room room;
  final Room? space;
  final bool noBackgroundColor;
  final bool activeChat;
  final void Function(BuildContext context)? onLongPress;
  final void Function()? onForget;
  final void Function() onTap;
  final String? filter;

  const ChatListItem(
    this.room, {
    this.activeChat = false,
    this.noBackgroundColor = false,
    required this.onTap,
    this.onLongPress,
    this.onForget,
    this.filter,
    this.space,
    super.key,
  });

  @override
  State<ChatListItem> createState() => _ChatListItemState();
}

class _ChatListItemState extends State<ChatListItem> {
  Widget? _cachedChild;
  StreamSubscription<SyncUpdate>? _roomUpdateSubscription;

  void _invalidateChild() {
    if (!mounted) return;
    setState(() => _cachedChild = null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cachedChild = null;
    _roomUpdateSubscription ??= Matrix.of(context).client.onSync.stream
        .where((update) => update.rooms?.join?[widget.room.id] != null)
        .listen((_) => _invalidateChild());
  }

  @override
  void didUpdateWidget(covariant ChatListItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room != widget.room ||
        oldWidget.space != widget.space ||
        oldWidget.activeChat != widget.activeChat ||
        oldWidget.noBackgroundColor != widget.noBackgroundColor ||
        oldWidget.filter != widget.filter) {
      _cachedChild = null;
    }
  }

  @override
  void dispose() {
    _roomUpdateSubscription?.cancel();
    super.dispose();
  }

  Widget _buildItem(BuildContext context) {
    final client = Matrix.of(context).client;
    final theme = Theme.of(context);

    final isMuted = widget.room.pushRuleState != PushRuleState.notify;
    final typingText = widget.room.getLocalizedTypingText(context);
    final lastEvent = widget.room.lastEvent;
    final ownMessage = lastEvent?.senderId == widget.room.client.userID;
    final unread = widget.room.isUnread;
    final directChatMatrixId = widget.room.directChatMatrixID;
    final isDirectChat = directChatMatrixId != null;
    final hasNotifications = widget.room.notificationCount > 0;
    final backgroundColor = widget.activeChat
        ? theme.colorScheme.secondaryContainer
        : Colors.transparent;
    final displayname = widget.room.getLocalizedDisplayname(
      MatrixLocals(L10n.of(context)),
    );
    final filter = widget.filter;
    if (filter != null && !displayname.toLowerCase().contains(filter)) {
      return const SizedBox.shrink();
    }

    final needLastEventSender = lastEvent == null
        ? false
        : widget.room.getState(EventTypes.RoomMember, lastEvent.senderId) ==
              null;
    final space = widget.space;

    final borderRadius = BorderRadius.circular(AppConfig.borderRadius);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Material(
        borderRadius: borderRadius,
        clipBehavior: Clip.hardEdge,
        color: widget.noBackgroundColor ? null : backgroundColor,
        child: HoverBuilder(
          builder: (context, listTileHovered) => ListTile(
            visualDensity: const VisualDensity(vertical: -0.5),
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            onLongPress: () => widget.onLongPress?.call(context),
            leading: HoverBuilder(
              builder: (context, hovered) => AnimatedScale(
                duration: FluffyThemes.animationDuration,
                curve: FluffyThemes.animationCurve,
                scale: hovered ? 1.1 : 1.0,
                child: SizedBox(
                  width: Avatar.defaultSize,
                  height: Avatar.defaultSize,
                  child: Stack(
                    children: [
                      if (space != null)
                        Positioned(
                          top: 0,
                          left: 0,
                          child: Avatar(
                            border: BorderSide(
                              width: 2,
                              color: backgroundColor,
                            ),
                            borderRadius: BorderRadius.circular(
                              AppConfig.borderRadius / 4,
                            ),
                            mxContent: space.avatar,
                            size: Avatar.defaultSize * 0.75,
                            name: space.getLocalizedDisplayname(),
                            onTap: () => widget.onLongPress?.call(context),
                          ),
                        ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Avatar(
                          border: space == null
                              ? widget.room.isSpace
                                    ? BorderSide(
                                        width: 1,
                                        color: theme.dividerColor,
                                      )
                                    : null
                              : BorderSide(width: 2, color: backgroundColor),
                          borderRadius: widget.room.isSpace
                              ? BorderRadius.circular(
                                  AppConfig.borderRadius / 4,
                                )
                              : null,
                          mxContent:
                              widget.room.membership != .invite ||
                                  !AppSettings.hideAvatarsInInvites.value
                              ? widget.room.avatar
                              : null,
                          size: space != null
                              ? Avatar.defaultSize * 0.75
                              : Avatar.defaultSize,
                          name: displayname,
                          presenceUserId: directChatMatrixId,
                          presenceBackgroundColor: backgroundColor,
                          onTap: () => widget.onLongPress?.call(context),
                        ),
                      ),
                      Positioned(
                        top: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: () => widget.onLongPress?.call(context),
                          child: AnimatedScale(
                            duration: FluffyThemes.animationDuration,
                            curve: FluffyThemes.animationCurve,
                            scale: listTileHovered ? 1.0 : 0.0,
                            child: Material(
                              color: backgroundColor,
                              borderRadius: BorderRadius.circular(16),
                              child: const Icon(
                                Icons.arrow_drop_down_circle_outlined,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            title: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    displayname,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                    style: TextStyle(
                      fontWeight: unread || widget.room.hasNewMessages
                          ? FontWeight.w500
                          : null,
                    ),
                  ),
                ),
                ChatCallIndicator(room: widget.room),
                if (widget.room.isBanned)
                  Padding(
                    padding: const EdgeInsets.only(left: 4.0),
                    child: Icon(
                      Icons.block_outlined,
                      size: 16,
                      color: theme.colorScheme.error,
                    ),
                  ),
                if (isMuted)
                  const Padding(
                    padding: EdgeInsets.only(left: 4.0),
                    child: Icon(Icons.notifications_off_outlined, size: 16),
                  ),
                if (widget.room.isLowPriority)
                  Padding(
                    padding: EdgeInsets.only(
                      right: hasNotifications ? 4.0 : 0.0,
                    ),
                    child: Icon(
                      Icons.low_priority,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                if (widget.room.isFavourite)
                  Padding(
                    padding: EdgeInsets.only(
                      right: hasNotifications ? 4.0 : 0.0,
                    ),
                    child: Icon(
                      Icons.push_pin,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                if (!widget.room.isSpace &&
                    widget.room.membership != Membership.invite)
                  Padding(
                    padding: const EdgeInsets.only(left: 4.0),
                    child: Text(
                      widget.room.latestEventReceivedTime.localizedTimeShort(
                        context,
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ),
              ],
            ),
            subtitle: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                if (typingText.isEmpty &&
                    ownMessage &&
                    widget.room.lastEvent?.status.isSending == true) ...[
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                  ),
                  const SizedBox(width: 4),
                ],
                AnimatedContainer(
                  width: typingText.isEmpty ? 0 : 18,
                  clipBehavior: Clip.hardEdge,
                  decoration: const BoxDecoration(),
                  duration: FluffyThemes.animationDuration,
                  curve: FluffyThemes.animationCurve,
                  padding: const EdgeInsets.only(right: 4),
                  child: Icon(
                    Icons.edit_outlined,
                    color: theme.colorScheme.secondary,
                    size: 14,
                  ),
                ),
                Expanded(
                  child:
                      widget.room.isSpace &&
                          widget.room.membership == Membership.join
                      ? Text(
                          L10n.of(context).countChatsAndCountParticipants(
                            widget.room.spaceChildren.length,
                            (widget.room.summary.mJoinedMemberCount ?? 1),
                          ),
                          style: TextStyle(color: theme.colorScheme.outline),
                          // Added overflow handling here for safety
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        )
                      : typingText.isNotEmpty
                      ? Text(
                          typingText,
                          style: TextStyle(color: theme.colorScheme.primary),
                          maxLines: 1,
                          softWrap: false,
                          // Added overflow handling here for safety
                          overflow: TextOverflow.ellipsis,
                        )
                      : FutureBuilder(
                          key: ValueKey(
                            '${lastEvent?.eventId}_${lastEvent?.type}_${lastEvent?.redacted}',
                          ),
                          future: needLastEventSender
                              ? lastEvent.calcLocalizedBody(
                                  MatrixLocals(L10n.of(context)),
                                  hideReply: true,
                                  hideEdit: true,
                                  plaintextBody: true,
                                  removeMarkdown: false,
                                  withSenderNamePrefix:
                                      (!isDirectChat ||
                                      directChatMatrixId !=
                                          widget.room.lastEvent?.senderId),
                                )
                              : null,
                          initialData: lastEvent?.calcLocalizedBodyFallback(
                            MatrixLocals(L10n.of(context)),
                            hideReply: true,
                            hideEdit: true,
                            plaintextBody: true,
                            removeMarkdown: true,
                            withSenderNamePrefix: !isDirectChat,
                          ),
                          builder: (context, snapshot) => Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 2,
                            children: [
                              if (widget.room.membership == Membership.join &&
                                  ownMessage)
                                Icon(
                                  lastEvent!.status == EventStatus.error
                                      ? Icons.close
                                      : lastEvent.receipts
                                            .where(
                                              (receipt) =>
                                                  widget
                                                          .room
                                                          .directChatMatrixID ==
                                                      null
                                                  ? receipt.user.id !=
                                                        client.userID!
                                                  : receipt.user.id ==
                                                        widget
                                                            .room
                                                            .directChatMatrixID,
                                            )
                                            .isNotEmpty
                                      ? Icons.done_all
                                      : Icons.done,
                                  size: 16,
                                  color: theme.colorScheme.outline,
                                ),
                              Flexible(
                                child: Text(
                                  _truncateLastEventPreview(
                                    widget.room.membership == Membership.invite
                                        ? widget.room
                                                  .getState(
                                                    EventTypes.RoomMember,
                                                    widget.room.client.userID!,
                                                  )
                                                  ?.content
                                                  .tryGet<String>('reason') ??
                                              (isDirectChat
                                                  ? L10n.of(
                                                      context,
                                                    ).newChatRequest
                                                  : L10n.of(
                                                      context,
                                                    ).inviteGroupChat)
                                        : snapshot.data ??
                                              L10n.of(context).noMessagesYet,
                                  ),
                                  softWrap: false,
                                  maxLines: widget.room.notificationCount >= 1
                                      ? 2
                                      : 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: unread || widget.room.hasNewMessages
                                        ? theme.colorScheme.onSurface
                                        : theme.colorScheme.outline,
                                    decoration:
                                        widget.room.lastEvent?.redacted == true
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
                const SizedBox(width: 8),
                UnreadBubble(room: widget.room),
              ],
            ),
            onTap: widget.onTap,
            trailing: widget.onForget == null
                ? widget.room.membership == Membership.invite
                      ? IconButton(
                          tooltip: L10n.of(context).decline,
                          icon: const Icon(Icons.close),
                          color: theme.colorScheme.error,
                          onPressed: () async {
                            final consent = await showOkCancelAlertDialog(
                              context: context,
                              title: L10n.of(context).decline,
                              message: L10n.of(context).areYouSure,
                              okLabel: L10n.of(context).yes,
                              isDestructive: true,
                            );
                            if (consent != OkCancelResult.ok) return;
                            if (!context.mounted) return;
                            await showFutureLoadingDialog(
                              context: context,
                              future: widget.room.leave,
                            );
                          },
                        )
                      : null
                : IconButton(
                    icon: const Icon(Icons.delete_outlined),
                    onPressed: widget.onForget,
                  ),
          ),
        ),
      ),
    );
  }

  // Cache the built child so unchanged list items skip rebuilds.
  @override
  Widget build(BuildContext context) => _cachedChild ??= _buildItem(context);
}
