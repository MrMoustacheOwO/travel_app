class ExpensePayment {
  final String id;
  final String expenseId;
  final String tripId;
  final String participantId;
  final String createdBy;
  final double amount;
  final DateTime paidAt;
  bool synced;

  ExpensePayment({
    required this.id,
    required this.expenseId,
    required this.tripId,
    required this.participantId,
    required this.createdBy,
    required this.amount,
    required this.paidAt,
    this.synced = false,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'expense_id': expenseId,
        'trip_id': tripId,
        'participant_id': participantId,
        'created_by': createdBy,
        'amount': amount,
        'paid_at': paidAt.toIso8601String(),
        'synced': synced ? 1 : 0,
      };

  factory ExpensePayment.fromMap(Map<String, Object?> map) => ExpensePayment(
        id: map['id'] as String,
        expenseId: map['expense_id'] as String,
        tripId: map['trip_id'] as String,
        participantId: map['participant_id'] as String,
        createdBy: map['created_by'] as String,
        amount: (map['amount'] as num).toDouble(),
        paidAt: DateTime.parse(map['paid_at'] as String),
        synced: (map['synced'] as int? ?? 0) == 1,
      );
}
