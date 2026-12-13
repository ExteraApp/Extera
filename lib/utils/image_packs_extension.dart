import 'package:matrix/matrix.dart';
import 'package:slugify/slugify.dart';

extension ImagePackClientExtension on Client {
  /// All image packs usable without a room context: the personal pack from
  /// account data and room packs enabled globally via im.ponies.emote_rooms.
  Map<String, ImagePackContent> getGlobalImagePacks([ImagePackUsage? usage]) {
    // ported from the SDK's Room extension, without the current-room step
    final allMxcs = <Uri>{}; // used for easy deduplication
    final packs = <String, ImagePackContent>{};

    // first we add the user image pack
    _addImagePack(
      packs,
      allMxcs,
      accountData['im.ponies.user_emotes'],
      usage: usage,
      slug: 'user',
    );
    // next we add all the external image packs
    final packRooms = accountData['im.ponies.emote_rooms'];
    final rooms = packRooms?.content.tryGetMap<String, Object?>('rooms');
    if (packRooms != null && rooms != null) {
      for (final roomEntry in rooms.entries) {
        final roomId = roomEntry.key;
        final room = getRoomById(roomId);
        final roomEntryValue = roomEntry.value;
        if (room != null && roomEntryValue is Map<String, Object?>) {
          for (final stateKeyEntry in roomEntryValue.entries) {
            final stateKey = stateKeyEntry.key;
            final fallbackSlug =
                '${room.getLocalizedDisplayname()}-${stateKey.isNotEmpty ? '$stateKey-' : ''}${room.id}';
            _addImagePack(
              packs,
              allMxcs,
              room.getState('im.ponies.room_emotes', stateKey),
              room: room,
              usage: usage,
              slug: fallbackSlug,
            );
          }
        }
      }
    }
    return packs;
  }

  /// Flattened name -> mxc url map, as consumed by markdown()'s getEmotePacks.
  Map<String, Map<String, String>> getGlobalImagePacksFlat([
    ImagePackUsage? usage,
  ]) => getGlobalImagePacks(usage).map(
    (pack, content) => MapEntry(
      pack,
      content.images.map((name, image) => MapEntry(name, image.url.toString())),
    ),
  );
}

void _addImagePack(
  Map<String, ImagePackContent> packs,
  Set<Uri> allMxcs,
  BasicEvent? event, {
  Room? room,
  ImagePackUsage? usage,
  String? slug,
}) {
  if (event == null) return;
  final imagePack = event.parsedImagePackContent;
  final finalSlug = slugify(slug ?? 'pack');
  for (final entry in imagePack.images.entries) {
    final image = entry.value;
    if (allMxcs.contains(image.url)) {
      continue;
    }
    final imageUsage = image.usage ?? imagePack.pack.usage;
    if (usage != null && imageUsage != null && !imageUsage.contains(usage)) {
      continue;
    }
    packs
            .putIfAbsent(
              finalSlug,
              () => ImagePackContent.fromJson({})
                ..pack.displayName =
                    imagePack.pack.displayName ??
                    room?.getLocalizedDisplayname() ??
                    finalSlug
                ..pack.avatarUrl = imagePack.pack.avatarUrl ?? room?.avatar
                ..pack.attribution = imagePack.pack.attribution,
            )
            .images[entry.key] =
        image;
    allMxcs.add(image.url);
  }
}
