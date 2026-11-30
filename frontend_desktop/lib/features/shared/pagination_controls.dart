import 'dart:math' as math;

import 'package:flutter/material.dart';

class PaginationControls extends StatelessWidget {
  const PaginationControls({
    super.key,
    required this.page,
    required this.lastPage,
    required this.totalItems,
    required this.pageSize,
    required this.itemCount,
    required this.onPageChanged,
  });

  final int page;
  final int lastPage;
  final int totalItems;
  final int pageSize;
  final int itemCount;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    final safeLastPage = math.max(1, lastPage);
    final firstItem = totalItems == 0 ? 0 : (page - 1) * pageSize + 1;
    final lastItem = math.min(totalItems, (page - 1) * pageSize + itemCount);
    final theme = Theme.of(context);

    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text(
            '$firstItem–$lastItem sur $totalItems',
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Page précédente',
            onPressed: page > 1 ? () => onPageChanged(page - 1) : null,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chevron_left),
          ),
          Text(
            '$page / $safeLastPage',
            style: TextStyle(
              color: theme.colorScheme.onSurface,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          IconButton(
            tooltip: 'Page suivante',
            onPressed: page < safeLastPage
                ? () => onPageChanged(page + 1)
                : null,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}
