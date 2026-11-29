import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/repositories/expense_repository.dart';
import '../models/expense.dart';
import '../models/expense_payment.dart';
import '../models/spending_category.dart';
import '../models/ticket_info.dart';

class ExpensesProvider extends ChangeNotifier {
  final ExpenseRepository _repository;
  final _uuid = const Uuid();

  ExpensesProvider(this._repository);

  String? _tripId;
  List<Expense> _expenses = [];
  List<ExpensePayment> _payments = [];
  bool _loading = false;

  List<Expense> get expenses => List.unmodifiable(_expenses);
  List<ExpensePayment> get payments => List.unmodifiable(_payments);
  List<ExpensePayment> paymentsForExpense(String expenseId) =>
      List.unmodifiable(
          _payments.where((payment) => payment.expenseId == expenseId));
  double amountPaidForExpense(String expenseId) => paymentsForExpense(expenseId)
      .fold(0.0, (total, payment) => total + payment.amount);
  List<Expense> get pendingConfirmations => _expenses
      .where((e) => e.confirmation == ExpenseConfirmation.pending)
      .toList();
  bool get loading => _loading;

  double get total => _expenses
      .where((e) => e.confirmation != ExpenseConfirmation.rejected)
      .fold(0.0, (sum, e) => sum + e.amount);

  Map<SpendingCategory, double> get totalByCategory {
    final map = <SpendingCategory, double>{};
    for (final e in _expenses) {
      if (e.confirmation == ExpenseConfirmation.rejected) continue;
      map[e.category] = (map[e.category] ?? 0) + e.amount;
    }
    return map;
  }

  double totalPaidByParticipant(String participantId) {
    var total = 0.0;
    for (final expense in _expenses.where(
      (expense) => expense.confirmation == ExpenseConfirmation.confirmed,
    )) {
      final payments = paymentsForExpense(expense.id);
      if (payments.isEmpty) {
        if (expense.paidByParticipantId == participantId) {
          total += expense.amount;
        }
      } else {
        total += payments
            .where((payment) => payment.participantId == participantId)
            .fold(0.0, (sum, payment) => sum + payment.amount);
      }
    }
    return total;
  }

  Future<void> loadForTrip(String tripId) async {
    _tripId = tripId;
    _loading = true;
    notifyListeners();
    _expenses = await _repository.getForTrip(tripId);
    _payments = await _repository.getPaymentsForTrip(tripId);
    _loading = false;
    notifyListeners();
  }

  Future<void> addExpense({
    String? activityId,
    required SpendingCategory category,
    required String name,
    required double amount,
    int quantity = 1,
    double? unitPrice,
    required DateTime date,
    String comment = '',
    ExpensePaymentType paymentType = ExpensePaymentType.additional,
    String? paidByParticipantId,
    List<String> participantIds = const [],
    TicketInfo? ticket,
    ExpenseConfirmation confirmation = ExpenseConfirmation.confirmed,
    String? createdBy,
    String scope = 'shared',
  }) async {
    if (_tripId == null) return;
    final expense = Expense(
      id: _uuid.v4(),
      tripId: _tripId!,
      activityId: activityId,
      category: category,
      name: name,
      amount: amount,
      quantity: quantity,
      unitPrice: unitPrice,
      date: date,
      comment: comment,
      paymentType: paymentType,
      paidByParticipantId: paidByParticipantId,
      participantIds: List.of(participantIds),
      ticket: ticket,
      confirmation: confirmation,
      createdBy: createdBy,
      scope: scope,
    );
    await _repository.create(expense);
    await loadForTrip(_tripId!);
  }

  Future<void> addPayment({
    required String expenseId,
    required String participantId,
    required String userId,
    required double amount,
  }) async {
    final tripId = _tripId;
    if (tripId == null || amount <= 0) return;
    final payment = ExpensePayment(
      id: _uuid.v4(),
      expenseId: expenseId,
      tripId: tripId,
      participantId: participantId,
      createdBy: userId,
      amount: amount,
      paidAt: DateTime.now(),
    );
    await _repository.createPayment(payment);
    await loadForTrip(tripId);
  }

  Future<void> updateExpense(Expense expense) async {
    await _repository.update(expense);
    if (_tripId != null) await loadForTrip(_tripId!);
  }

  Future<void> setConfirmation(
      String expenseId, ExpenseConfirmation status) async {
    final expense = _expenses.firstWhere((e) => e.id == expenseId);
    expense.confirmation = status;
    await _repository.update(expense);
    if (_tripId != null) await loadForTrip(_tripId!);
  }

  Future<void> deleteExpense(String id) async {
    await _repository.delete(id);
    if (_tripId != null) await loadForTrip(_tripId!);
  }
}
