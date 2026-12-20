import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:web/web.dart' as web;

import 'photo_image.dart' show PhotoDecodeError;

class PhotoImage extends StatefulWidget {
  const PhotoImage({super.key, required this.bytes, this.fit = BoxFit.cover});

  final Uint8List bytes;
  final BoxFit fit;

  @override
  State<PhotoImage> createState() => _PhotoImageState();
}

class _PhotoImageState extends State<PhotoImage> {
  late String _url;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _url = _imageUrl();
  }

  @override
  void didUpdateWidget(PhotoImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.bytes, widget.bytes)) {
      web.URL.revokeObjectURL(_url);
      _url = _imageUrl();
      _failed = false;
    }
  }

  @override
  void dispose() {
    web.URL.revokeObjectURL(_url);
    super.dispose();
  }

  String _imageUrl() {
    final bytes = widget.bytes;
    final type = switch (bytes) {
      [0xff, 0xd8, 0xff, ...] => 'image/jpeg',
      [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, ...] => 'image/png',
      [0x47, 0x49, 0x46, 0x38, 0x37 || 0x39, 0x61, ...] => 'image/gif',
      [0x52, 0x49, 0x46, 0x46, _, _, _, _, 0x57, 0x45, 0x42, 0x50, ...] =>
        'image/webp',
      _ => 'application/octet-stream',
    };
    return web.URL.createObjectURL(
      web.Blob(<JSAny>[bytes.toJS].toJS, web.BlobPropertyBag(type: type)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const PhotoDecodeError();

    final url = _url;
    final fit = widget.fit;
    return HtmlElementView.fromTagName(
      key: ValueKey((url, fit)),
      tagName: 'img',
      hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      onElementCreated: (element) {
        final image = element as web.HTMLImageElement;
        image
          ..alt = 'Photo'
          ..draggable = false;
        image.style
          ..width = '100%'
          ..height = '100%'
          ..objectFit = fit.name
          ..pointerEvents = 'none';
        image.addEventListener(
          'error',
          ((web.Event _) {
            if (mounted && _url == url) setState(() => _failed = true);
          }).toJS,
        );
        image.src = url;
      },
    );
  }
}
