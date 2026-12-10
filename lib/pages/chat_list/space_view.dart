import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart' as sdk;
import 'package:matrix/matrix.dart';

import 'package:extera_next/config/app_config.dart';
import 'package:extera_next/config/themes.dart';
import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/pages/chat_list/chat_call_indicator.dart';
import 'package:extera_next/pages/chat_list/unread_bubble.dart';
import 'package:extera_next/utils/localized_exception_extension.dart';
import 'package:extera_next/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:extera_next/utils/matrix_sdk_extensions/msc4584_soft_ignore.dart';
import 'package:extera_next/utils/room_status_extension.dart';
import 'package:extera_next/utils/stream_extension.dart';
import 'package:extera_next/widgets/adaptive_dialogs/public_room_dialog.dart';
import 'package:extera_next/widgets/adaptive_dialogs/show_modal_action_popup.dart';
import 'package:extera_next/widgets/adaptive_dialogs/show_ok_cancel_alert_dialog.dart';
import 'package:extera_next/widgets/avatar.dart';
import 'package:extera_next/widgets/future_loading_dialog.dart';
import 'package:extera_next/widgets/hover_builder.dart';
import 'package:extera_next/widgets/matrix.dart';

enum AddRoomType { chat, subspace }

enum SpaceChildAction { edit, moveToSpace, removeFromSpace }

enum SpaceActions { settings, invite, members, leave }

class SpaceView extends StatefulWidget {
  final String spaceId;
  final void Function() onBack;
  final void Function(String spaceId) toParentSpace;
  final void Function(Room room) onChatTab;
  final void Function(Room room, BuildContext context) onChatContext;
  final String? activeChat;

  const SpaceView({
    required this.spaceId,
    required this.onBack,
    required this.onChatTab,
    required this.activeChat,
    required this.toParentSpace,
    required this.onChatContext,
    super.key,
  });

  @override
  State<SpaceView> createState() => _SpaceViewState();
}

class _LastMessageSubtitle extends StatelessWidget {
  final Room joinedRoom;
  final Client client;
  final ThemeData theme;

