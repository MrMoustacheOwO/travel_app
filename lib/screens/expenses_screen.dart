import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/expense.dart';
import '../models/participant.dart';
import '../models/spending_category.dart';
import '../models/trip.dart';
import '../providers/activities_provider.dart';
import '../providers/expenses_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/participants_provider.dart';
import '../widgets/confirm_delete.dart';
import '../widgets/expense_tile.dart';
import '../utils/trip_access.dart';
import 'add_expense_screen.dart';
import 'add_contribution_screen.dart';

class ExpensesScreen extends StatefulWidget {
  final Trip trip;

  const ExpensesScreen({super.key, required this.trip});

  @override
  State<ExpensesScreen> createState() => ExpensesScreenState();
}

class ExpensesScreenState extends State<ExpensesScreen>
    with SingleTickerProviderStateMixin {
  Set<SpendingCategory> _selectedCategories = {};
  _ExpenseSort _sort = _ExpenseSort.newest;
  _ActivityFilter _activityFilter = _ActivityFilter.all;
  late TabController _tabController;
  int _selectedTabIndex = 0;

  int _tabCount() => isTripOrganizer(
        widget.trip,
        context.read<AuthProvider>().currentUser?.id,
      )
          ? 3
          : 2;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabCount(), vsync: this)
      ..addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ExpensesProvider>().loadForTrip(widget.trip.id);
      context.read<ParticipantsProvider>().loadForTrip(widget.trip.id);
      context.read<ActivitiesProvider>().loadForTrip(widget.trip.id);
    });
  }

  void _onTabChanged() {
    if (_selectedTabIndex == _tabController.index) return;
    setState(() => _selectedTabIndex = _tabController.index);
  }

  Future<void> openFilter() async {
    final result = await showDialog<_ExpenseFilterSelection>(
      context: context,
      builder: (context) => _ExpenseFilterDialog(
        selectedCategories: _selectedCategories,
        sort: _sort,
        activityFilter: _activityFilter,
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _selectedCategories = result.categories;
        _sort = result.sort;
        _activityFilter = result.activityFilter;
      });
    }
  }

  @override
  void didUpdateWidget(covariant ExpensesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trip.id != widget.trip.id) {
      final expectedLength = _tabCount();
      if (_tabController.length != expectedLength) {
        _tabController
          ..removeListener(_onTabChanged)
          ..dispose();
        _tabController = TabController(length: expectedLength, vsync: this)
          ..addListener(_onTabChanged);
      }
      _selectedTabIndex = 0;
      _tabController.index = 0;
      context.read<ExpensesProvider>().loadForTrip(widget.trip.id);
      context.read<ParticipantsProvider>().loadForTrip(widget.trip.id);
      context.read<ActivitiesProvider>().loadForTrip(widget.trip.id);
    }
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final expensesProvider = context.watch<ExpensesProvider>();
    final participantsProvider = context.watch<ParticipantsProvider>();
    final activities = context.watch<ActivitiesProvider>().activities;
    final participants = participantsProvider.participants;
    final user = context.watch<AuthProvider>().currentUser;
    final self = participantForUser(
      participants,
      userId: user?.id,
      email: user?.email,
    );
    final isOrganizer = isTripOrganizer(widget.trip, user?.id);

    final filteredExpenses = expensesProvider.expenses
        .where((e) =>
            isRecordVisibleToUser(
              isOrganizer: isOrganizer,
              participantIds: e.participantIds,
              currentParticipantId: self?.id,
              currentUserId: user?.id,
              organizerId: widget.trip.organizerId ?? widget.trip.userId,
              createdBy: e.createdBy,
              scope: e.scope,
            ) &&
            (_selectedCategories.isEmpty ||
                _selectedCategories.contains(e.category)) &&
            switch (_activityFilter) {
              _ActivityFilter.all => true,
              _ActivityFilter.linked => e.activityId != null,
              _ActivityFilter.unlinked => e.activityId == null,
            })
        .toList();
    filteredExpenses.sort((left, right) {
      switch (_sort) {
        case _ExpenseSort.newest:
          return right.date.compareTo(left.date);
        case _ExpenseSort.amountHigh:
          return right.amount.compareTo(left.amount);
        case _ExpenseSort.amountLow:
          return left.amount.compareTo(right.amount);
        case _ExpenseSort.name:
          return left.name.toLowerCase().compareTo(right.name.toLowerCase());
        case _ExpenseSort.activity:
          final leftName = _activityName(left, activities).toLowerCase();
          final rightName = _activityName(right, activities).toLowerCase();
          return leftName.compareTo(rightName);
      }
    });
    final participantsById = {
      for (final participant in participants) participant.id: participant,
    };

    return Scaffold(
      body: expensesProvider.loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                TabBar(
                  controller: _tabController,
                  isScrollable: false,
                  tabAlignment: TabAlignment.fill,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                  tabs: [
                    const Tab(text: 'Общие'),
                    const Tab(text: 'Индивидуальные'),
                    if (isOrganizer) const Tab(text: 'Взносы'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _expenseList(
                        expensesProvider,
                        filteredExpenses
                            .where((expense) => expense.scope == 'shared')
                            .toList(),
                        participantsProvider,
                        participantsById,
                        activities,
                        user?.id,
                        isOrganizer,
                      ),
                      _expenseList(
                        expensesProvider,
                        filteredExpenses
                            .where((expense) => expense.scope == 'private')
                            .toList(),
                        participantsProvider,
                        participantsById,
                        activities,
                        user?.id,
                        isOrganizer,
                      ),
                      if (isOrganizer)
                        _contributionList(
                          expensesProvider,
                          filteredExpenses,
                          participantsById,
                          activities,
                        ),
                    ],
                  ),
                ),
              ],
            ),
      floatingActionButton: isOrganizer || self != null
          ? FloatingActionButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => isOrganizer && _selectedTabIndex == 2
                        ? AddContributionScreen(
                            tripId: widget.trip.id,
                            expenses: filteredExpenses,
                          )
                        : AddExpenseScreen(tripId: widget.trip.id),
                  ),
                );
              },
              child: const Icon(Icons.add),
            )
          : null,
    );
  }

  void _openExpense(Expense expense, {bool readOnly = false}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AddExpenseScreen(
          tripId: widget.trip.id,
          expense: expense,
          readOnly: readOnly,
        ),
      ),
    );
  }

  Future<void> _deleteExpense(Expense expense) async {
    final ok = await confirmDelete(
      context,
      title: 'Удалить расход?',
      content: 'Расход «${expense.name}» будет удален.',
    );
    if (!ok || !mounted) return;
    await context.read<ExpensesProvider>().deleteExpense(expense.id);
  }

  String _activityName(Expense expense, List activities) {
    for (final activity in activities) {
      if (activity.id == expense.activityId) return activity.displayName;
    }
    return '';
  }

  Widget _expenseList(
    ExpensesProvider provider,
    List<Expense> expenses,
    ParticipantsProvider participantsProvider,
    Map<String, Participant> participantsById,
    List activities,
    String? userId,
    bool isOrganizer,
  ) {
    final pending = expenses
        .where((expense) => expense.confirmation == ExpenseConfirmation.pending)
        .toList();
    final confirmed = expenses
        .where((expense) => expense.confirmation != ExpenseConfirmation.pending)
        .toList();
    return ListView(
      padding: const EdgeInsets.only(bottom: 80, top: 8),
      children: [
        _StatsCard(expenses: expenses),
        if (pending.isNotEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Ожидают подтверждения',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        for (final expense in [...pending, ...confirmed])
          ExpenseTile(
            expense: expense,
            activityName: _activityName(expense, activities),
            paidAmount: provider.amountPaidForExpense(expense.id),
            onTap: () => _openExpense(
              expense,
              readOnly: !canManageTripRecord(
                isOrganizer: isOrganizer,
                currentUserId: userId,
                createdBy: expense.createdBy,
                scope: expense.scope,
              ),
            ),
            onConfirm: isOrganizer &&
                    expense.confirmation == ExpenseConfirmation.pending
                ? () => provider.setConfirmation(
                    expense.id, ExpenseConfirmation.confirmed)
                : null,
            onReject: isOrganizer &&
                    expense.confirmation == ExpenseConfirmation.pending
                ? () => provider.setConfirmation(
                    expense.id, ExpenseConfirmation.rejected)
                : null,
            onDelete: canManageTripRecord(
              isOrganizer: isOrganizer,
              currentUserId: userId,
              createdBy: expense.createdBy,
              scope: expense.scope,
            )
                ? () => _deleteExpense(expense)
                : null,
          ),
        if (expenses.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('Расходов пока нет')),
          ),
      ],
    );
  }

  Widget _contributionList(
    ExpensesProvider provider,
    List<Expense> expenses,
    Map<String, Participant> participantsById,
    List activities,
  ) {
    final expensesById = {for (final expense in expenses) expense.id: expense};
    final payments = provider.payments
        .where((payment) => expensesById.containsKey(payment.expenseId))
        .toList()
      ..sort((left, right) => right.paidAt.compareTo(left.paidAt));
    final totalDue = expenses.fold<double>(
      0,
      (total, expense) => expense.confirmation == ExpenseConfirmation.rejected
          ? total
          : total + expense.amount,
    );
    final totalPaid = expenses.fold<double>(
      0,
      (total, expense) => expense.confirmation == ExpenseConfirmation.rejected
          ? total
          : total + provider.amountPaidForExpense(expense.id),
    );
    final remaining = (totalDue - totalPaid).clamp(0.0, totalDue);
    return ListView(
      padding: const EdgeInsets.only(bottom: 24, top: 8),
      children: [
        _ContributionStats(
          totalDue: totalDue,
          totalPaid: totalPaid,
          remaining: remaining,
        ),
        if (payments.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: Text('Взносов пока нет')),
          )
        else
          for (final payment in payments)
            Builder(builder: (context) {
              final expense = expensesById[payment.expenseId]!;
              final participant = participantsById[payment.participantId];
              final activityName = _activityName(expense, activities);
              return ListTile(
                leading:
                    const CircleAvatar(child: Icon(Icons.payments_outlined)),
                title: Text(
                  '${participant?.name ?? 'Участник'} · ${expense.paymentType.label}',
                ),
                subtitle: Text(
                  '${activityName.isEmpty ? expense.name : activityName} · ${expense.name} · ${payment.paidAt.day.toString().padLeft(2, '0')}.${payment.paidAt.month.toString().padLeft(2, '0')}.${payment.paidAt.year}',
                ),
                trailing: Text(
                  '${payment.amount.toStringAsFixed(0)} ₽',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              );
            }),
      ],
    );
  }
}

