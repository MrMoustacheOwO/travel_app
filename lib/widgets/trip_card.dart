import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/trip.dart';

class TripCard extends StatelessWidget {
  final Trip trip;
  final int participantCount;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;

  const TripCard({
    super.key,
    required this.trip,
    required this.participantCount,
    required this.onTap,
    this.onEdit,
    required this.onDelete,
    this.onAccept,
    this.onDecline,
  });

  Color _statusColor() {
    switch (trip.status) {
      case TripStatus.planned:
        return Colors.blue.shade700;
      case TripStatus.active:
        return Colors.green.shade700;
      case TripStatus.completed:
        return Colors.grey.shade600;
    }
  }

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('dd.MM.yyyy');

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(trip.name,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(
                        '${df.format(trip.startDate)} — ${df.format(trip.endDate)}'),
                    const SizedBox(height: 4),
                    Text('Участников: $participantCount'),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          trip.membershipStatus == 'invited'
                              ? Icons.mark_email_unread_outlined
                              : switch (trip.status) {
                                  TripStatus.planned => Icons.event_available,
                                  TripStatus.active => Icons.flight_takeoff,
                                  TripStatus.completed => Icons.check_circle,
                                },
                          color: trip.membershipStatus == 'invited'
                              ? Theme.of(context).colorScheme.tertiary
                              : _statusColor(),
                          size: 19,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          trip.membershipStatus == 'invited'
                              ? 'Ожидает ответа'
                              : trip.status.label,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    if (trip.membershipStatus == 'invited')
                      Wrap(
                        spacing: 8,
                        children: [
                          TextButton.icon(
                            onPressed: onAccept,
                            icon: const Icon(Icons.check),
                            label: const Text('Принять'),
                          ),
                          TextButton.icon(
                            onPressed: onDecline,
                            icon: const Icon(Icons.close),
                            label: const Text('Отказаться'),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              if (onEdit != null || onDelete != null)
                PopupMenuButton<String>(
                  tooltip: 'Действия с поездкой',
                  icon: const Icon(Icons.menu),
                  onSelected: (action) {
                    if (action == 'edit') onEdit?.call();
                    if (action == 'delete') onDelete?.call();
                  },
                  itemBuilder: (context) => [
                    if (onEdit != null)
                      const PopupMenuItem(
                        value: 'edit',
                        child: ListTile(
                          leading: Icon(Icons.edit_outlined),
                          title: Text('Изменить поездку'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    if (onDelete != null)
                      const PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          leading: Icon(Icons.delete_outline),
                          title: Text('Удалить поездку'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
