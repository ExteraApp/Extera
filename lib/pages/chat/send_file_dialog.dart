import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:html_unescape/html_unescape.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:matrix/src/utils/markdown.dart';
import 'package:mime/mime.dart';

import 'package:extera_next/config/app_config.dart';
import 'package:extera_next/config/app_settings.dart';
import 'package:extera_next/generated/l10n/l10n.dart';
import 'package:extera_next/utils/clean_exif.dart';
import 'package:extera_next/utils/foreground_task_manager.dart';
import 'package:extera_next/utils/loading_snackbar_extension.dart';
import 'package:extera_next/utils/localized_exception_extension.dart';
import 'package:extera_next/utils/matrix_sdk_extensions/matrix_file_extension.dart';
import 'package:extera_next/utils/platform_infos.dart';
import 'package:extera_next/utils/size_string.dart';
import 'package:extera_next/widgets/adaptive_dialogs/dialog_text_field.dart';
import 'package:extera_next/widgets/adaptive_dialogs/image_editor_dialog.dart';
import 'package:extera_next/widgets/matrix.dart';
import '../../utils/resize_video.dart';

// ignore: implementation_imports
// ignore: depend_on_referenced_packages

class SendFileDialog extends StatefulWidget {
  final Room room;
  final Thread? thread;
  final List<XFile> files;
  final BuildContext outerContext;
  final Event? replyEvent;
  final void Function()? onClearReply;

  const SendFileDialog({
    required this.room,
    required this.thread,
    required this.files,
    required this.outerContext,
    this.onClearReply,
    this.replyEvent,
    super.key,
  });

  @override
  SendFileDialogState createState() => SendFileDialogState();
}

class SendFileDialogState extends State<SendFileDialog> {
  bool compress = true;
  bool isSending = false;
  String? contentWarning;

  /// Images smaller than 20kb don't need compression.
  static const int minSizeToCompress = 20 * 1000;

  final TextEditingController _labelTextController = TextEditingController();

