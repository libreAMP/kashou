import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class BlurredArt extends StatefulWidget {
  const BlurredArt({
    super.key,
    required this.image,
    required this.sigma,
    required this.tileMode,
    this.placeholder = const SizedBox.expand(),
  });

  final ImageProvider image;
  final double sigma;
  final TileMode tileMode;
  final Widget placeholder;

  @override
  State<BlurredArt> createState() => _BlurredArtState();
}

class _BlurredArtState extends State<BlurredArt> {
  static const _longSide = 160.0;

  ImageStream? _stream;
  late final _listener = ImageStreamListener(_onImage, onError: _onError);
  ui.Image? _source;
  ui.Image? _baked;
  Size? _size;
  int _turn = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(BlurredArt old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image) _resolve();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _source?.dispose();
    _baked?.dispose();
    super.dispose();
  }

  void _resolve() {
    final stream = ResizeImage.resizeIfNeeded(null, 160, widget.image)
        .resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  void _onImage(ImageInfo info, bool _) {
    _source?.dispose();
    _source = info.image;
    _bake();
  }

  void _onError(Object _, StackTrace? __) {
    _turn++;
    if (!mounted || _baked == null) return;
    setState(() {
      _baked?.dispose();
      _baked = null;
    });
  }

  Future<void> _bake() async {
    final source = _source;
    final size = _size;
    if (source == null || size == null || size.isEmpty) return;
    final turn = ++_turn;
    final scale = _longSide / size.longestSide;
    final small = Offset.zero & size * scale;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.saveLayer(
      null,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: widget.sigma * scale,
          sigmaY: widget.sigma * scale,
          tileMode: widget.tileMode,
        ),
    );
    paintImage(canvas: canvas, rect: small, image: source, fit: BoxFit.cover);
    canvas.restore();
    final picture = recorder.endRecording();
    final baked =
        await picture.toImage(small.width.ceil(), small.height.ceil());
    picture.dispose();
    if (!mounted || turn != _turn) return baked.dispose();
    setState(() {
      _baked?.dispose();
      _baked = baked;
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      if (_size != box.biggest) {
        _size = box.biggest;
        _bake();
      }
      if (_baked == null) return widget.placeholder;
      return RawImage(
        image: _baked,
        fit: BoxFit.fill,
        width: box.maxWidth,
        height: box.maxHeight,
        filterQuality: FilterQuality.medium,
      );
    });
  }
}
