import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/user_profile.dart';
import '../providers/participants_provider.dart';
import '../data/supabase_sync_service.dart';

class UserPickerScreen extends StatefulWidget {
  final String? tripId;
  final List<UserProfile> initialSelection;

  const UserPickerScreen({
    super.key,
    this.tripId,
    this.initialSelection = const [],
  });

  @override
  State<UserPickerScreen> createState() => _UserPickerScreenState();
}

class _UserPickerScreenState extends State<UserPickerScreen> {
  final TextEditingController _searchController = TextEditingController();
  late final Future<List<UserProfile>> _usersFuture;
  late Set<String> _selectedIds;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedIds = widget.initialSelection.map((user) => user.id).toSet();
    _usersFuture = _loadUsers();
    _searchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<UserProfile>> _loadUsers() async {
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    final rows = await Supabase.instance.client.rpc('get_user_directory');
    return (rows as List)
        .where((row) => row['id'] != currentUserId)
        .map((row) => UserProfile(
              id: row['id'] as String,
              name: (row['display_name'] as String?)?.trim() ?? '',
              email: row['email'] as String? ?? '',
            ))
        .toList();
  }

  Future<void> _apply(List<UserProfile> users) async {
    final selected =
        users.where((user) => _selectedIds.contains(user.id)).toList();
    if (widget.tripId != null) {
      final syncService = context.read<SupabaseSyncService>();
      final participantsProvider = context.read<ParticipantsProvider>();
      setState(() => _saving = true);
      try {
        await syncService.inviteTripMembers(
          tripId: widget.tripId!,
          members: selected
              .map((user) => (
                    email: user.email,
                    displayName: user.name,
                  ))
              .toList(),
        );
        await participantsProvider.loadForTrip(widget.tripId!);
      } catch (error) {
        if (!mounted) return;
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось добавить участников: $error')),
        );
        return;
      }
    }
    if (mounted) Navigator.of(context).pop(selected);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const Text('Выбор пользователей'),
        actions: [
          TextButton(
            onPressed: _selectedIds.isEmpty || _saving
                ? null
                : () => setState(() => _selectedIds.clear()),
            child: const Text('Сбросить'),
          ),
          TextButton(
            onPressed: _saving
                ? null
                : () async {
                    final users = await _usersFuture;
                    if (mounted) await _apply(users);
                  },
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Готово'),
          ),
        ],
      ),
      body: FutureBuilder<List<UserProfile>>(
        future: _usersFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Не удалось загрузить пользователей: ${snapshot.error}',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final users = snapshot.data ?? const <UserProfile>[];
          final query = _searchController.text.trim().toLowerCase();
          final filtered = users
              .where((user) => user.name.toLowerCase().contains(query))
              .toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Поиск пользователей',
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
                    onPressed: filtered.isEmpty || _saving
                        ? null
                        : () => setState(() => _selectedIds
                            .addAll(filtered.map((user) => user.id))),
                    icon: const Icon(Icons.select_all),
                    label: const Text('Выбрать всех'),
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
                child: filtered.isEmpty
                    ? Center(
                        child: Text(users.isEmpty
                            ? 'Нет доступных пользователей'
                            : 'Ничего не найдено'),
                      )
                    : ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final user = filtered[index];
                          return CheckboxListTile(
                            value: _selectedIds.contains(user.id),
                            title: Text(
                              user.name.isEmpty ? 'Без имени' : user.name,
                            ),
                            secondary: const CircleAvatar(
                              child: Icon(Icons.person_outline),
                            ),
                            onChanged: _saving
                                ? null
                                : (checked) => setState(() {
                                      if (checked ?? false) {
                                        _selectedIds.add(user.id);
                                      } else {
                                        _selectedIds.remove(user.id);
                                      }
                                    }),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