  Future<void> _send() async {
    final scaffoldMessenger = ScaffoldMessenger.of(widget.outerContext);
    final l10n = L10n.of(context);
    final convertLinebreaks = Matrix.of(
      context,
    ).client.convertLinebreaksInFormatting;

    try {
      setState(() {
        isSending = true;
      });
      final clientConfig = await widget.room.client.getConfig();
      final maxUploadSize = clientConfig.mUploadSize ?? 100 * 1000 * 1000;

      if (mounted) {
        Navigator.of(context, rootNavigator: false).pop();
      }

      await ForegroundTaskManager.startFileUpload(context);

      final useGalleries =
          AppSettings.useExperimentalGalleries.value && widget.files.length > 1;

      if (useGalleries) {
        await _sendGallery(
          scaffoldMessenger,
          l10n,
          maxUploadSize,
          convertLinebreaks,
        );
      } else {
        for (final xfile in widget.files) {
          final MatrixFile file;
          MatrixImageFile? thumbnail;
          final length = await xfile.length();
          final mimeType = xfile.mimeType ?? lookupMimeType(xfile.path);
          final name = xfile.name.isNotEmpty
              ? xfile.name
              : "file.${mimeType!.split('/').last}";

          // If file is a video, shrink it!
          if (PlatformInfos.isMobile &&
              mimeType != null &&
              mimeType.startsWith('video') &&
              length > minSizeToCompress &&
              compress) {
            scaffoldMessenger.showLoadingSnackBar(l10n.compressVideo);
            file = await xfile.resizeVideo();
          } else if (mimeType != null &&
              mimeType.startsWith('image') &&
              AppSettings.cleanExif.value) {
            if (length > maxUploadSize) {
              throw FileTooBigMatrixException(length, maxUploadSize);
            }

            // Else we just create a MatrixFile
            file = MatrixFile(
              bytes: Uint8List.fromList(
                ExifCleaner.removeExifData(await xfile.readAsBytes()),
              ),
              name: name,
              mimeType: mimeType,
            ).detectFileType;
          } else {
            if (length > maxUploadSize) {
              throw FileTooBigMatrixException(length, maxUploadSize);
            }

            // Else we just create a MatrixFile
            file = MatrixFile(
              bytes: await xfile.readAsBytes(),
              name: name,
              mimeType: mimeType,
            ).detectFileType;
          }

          if (file.bytes.length > maxUploadSize) {
            throw FileTooBigMatrixException(length, maxUploadSize);
          }

          if (PlatformInfos.isMobile &&
              mimeType != null &&
              mimeType.startsWith('video')) {
            try {
              scaffoldMessenger.showLoadingSnackBar(
                l10n.generatingVideoThumbnail,
              );
              thumbnail = await xfile.getVideoThumbnail();
            } catch (e) {
              Logs().e("Failed to generate video thumbnail", e);
              scaffoldMessenger.showLoadingSnackBar(
                e.toLocalizedString(widget.outerContext),
              );
            }
          }

          if (widget.files.length > 1) {
            scaffoldMessenger.showLoadingSnackBar(
              l10n.sendingAttachmentCountOfCount(
                widget.files.indexOf(xfile) + 1,
                widget.files.length,
              ),
            );
          } else {
            scaffoldMessenger.clearSnackBars();
          }

          final label = _labelTextController.text.trim();
          final extraContent = <String, dynamic>{};

          if (contentWarning != null) {
            extraContent['town.robin.msc3725.content_warning'] = {
              'type': contentWarning,
            };
            extraContent['page.codeberg.everypizza.msc4193.spoiler'] = true;
          }

          if (label.isNotEmpty) {
            extraContent['body'] = label;
            final html = markdown(
              label,
              getEmotePacks: () =>
                  widget.room.getImagePacksFlat(ImagePackUsage.emoticon),
              getMention: widget.room.getMention,
              convertLinebreaks: convertLinebreaks,
            );

            // if the decoded html is the same as the body, there is no need in sending a formatted message
            if (HtmlUnescape().convert(
                  html.replaceAll(RegExp(r'<br />\n?'), '\n'),
                ) !=
                label) {
              extraContent['format'] = 'org.matrix.custom.html';
              extraContent['formatted_body'] = html;
            }
          }

          if (widget.replyEvent != null) {
            extraContent['m.relates_to'] = {
              'm.in_reply_to': {'event_id': widget.replyEvent!.eventId},
            };
          }

          widget.onClearReply?.call();

          try {
            await widget.room.sendFileEvent(
              file,
              thumbnail: thumbnail,
              shrinkImageMaxDimension: compress ? 1600 : null,
              extraContent: extraContent,
              threadLastEventId:
                  widget.thread?.lastEvent?.eventId ??
                  widget.thread?.rootEvent.eventId,
              threadRootEventId: widget.thread?.rootEvent.eventId,
            );
          } on MatrixException catch (e) {
            final retryAfterMs = e.retryAfterMs;
            if (e.error != MatrixError.M_LIMIT_EXCEEDED ||
                retryAfterMs == null) {
              rethrow;
            }
            final retryAfterDuration = Duration(
              milliseconds: retryAfterMs + 1000,
            );

            scaffoldMessenger.showSnackBar(
              SnackBar(
                content: Text(
                  l10n.serverLimitReached(retryAfterDuration.inSeconds),
                ),
              ),
            );
            await Future.delayed(retryAfterDuration);

            scaffoldMessenger.showLoadingSnackBar(l10n.sendingAttachment);

            await widget.room.sendFileEvent(
              file,
              thumbnail: thumbnail,
              shrinkImageMaxDimension: compress ? 1600 : null,
              extraContent: extraContent,
              threadLastEventId:
                  widget.thread?.lastEvent?.eventId ??
                  widget.thread?.rootEvent.eventId,
              threadRootEventId: widget.thread?.rootEvent.eventId,
            );
          }
        }
      }
      scaffoldMessenger.clearSnackBars();
      await ForegroundTaskManager.stopTask(taskType: .fileUpload);
    } catch (e) {
      Logs().e('error on send', e);
      if (mounted) {
        setState(() {
          isSending = false;
        });
      }
      scaffoldMessenger.clearSnackBars();
      final theme = Theme.of(widget.outerContext);
      scaffoldMessenger.showSnackBar(
        SnackBar(
          backgroundColor: theme.colorScheme.errorContainer,
          closeIconColor: theme.colorScheme.onErrorContainer,
          content: Text(
            e.toLocalizedString(widget.outerContext),
            style: TextStyle(color: theme.colorScheme.onErrorContainer),
          ),
          duration: const Duration(seconds: 30),
          showCloseIcon: true,
        ),
      );
      rethrow;
    }

    return;
  }

