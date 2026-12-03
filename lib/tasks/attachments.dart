import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_theme.dart';
import 'form_buttons.dart';
import 'task.dart';
import '../files/arriving_file.dart';
import '../widgets/slide_switcher.dart';

/// Opens [file] in its own app (a PDF in Preview, say).
Future<void> openInDefaultApp(File file) => launchUrl(Uri.file(file.path));

/// Asks where to save a copy of [attachment] (named as it was picked),
/// then copies [file] there.
Future<void> downloadAttachment(Attachment attachment, File file) async {
  final location = await getSaveLocation(suggestedName: attachment.name);
  if (location == null) return; // Cancelled.
  await file.copy(location.path);
}

/// A task's attachments as a grid of square tiles, three to a row, with an
/// Add tile at the end. Images show as pictures and open in a viewer;
/// other files (PDFs) show their name and open in their app. Hovering a
/// tile shows Download; while [editing], each shows a ✕ to remove it.
class AttachmentGrid extends StatelessWidget {
  const AttachmentGrid({
    super.key,
    required this.attachments,
    required this.fileOf,
    required this.onAdd,
    required this.onRemove,
    this.editing = false,
    this.addTooltip = 'Add images or PDFs',
  });

  /// The upload tile's tooltip: what can be added.
  final String addTooltip;

  final List<Attachment> attachments;

  /// Removing: every tile shows a ✕ (and no Download).
  final bool editing;

  /// Where an attachment's copy is on disk.
  final File Function(Attachment) fileOf;

  /// Null for no upload tile (files that can't be changed).
  final VoidCallback? onAdd;
  final ValueChanged<Attachment> onRemove;

  /// Tiles to a row, across the form (the upload tile is one too).
  static const _columns = 8;
  static const _gap = 8.0;

  void _open(BuildContext context, Attachment a) {
    if (!a.isImage) {
      openInDefaultApp(fileOf(a));
      return;
    }
    final images = attachments.where((x) => x.isImage).toList();
    showAttachmentViewer(
      context,
      images: images,
      index: images.indexOf(a),
      fileOf: fileOf,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final side = (constraints.maxWidth - _gap * (_columns - 1)) / _columns;
      return Wrap(
        spacing: _gap,
        runSpacing: _gap,
        children: [
          for (final a in attachments)
            SizedBox.square(
              dimension: side,
              child: _AttachmentTile(
                attachment: a,
                file: fileOf(a),
                onOpen: () => _open(context, a),
                editing: editing,
                onRemove: () => onRemove(a),
              ),
            ),
          // Last in the grid, the size of a tile.
          if (onAdd case final add?)
            SizedBox.square(
              dimension: side,
              child: _UploadArea(onPressed: add, tooltip: addTooltip),
            ),
        ],
      );
    },
  );
}

/// The upload tile after the attachments: a dashed outline and the
/// paperclip.
class _UploadArea extends StatelessWidget {
  const _UploadArea({required this.onPressed, required this.tooltip});
  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    waitDuration: const Duration(milliseconds: 600),
    child: CustomPaint(
      foregroundPainter: DashedBorder(context.colors.formBorder),
      child: SizedBox.expand(
        child: TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(borderRadius: formRadius),
            padding: EdgeInsets.zero,
            foregroundColor: context.colors.placeholder,
            overlayColor: context.colors.text,
          ),
          // Just the paperclip: the tiles are small (the tooltip says
          // what it's for).
          child: const Icon(Symbols.attach_file, size: 18),
        ),
      ),
    ),
  );
}

/// A dashed 1px outline with the app's corner radius, for upload areas
/// (as a [CustomPaint.foregroundPainter]).
class DashedBorder extends CustomPainter {
  const DashedBorder(this.color);
  final Color color;

