import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/expense.dart';

class ExpenseTile extends StatelessWidget {
  final Expense expense;
  final String? activityName;
  final double paidAmount;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final VoidCallback? onConfirm;
  final VoidCallback? onReject;

  const ExpenseTile({
    super.key,
    required this.expense,
    this.activityName,
    this.paidAmount = 0,
    this.onTap,
    this.onDelete,
    this.onConfirm,
    this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('dd.MM.yyyy');
    final isPending = expense.confirmation == ExpenseConfirmation.pending;
    final isRejected = expense.confirmation == ExpenseConfirmation.rejected;
    final progress = expense.amount <= 0
        ? 0.0
        : (paidAmount / expense.amount).clamp(0.0, 1.0);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: isRejected ? Colors.grey.shade100 : null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      activityName?.trim().isNotEmpty == true
                          ? activityName!
                          : expense.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text('${expense.amount.toStringAsFixed(0)} ₽',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                  if (onDelete != null)
                    IconButton(
                      tooltip: 'Удалить расход',
                      icon: const Icon(Icons.delete_outline, size: 20),
                      onPressed: onDelete,
                    ),
                ],
              ),
              Row(
                children: [
                  Expanded(child: Text(df.format(expense.date))),
                  Text('Внесено ${paidAmount.toStringAsFixed(0)} ₽'),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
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
                  ),
                  const SizedBox(width: 8),
                  Text('${(progress * 100).round()}%'),
                ],
              ),
              if (isPending && (onConfirm != null || onReject != null)) ...[
                const Divider(),
                Text(
                  'Ожидает подтверждения от организатора: '
                  '${expense.name}, ${expense.amount.toStringAsFixed(0)} ₽',
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: onReject,
                      child: const Text('Отклонить'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: onConfirm,
                      child: const Text('Подтвердить'),
                    ),
                  ],
                ),
              ],
              if (isRejected)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text('Отклонено', style: TextStyle(color: Colors.red)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