class _StatsCard extends StatelessWidget {
  final List<Expense> expenses;

  const _StatsCard({required this.expenses});

  @override
  Widget build(BuildContext context) {
    final byCategory = <SpendingCategory, double>{};
    var total = 0.0;
    for (final expense in expenses) {
      if (expense.confirmation == ExpenseConfirmation.rejected) continue;
      total += expense.amount;
      byCategory[expense.category] =
          (byCategory[expense.category] ?? 0) + expense.amount;
    }
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Итого потрачено: ${total.toStringAsFixed(0)} ₽',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            if (byCategory.isEmpty) const Text('Пока нет данных по категориям'),
            for (final entry in byCategory.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(entry.key.label),
                    Text('${entry.value.toStringAsFixed(0)} ₽'),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ContributionStats extends StatelessWidget {
  final double totalDue;
  final double totalPaid;
  final double remaining;

  const _ContributionStats({
    required this.totalDue,
    required this.totalPaid,
    required this.remaining,
  });

  @override
  Widget build(BuildContext context) {
    final progress = totalDue <= 0
      ? 0.0
      : (totalPaid / totalDue).clamp(0.0, 1.0).toDouble();
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Внесено ${totalPaid.toStringAsFixed(0)} ₽ из ${totalDue.toStringAsFixed(0)} ₽',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 4),
            Text('Осталось погасить ${remaining.toStringAsFixed(0)} ₽'),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                color: progress >= 1
                    ? Colors.green
                    : progress >= 0.5
                        ? Colors.amber.shade800
                        : Colors.red.shade400,
                backgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: Text('${(progress * 100).round()}%'),
            ),
          ],
        ),
      ),
    );
  }
}