  static const _dash = 5.0, _space = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final outline = Path()
      ..addRRect(formRadius.toRRect(Offset.zero & size).deflate(0.5));
    for (final metric in outline.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += _dash + _space) {
        canvas.drawPath(metric.extractPath(d, d + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(DashedBorder old) => old.color != color;
}

class _AttachmentTile extends StatefulWidget {
  const _AttachmentTile({
    required this.attachment,
    required this.file,
    required this.onOpen,
    required this.onRemove,
    required this.editing,
  });

  final Attachment attachment;
  final bool editing;
  final File file;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  State<_AttachmentTile> createState() => _AttachmentTileState();
}

class _AttachmentTileState extends State<_AttachmentTile> {
  bool _hover = false;

  /// The pointer is on the ✕: the tile is outlined red, to show what
  /// goes.
  bool _removeHover = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.attachment;
    final content = a.isImage
        ? ArrivingFile(
            file: widget.file,
            builder: (context) => Image.file(
              widget.file,
              fit: BoxFit.cover,
              cacheWidth: 400,
              frameBuilder: (_, child, frame, syncLoaded) =>
                  frame == null && !syncLoaded
                  ? ColoredBox(color: context.colors.hover)
                  : child,
              errorBuilder: (_, _, _) => _missing(context),
            ),
          )
        : _document(context, a);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Tooltip(
        message: a.name,
        waitDuration: const Duration(milliseconds: 600),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(borderRadius: formRadius, child: content),
            // The outline, over the picture's edge; the open click.
            Material(
              type: MaterialType.transparency,
              shape: RoundedRectangleBorder(
                borderRadius: formRadius,
                side: widget.editing && _removeHover
                    ? BorderSide(color: deleteColor, width: 2)
                    : BorderSide(color: context.colors.formBorder),
              ),
              child: InkWell(
                customBorder: formShape,
                onTap: widget.onOpen,
                mouseCursor: SystemMouseCursors.click,
              ),
            ),
            // Editing: a ✕ on every tile. Otherwise Download, on hover.
            if (widget.editing)
              Positioned(
                top: 3,
                right: 3,
                // Red, with dark ✕, like the delete buttons.
                child: MouseRegion(
                  onEnter: (_) => setState(() => _removeHover = true),
                  onExit: (_) => setState(() => _removeHover = false),
                  child: _overlayButton(
                    'Remove',
                    Symbols.close,
                    widget.onRemove,
                    fill: deleteColor,
                    iconColor: accentText,
                  ),
                ),
              )
            else if (_hover)
              Positioned(
                top: 3,
                right: 3,
                child: _overlayButton(
                  'Download',
                  Symbols.download,
                  () => downloadAttachment(widget.attachment, widget.file),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// A small square button over the tile's corner.
  Widget _overlayButton(
    String tooltip,
    IconData icon,
    VoidCallback onTap, {
    Color? fill,
    Color? iconColor,
  }) => Tooltip(
    message: tooltip,
    child: Material(
      color: fill ?? context.colors.divider,
      shape: formShape,
      child: InkWell(
        customBorder: formShape,
        onTap: onTap,
        // Small, for the small tiles.
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Icon(icon, size: 12, color: iconColor ?? context.colors.text),
        ),
      ),
    ),
  );

  /// A document's tile: its file type in letters ("PDF", "DOCX", "XLSX",
  /// "TXT"), clearer at this size than an icon; a document icon only when
  /// the file has no extension. Its name shows on hover; the tiles are too
  /// small for it.
  Widget _document(BuildContext context, Attachment a) => ColoredBox(
    color: context.colors.hover,
    child: Center(
      child: a.extension.isEmpty
          ? Icon(Symbols.draft, size: 20, color: context.colors.text)
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              // A long extension shrinks to fit rather than wrapping.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  a.extension.toUpperCase(),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w400,
                    letterSpacing: 0.5,
                    color: context.colors.text,
                  ),
                ),
              ),
            ),
    ),
  );

  Widget _missing(BuildContext context) => ColoredBox(
    color: context.colors.hover,
    child: Center(
      child: Icon(Symbols.broken_image, color: context.colors.mutedText),
    ),
  );
}

/// Shows [images] in a modal, starting at [index]: one at a time, as big
/// as the window allows, with ← → (buttons or keys) between them. Escape,
/// ✕ or a click outside the picture closes it.
Future<void> showAttachmentViewer(
  BuildContext context, {
  required List<Attachment> images,
  required int index,
  required File Function(Attachment) fileOf,
}) => showDialog(
  context: context,
  barrierColor: Colors.black87,
  builder: (_) =>
      _AttachmentViewer(images: images, index: index, fileOf: fileOf),
);

class _AttachmentViewer extends StatefulWidget {
  const _AttachmentViewer({
    required this.images,
    required this.index,
    required this.fileOf,
  });

