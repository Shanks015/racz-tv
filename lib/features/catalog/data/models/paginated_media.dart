import 'media_item.dart';

class PaginatedMedia {
  const PaginatedMedia({
    required this.items,
    required this.page,
    required this.totalPages,
  });

  final List<MediaItem> items;
  final int page;
  final int totalPages;

  bool get hasMore => page < totalPages;
}
