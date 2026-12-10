import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'package:extera_next/utils/matrix_sdk_extensions/msc4584_soft_ignore.dart';
import 'package:extera_next/widgets/avatar.dart';

class ReadReceiptAvatars extends StatelessWidget {
  final List<Receipt> receipts;
  final int maxAvatars;

  const ReadReceiptAvatars(this.receipts, {super.key, this.maxAvatars = 5});

  static List<Receipt> receiptsFor(Event event) {
    final receipts =
        event.receipts
            .where(
              (receipt) =>
                  receipt.user.id != event.room.client.userID &&
                  receipt.user.id != event.senderId &&
                  !event.room.client.ignoredUsers.contains(receipt.user.id) &&
                  !event.room.client.shouldHideSoftIgnoredUser(
                    receipt.user.id,
                  ),
            )
            .toList();
    receipts.sort((a, b) => a.time.compareTo(b.time));
    return receipts;
  }

  @override
  Widget build(BuildContext context) {
    if (receipts.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Padding(
        padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final receipt in receipts.take(maxAvatars))
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: Avatar(
                  mxContent: receipt.user.avatarUrl,
                  name: receipt.user.calcDisplayname(),
                  size: 18,
                ),
              ),
            if (receipts.length > maxAvatars)
              SizedBox(
                width: 18,
                height: 18,
                child: Material(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  shape: const CircleBorder(),
                  child: Center(
                    child: Text(
                      '+${receipts.length - maxAvatars}',
                      style: const TextStyle(fontSize: 9),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