  Future<String> _calcCombinedFileSize() async {
    final lengths = await Future.wait(
      widget.files.map((file) => file.length()),
    );
    return lengths.fold<double>(0, (p, length) => p + length).sizeString;
  }

  /// Prepares a single [XFile] exactly like the per-file send path (EXIF
  /// cleaning, video compression, video thumbnails) and uploads it, returning
  /// the MSC4274 item content map. Mirrors the upload/encryption/content
  /// building of [Room.sendFileEvent].
  Future<Map<String, dynamic>> _prepareGalleryItem({
    required ScaffoldMessengerState scaffoldMessenger,
    required L10n l10n,
    required int maxUploadSize,
    required XFile xfile,
  }) async {
    final length = await xfile.length();
    final mimeType = xfile.mimeType ?? lookupMimeType(xfile.path);
    final name = xfile.name.isNotEmpty
        ? xfile.name
        : "file.${mimeType!.split('/').last}";

    MatrixFile file;
    MatrixImageFile? thumbnail;

    // If file is a video, shrink it!
    if (PlatformInfos.isMobile &&
        mimeType != null &&
        mimeType.startsWith('video') &&
        length > minSizeToCompress &&
        compress) {
      scaffoldMessenger.showLoadingSnackBar(l10n.compressVideo);
      file = await xfile.resizeVideo();
    } else if (mimeType != null &&
        mimeType.startsWith('image') &&
        AppSettings.cleanExif.value) {
      if (length > maxUploadSize) {
        throw FileTooBigMatrixException(length, maxUploadSize);
      }

      file = MatrixFile(
        bytes: Uint8List.fromList(
          ExifCleaner.removeExifData(await xfile.readAsBytes()),
        ),
        name: name,
        mimeType: mimeType,
      ).detectFileType;
    } else {
      if (length > maxUploadSize) {
        throw FileTooBigMatrixException(length, maxUploadSize);
      }

      file = MatrixFile(
        bytes: await xfile.readAsBytes(),
        name: name,
        mimeType: mimeType,
      ).detectFileType;
    }

    if (file.bytes.length > maxUploadSize) {
      throw FileTooBigMatrixException(length, maxUploadSize);
    }

    if (PlatformInfos.isMobile &&
        mimeType != null &&
        mimeType.startsWith('video')) {
      try {
        scaffoldMessenger.showLoadingSnackBar(l10n.generatingVideoThumbnail);
        thumbnail = await xfile.getVideoThumbnail();
      } catch (e) {
        Logs().e("Failed to generate video thumbnail", e);
        scaffoldMessenger.showLoadingSnackBar(
          e.toLocalizedString(widget.outerContext),
        );
      }
    }

    scaffoldMessenger.showLoadingSnackBar(
      l10n.sendingAttachmentCountOfCount(
        widget.files.indexOf(xfile) + 1,
        widget.files.length,
      ),
    );

    final client = widget.room.client;

    // Shrink images and/or generate an image thumbnail like
    // Room.sendFileEvent does.
    if (file is MatrixImageFile && (thumbnail == null || compress)) {
      try {
        thumbnail ??= await file.generateThumbnail(
          nativeImplementations: client.nativeImplementations,
          customImageResizer: client.customImageResizer,
        );
        if (compress) {
          file = await MatrixImageFile.shrink(
            bytes: file.bytes,
            name: file.name,
            maxDimension: 1600,
            customImageResizer: client.customImageResizer,
            nativeImplementations: client.nativeImplementations,
          );
        }
        if (thumbnail != null && file.size < thumbnail.size) {
          thumbnail = null;
        }
      } catch (e, s) {
        Logs().e('Unable to shrink image before sending!', e, s);
      }
    }

    // Encrypt file and thumbnail when in an encrypted room, like
    // Room.sendFileEvent does.
    MatrixFile? uploadFile;
    MatrixFile? uploadThumbnail = thumbnail;
    EncryptedFile? encryptedFile;
    EncryptedFile? encryptedThumbnail;
    if (widget.room.encrypted && client.fileEncryptionEnabled) {
      encryptedFile = await file.encrypt();
      uploadFile = encryptedFile.toMatrixFile();
      if (thumbnail != null) {
        encryptedThumbnail = await thumbnail.encrypt();
        uploadThumbnail = encryptedThumbnail.toMatrixFile();
      }
    }

    final uploadResp = await client.uploadContent(
      (uploadFile ?? file).bytes,
      filename: (uploadFile ?? file).name,
      contentType: (uploadFile ?? file).mimeType,
    );
    final thumbnailUploadResp = uploadThumbnail != null
        ? await client.uploadContent(
            uploadThumbnail.bytes,
            filename: uploadThumbnail.name,
            contentType: uploadThumbnail.mimeType,
          )
        : null;

    final itemtype = MatrixFile.msgTypeFromMime(file.mimeType);

    return {
      'itemtype': itemtype,
      'body': file.name,
      'filename': file.name,
      if (encryptedFile == null) 'url': uploadResp.toString(),
      if (encryptedFile != null)
        'file': {
          'url': uploadResp.toString(),
          'mimetype': file.mimeType,
          'v': 'v2',
          'key': {
            'alg': 'A256CTR',
            'ext': true,
            'k': encryptedFile.k,
            'key_ops': ['encrypt', 'decrypt'],
            'kty': 'oct',
          },
          'iv': encryptedFile.iv,
          'hashes': {'sha256': encryptedFile.sha256},
        },
      'info': {
        ...file.info,
        if (thumbnail != null && encryptedThumbnail == null)
          'thumbnail_url': thumbnailUploadResp.toString(),
        if (thumbnail != null && encryptedThumbnail != null)
          'thumbnail_file': {
            'url': thumbnailUploadResp.toString(),
            'mimetype': thumbnail.mimeType,
            'v': 'v2',
            'key': {
              'alg': 'A256CTR',
              'ext': true,
              'k': encryptedThumbnail.k,
              'key_ops': ['encrypt', 'decrypt'],
              'kty': 'oct',
            },
            'iv': encryptedThumbnail.iv,
            'hashes': {'sha256': encryptedThumbnail.sha256},
          },
        if (thumbnail != null) 'thumbnail_info': thumbnail.info,
        if (thumbnail?.blurhash != null &&
            ((file is MatrixImageFile && file.blurhash == null) ||
                file is MatrixVideoFile))
          'xyz.amorgan.blurhash': thumbnail!.blurhash,
      },
    };
  }