  final List<Attachment> images;
  final int index;
  final File Function(Attachment) fileOf;

  @override
  State<_AttachmentViewer> createState() => _AttachmentViewerState();
}

class _AttachmentViewerState extends State<_AttachmentViewer> {
  late int _index = widget.index.clamp(0, widget.images.length - 1);

  bool get _many => widget.images.length > 1;

  /// Steps taken (Next +1, Previous -1, not wrapping round), so a step
  /// back slides the reverse way even past the first or last picture.
  int _position = 0;

  void _step(int by) {
    setState(() {
      _position += by;
      _index = (_index + by) % widget.images.length;
    });
    _loadAround();
  }

  /// Pictures are decoded at most the window's size in pixels (a big
  /// photo at full size takes tens of MB, and a few of those overflow
  /// Flutter's image cache, so they'd decode again, popping in).
  Size? _decodeSize;

  /// The pictures near the one shown ([_reach] either side), held in
  /// memory (a listener keeps each live in the image cache) so stepping
  /// to one shows it at once instead of decoding it as it slides in.
  /// Pictures further away are let go, so a task with many images holds
  /// only a few at a time.
  final _loaded = <String, (ImageStream, ImageStreamListener)>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = _windowPixels();
    if (size != _decodeSize) {
      // A new size is a new decode: let go of the old ones.
      _decodeSize = size;
      _release();
    }
    _loadAround();
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  void _release() {
    for (final (stream, listener) in _loaded.values) {
      stream.removeListener(listener);
    }
    _loaded.clear();
  }

  Size _windowPixels() =>
      MediaQuery.sizeOf(context) * MediaQuery.devicePixelRatioOf(context);

  ImageProvider _provider(Attachment image) {
    final size = _decodeSize ??= _windowPixels();
    return ResizeImage(
      FileImage(widget.fileOf(image)),
      width: size.width.ceil(),
      height: size.height.ceil(),
      // Fits inside the window (keeping its shape); never enlarged.
      policy: ResizeImagePolicy.fit,
      allowUpscaling: false,
    );
  }

  /// How many pictures either side of the one shown are kept loaded.
  static const _reach = 2;

  /// Loads (and keeps) the picture shown and the ones near it, so the
  /// next one is ready to slide in rather than appearing partway
  /// through, and lets go of the rest.
  void _loadAround() {
    final n = widget.images.length;
    final near = {
      for (var d = -_reach; d <= _reach; d++)
        widget.images[((_index + d) % n + n) % n].file,
    };
    for (final file in _loaded.keys.where((f) => !near.contains(f)).toList()) {
      final (stream, listener) = _loaded.remove(file)!;
      stream.removeListener(listener);
    }
    for (final image in widget.images) {
      if (near.contains(image.file)) _keep(image);
    }
  }

  void _keep(Attachment image) {
    if (_loaded.containsKey(image.file)) return;
    // Not here yet (still arriving from storage): tried again later.
    if (!widget.fileOf(image).existsSync()) return;
    final stream = _provider(image)
        .resolve(createLocalImageConfiguration(context));
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (_, _) {},
      onError: (_, _) {
        stream.removeListener(listener);
        _loaded.remove(image.file);
      },
    );
    stream.addListener(listener);
    _loaded[image.file] = (stream, listener);
  }

  /// How far a swipe has gone sideways.
  double _swipe = 0;

  void _swipeStart(DragStartDetails _) => _swipe = 0;

  void _swipeUpdate(DragUpdateDetails d) => _swipe += d.delta.dx;

