import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'package:extera_next/config/app_config.dart';
import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/pages/chat/events/video_player.dart';
import 'package:extera_next/pages/image_viewer/image_viewer.dart';
import 'package:extera_next/utils/matrix_sdk_extensions/matrix_locals.dart';
import 'package:extera_next/widgets/mxc_image.dart';

class ChatSearchImagesTab extends StatelessWidget {
  final Room room;
  final Stream<(List<Event>, String?)>? searchStream;
  final void Function({String? prevBatch, List<Event>? previousSearchResult})
  startSearch;

  const ChatSearchImagesTab({
    required this.room,
    required this.startSearch,
    required this.searchStream,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(AppConfig.borderRadius / 2);
    return StreamBuilder(
      stream: searchStream,
      builder: (context, snapshot) {
        final events = snapshot.data?.$1;
        if (searchStream == null || events == null) {
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator.adaptive(strokeWidth: 2),
              const SizedBox(height: 8),
              Text(
                L10n.of(context).searchIn(
                  room.getLocalizedDisplayname(MatrixLocals(L10n.of(context))),
                ),
              ),
            ],
          );
        }
        if (events.isEmpty) {
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.photo_outlined, size: 64),
              const SizedBox(height: 8),
              Text(L10n.of(context).nothingFound),
            ],
          );
        }
        final eventsByMonth = <DateTime, List<Event>>{};
        for (final event in events) {
          final month = DateTime(
            event.originServerTs.year,
            event.originServerTs.month,
          );
          eventsByMonth[month] ??= [];
          eventsByMonth[month]!.add(event);
        }
        final eventsByMonthList = eventsByMonth.entries.toList();

        const padding = 8.0;

        return CustomScrollView(
          slivers: [
            ...eventsByMonthList.map(
              (monthEntry) => SliverMainAxisGroup(
                slivers: [
                  SliverToBoxAdapter(
                    child: _GalleryMonthHeader(monthKey: monthEntry.key),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.all(padding),
                    sliver: SliverGrid(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            mainAxisSpacing: padding,
                            crossAxisSpacing: padding,
                          ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => _GalleryTile(
                          event: monthEntry.value[index],
                          borderRadius: borderRadius,
                        ),
                        childCount: monthEntry.value.length,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (snapshot.connectionState != ConnectionState.done)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Center(
                    child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                  ),
                ),
              )
            else
              _GallerySearchMoreSliver(
                nextBatch: snapshot.data?.$2,
                startSearch: startSearch,
                events: events,
              ),
          ],
        );
      },
    );
  }
}

class _GallerySearchMoreSliver extends StatelessWidget {
  final String? nextBatch;
  final void Function({String? prevBatch, List<Event>? previousSearchResult})
  startSearch;
  final List<Event> events;

  const _GallerySearchMoreSliver({
    required this.nextBatch,
    required this.startSearch,
    required this.events,
  });

  @override
  Widget build(BuildContext context) {
    if (nextBatch == null) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final theme = Theme.of(context);
    return SliverToBoxAdapter(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: TextButton.icon(
            style: TextButton.styleFrom(
              backgroundColor: theme.colorScheme.secondaryContainer,
              foregroundColor: theme.colorScheme.onSecondaryContainer,
            ),
            onPressed: () =>
                startSearch(prevBatch: nextBatch, previousSearchResult: events),
            icon: const Icon(Icons.arrow_downward_outlined),
            label: Text(L10n.of(context).searchMore),
          ),
        ),
      ),
    );
  }
}

class _GalleryMonthHeader extends StatelessWidget {
  final DateTime monthKey;

  const _GalleryMonthHeader({required this.monthKey});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(child: Container(height: 1, color: theme.dividerColor)),
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Text(
                DateFormat.yMMMM(
                  Localizations.localeOf(context).languageCode,
                ).format(monthKey),
                style: theme.textTheme.labelSmall,
                textAlign: TextAlign.center,
              ),
            ),
            Expanded(child: Container(height: 1, color: theme.dividerColor)),
          ],
        ),
      ],
    );
  }
}

class _GalleryTile extends StatelessWidget {
  final Event event;
  final BorderRadius borderRadius;

  const _GalleryTile({required this.event, required this.borderRadius});

  @override
  Widget build(BuildContext context) {
    if (event.messageType == MessageTypes.Video) {
      return Material(
        clipBehavior: Clip.hardEdge,
        borderRadius: borderRadius,
        child: EventVideoPlayer(
          event,
          Theme.of(context).colorScheme.onSurface,
          Theme.of(context).colorScheme.primary,
          layout: .bubbles,
        ),
      );
    }
    return InkWell(
      onTap: () => showDialog(
        context: context,
        useRootNavigator: false,
        builder: (_) => ImageViewer(event, outerContext: context),
      ),
      borderRadius: borderRadius,
      child: Material(
        clipBehavior: Clip.hardEdge,
        borderRadius: borderRadius,
        child: MxcImage(
          event: event,
          uri: event.isAttachmentEncrypted
              ? null
              : event.attachmentOrThumbnailMxcUrl(getThumbnail: true),
          width: 128,
          height: 128,
          fit: BoxFit.cover,
          animated: true,
          isThumbnail: true,
        ),
      ),
    );
  }
}
