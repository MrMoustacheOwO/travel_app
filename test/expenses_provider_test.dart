import 'package:flutter_test/flutter_test.dart';
import 'package:travel_expenses_app/data/repositories/expense_repository.dart';
import 'package:travel_expenses_app/models/expense.dart';
import 'package:travel_expenses_app/models/expense_payment.dart';
import 'package:travel_expenses_app/models/spending_category.dart';
import 'package:travel_expenses_app/providers/expenses_provider.dart';

void main() {
  test('expense total is price per unit multiplied by quantity', () async {
    final repository = _MemoryExpenseRepository();
    final provider = ExpensesProvider(repository);
    await provider.loadForTrip('trip-1');
    await provider.addExpense(
      activityId: 'activity-1',
      category: SpendingCategory.tickets,
      name: 'Москва → Казань',
      amount: 0,
      quantity: 3,
      unitPrice: 1250,
      paymentType: ExpensePaymentType.prepayment,
      date: DateTime(2026),
    );

    expect(provider.expenses, hasLength(1));
    expect(provider.expenses.single.activityId, 'activity-1');
    expect(provider.expenses.single.quantity, 3);
    expect(provider.expenses.single.unitPrice, 1250);
    expect(provider.expenses.single.amount, 3750);
    expect(provider.expenses.single.paymentType, ExpensePaymentType.prepayment);
    expect(provider.total, 3750);

    await provider.addPayment(
      expenseId: provider.expenses.single.id,
      participantId: 'participant-1',
      userId: 'user-1',
      amount: 1250,
    );

    expect(provider.amountPaidForExpense(provider.expenses.single.id), 1250);
    expect(provider.totalPaidByParticipant('participant-1'), 1250);
    provider.dispose();
  });
}

class _MemoryExpenseRepository implements ExpenseRepository {
  final List<Expense> _expenses = [];
  final List<ExpensePayment> _payments = [];

  @override
  Future<List<Expense>> getForTrip(String tripId) async =>
      _expenses.where((expense) => expense.tripId == tripId).toList();

  @override
  Future<void> create(Expense expense) async => _expenses.add(expense);

  @override
  Future<void> update(Expense expense) async {
    final index = _expenses.indexWhere((item) => item.id == expense.id);
    if (index >= 0) _expenses[index] = expense;
  }

  @override
  Future<void> delete(String id) async {
    _expenses.removeWhere((expense) => expense.id == id);
  }

  @override
  Future<List<ExpensePayment>> getPaymentsForTrip(String tripId) async =>
      _payments.where((payment) => payment.tripId == tripId).toList();

  @override
  Future<void> createPayment(ExpensePayment payment) async =>
      _payments.add(payment);
}