  /// Sends all files as a single MSC4274 gallery event.
  Future<void> _sendGallery(
    ScaffoldMessengerState scaffoldMessenger,
    L10n l10n,
    int maxUploadSize,
    bool convertLinebreaks,
  ) async {
    final items = <Map<String, dynamic>>[];
    for (final xfile in widget.files) {
      items.add(
        await _prepareGalleryItem(
          scaffoldMessenger: scaffoldMessenger,
          l10n: l10n,
          maxUploadSize: maxUploadSize,
          xfile: xfile,
        ),
      );
    }

    final label = _labelTextController.text.trim();

    final content = <String, dynamic>{
      'msgtype': MessageTypes.Gallery,
      'body': label,
      'itemtypes': items,
      ...extraGalleryContent(label, convertLinebreaks),
    };

    widget.onClearReply?.call();

    final txid = widget.room.client.generateUniqueTransactionId();
    try {
      await widget.room.sendEvent(
        content,
        txid: txid,
        threadRootEventId: widget.thread?.rootEvent.eventId,
        threadLastEventId:
            widget.thread?.lastEvent?.eventId ??
            widget.thread?.rootEvent.eventId,
      );
    } on MatrixException catch (e) {
      final retryAfterMs = e.retryAfterMs;
      if (e.error != MatrixError.M_LIMIT_EXCEEDED || retryAfterMs == null) {
        rethrow;
      }
      final retryAfterDuration = Duration(milliseconds: retryAfterMs + 1000);

      scaffoldMessenger.showSnackBar(
        SnackBar(
          content: Text(l10n.serverLimitReached(retryAfterDuration.inSeconds)),
        ),
      );
      await Future.delayed(retryAfterDuration);

      scaffoldMessenger.showLoadingSnackBar(l10n.sendingAttachment);

      await widget.room.sendEvent(
        content,
        txid: txid,
        threadRootEventId: widget.thread?.rootEvent.eventId,
        threadLastEventId:
            widget.thread?.lastEvent?.eventId ??
            widget.thread?.rootEvent.eventId,
      );
    }
  }

