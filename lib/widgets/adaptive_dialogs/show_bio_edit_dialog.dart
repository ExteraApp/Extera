import 'package:collection/collection.dart';

import 'package:emojis/emoji.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/utils/adaptive_bottom_sheet.dart';
import 'package:extera_next/utils/image_packs_extension.dart';
import 'package:extera_next/widgets/adaptive_dialogs/dialog_text_field.dart';
import 'package:extera_next/widgets/emoji_picker.dart';
import 'package:extera_next/widgets/matrix.dart';
import 'package:extera_next/widgets/mxc_image.dart';

Future<String?> showBioEditDialog({
  required BuildContext context,
  String? initialText,
}) {
  return showAdaptiveDialog<String>(
    context: context,
    builder: (context) => _BioEditorDialog(initialText: initialText),
  );
}

class _BioEditorDialog extends StatefulWidget {
  final String? initialText;

  const _BioEditorDialog({required this.initialText});

  @override
  State<_BioEditorDialog> createState() => _BioEditorDialogState();
}

class _BioEditorDialogState extends State<_BioEditorDialog> {
  late final TextEditingController textController = TextEditingController(
    text: widget.initialText,
  );

  Future<void> _emojiPickerAction() async {
    FocusScope.of(context).unfocus();
    final imagePacks = Matrix.of(
      context,
    ).client.getGlobalImagePacks(ImagePackUsage.emoticon);
    final recentEmojis = Matrix.of(context).client.recentEmojis.entries
        .sortedByCompare((element) => element.value, (a, b) => b - a)
        .map((entry) => entry.key)
        .map((recent) {
          // MXC custom emoji
          if (recent.startsWith('mxc://')) {
            for (final entry in imagePacks.entries) {
              for (final imgEntry in entry.value.images.entries) {
                final url = imgEntry.value.url.toString();
                if (url == recent) {
                  return PickerEmoji.custom(
                    name: imgEntry.key,
                    customData: url,
                    categoryId: entry.key,
                  );
                }
              }
            }

            // fallback: keep the MXC url as custom data
            return PickerEmoji.custom(
              name: recent,
              customData: recent,
              categoryId: null,
            );
          }

          // Try to find a matching standard Emoji by char, name or shortName
          Emoji? found;
          final all = Emoji.all();
          try {
            found = all.firstWhere(
              (e) =>
                  e.char == recent || e.name == recent || e.shortName == recent,
            );
          } catch (_) {
            found = null;
          }

          if (found != null) {
            return PickerEmoji.standard(found);
          }

          // fallback: treat as custom string
          return PickerEmoji.custom(
            name: recent,
            customData: recent,
            categoryId: null,
          );
        })
        .toList();

    await showAdaptiveBottomSheet<void>(
      context: context,
      builder: (context) => Scaffold(
        appBar: AppBar(
          title: Text(L10n.of(context).emojis),
          leading: CloseButton(onPressed: () => Navigator.of(context).pop()),
        ),
        body: SizedBox(
          height: double.infinity,
          child: MatrixEmojiPicker(
            onEmojiSelected: _typeEmoji,
            onBackspacePressed: _emojiBackspace,
            recentEmojis: recentEmojis,
            customCategories: imagePacks.entries
                .map(
                  (entry) => CustomCategory(
                    id: entry.key,
                    name: entry.value.pack.displayName!,
                    icon: MxcImage(
                      uri: entry.value.images.values.first.url,
                      width: 32,
                      height: 32,
                      cacheKey: entry.value.images.values.first.url.toString(),
                    ),
                    emojis: entry.value.images.map((name, content) {
                      return MapEntry(name, content.url.toString());
                    }),
                  ),
                )
                .toList(),
            customEmojiBuilder: (context, name, size) {
              return MxcImage(
                uri: Uri.parse(name),
                width: 32,
                height: 32,
                cacheKey: name,
                animated: true,
              );
            },
          ),
        ),
      ),
    );
  }

  void _typeEmoji(Category? _, PickerEmoji emoji) {
    Matrix.of(
      context,
    ).client.addRecentEmoji(emoji.customData ?? emoji.standardEmoji!.char);
    if (emoji.type == .custom) {
      final text = textController.text;
      final selection = textController.selection;

      final customId = emoji.customId ?? emoji.customData ?? '';
      final insertPack = emoji.categoryId;

      var isUnique = true;
      if (customId.isNotEmpty && insertPack != null) {
        final emotePacks = Matrix.of(
          context,
        ).client.getGlobalImagePacks(ImagePackUsage.emoticon);
        for (final pack in emotePacks.entries) {
          if (pack.key == insertPack) continue;
          for (final emote in pack.value.images.entries) {
            if (emote.key == customId) {
              isUnique = false;
              break;
            }
          }
          if (!isUnique) break;
        }
      }

      final packPrefix = (!isUnique && insertPack != null)
          ? '$insertPack~'
          : '';
      final insertText = ':$packPrefix$customId: ';

      final start = (selection.isValid ? selection.start : text.length).clamp(
        0,
        text.length,
      );
      final end = (selection.isValid ? selection.end : text.length).clamp(
        0,
        text.length,
      );

      final newText = text.isEmpty
          ? insertText
          : text.replaceRange(start, end, insertText);
      final cursorOffset = (start + insertText.length).clamp(0, newText.length);

      textController.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: cursorOffset),
      );
      return;
    }
    final text = textController.text;
    final selection = textController.selection;
    final char = emoji.standardEmoji!.char;
    final newText = textController.text.isEmpty
        ? char
        : text.replaceRange(selection.start, selection.end, char);
    textController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        // don't forget an UTF-8 combined emoji might have a length > 1
        offset: selection.baseOffset + char.length,
      ),
    );
  }

  void _emojiBackspace() {
    textController
      ..text = textController.text.characters.skipLast(1).toString()
      ..selection = TextSelection.fromPosition(
        TextPosition(offset: textController.text.length),
      );
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 512),
      child: AlertDialog.adaptive(
        title: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 256),
          child: Text(L10n.of(context).editAbout),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 256),
          child: DialogTextField(
            hintText: L10n.of(context).aboutExample,
            controller: textController,
            initialText: widget.initialText,
            minLines: 3,
            maxLines: null,
            maxLength: 2048,
            counterText: '',
          ),
        ),
        actions: [
          Row(
            mainAxisSize: MainAxisSize.max,
            children: [
              IconButton(
                icon: const Icon(Icons.emoji_emotions_outlined),
                tooltip: L10n.of(context).emojis,
                onPressed: _emojiPickerAction,
              ),
              const Spacer(),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(null),
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24.0),
                  ),
                ),
                child: Text(L10n.of(context).cancel),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(textController.text),
                autofocus: true,
                child: Text(L10n.of(context).ok),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    textController.dispose();
    super.dispose();
  }
}
