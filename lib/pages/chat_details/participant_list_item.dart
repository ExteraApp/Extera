import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'package:extera_next/config/app_config.dart';
import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/utils/matrix_sdk_extensions/msc4584_soft_ignore.dart';
import 'package:extera_next/widgets/member_actions_popup_menu_button.dart';
import '../../widgets/avatar.dart';

class ParticipantListItem extends StatelessWidget {
  final User user;

  const ParticipantListItem(this.user, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final membershipBatch = switch (user.membership) {
      Membership.ban => L10n.of(context).banned,
      Membership.invite => L10n.of(context).invited,
      Membership.join => null,
      Membership.knock => L10n.of(context).knocking,
      Membership.leave => L10n.of(context).leftTheChat,
    };

    final permissionBatch = switch (user.powerLevel.role) {
      PowerLevelRole.user => '',
      PowerLevelRole.moderator => L10n.of(context).moderator,
      PowerLevelRole.admin => L10n.of(context).admin,
      PowerLevelRole.owner => L10n.of(context).owner,
    };

    final isAdminOrOwner =
        user.powerLevel.role == PowerLevelRole.admin ||
        user.powerLevel.role == PowerLevelRole.owner;

    final ignored =
        user.room.client.ignoredUsers.contains(user.id) ||
        user.room.client.shouldHideSoftIgnoredUser(user.id);

    return ListTile(
      onTap: () => showMemberActionsPopupMenu(context: context, user: user),
      title: Row(
        children: <Widget>[
          Expanded(
            child: Row(
              spacing: 4,
              mainAxisSize: .min,
              children: [
                if (ignored)
                  Icon(
                    Icons.block_outlined,
                    color: theme.colorScheme.error,
                    size: 18,
                  ),
                if (user.room.encrypted &&
                    user.room.client.userDeviceKeys[user.id]?.verified ==
                        .verified)
                  Icon(
                    Icons.shield,
                    color: theme.colorScheme.primary,
                    size: 18,
                  ),
                if (user.room.encrypted &&
                    user.room.client.userDeviceKeys[user.id]?.verified ==
                        .unknownDevice)
                  Icon(Icons.shield, color: theme.colorScheme.error, size: 18),
                if (user.room.encrypted &&
                    user.room.client.userDeviceKeys[user.id]?.verified ==
                        .unknown)
                  Icon(
                    Icons.shield_outlined,
                    color: theme.colorScheme.error,
                    size: 18,
                  ),
                Expanded(
                  child: Text(
                    user.calcDisplayname(),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          if (permissionBatch.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: isAdminOrOwner
                    ? theme.colorScheme.tertiary
                    : theme.colorScheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(AppConfig.borderRadius),
              ),
              child: Text(
                permissionBatch,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isAdminOrOwner
                      ? theme.colorScheme.onTertiary
                      : theme.colorScheme.onTertiaryContainer,
                ),
              ),
            ),
          membershipBatch == null
              ? const SizedBox.shrink()
              : Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 4,
                    horizontal: 8,
                  ),
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Text(
                      membershipBatch,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ),
        ],
      ),
      subtitle: FutureBuilder<CachedPresence>(
        future: user.fetchCurrentPresence(),
        builder: (context, snapshot) {
          final statusMsg = snapshot.hasData ? snapshot.data?.statusMsg : null;
          return Text(
            statusMsg != null && !statusMsg.startsWith('@')
                ? statusMsg
                : user.id,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontStyle: statusMsg != null ? .italic : .normal),
          );
        },
      ),
      leading: Opacity(
        opacity: user.membership == Membership.join && !ignored ? 1 : 0.5,
        child: Avatar(
          mxContent: user.avatarUrl,
          name: user.calcDisplayname(),
          presenceUserId: user.stateKey,
        ),
      ),
    );
  }
}
