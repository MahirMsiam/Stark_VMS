/// One page of a list plus the size of the whole result. Shared by every paged list (vehicles, drivers, history).
class ListPage<T> {
  const ListPage({
    required this.items,
    required this.page,
    required this.size,
    required this.totalItems,
    required this.totalPages,
  });

  final List<T> items;
  final int page;
  final int size;
  final int totalItems;
  final int totalPages;

  /// 1-based position of the first row, for "Showing 21–25 of 25" (0 when empty).
  int get firstRow => items.isEmpty ? 0 : page * size + 1;
  int get lastRow => items.isEmpty ? 0 : page * size + items.length;
  bool get hasPrevious => page > 0;
  bool get hasNext => page + 1 < totalPages;
}
