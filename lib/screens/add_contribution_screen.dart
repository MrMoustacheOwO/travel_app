import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/expense.dart';
import '../models/participant.dart';
import '../providers/auth_provider.dart';
import '../providers/expenses_provider.dart';
import '../providers/participants_provider.dart';
import '../utils/trip_access.dart';

class AddContributionScreen extends StatefulWidget {
  final String tripId;
  final List<Expense> expenses;

  const AddContributionScreen({
    super.key,
    required this.tripId,
    required this.expenses,
  });

  @override
  State<AddContributionScreen> createState() => _AddContributionScreenState();
}

class _AddContributionScreenState extends State<AddContributionScreen> {
  final _amountController = TextEditingController();
  String? _expenseId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _expenseId = widget.expenses.isEmpty ? null : widget.expenses.first.id;
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _save(
      Expense expense, Participant participant, String userId) async {
    final amount = double.tryParse(
      _amountController.text.trim().replaceAll(',', '.'),
    );
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Введите сумму взноса больше нуля.')),
      );
      return;
    }

    final provider = context.read<ExpensesProvider>();
    final paid = provider.amountPaidForExpense(expense.id);
    final remaining = (expense.amount - paid).clamp(0.0, expense.amount);
    if (amount > remaining) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text('Остаток к погашению: ${remaining.toStringAsFixed(2)} ₽.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      await provider.addPayment(
        expenseId: expense.id,
        participantId: participant.id,
        userId: userId,
        amount: amount,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось сохранить взнос: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ExpensesProvider>();
    final participants = context.watch<ParticipantsProvider>().participants;
    final user = context.watch<AuthProvider>().currentUser;
    final self = participantForUser(
      participants,
      userId: user?.id,
      email: user?.email,
    );
    final availableExpenses = widget.expenses
        .where(
            (expense) => expense.confirmation != ExpenseConfirmation.rejected)
        .toList();
    final selectedExpense = availableExpenses
        .where((expense) => expense.id == _expenseId)
        .firstOrNull;
    final paid = selectedExpense == null
        ? 0.0
        : provider.amountPaidForExpense(selectedExpense.id);
    final remaining = selectedExpense == null
        ? 0.0
        : (selectedExpense.amount - paid).clamp(0.0, selectedExpense.amount);
    final progress = selectedExpense == null || selectedExpense.amount <= 0
        ? 0.0
        : (paid / selectedExpense.amount).clamp(0.0, 1.0);

    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const Text('Новый взнос'),
      ),
      body: availableExpenses.isEmpty
          ? const Center(child: Text('Нет расходов, требующих погашения'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _expenseId,
                  decoration: const InputDecoration(
                    labelText: 'Расход',
                    border: OutlineInputBorder(),
                  ),
                  items: availableExpenses
                      .map((expense) => DropdownMenuItem(
                            value: expense.id,
                            child: Text(
                              expense.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (id) => setState(() => _expenseId = id),
                ),
                if (selectedExpense != null) ...[
                  const SizedBox(height: 20),
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Погашение расхода',
                      border: OutlineInputBorder(),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                            'Расход: ${selectedExpense.amount.toStringAsFixed(2)} ₽'),
                        Text(
                            'Вид оплаты: ${selectedExpense.paymentType.label}'),
                        const SizedBox(height: 4),
                        Text('Внесено: ${paid.toStringAsFixed(2)} ₽'),
                        const SizedBox(height: 4),
                        Text('Осталось: ${remaining.toStringAsFixed(2)} ₽'),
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
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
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
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _amountController,
                    enabled: remaining > 0,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Сумма взноса',
                      suffixText: '₽',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _saving ||
                            remaining <= 0 ||
                            self == null ||
                            user == null
                        ? null
                        : () => _save(selectedExpense, self, user.id),
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.payments_outlined),
                    label: Text(remaining <= 0 ? 'Погашено' : 'Внести сумму'),
                  ),
                  if (self == null)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text(
                        'Не удалось определить участника текущего аккаунта в этой поездке.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ],
            ),
    );
  }
}
