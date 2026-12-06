import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

class SortOption {
  final String value;
  final String label;

  const SortOption(this.value, this.label);
}

class FilterOption {
  final String value;
  final String label;

  const FilterOption(this.value, this.label);
}

class SearchSortBar extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onSearchChanged;
  final List<SortOption> sortOptions;
  final String currentSort;
  final ValueChanged<String> onSortChanged;
  final List<FilterOption> filterOptions;
  final String currentFilter;
  final ValueChanged<String>? onFilterChanged;
  final Widget? trailingAction;

  const SearchSortBar({
    super.key,
    required this.controller,
    required this.hintText,
    required this.onSearchChanged,
    required this.sortOptions,
    required this.currentSort,
    required this.onSortChanged,
    this.filterOptions = const [],
    this.currentFilter = 'all',
    this.onFilterChanged,
    this.trailingAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      color: AppColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  onChanged: onSearchChanged,
                  decoration: InputDecoration(
                    hintText: hintText,
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: controller.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              controller.clear();
                              onSearchChanged('');
                            },
                          )
                        : null,
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                tooltip: 'ترتيب',
                initialValue: currentSort,
                onSelected: onSortChanged,
                icon: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.border),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.sort, color: AppColors.primary),
                ),
                itemBuilder: (context) => sortOptions
                    .map(
                      (o) => PopupMenuItem<String>(
                        value: o.value,
                        child: Row(
                          children: [
                            Icon(
                              o.value == currentSort
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              size: 18,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(o.label),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
              if (trailingAction != null) ...[
                const SizedBox(width: 6),
                trailingAction!,
              ],
            ],
          ),
          if (filterOptions.isNotEmpty && onFilterChanged != null) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: filterOptions.map((opt) {
                  final selected = opt.value == currentFilter;
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      label: Text(opt.label),
                      selected: selected,
                      onSelected: (_) => onFilterChanged!(opt.value),
                      selectedColor: AppColors.primary.withValues(alpha: 0.14),
                      labelStyle: TextStyle(
                        color: selected ? AppColors.primary : AppColors.textSecondary,
                        fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
