import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_expenses_app/models/spending_category.dart';
import 'package:travel_expenses_app/widgets/category_filter_chips.dart';

void main() {
  testWidgets('reset clears selected categories after apply', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: _FilterHarness()));

    await tester.tap(find.byTooltip('Фильтр'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сбросить фильтр'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Применить'));
    await tester.pumpAndSettle();

    expect(find.text('Выбрано категорий: 0'), findsOneWidget);
  });
}

class _FilterHarness extends StatefulWidget {
  const _FilterHarness();

  @override
  State<_FilterHarness> createState() => _FilterHarnessState();
}

class _FilterHarnessState extends State<_FilterHarness> {
  Set<SpendingCategory> _selected = {SpendingCategory.food};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Text('Выбрано категорий: ${_selected.length}'),
          CategoryFilterButton(
            selected: _selected,
            onChanged: (value) => setState(() => _selected = value),
          ),
        ],
      ),
    );
  }
}
