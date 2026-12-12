import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/spending_category.dart';
import '../models/expense.dart';
import '../models/trip.dart';
import '../providers/activities_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/expenses_provider.dart';
import '../providers/participants_provider.dart';
import '../widgets/activity_tile.dart';
import '../widgets/confirm_delete.dart';
import '../utils/trip_access.dart';
import 'add_activity_screen.dart';

class TripDetailScreen extends StatefulWidget {
  final Trip trip;

  const TripDetailScreen({super.key, required this.trip});

  @override
  State<TripDetailScreen> createState() => TripDetailScreenState();
}

class TripDetailScreenState extends State<TripDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  SpendingCategory? get _selectedCategory => _tabController.index == 0
      ? null
      : activityExpenseCategories[_tabController.index - 1];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: activityExpenseCategories.length + 1,
      vsync: this,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ActivitiesProvider>().loadForTrip(widget.trip.id);
      context.read<ParticipantsProvider>().loadForTrip(widget.trip.id);
      context.read<ExpensesProvider>().loadForTrip(widget.trip.id);
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TripDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trip.id != widget.trip.id) {
      context.read<ActivitiesProvider>().loadForTrip(widget.trip.id);
      context.read<ParticipantsProvider>().loadForTrip(widget.trip.id);
      context.read<ExpensesProvider>().loadForTrip(widget.trip.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activitiesProvider = context.watch<ActivitiesProvider>();
    final expenses = context.watch<ExpensesProvider>().expenses;
    final participants = context.watch<ParticipantsProvider>().participants;
    final user = context.watch<AuthProvider>().currentUser;
    final self = participantForUser(
      participants,
      userId: user?.id,
      email: user?.email,
    );
    final isOrganizer = isTripOrganizer(widget.trip, user?.id);
    final df = DateFormat('dd.MM.yyyy');
    final statusIcon = widget.trip.membershipStatus == 'invited'
        ? Icons.mark_email_unread_outlined
        : switch (widget.trip.status) {
            TripStatus.planned => Icons.event_available,
            TripStatus.active => Icons.flight_takeoff,
            TripStatus.completed => Icons.check_circle,
          };
    final statusColor = widget.trip.membershipStatus == 'invited'
        ? Theme.of(context).colorScheme.tertiary
        : switch (widget.trip.status) {
            TripStatus.planned => Colors.blue.shade700,
            TripStatus.active => Colors.green.shade700,
            TripStatus.completed => Colors.grey.shade600,
          };
    final activities = activitiesProvider.activities
        .where((activity) => isRecordVisibleToUser(
              isOrganizer: isOrganizer,
              participantIds: activity.participantIds,
              currentParticipantId: self?.id,
              currentUserId: user?.id,
              organizerId: widget.trip.organizerId ?? widget.trip.userId,
              createdBy: activity.createdBy,
              scope: activity.scope,
            ))
        .toList();

    Widget activityList(SpendingCategory? category) {
      final categoryActivities = category == null
          ? activities
          : activities
              .where((activity) => activity.category == category)
              .toList();
      if (categoryActivities.isEmpty) {
        return Center(
          child: Text(
            activitiesProvider.activities.isEmpty
                ? 'Пока нет запланированных активностей.\nНажмите «+», чтобы добавить.'
                : 'В этой категории пока нет активностей.',
            textAlign: TextAlign.center,
          ),
        );
      }
      return ListView.builder(
        padding: const EdgeInsets.only(bottom: 80),
        itemCount: categoryActivities.length,
        itemBuilder: (context, index) {
          final activity = categoryActivities[index];
          return ActivityTile(
            activity: activity,
            expenseTotal: expenses
                .where((expense) =>
                    expense.activityId == activity.id &&
                    isRecordVisibleToUser(
                      isOrganizer: isOrganizer,
                      participantIds: expense.participantIds,
                      currentParticipantId: self?.id,
                      currentUserId: user?.id,
                      organizerId:
                          widget.trip.organizerId ?? widget.trip.userId,
                      createdBy: expense.createdBy,
                      scope: expense.scope,
                    ) &&
                    expense.confirmation != ExpenseConfirmation.rejected)
                .fold(0.0, (total, expense) => total + expense.amount),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AddActivityScreen(
                    tripId: widget.trip.id,
                    activity: activity,
                    readOnly: !canManageTripRecord(
                      isOrganizer: isOrganizer,
                      currentUserId: user?.id,
                      createdBy: activity.createdBy,
                      scope: activity.scope,
                    ),
                  ),
                ),
              );
            },
            onDelete: canManageTripRecord(
              isOrganizer: isOrganizer,
              currentUserId: user?.id,
              createdBy: activity.createdBy,
              scope: activity.scope,
            )
                ? () async {
                    final ok = await confirmDelete(
                      context,
                      title: 'Удалить активность?',
                      content:
                          'Активность «${activity.name}» и связанный расход будут удалены.',
                    );
                    if (!ok || !context.mounted) return;
                    await context
                        .read<ActivitiesProvider>()
                        .deleteActivity(activity.id);
                    if (!context.mounted) return;
                    await context
                        .read<ExpensesProvider>()
                        .loadForTrip(widget.trip.id);
                  }
                : null,
          );
        },
      );
    }

    return Scaffold(
      body: activitiesProvider.loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    children: [
                      Icon(
                        statusIcon,
                        color: statusColor,
                        size: 19,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '${df.format(widget.trip.startDate)} — ${df.format(widget.trip.endDate)}',
                        ),
                      ),
                    ],
                  ),
                ),
                TabBar(
                  controller: _tabController,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [
                    const Tab(text: 'Все'),
                    for (final category in activityExpenseCategories)
                      Tab(text: category.label),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      activityList(null),
                      for (final category in activityExpenseCategories)
                        activityList(category),
                    ],
                  ),
                ),
              ],
            ),
      floatingActionButton: isOrganizer || self != null
          ? FloatingActionButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => AddActivityScreen(
                      tripId: widget.trip.id,
                      initialCategory: _selectedCategory,
                    ),
                  ),
                );
              },
              child: const Icon(Icons.add),
            )
          : null,
    );
  }
}