  /// Builds the caption/format/content-warning/reply keys for the gallery
  /// event content, mirroring the per-file extraContent logic.
  Map<String, dynamic> extraGalleryContent(
    String label,
    bool convertLinebreaks,
  ) {
    final extraContent = <String, dynamic>{};

    if (contentWarning != null) {
      extraContent['town.robin.msc3725.content_warning'] = {
        'type': contentWarning,
      };
      extraContent['page.codeberg.everypizza.msc4193.spoiler'] = true;
    }

    if (label.isNotEmpty) {
      final html = markdown(
        label,
        getEmotePacks: () =>
            widget.room.getImagePacksFlat(ImagePackUsage.emoticon),
        getMention: widget.room.getMention,
        convertLinebreaks: convertLinebreaks,
      );

      // if the decoded html is the same as the body, there is no need in sending a formatted message
      if (HtmlUnescape().convert(html.replaceAll(RegExp(r'<br />\n?'), '\n')) !=
          label) {
        extraContent['format'] = 'org.matrix.custom.html';
        extraContent['formatted_body'] = html;
      }
    }

    if (widget.replyEvent != null) {
      extraContent['m.relates_to'] = {
        'm.in_reply_to': {'event_id': widget.replyEvent!.eventId},
      };
    }

    return extraContent;
  }

