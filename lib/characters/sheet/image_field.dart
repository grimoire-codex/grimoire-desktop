import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:flutter/material.dart';
import 'package:grimoire_client/grimoire_client.dart';
import 'package:path/path.dart' as p;

import '../../app/theme.dart';
import '../../widgets/async_body.dart';
import '../../widgets/grimoire_image.dart';
import 'binding.dart';
import 'sheet_scope.dart';

const _imageTypes = file_selector.XTypeGroup(
  label: 'Images',
  extensions: ['png', 'jpg', 'jpeg', 'webp', 'gif'],
);

/// Asks for a picture file; null when cancelled.
Future<Upload?> pickImage() async {
  final file = await file_selector.openFile(acceptedTypeGroups: const [_imageTypes]);
  if (file == null) return null;
  final ext = p.extension(file.name).toLowerCase().replaceFirst('.', '');
  return Upload(
    await file.readAsBytes(),
    filename: file.name,
    contentType: switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      _ => 'image/png',
    },
  );
}

/// An `image` field: the picture, and a way to set or remove it. Pictures
/// upload straight to the character rather than through the edit queue.
class ImageFieldBox extends StatefulWidget {
  const ImageFieldBox({super.key, required this.binding});

  final Binding binding;

  @override
  State<ImageFieldBox> createState() => _ImageFieldBoxState();
}

class _ImageFieldBoxState extends State<ImageFieldBox> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on GrimoireException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = SheetScope.of(context);
    final c = scope.controller;
    final value = widget.binding.value is String ? widget.binding.value! as String : '';
    final canEdit = c.editable && !scope.readOnly && scope.row == null;
    final name = widget.binding.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: BoxDecoration(
              color: GrimoireColors.card,
              border: Border.all(color: GrimoireColors.border),
              borderRadius: BorderRadius.circular(6),
            ),
            clipBehavior: Clip.antiAlias,
            child: value.isEmpty
                ? const Icon(Icons.image_outlined, color: GrimoireColors.textMuted)
                : Image(
                    image: GrimoireImage(
                      'character/${c.characterId}/image/$name/$value',
                      () => c.client.characterImage(c.characterId, name, value: value),
                    ),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
                  ),
          ),
        ),
        if (canEdit)
          Row(
            children: [
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                        final upload = await pickImage();
                        if (upload == null) return;
                        await c.client.uploadCharacterImage(c.characterId, name, upload);
                        await c.refresh();
                      }),
                child: Text(value.isEmpty ? 'Add picture' : 'Replace'),
              ),
              if (value.isNotEmpty)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                          await c.client.deleteCharacterImage(c.characterId, name);
                          await c.refresh();
                        }),
                  child: const Text('Remove'),
                ),
            ],
          ),
      ],
    );
  }
}