enum _ExpenseSort { newest, amountHigh, amountLow, name, activity }

enum _ActivityFilter { all, linked, unlinked }

class _ExpenseFilterSelection {
  final Set<SpendingCategory> categories;
  final _ExpenseSort sort;
  final _ActivityFilter activityFilter;

  const _ExpenseFilterSelection({
    required this.categories,
    required this.sort,
    required this.activityFilter,
  });
}

class _ExpenseFilterDialog extends StatefulWidget {
  final Set<SpendingCategory> selectedCategories;
  final _ExpenseSort sort;
  final _ActivityFilter activityFilter;

  const _ExpenseFilterDialog({
    required this.selectedCategories,
    required this.sort,
    required this.activityFilter,
  });

  @override
  State<_ExpenseFilterDialog> createState() => _ExpenseFilterDialogState();
}

class _ExpenseFilterDialogState extends State<_ExpenseFilterDialog> {
  late final Set<SpendingCategory> _categories = {
    ...widget.selectedCategories,
  };
  late _ExpenseSort _sort = widget.sort;
  late _ActivityFilter _activityFilter = widget.activityFilter;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Фильтр расходов'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<_ExpenseSort>(
                isExpanded: true,
                initialValue: _sort,
                decoration: const InputDecoration(
                  labelText: 'Сортировка',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: _ExpenseSort.newest,
                    child: SizedBox(
                      width: 260,
                      child: Text('Сначала новые',
                          overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  DropdownMenuItem(
                    value: _ExpenseSort.amountHigh,
                    child: SizedBox(
                      width: 260,
                      child: Text('Сумма: сначала больше',
                          overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  DropdownMenuItem(
                    value: _ExpenseSort.amountLow,
                    child: SizedBox(
                      width: 260,
                      child: Text('Сумма: сначала меньше',
                          overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  DropdownMenuItem(
                    value: _ExpenseSort.name,
                    child: SizedBox(
                      width: 260,
                      child:
                          Text('По названию', overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  DropdownMenuItem(
                    value: _ExpenseSort.activity,
                    child: SizedBox(
                      width: 260,
                      child: Text('По активности',
                          overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _sort = value);
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<_ActivityFilter>(
                isExpanded: true,
                initialValue: _activityFilter,
                decoration: const InputDecoration(
                  labelText: 'Связь с активностью',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: _ActivityFilter.all,
                    child: SizedBox(
                      width: 260,
                      child:
                          Text('Все расходы', overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  DropdownMenuItem(
                    value: _ActivityFilter.linked,
                    child: SizedBox(
                      width: 260,
                      child: Text('Привязанные к активности',
                          overflow: TextOverflow.ellipsis),
                    ),
                  ),
                  DropdownMenuItem(
                    value: _ActivityFilter.unlinked,
                    child: SizedBox(
                      width: 260,
                      child: Text('Без активности',
                          overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _activityFilter = value);
                },
              ),
              const SizedBox(height: 12),
              Text('Категории', style: Theme.of(context).textTheme.titleSmall),
              for (final category in SpendingCategory.values)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _categories.contains(category),
                  title: Text(category.label),
                  onChanged: (checked) => setState(() {
                    if (checked ?? false) {
                      _categories.add(category);
                    } else {
                      _categories.remove(category);
                    }
                  }),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(() {
            _categories.clear();
            _sort = _ExpenseSort.newest;
            _activityFilter = _ActivityFilter.all;
          }),
          child: const Text('Сбросить'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            _ExpenseFilterSelection(
              categories: _categories,
              sort: _sort,
              activityFilter: _activityFilter,
            ),
          ),
          child: const Text('Применить'),
        ),
      ],
    );
  }
}
