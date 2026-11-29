import 'package:flutter/material.dart';

import '../models/participant.dart';

class ActivityParticipantPickerScreen extends StatefulWidget {
  final List<Participant> participants;
  final Set<String> selectedIds;

  const ActivityParticipantPickerScreen({
    super.key,
    required this.participants,
    required this.selectedIds,
  });

  @override
  State<ActivityParticipantPickerScreen> createState() =>
      _ActivityParticipantPickerScreenState();
}

class _ActivityParticipantPickerScreenState
    extends State<ActivityParticipantPickerScreen> {
  final _searchController = TextEditingController();
  late final Set<String> _selectedIds;

  @override
  void initState() {
    super.initState();
    _selectedIds = {...widget.selectedIds};
    _searchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim().toLowerCase();
    final available = widget.participants
        .where((participant) =>
            participant.status != ParticipationStatus.declined &&
            (participant.name.toLowerCase().contains(query) ||
                participant.contact.toLowerCase().contains(query)))
        .toList();

    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const Text('Участники активности'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(_selectedIds),
            child: const Text('Готово'),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Поиск участников поездки',
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Очистить поиск',
                        onPressed: _searchController.clear,
                        icon: const Icon(Icons.close),
                      ),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
          Row(
            children: [
              TextButton.icon(
                onPressed: available.isEmpty
                    ? null
                    : () => setState(() => _selectedIds.addAll(
                        available.map((participant) => participant.id))),
                icon: const Icon(Icons.select_all),
                label: const Text('Выбрать всех'),
              ),
              TextButton(
                onPressed: _selectedIds.isEmpty
                    ? null
                    : () => setState(_selectedIds.clear),
                child: const Text('Сбросить'),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text('Выбрано: ${_selectedIds.length}'),
              ),
            ],
          ),
          const Divider(height: 1),
          Expanded(
            child: available.isEmpty
                ? const Center(child: Text('В поездке пока нет участников'))
                : ListView.builder(
                    itemCount: available.length,
                    itemBuilder: (context, index) {
                      final participant = available[index];
                      return CheckboxListTile(
                        value: _selectedIds.contains(participant.id),
                        title: Text(participant.name),
                        subtitle: Text(participant.role.label),
                        secondary: CircleAvatar(
                          child: Icon(
                              participant.role == TripParticipantRole.organizer
                                  ? Icons.star_outline
                                  : Icons.person_outline),
                        ),
                        onChanged: (checked) => setState(() {
                          if (checked ?? false) {
                            _selectedIds.add(participant.id);
                          } else {
                            _selectedIds.remove(participant.id);
                          }
                        }),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
