import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/expense.dart';
import '../models/user_profile.dart';
import '../providers/activities_provider.dart';
import '../providers/expenses_provider.dart';
import '../providers/participants_provider.dart';

class UserProfileViewScreen extends StatefulWidget {
  final UserProfile user;
  final String? tripId;
  final String? participantId;

  const UserProfileViewScreen({
    super.key,
    required this.user,
    this.tripId,
    this.participantId,
  });

  @override
  State<UserProfileViewScreen> createState() => _UserProfileViewScreenState();
}

class _UserProfileViewScreenState extends State<UserProfileViewScreen>
    with SingleTickerProviderStateMixin {
  late Future<UserProfile> _profile;
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _profile = _loadProfile();
    if (widget.tripId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<ActivitiesProvider>().loadForTrip(widget.tripId!);
        context.read<ExpensesProvider>().loadForTrip(widget.tripId!);
        context.read<ParticipantsProvider>().loadForTrip(widget.tripId!);
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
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
    final activities = context.watch<ActivitiesProvider>().activities;
    final expensesProvider = context.watch<ExpensesProvider>();
    final participants = context.watch<ParticipantsProvider>().participants;
    final participantId = widget.participantId ??
        participants
            .where((participant) => participant.userId == widget.user.id)
            .map((participant) => participant.id)
            .firstOrNull ??
        widget.user.id;
    final participantActivities = activities
        .where((activity) =>
            widget.tripId != null &&
            activity.participantIds.contains(participantId))
        .toList()
      ..sort((left, right) => left.dateTime.compareTo(right.dateTime));
    final participantExpenses = expensesProvider.expenses
        .where((expense) =>
            widget.tripId != null &&
            expense.confirmation != ExpenseConfirmation.rejected &&
            (expense.participantIds.contains(participantId) ||
                (expense.participantIds.isEmpty &&
                    expense.paidByParticipantId == participantId)))
        .toList()
      ..sort((left, right) => right.date.compareTo(left.date));
    double paidFor(Expense expense) {
      final payments = expensesProvider.paymentsForExpense(expense.id);
      if (payments.isEmpty) {
        return expense.paidByParticipantId == participantId
            ? expense.amount
            : 0;
      }
      return payments
          .where((payment) => payment.participantId == participantId)
          .fold(0.0, (total, payment) => total + payment.amount);
    }

    double shareFor(Expense expense) {
      final count =
          expense.participantIds.isEmpty ? 1 : expense.participantIds.length;
      return expense.amount / count;
    }

    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const Text('Профиль пользователя'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Личные данные'),
            Tab(text: 'Активности'),
            Tab(text: 'Взносы'),
          ],
        ),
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
          final totalDue = participantExpenses.fold<double>(
            0,
            (total, expense) => total + shareFor(expense),
          );
          final totalPaid = participantExpenses.fold<double>(
            0,
            (total, expense) => total + paidFor(expense),
          );
          final totalRemaining = (totalDue - totalPaid).clamp(0.0, totalDue);
          return TabBarView(
            controller: _tabController,
            children: [
              ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Center(
                    child: CircleAvatar(
                      radius: 40,
                      child: Icon(Icons.person_outline, size: 40),
                    ),
                  ),
                  const SizedBox(height: 24),
                  ListTile(title: const Text('Имя'), subtitle: Text(name)),
                  ListTile(
                    title: const Text('Электронная почта'),
                    subtitle:
                        Text(user.email.isEmpty ? 'Не указан' : user.email),
                  ),
                ],
              ),
              participantActivities.isEmpty
                  ? const Center(child: Text('Нет назначенных активностей'))
                  : ListView.builder(
                      itemCount: participantActivities.length,
                      itemBuilder: (context, index) {
                        final activity = participantActivities[index];
                        return ListTile(
                          leading: const Icon(Icons.event_outlined),
                          title: Text(activity.displayName),
                          subtitle: Text(
                            '${activity.category.label} · ${DateFormat('dd.MM.yyyy HH:mm').format(activity.dateTime)}',
                          ),
                        );
                      },
                    ),
              participantExpenses.isEmpty
                  ? const Center(child: Text('Нет назначенных расходов'))
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        ListTile(
                          title: const Text('Внесено'),
                          trailing: Text('${totalPaid.toStringAsFixed(2)} ₽'),
                        ),
                        ListTile(
                          title: const Text('Осталось'),
                          trailing:
                              Text('${totalRemaining.toStringAsFixed(2)} ₽'),
                        ),
                        const Divider(),
                        for (final expense in participantExpenses)
                          ListTile(
                            title: Text(expense.name),
                            subtitle: Text(
                              'Доля ${shareFor(expense).toStringAsFixed(2)} ₽ · внесено ${paidFor(expense).toStringAsFixed(2)} ₽ · осталось ${(shareFor(expense) - paidFor(expense)).clamp(0.0, shareFor(expense)).toStringAsFixed(2)} ₽',
                            ),
                            trailing: Text(
                              DateFormat('dd.MM.yyyy').format(expense.date),
                            ),
                          ),
                      ],
                    ),
            ],
          );
        },
      ),
    );
  }
}
