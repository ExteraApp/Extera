import 'package:flutter/widgets.dart';

import 'package:matrix/matrix.dart';

import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/utils/matrix_sdk_extensions/filtered_timeline_extension.dart';
import 'package:extera_next/utils/matrix_sdk_extensions/msc4584_soft_ignore.dart';
import '../config/app_config.dart';

extension RoomStatusExtension on Room {
  String getLocalizedTypingText(BuildContext context) {
    var typingText = '';
    final typingUsers = this.typingUsers;
    typingUsers.removeWhere((User u) => u.id == client.userID);
    typingUsers.removeWhere((User u) => client.ignoredUsers.contains(u.id));
    typingUsers.removeWhere(
      (User u) => client.shouldHideSoftIgnoredUser(u.id),
    );

    if (AppConfig.hideTypingUsernames) {
      typingText = L10n.of(context).isTyping;
      if (typingUsers.first.id != directChatMatrixID) {
        typingText = L10n.of(context).numUsersTyping(typingUsers.length);
      }
    } else if (typingUsers.length == 1) {
      typingText = L10n.of(context).isTyping;
      if (typingUsers.first.id != directChatMatrixID) {
        typingText = L10n.of(
          context,
        ).userIsTyping(typingUsers.first.calcDisplayname());
      }
    } else if (typingUsers.length == 2) {
      typingText = L10n.of(context).userAndUserAreTyping(
        typingUsers.first.calcDisplayname(),
        typingUsers[1].calcDisplayname(),
      );
    } else if (typingUsers.length > 2) {
      typingText = L10n.of(context).userAndOthersAreTyping(
        typingUsers.first.calcDisplayname(),
        (typingUsers.length - 1),
      );
    }
    return typingText;
  }

  /// The newest event that should be previewed in the chat list.
  Event? get previewLastEvent {
    final lastEvent = this.lastEvent;
    if (lastEvent == null ||
        !client.shouldHideSoftIgnoredUser(lastEvent.senderId)) {
      return lastEvent;
    }
    final events = timeline?.events;
    if (events == null) return null;
    for (final event in events) {
      if (event.isVisibleInGui &&
          !client.shouldHideSoftIgnoredUser(event.senderId)) {
        return event;
      }
    }
    return null;
  }

  List<Receipt> getReceipts(Timeline timeline, {String? eventId}) {
    if (timeline.events.isEmpty) return [];
    eventId ??= timeline.events.first.eventId;
    // print(eventId);

    final lastReceipts = <Receipt>{};
    // now we iterate the timeline events until we hit the first rendered event
    for (final event in timeline.events) {
      lastReceipts.addAll(event.receipts);
      if (event.eventId == eventId) {
        break;
      }
    }
    lastReceipts.removeWhere(
      (receipt) =>
          receipt.user.id == client.userID ||
          receipt.user.id == timeline.events.first.senderId ||
          client.ignoredUsers.contains(receipt.user.id) ||
          client.shouldHideSoftIgnoredUser(receipt.user.id),
    );
    return lastReceipts.toList();
  }

  bool hasBeenReadBySomeone(Timeline timeline, String eventId) {
    if (timeline.events.isEmpty) return false;
    for (final event in timeline.events) {
      if (event.receipts
          .where(
            (receipt) =>
                receipt.user.id != client.userID! &&
                !client.shouldHideSoftIgnoredUser(receipt.user.id),
          )
          .isNotEmpty) {
        return true;
      }
      if (event.eventId == eventId) {
        break;
      }
    }
    return true;
  }

  String? getLatestReadMessage(Timeline timeline, {String? userID}) {
    if (timeline.events.isEmpty) return null;
    for (final event in timeline.events.filterByVisibleInGui()) {
      if (event.receipts
          .where(
            (receipt) =>
                (userID == null
                    ? receipt.user.id != client.userID!
                    : receipt.user.id == userID) &&
                !client.shouldHideSoftIgnoredUser(receipt.user.id),
          )
          .isNotEmpty) {
        return event.eventId;
      }
    }
    return null;
  }
}
