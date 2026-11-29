import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/user_profile.dart';

class UserProfileViewScreen extends StatefulWidget {
  final UserProfile user;

  const UserProfileViewScreen({super.key, required this.user});

  @override
  State<UserProfileViewScreen> createState() => _UserProfileViewScreenState();
}

class _UserProfileViewScreenState extends State<UserProfileViewScreen> {
  late Future<UserProfile> _profile;

  @override
  void initState() {
    super.initState();
    _profile = _loadProfile();
  }

  Future<UserProfile> _loadProfile() async {
    if (widget.user.email.isNotEmpty) return widget.user;
    final rows = await Supabase.instance.client.rpc('get_user_directory');
    for (final row in rows as List) {
      if (row['id'] == widget.user.id) {
        return UserProfile(
          id: widget.user.id,
          name: (row['display_name'] as String?) ?? widget.user.name,
          email: (row['email'] as String?) ?? '',
        );
      }
    }
    return widget.user;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const Text('Профиль пользователя'),
      ),
      body: FutureBuilder<UserProfile>(
        future: _profile,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final user = snapshot.data ?? widget.user;
          final name =
              user.name.trim().isEmpty ? 'Без имени' : user.name.trim();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Center(
                child: CircleAvatar(
                  radius: 40,
                  child: Icon(Icons.person_outline, size: 40),
                ),
              ),
              const SizedBox(height: 24),
              TextFormField(
                initialValue: name,
                readOnly: true,
                decoration: const InputDecoration(
                  labelText: 'Имя',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: user.email.isEmpty ? 'Не указан' : user.email,
                readOnly: true,
                decoration: const InputDecoration(
                  labelText: 'Электронная почта',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
