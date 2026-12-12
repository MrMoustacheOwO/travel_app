import 'package:flutter/material.dart';

import '../models/participant.dart';

class ParticipantTile extends StatelessWidget {
  final Participant participant;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  const ParticipantTile({
    super.key,
    required this.participant,
    this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          child: Text(participant.name.isNotEmpty
              ? participant.name.substring(0, 1).toUpperCase()
              : '?'),
        ),
        title: Text(participant.name),
        trailing: onDelete != null
            ? IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: onDelete,
              )
            : null,
      ),
    );
  }
}