  /// Far enough (or fast enough): a swipe left shows the next picture,
  /// right the previous one, as if pushing them along.
  void _swipeEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (_swipe < -48 || v < -400) {
      _step(1);
    } else if (_swipe > 48 || v > 400) {
      _step(-1);
    }
    _swipe = 0;
  }

  Widget _button(String tooltip, IconData icon, VoidCallback onPressed) =>
      Tooltip(
        message: tooltip,
        child: Material(
          color: context.colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: formRadius,
            side: BorderSide(color: context.colors.formBorder),
          ),
          child: InkWell(
            customBorder: formShape,
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.all(7),
              child: Icon(icon, size: 18, color: context.colors.text),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 700;
    final image = widget.images[_index];
    final file = widget.fileOf(image);
    return CallbackShortcuts(
      bindings: {
        if (_many) ...{
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _step(-1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => _step(1),
        },
      },
      child: Focus(
        autofocus: true,
        child: Stack(
          children: [
            // A click anywhere but the picture closes it.
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.pop(context),
                // Swiping (a drag, or two fingers on a trackpad) steps
                // to the next or previous picture.
                onHorizontalDragStart: _many ? _swipeStart : null,
                onHorizontalDragUpdate: _many ? _swipeUpdate : null,
                onHorizontalDragEnd: _many ? _swipeEnd : null,
              ),
            ),
            Positioned.fill(
              child: Padding(
                // Narrow (under 700px): nearly the window's full width,
                // with Previous and Next underneath instead of beside it.
                padding: narrow
                    ? EdgeInsets.fromLTRB(16, 64, 16, _many ? 72 : 40)
                    : const EdgeInsets.fromLTRB(72, 64, 72, 40),
                // Stepping: the old picture slides out the way you went
                // and the new one slides in behind it, like the Focus
                // timer's task line but sideways and fading; cut off at
                // the pictures' area.
                child: ClipRect(
                  child: SlideSwitcher(
                    axis: Axis.horizontal,
                    // Fading out as it leaves, in as it comes.
                    fade: true,
                    slideKey: ValueKey(_index),
                    order: _position,
                    child: Center(
                      child: GestureDetector(
                        // Clicking the picture itself keeps it open.
                        onTap: () {},
                        onHorizontalDragStart: _many ? _swipeStart : null,
                        onHorizontalDragUpdate: _many ? _swipeUpdate : null,
                        onHorizontalDragEnd: _many ? _swipeEnd : null,
                        child: ClipRRect(
                          borderRadius: formRadius,
                          child: ArrivingFile(
                            file: file,
                            builder: (context) => Image(
                              image: _provider(image),
                              key: ValueKey(image.file),
                              // Shown at once when loaded (see _loaded).
                              gaplessPlayback: true,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.medium,
                              errorBuilder: (_, _, _) => Icon(
                                Symbols.broken_image,
                                size: 48,
                                color: context.colors.mutedText,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Its name (and place among them), Open, and ✕ along the top.
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: Row(
                spacing: 8,
                children: [
                  // All the room the buttons don't use, the name at its
                  // left: the buttons sit right at the edge. (A Spacer
                  // beside a Flexible got half the room, pulling them in.)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: context.colors.surface,
                          borderRadius: formRadius,
                          border: Border.all(color: context.colors.formBorder),
                        ),
                        child: Text(
                          _many
                              ? '${image.name}  ·  ${_index + 1} of '
                                    '${widget.images.length}'
                              : image.name,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: context.colors.text,
                          ),
                        ),
                      ),
                    ),
                  ),
                  _button(
                    'Download',
                    Symbols.download,
                    () => downloadAttachment(image, file),
                  ),
                  _button(
                    'Open in default app',
                    Symbols.open_in_new,
                    () => openInDefaultApp(file),
                  ),
                  _button('Close', Symbols.close, () => Navigator.pop(context)),
                ],
              ),
            ),
            if (_many && narrow)
              Positioned(
                left: 0,
                right: 0,
                bottom: 24,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 8,
                  children: [
                    _button('Previous', Symbols.chevron_left, () => _step(-1)),
                    _button('Next', Symbols.chevron_right, () => _step(1)),
                  ],
                ),
              ),
            if (_many && !narrow) ...[
              Positioned(
                left: 16,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _button(
                    'Previous',
                    Symbols.chevron_left,
                    () => _step(-1),
                  ),
                ),
              ),
              Positioned(
                right: 16,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _button('Next', Symbols.chevron_right, () => _step(1)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