  void editImage(int index) async {
    final file = widget.files[index];
    final edited = await showImageEditor(
      context: context,
      byteArray: await file.readAsBytes(),
    );
    if (edited == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(L10n.of(context).imageEditFailed)));
      return;
    }
    setState(() {
      widget.files[index] = XFile.fromData(
        edited,
        mimeType: file.mimeType,
        name: file.name,
        path: file.path,
      );
    });
  }

  @override
  void dispose() {
    _labelTextController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    var sendStr = L10n.of(context).sendFile;
    final uniqueFileType = widget.files
        .map((file) => file.mimeType ?? lookupMimeType(file.name))
        .map((mimeType) => mimeType?.split('/').first)
        .toSet()
        .singleOrNull;

    final fileName = widget.files.length == 1
        ? widget.files.single.name
        : L10n.of(context).countFiles(widget.files.length);
    final fileTypes = widget.files
        .map((file) => file.name.split('.').last)
        .toSet()
        .join(', ')
        .toUpperCase();

    if (uniqueFileType == 'image') {
      if (widget.files.length == 1) {
        sendStr = L10n.of(context).sendImage;
      } else {
        sendStr = L10n.of(context).sendImages(widget.files.length);
      }
    } else if (uniqueFileType == 'audio') {
      sendStr = L10n.of(context).sendAudio;
    } else if (uniqueFileType == 'video') {
      sendStr = L10n.of(context).sendVideo;
    }

    final compressionSupported =
        uniqueFileType != 'video' || PlatformInfos.isMobile;

    return FutureBuilder<String>(
      future: _calcCombinedFileSize(),
      builder: (context, snapshot) {
        final sizeString =
            snapshot.data ?? L10n.of(context).calculatingFileSize;

        return AlertDialog.adaptive(
          title: Text(sendStr),
          content: SizedBox(
            width: 256,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 12),
                  if (uniqueFileType == 'image')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16.0),
                      child: SizedBox(
                        height: 256,
                        child: Center(
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: widget.files.length,
                            scrollDirection: Axis.horizontal,
                            itemBuilder: (context, i) => Padding(
                              padding: const EdgeInsets.only(right: 8.0),
                              child: Material(
                                borderRadius: BorderRadius.circular(
                                  AppConfig.borderRadius / 2,
                                ),
                                color: Colors.black,
                                clipBehavior: Clip.hardEdge,
                                child: FutureBuilder(
                                  future: widget.files[i].readAsBytes(),
                                  builder: (context, snapshot) {
                                    final bytes = snapshot.data;
                                    if (bytes == null) {
                                      return const Center(
                                        child:
                                            CircularProgressIndicator.adaptive(),
                                      );
                                    }
                                    if (snapshot.error != null) {
                                      Logs().w(
                                        'Unable to preview image',
                                        snapshot.error,
                                        snapshot.stackTrace,
                                      );
                                      return const Center(
                                        child: SizedBox(
                                          width: 256,
                                          height: 256,
                                          child: Icon(
                                            Icons.broken_image_outlined,
                                            size: 64,
                                          ),
                                        ),
                                      );
                                    }
                                    return Stack(
                                      children: [
                                        Image.memory(
                                          bytes,
                                          height: 256,
                                          width: widget.files.length == 1
                                              ? 256 - 36
                                              : null,
                                          fit: BoxFit.contain,
                                          errorBuilder: (context, e, s) {
                                            Logs().w(
                                              'Unable to preview image',
                                              e,
                                              s,
                                            );
                                            return const Center(
                                              child: SizedBox(
                                                width: 256,
                                                height: 256,
                                                child: Icon(
                                                  Icons.broken_image_outlined,
                                                  size: 64,
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                        Positioned(
                                          right: 8,
                                          bottom: 8,
                                          child: IconButton.filledTonal(
                                            onPressed: () => editImage(i),
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (uniqueFileType != 'image')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16.0),
                      child: Row(
                        children: [
                          Icon(
                            uniqueFileType == null
                                ? Icons.description_outlined
                                : uniqueFileType == 'video'
                                ? Icons.video_file_outlined
                                : uniqueFileType == 'audio'
                                ? Icons.audio_file_outlined
                                : Icons.description_outlined,
                            size: 32,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  fileName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  '$sizeString - $fileTypes',
                                  style: theme.textTheme.labelSmall,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (widget.files.length == 1 ||
                      (AppSettings.useExperimentalGalleries.value &&
                          widget.files.length > 1))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8.0),
                      child: DialogTextField(
                        controller: _labelTextController,
                        labelText: L10n.of(context).optionalMessage,
                        keyboardType: .multiline,
                        textCapitalization: TextCapitalization.sentences,
                        spellCheckConfiguration: SpellCheckConfiguration(
                          spellCheckSuggestionsToolbarBuilder:
                              (context, state) => const SizedBox.shrink(),
                        ),
                        maxLength: 4096,
                        counterText: '',
                        textInputAction: AppSettings.sendOnEnter.value
                            ? .send
                            : null,
                        onSubmitted: (_) => _send(),
                        suffix: PopupMenuButton<String?>(
                          initialValue: contentWarning,
                          onSelected: (value) {
                            setState(() {
                              contentWarning = value;
                            });
                          },
                          icon: Icon(
                            contentWarning == null
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          tooltip: L10n.of(context).contentWarning,
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: null,
                              child: Text(L10n.of(context).none),
                            ),
                            PopupMenuItem(
                              value: "town.robin.msc3725.spoiler",
                              child: Text(
                                L10n.of(context).contentWarningSpoiler,
                              ),
                            ),
                            PopupMenuItem(
                              value: "town.robin.msc3725.nsfw",
                              child: Text(L10n.of(context).contentWarningNsfw),
                            ),
                            PopupMenuItem(
                              value: "town.robin.msc3725.graphic",
                              child: Text(
                                L10n.of(context).contentWarningGraphic,
                              ),
                            ),
                            PopupMenuItem(
                              value: "town.robin.msc3725.medical",
                              child: Text(
                                L10n.of(context).contentWarningMedical,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  // Workaround for SwitchListTile.adaptive crashes in CupertinoDialog
                  if ({'image', 'video'}.contains(uniqueFileType))
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Switch.adaptive(
                          value: compressionSupported && compress,
                          onChanged: compressionSupported
                              ? (v) => setState(() => compress = v)
                              : null,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    L10n.of(context).compress,
                                    style: theme.textTheme.titleMedium,
                                    textAlign: TextAlign.left,
                                  ),
                                ],
                              ),
                              if (!compress)
                                Text(
                                  ' ($sizeString)',
                                  style: theme.textTheme.labelSmall,
                                ),
                              if (!compressionSupported)
                                Text(
                                  L10n.of(context).notSupportedOnThisDevice,
                                  style: theme.textTheme.labelSmall,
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
          actions: <Widget>[
            if (!isSending)
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24.0),
                  ),
                ),
                onPressed: () =>
                    Navigator.of(context, rootNavigator: false).pop(),
                child: Text(L10n.of(context).cancel),
              ),
            if (!isSending)
              FilledButton(
                onPressed: _send,
                child: Text(L10n.of(context).send),
              ),
            if (isSending) const CircularProgressIndicator.adaptive(),
          ],
        );
      },
    );
  }
}
