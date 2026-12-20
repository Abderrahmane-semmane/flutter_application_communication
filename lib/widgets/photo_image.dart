import 'dart:typed_data';

import 'package:flutter/material.dart';

class PhotoImage extends StatelessWidget {
  const PhotoImage({super.key, required this.bytes, this.fit = BoxFit.cover});

  final Uint8List bytes;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => Image.memory(
    bytes,
    fit: fit,
    errorBuilder: (_, _, _) => const PhotoDecodeError(),
  );
}

class PhotoDecodeError extends StatelessWidget {
  const PhotoDecodeError({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    child: Icon(Icons.broken_image_outlined, semanticLabel: 'Photo illisible'),
  );
}