  const _LastMessageSubtitle({
    required this.joinedRoom,
    required this.client,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final lastEvent = joinedRoom.previewLastEvent;
    final ownMessage = lastEvent?.senderId == client.userID;
    final directChatMatrixId = joinedRoom.directChatMatrixID;
    final isDirectChat = directChatMatrixId != null;
    final typingText = joinedRoom.getLocalizedTypingText(context);
    final unread = joinedRoom.isUnread;
    final needLastEventSender = lastEvent == null
        ? false
        : joinedRoom.getState(EventTypes.RoomMember, lastEvent.senderId) ==
              null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (typingText.isEmpty &&
            ownMessage &&
            lastEvent?.status.isSending == true) ...[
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
          child: joinedRoom.isSpace && joinedRoom.membership == Membership.join
              ? Text(
                  L10n.of(context).countChatsAndCountParticipants(
                    joinedRoom.spaceChildren.length,
                    (joinedRoom.summary.mJoinedMemberCount ?? 1),
                  ),
                  style: TextStyle(color: theme.colorScheme.outline),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              : typingText.isNotEmpty
              ? Text(
                  typingText,
                  style: TextStyle(color: theme.colorScheme.primary),
                  maxLines: 1,
                  softWrap: false,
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
                              joinedRoom.directChatMatrixID !=
                                  lastEvent.senderId),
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
                      if (joinedRoom.membership == .join &&
                          lastEvent?.senderId == client.userID)
                        Icon(
                          lastEvent != null &&
                                  lastEvent.receipts
                                      .where(
                                        (receipt) =>
                                            (directChatMatrixId == null
                                                ? receipt.user.id !=
                                                      client.userID!
                                                : receipt.user.id ==
                                                      directChatMatrixId) &&
                                            !client.shouldHideSoftIgnoredUser(
                                              receipt.user.id,
                                            ),
                                      )
                                      .isNotEmpty
                              ? Icons.done_all
                              : Icons.done,
                          size: 16,
                          color: theme.colorScheme.outline,
                        ),
                      Flexible(
                        child: Text(
                          snapshot.data ?? L10n.of(context).noMessagesYet,
                          softWrap: false,
                          maxLines: joinedRoom.notificationCount >= 1 ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: unread || joinedRoom.hasNewMessages
                                ? theme.colorScheme.onSurface
                                : theme.colorScheme.outline,
                            decoration: lastEvent?.redacted == true
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _SpaceViewState extends State<SpaceView> {
  final List<SpaceRoomsChunk$2> _discoveredChildren = [];
  final TextEditingController _filterController = TextEditingController();
  String? _nextBatch;
  bool _noMoreRooms = false;
  bool _isLoading = false;
  Timer? _filterDebounce;
  List<SpaceRoomsChunk$2>? _cachedFilteredChildren;
  String _appliedFilter = '';

  @override
  void initState() {
    _loadHierarchy();
    super.initState();
  }

  @override
  void dispose() {
    _filterDebounce?.cancel();
    _filterController.dispose();
    super.dispose();
  }

  void _onFilterChanged(String _) {
    _filterDebounce?.cancel();
    _filterDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _invalidateFilterCache();
      setState(() {});
    });
  }

  void _invalidateFilterCache() {
    _cachedFilteredChildren = null;
  }

  List<SpaceRoomsChunk$2> _getFilteredChildren(Room room) {
    final filter = _filterController.text.trim().toLowerCase();
    if (filter == _appliedFilter && _cachedFilteredChildren != null) {
      return _cachedFilteredChildren!;
    }
    _appliedFilter = filter;
    if (filter.isEmpty) {
      _cachedFilteredChildren = _discoveredChildren;
      return _cachedFilteredChildren!;
    }
    _cachedFilteredChildren = _discoveredChildren.where((item) {
      final joinedRoom = room.client.getRoomById(item.roomId);
      final displayname =
          item.name ??
          item.canonicalAlias ??
          joinedRoom?.getLocalizedDisplayname() ??
          '';
      return displayname.toLowerCase().contains(filter);
    }).toList();
    return _cachedFilteredChildren!;
  }

  void _loadHierarchy() async {
    final matrix = Matrix.of(context);
    final room = matrix.client.getRoomById(widget.spaceId);
    if (room == null) return;

    final cacheKey = 'spaces_history_cache${room.id}';
    if (_discoveredChildren.isEmpty) {
      final cachedChildren = matrix.store.getStringList(cacheKey);
      if (cachedChildren != null) {
        try {
          _discoveredChildren.addAll(
            cachedChildren.map(
              (jsonString) =>
                  SpaceRoomsChunk$2.fromJson(jsonDecode(jsonString)),
            ),
          );
        } catch (e, s) {
          Logs().e('Unable to json decode spaces hierarchy cache!', e, s);
          matrix.store.remove(cacheKey);
        }
      }
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final hierarchy = await room.client.getSpaceHierarchy(
        widget.spaceId,
        suggestedOnly: false,
        maxDepth: 2,
        from: _nextBatch,
      );
      if (!mounted) return;
      setState(() {
        if (_nextBatch == null) _discoveredChildren.clear();
        _nextBatch = hierarchy.nextBatch;
        if (hierarchy.nextBatch == null) {
          _noMoreRooms = true;
        }
        _discoveredChildren.addAll(
          hierarchy.rooms.where((room) => room.roomId != widget.spaceId),
        );
        _invalidateFilterCache();
        _isLoading = false;
      });

      if (_nextBatch == null) {
        matrix.store.setStringList(
          cacheKey,
          _discoveredChildren
              .map((child) => jsonEncode(child.toJson()))
              .toList(),
        );
      }
    } catch (e, s) {
      Logs().w('Unable to load hierarchy', e, s);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toLocalizedString(context))));
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _joinChildRoom(SpaceRoomsChunk$2 item) async {
    final client = Matrix.of(context).client;
    final space = client.getRoomById(widget.spaceId);

    final joined = await showAdaptiveDialog<bool>(
      context: context,
      builder: (_) => PublicRoomDialog(
        chunk: item,
        roomAlias: item.canonicalAlias,
        via: space?.spaceChildren
            .firstWhereOrNull((child) => child.roomId == item.roomId)
            ?.via,
      ),
    );
    if (mounted && joined == true) {
      setState(() {});
    }
  }

  void _onSpaceAction(SpaceActions action) async {
    final space = Matrix.of(context).client.getRoomById(widget.spaceId);

    switch (action) {
      case SpaceActions.settings:
        await space?.postLoad();
        context.push('/rooms/${widget.spaceId}/details');
        break;
      case SpaceActions.invite:
        await space?.postLoad();
        context.push('/rooms/${widget.spaceId}/invite');
        break;
      case SpaceActions.members:
        await space?.postLoad();
        context.push('/rooms/${widget.spaceId}/details/members');
        break;
      case SpaceActions.leave:
        final confirmed = await showOkCancelAlertDialog(
          context: context,
          title: L10n.of(context).areYouSure,
          message: L10n.of(context).archiveRoomDescription,
          okLabel: L10n.of(context).leave,
          cancelLabel: L10n.of(context).cancel,
          isDestructive: true,
        );
        if (!mounted) return;
        if (confirmed != OkCancelResult.ok) return;

        final success = await showFutureLoadingDialog(
          context: context,
          future: () async => await space?.leave(),
        );
        if (!mounted) return;
        if (success.error != null) return;
        widget.onBack();
    }
  }

  void _addChatOrSubspace(AddRoomType roomType) async {
    context.go(
      '/rooms/${roomType == .chat ? 'newgroup' : 'newspace'}?parentSpaceId=${widget.spaceId}',
    );
  }

  void _showSpaceChildEditMenu(BuildContext posContext, String roomId) async {
    final overlay =
        Overlay.of(posContext).context.findRenderObject() as RenderBox;

    final button = posContext.findRenderObject() as RenderBox;

    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        button.localToGlobal(const Offset(0, -65), ancestor: overlay),
        button.localToGlobal(
          button.size.bottomRight(Offset.zero) + const Offset(-50, 0),
          ancestor: overlay,
        ),
      ),
      Offset.zero & overlay.size,
    );

    final action = await showMenu<SpaceChildAction>(
      context: posContext,
      position: position,
      items: [
        PopupMenuItem(
          value: SpaceChildAction.moveToSpace,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.move_down_outlined),
              const SizedBox(width: 12),
              Text(L10n.of(context).moveToDifferentSpace),
            ],
          ),
        ),
        PopupMenuItem(
          value: SpaceChildAction.edit,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.edit_outlined),
              const SizedBox(width: 12),
              Text(L10n.of(context).edit),
            ],
          ),
        ),
        PopupMenuItem(
          value: SpaceChildAction.removeFromSpace,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.group_remove_outlined),
              const SizedBox(width: 12),
              Text(L10n.of(context).removeFromSpace),
            ],
          ),
        ),
      ],
    );
    if (action == null) return;
    if (!mounted) return;
    final space = Matrix.of(context).client.getRoomById(widget.spaceId);
    if (space == null) return;
    switch (action) {
      case SpaceChildAction.edit:
        context.push('/rooms/${widget.spaceId}/details');
      case SpaceChildAction.moveToSpace:
        final spacesWithPowerLevels = space.client.rooms
            .where(
              (room) =>
                  room.isSpace &&
                  room.canChangeStateEvent(EventTypes.SpaceChild) &&
                  room.id != widget.spaceId,
            )
            .toList();
        final newSpace = await showModalActionPopup(
          context: context,
          title: L10n.of(context).space,
          actions: spacesWithPowerLevels
              .map(
                (space) => AdaptiveModalAction(
                  value: space,
                  label: space.getLocalizedDisplayname(
                    MatrixLocals(L10n.of(context)),
                  ),
                ),
              )
              .toList(),
        );
        if (newSpace == null) return;
        final result = await showFutureLoadingDialog(
          context: context,
          future: () async {
            await newSpace.setSpaceChild(newSpace.id);
            await space.removeSpaceChild(roomId);
          },
        );
        if (result.isError) return;
        if (!mounted) return;
        _nextBatch = null;
        _loadHierarchy();
        return;

      case SpaceChildAction.removeFromSpace:
        final consent = await showOkCancelAlertDialog(
          context: context,
          title: L10n.of(context).removeFromSpace,
          message: L10n.of(context).removeFromSpaceDescription,
        );
        if (consent != OkCancelResult.ok) return;
        if (!mounted) return;
        final result = await showFutureLoadingDialog(
          context: context,
          future: () => space.removeSpaceChild(roomId),
        );
        if (result.isError) return;
        if (!mounted) return;
        _nextBatch = null;
        _loadHierarchy();
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final room = Matrix.of(context).client.getRoomById(widget.spaceId);
    final displayname =
        room?.getLocalizedDisplayname() ?? L10n.of(context).nothingFound;
    const avatarSize = Avatar.defaultSize / 1.25;
    final isAdmin = room?.canChangeStateEvent(EventTypes.SpaceChild) == true;
    return Scaffold(
      appBar: AppBar(
        leading: FluffyThemes.isColumnMode(context)
            ? null
            : Center(child: CloseButton(onPressed: widget.onBack)),
        automaticallyImplyLeading: false,
        titleSpacing: FluffyThemes.isColumnMode(context) ? null : 0,
        title: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Avatar(
            size: avatarSize,
            mxContent: room?.avatar,
            name: displayname,
            border: BorderSide(width: 1, color: theme.dividerColor),
            borderRadius: BorderRadius.circular(AppConfig.borderRadius / 2),
          ),
          title: Text(
            displayname,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        actions: [
          if (isAdmin)
            PopupMenuButton<AddRoomType>(
              icon: const Icon(Icons.add_outlined),
              onSelected: _addChatOrSubspace,
              tooltip: L10n.of(context).addChatOrSubSpace,
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: AddRoomType.chat,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.group_add_outlined),
                      const SizedBox(width: 12),
                      Text(L10n.of(context).newGroup),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: AddRoomType.subspace,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.workspaces_outlined),
                      const SizedBox(width: 12),
                      Text(L10n.of(context).newSubSpace),
                    ],
                  ),
                ),
              ],
            ),
          PopupMenuButton<SpaceActions>(
            useRootNavigator: false,
            onSelected: _onSpaceAction,
            itemBuilder: (context) => [
              PopupMenuItem(
                value: SpaceActions.settings,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.settings_outlined),
                    const SizedBox(width: 12),
                    Text(L10n.of(context).settings),
                  ],
                ),
              ),
              PopupMenuItem(
                value: SpaceActions.invite,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.person_add_outlined),
                    const SizedBox(width: 12),
                    Text(L10n.of(context).invite),
                  ],
                ),
              ),
              PopupMenuItem(
                value: SpaceActions.members,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.group_outlined),
                    const SizedBox(width: 12),
                    Text(
                      L10n.of(context).countParticipants(
                        room?.summary.mJoinedMemberCount ?? 1,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem(
                value: SpaceActions.leave,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.logout_outlined),
                    const SizedBox(width: 12),
                    Text(L10n.of(context).leave),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: room == null
          ? const Center(child: Icon(Icons.search_outlined, size: 80))
          : StreamBuilder(
              stream: room.client.onSync.stream
                  .where((s) => s.hasRoomUpdate)
                  .rateLimit(const Duration(seconds: 1)),
              builder: (context, snapshot) {
                // final childrenIds = room.spaceChildren
                //     .map((c) => c.roomId)
                //     .whereType<String>()
                //     .toSet();

                // final joinedRooms = Map.fromEntries(
                //   room.client.rooms
                //       .where((room) => childrenIds.remove(room.id))
                //       .map((room) => MapEntry(room.id, room)),
                // );

                final joinedParents = room.spaceParents
                    .map((parent) {
                      final roomId = parent.roomId;
                      if (roomId == null) return null;
                      return room.client.getRoomById(roomId);
                    })
                    .whereType<Room>()
                    .toList();
                // Invalidate filter cache on sync updates so new
                // room data is reflected in the filtered list.
                if (snapshot.hasData) _invalidateFilterCache();
                final filteredChildren = _getFilteredChildren(room);
                return CustomScrollView(
                  slivers: [
                    SliverAppBar(
                      floating: true,
                      scrolledUnderElevation: 0,
                      backgroundColor: Colors.transparent,
                      automaticallyImplyLeading: false,
                      title: TextField(
                        controller: _filterController,
                        onChanged: _onFilterChanged,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          filled: true,
                          contentPadding: EdgeInsets.zero,
                          hintText: L10n.of(context).search,
                          hintStyle: TextStyle(
                            color: theme.colorScheme.onSecondaryContainer,
                            fontWeight: FontWeight.normal,
                          ),
                          floatingLabelBehavior: FloatingLabelBehavior.never,
                          prefixIcon: IconButton(
                            onPressed: () {},
                            icon: Icon(
                              Icons.search_outlined,
                              color: theme.colorScheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SliverList.builder(
                      itemCount: joinedParents.length,
                      itemBuilder: (context, i) {
                        final displayname = joinedParents[i]
                            .getLocalizedDisplayname();
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 1,
                          ),
                          child: Material(
                            borderRadius: BorderRadius.circular(
                              AppConfig.borderRadius,
                            ),
                            clipBehavior: Clip.hardEdge,
                            child: ListTile(
                              minVerticalPadding: 0,
                              leading: Icon(
                                Icons.adaptive.arrow_back_outlined,
                                size: 16,
                              ),
                              title: Row(
                                children: [
                                  Avatar(
                                    mxContent: joinedParents[i].avatar,
                                    name: displayname,
                                    size: Avatar.defaultSize / 2,
                                    borderRadius: BorderRadius.circular(
                                      AppConfig.borderRadius / 4,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(displayname)),
                                ],
                              ),
                              onTap: () =>
                                  widget.toParentSpace(joinedParents[i].id),
                            ),
                          ),
                        );
                      },
                    ),
                    SliverList.builder(
                      itemCount: filteredChildren.length + 1,
                      itemBuilder: (context, i) {
                        if (i == filteredChildren.length) {
                          if (_noMoreRooms) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12.0,
                              vertical: 2.0,
                            ),
                            child: TextButton(
                              onPressed: _isLoading ? null : _loadHierarchy,
                              child: _isLoading
                                  ? const CircularProgressIndicator.adaptive()
                                  : Text(L10n.of(context).loadMore),
                            ),
                          );
                        }
                        final item = filteredChildren[i];
                        var joinedRoom = room.client.getRoomById(item.roomId);
                        final displayname =
                            item.name ??
                            item.canonicalAlias ??
                            joinedRoom?.getLocalizedDisplayname() ??
                            L10n.of(context).emptyChat;
                        final avatarUrl = item.avatarUrl ?? joinedRoom?.avatar;
                        final client = Matrix.of(context).client;
                        if (joinedRoom?.membership == .leave) {
                          joinedRoom = null;
                        }

                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 1,
                          ),
                          child: Material(
                            borderRadius: BorderRadius.circular(
                              AppConfig.borderRadius,
                            ),
                            clipBehavior: Clip.hardEdge,
                            color:
                                joinedRoom != null &&
                                    widget.activeChat == joinedRoom.id
                                ? theme.colorScheme.secondaryContainer
                                : Colors.transparent,
                            child: HoverBuilder(
                              builder: (context, hovered) => ListTile(
                                visualDensity: const VisualDensity(
                                  vertical: -0.5,
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                onTap: joinedRoom != null
                                    ? () => widget.onChatTab(joinedRoom!)
                                    : () => _joinChildRoom(item),
                                onLongPress: isAdmin
                                    ? () => _showSpaceChildEditMenu(
                                        context,
                                        item.roomId,
                                      )
                                    : null,
                                leading: hovered && isAdmin
                                    ? SizedBox.square(
                                        dimension: avatarSize,
                                        child: IconButton(
                                          splashRadius: avatarSize,
                                          style: IconButton.styleFrom(
                                            foregroundColor: theme
                                                .colorScheme
                                                .onTertiaryContainer,
                                            backgroundColor: theme
                                                .colorScheme
                                                .tertiaryContainer,
                                          ),
                                          onPressed: () =>
                                              _showSpaceChildEditMenu(
                                                context,
                                                item.roomId,
                                              ),
                                          icon: const Icon(Icons.edit_outlined),
                                        ),
                                      )
                                    : Avatar(
                                        size: avatarSize,
                                        mxContent: avatarUrl,
                                        name: displayname,
                                        border: item.roomType == 'm.space'
                                            ? BorderSide(
                                                color: theme
                                                    .colorScheme
                                                    .surfaceContainerHighest,
                                              )
                                            : null,
                                        borderRadius: item.roomType == 'm.space'
                                            ? BorderRadius.circular(
                                                AppConfig.borderRadius / 4,
                                              )
                                            : null,
                                      ),
                                title: Row(
                                  spacing: 8,
                                  children: [
                                    Expanded(
                                      child: Opacity(
                                        opacity: joinedRoom == null ? 0.5 : 1,
                                        child: Text(
                                          displayname,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontWeight:
                                                (joinedRoom?.isUnread == true ||
                                                    joinedRoom
                                                            ?.hasNewMessages ==
                                                        true)
                                                ? FontWeight.w500
                                                : null,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (joinedRoom != null)
                                      ChatCallIndicator(room: joinedRoom),
                                    if (joinedRoom != null)
                                      UnreadBubble(room: joinedRoom)
                                    else
                                      const Icon(Icons.chevron_right_outlined),
                                  ],
                                ),
                                subtitle: joinedRoom == null
                                    ? null
                                    : _LastMessageSubtitle(
                                        joinedRoom: joinedRoom,
                                        client: client,
                                        theme: theme,
                                      ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SliverPadding(padding: EdgeInsets.only(top: 86)),
                  ],
                );
              },
            ),
    );
  }
}
