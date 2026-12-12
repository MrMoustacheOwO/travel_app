import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/activity.dart';

class ActivityTile extends StatelessWidget {
  final TripActivity activity;
  final double expenseTotal;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  const ActivityTile({
    super.key,
    required this.activity,
    this.expenseTotal = 0,
    this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd.MM.yyyy');
    final dateTimeFormat = DateFormat('dd.MM.yyyy HH:mm');
    final isTransport = activity.isTickets;
    final title = isTransport
        ? activity.displayName
        : activity.name.trim().isEmpty
            ? 'Активность'
            : activity.name;
    final transportDates = [
      if (activity.ticket.departureDate != null)
        dateTimeFormat.format(activity.ticket.departureDate!),
      if (activity.ticket.arrivalDate != null)
        dateTimeFormat.format(activity.ticket.arrivalDate!),
    ];
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    if (isTransport && transportDates.isNotEmpty)
                      for (final date in transportDates) Text(date)
                    else
                      Text(isTransport
                          ? dateFormat.format(activity.dateTime)
                          : dateTimeFormat.format(activity.dateTime)),
                  ],
                ),
              ),
              Text(
                '${expenseTotal.toStringAsFixed(0)} ₽',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              if (onDelete != null)
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: onDelete,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
