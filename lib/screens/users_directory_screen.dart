import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/user_profile.dart';
import 'user_profile_view_screen.dart';

class UsersDirectoryScreen extends StatefulWidget {
  final String? tripId;

  const UsersDirectoryScreen({super.key, this.tripId});

  @override
  State<UsersDirectoryScreen> createState() => _UsersDirectoryScreenState();
}

class _UsersDirectoryScreenState extends State<UsersDirectoryScreen> {
  late Future<List<UserProfile>> _users;

  @override
  void initState() {
    super.initState();
    _users = _loadUsers();
  }

  Future<List<UserProfile>> _loadUsers() async {
    final rows = await Supabase.instance.client.rpc('get_user_directory');
    return (rows as List)
        .map((row) => UserProfile(
              id: row['id'] as String,
              name: row['display_name'] as String? ?? '',
              email: row['email'] as String? ?? '',
            ))
        .toList();
  }

  void _retry() => setState(() => _users = _loadUsers());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const Text('Все пользователи'),
      ),
      body: FutureBuilder<List<UserProfile>>(
        future: _users,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Не удалось загрузить пользователей. Проверьте подключение и права доступа.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _retry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            );
          }

          final users = snapshot.data ?? const [];
          if (users.isEmpty) {
            return const Center(child: Text('Пользователей пока нет'));
          }
          return ListView.separated(
            itemCount: users.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final user = users[index];
              return ListTile(
                leading: const CircleAvatar(
                  child: Icon(Icons.person_outline),
                ),
                title: Text(user.name.isEmpty ? 'Без имени' : user.name),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => UserProfileViewScreen(
                      user: user,
                      tripId: widget.tripId,
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
