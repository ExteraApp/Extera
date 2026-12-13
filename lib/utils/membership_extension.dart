import 'package:matrix/matrix.dart';

extension RoomMembershipExtension on Room {
  /// Whether the own user is banned from this room.
  ///
  /// The SDK maps banned rooms to [Membership.leave] on room level, so the
  /// ban state has to be read from the own m.room.member state event.
  bool get isBanned {
    if (membership == Membership.ban) return true;
    final userId = client.userID;
    if (userId == null) return false;
    return getState(EventTypes.RoomMember, userId)?.content
            .tryGet<String>('membership') ==
        'ban';
  }
}
