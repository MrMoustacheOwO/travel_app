import 'package:flutter/material.dart';

import '../models/spending_category.dart';

class CategoryFilterButton extends StatelessWidget {
  final Set<SpendingCategory> selected;
  final ValueChanged<Set<SpendingCategory>> onChanged;
  final bool mainOnly;
  final ValueChanged<bool>? onMainOnlyChanged;

  const CategoryFilterButton({
    super.key,
    required this.selected,
    required this.onChanged,
    this.mainOnly = false,
    this.onMainOnlyChanged,
  });

  @override
  Widget build(BuildContext context) {
    final hasFilter = selected.isNotEmpty || mainOnly;
    final filterCount = selected.length + (mainOnly ? 1 : 0);

    return IconButton(
      tooltip: 'Фильтр',
      icon: Badge(
        isLabelVisible: hasFilter,
        label: Text('$filterCount'),
        child: Icon(
          hasFilter ? Icons.filter_alt : Icons.filter_alt_outlined,
        ),
      ),
      onPressed: () => _showFilter(context),
    );
  }

  Future<void> _showFilter(BuildContext context) async {
    final result = await showCategoryFilterDialog(
      context,
      selected: selected,
      mainOnly: mainOnly,
      showMainOnly: onMainOnlyChanged != null,
    );
    if (result == null) return;
    onChanged(result.selected);
    onMainOnlyChanged?.call(result.mainOnly);
  }
}

class CategoryFilterSelection {
  final Set<SpendingCategory> selected;
  final bool mainOnly;

  const CategoryFilterSelection({
    required this.selected,
    required this.mainOnly,
  });
}

Future<CategoryFilterSelection?> showCategoryFilterDialog(
  BuildContext context, {
  required Set<SpendingCategory> selected,
  bool mainOnly = false,
  bool showMainOnly = false,
}) async {
  var draftSelected = Set<SpendingCategory>.of(selected);
  var draftMainOnly = mainOnly;
  final applied = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Фильтр'),
            leading: IconButton(
              tooltip: 'Отмена',
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(dialogContext, false),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Применить'),
              ),
            ],
          ),
          body: ListView(
            children: [
              ListTile(
                leading: const Icon(Icons.clear_all),
                title: const Text('Сбросить фильтр'),
                enabled: draftSelected.isNotEmpty || draftMainOnly,
                onTap: () => setDialogState(() {
                  draftSelected = {};
                  draftMainOnly = false;
                }),
              ),
              if (showMainOnly)
                SwitchListTile(
                  title: const Text('Только главные активности'),
                  value: draftMainOnly,
                  onChanged: (value) =>
                      setDialogState(() => draftMainOnly = value),
                ),
              const Divider(height: 1),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 20, 16, 8),
                child: Text('Категории'),
              ),
              for (final category in SpendingCategory.values)
                CheckboxListTile(
                  value: draftSelected.contains(category),
                  title: Text(category.label),
                  onChanged: (checked) => setDialogState(() {
                    if (checked ?? false) {
                      draftSelected.add(category);
                    } else {
                      draftSelected.remove(category);
                    }
                  }),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  if (applied != true) return null;
  return CategoryFilterSelection(
    selected: draftSelected,
    mainOnly: draftMainOnly,
  );
}
