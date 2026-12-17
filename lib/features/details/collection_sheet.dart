import 'package:flutter/material.dart';

import 'collection_page.dart';

enum CollectionKind { playlist, album, artist }

/// Opens the dedicated full-screen Playlist / Album / Artist page (`ss/playlist.jpg`)
/// with a smooth crossfade navigation transition.
Future<void> showCollectionSheet(
  BuildContext context, {
  required CollectionKind kind,
  required String browseId,
  required String title,
  String subtitle = '',
  String? thumbnailUrl,
}) {
  return openCollectionPage(
    context,
    kind: kind,
    browseId: browseId,
    title: title,
    subtitle: subtitle,
    thumbnailUrl: thumbnailUrl,
  );
}
