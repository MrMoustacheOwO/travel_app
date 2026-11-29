import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/trip.dart';
import '../data/supabase_sync_service.dart';
import '../providers/activities_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/expenses_provider.dart';
import '../providers/participants_provider.dart';
import '../providers/trips_provider.dart';
import '../utils/trip_access.dart';
import '../widgets/sync_status_banner.dart';
import 'add_activity_screen.dart';
import 'add_expense_screen.dart';
import 'add_trip_screen.dart';
import 'expenses_screen.dart';
import 'home_screen.dart';
import 'participants_screen.dart';
import 'user_picker_screen.dart';
import 'profile_settings_screen.dart';
import 'select_trip_screen.dart';
import 'trip_detail_screen.dart';
import 'users_directory_screen.dart';

/// Подвал (нижняя навигация) для основных экранов:
/// Главная страница, Поездка, Расходы, Участники.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _selectedIndex = 0;
  String? _selectedTripId;
  bool _syncWasRunning = false;
  final GlobalKey<TripDetailScreenState> _activityScreenKey =
      GlobalKey<TripDetailScreenState>();
  final GlobalKey<ExpensesScreenState> _expensesScreenKey =
      GlobalKey<ExpensesScreenState>();
  final GlobalKey<ParticipantsScreenState> _participantsScreenKey =
      GlobalKey<ParticipantsScreenState>();

  void _selectTrip(Trip trip) {
    setState(() {
      _selectedTripId = trip.id;
      _selectedIndex = 1;
    });
  }

  void _goHome() => setState(() => _selectedIndex = 0);

  void _handleTabBack() {
    setState(() => _selectedIndex = _selectedIndex > 1 ? 1 : 0);
  }

  Future<void> _switchTrip(List<Trip> trips) async {
    final navigator = Navigator.of(context);
    final participantsProvider = context.read<ParticipantsProvider>();
    final activitiesProvider = context.read<ActivitiesProvider>();
    final expensesProvider = context.read<ExpensesProvider>();
    final trip = await navigator.push<Trip>(
      MaterialPageRoute(
        builder: (_) => SelectTripScreen(
          trips: trips,
          selectedTripId: _selectedTripId,
        ),
      ),
    );
    if (trip == null || !mounted) return;
    setState(() => _selectedTripId = trip.id);
    await participantsProvider.loadForTrip(trip.id);
    await activitiesProvider.loadForTrip(trip.id);
    await expensesProvider.loadForTrip(trip.id);
  }

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SupabaseSyncService>();
    if (sync.syncing) {
      _syncWasRunning = true;
    } else if (_syncWasRunning) {
      _syncWasRunning = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !context.read<AuthProvider>().isAuthenticated) return;
        context.read<TripsProvider>().loadTrips();
        final tripId = _selectedTripId;
        if (tripId != null) {
          context.read<ParticipantsProvider>().loadForTrip(tripId);
          context.read<ActivitiesProvider>().loadForTrip(tripId);
          context.read<ExpensesProvider>().loadForTrip(tripId);
        }
      });
    }

    final tripsProvider = context.watch<TripsProvider>();
    final selectedTrip = _selectedTripId == null
        ? null
        : tripsProvider.tripById(_selectedTripId!);
    final isTripOrganizer = selectedTrip != null &&
        (selectedTrip.organizerId ?? selectedTrip.userId) ==
            context.watch<AuthProvider>().currentUser?.id;
    final user = context.watch<AuthProvider>().currentUser;
    final participants = context.watch<ParticipantsProvider>().participants;
    final canAddTripRecord = isTripOrganizer ||
        participantForUser(
              participants,
              userId: user?.id,
              email: user?.email,
            ) !=
            null;
    final canInviteTripMembers = isTripOrganizer;

    Widget body;
    switch (_selectedIndex) {
      case 0:
        body = HomeScreen(onTripSelected: _selectTrip);
        break;
      case 1:
        body = selectedTrip == null
            ? const _NoTripSelected()
            : TripDetailScreen(
                key: _activityScreenKey,
                trip: selectedTrip,
              );
        break;
      case 2:
        body = selectedTrip == null
            ? const _NoTripSelected()
            : ExpensesScreen(
                key: _expensesScreenKey,
                trip: selectedTrip,
              );
        break;
      case 3:
        body = selectedTrip == null
            ? const UsersDirectoryScreen()
            : ParticipantsScreen(
                key: _participantsScreenKey,
                trip: selectedTrip,
              );
        break;
      default:
        body = HomeScreen(onTripSelected: _selectTrip);
    }

    final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
    final appBar = _selectedIndex == 0 ||
            (_selectedIndex == 3 && selectedTrip == null)
        ? null
        : AppBar(
            leading: IconButton(
              tooltip: 'Назад',
              icon: const Icon(Icons.arrow_back),
              onPressed: _handleTabBack,
            ),
            title: Text(selectedTrip?.name ?? 'Поездка'),
            centerTitle: true,
            actions: [
              if (selectedTrip != null && _selectedIndex == 1)
                IconButton(
                  tooltip: 'Фильтр активностей',
                  icon: const Icon(Icons.filter_alt_outlined),
                  onPressed: () =>
                      _activityScreenKey.currentState?.openFilter(),
                ),
              if (selectedTrip != null && _selectedIndex == 2)
                IconButton(
                  tooltip: 'Фильтр расходов',
                  icon: const Icon(Icons.filter_alt_outlined),
                  onPressed: () =>
                      _expensesScreenKey.currentState?.openFilter(),
                ),
              if (selectedTrip != null && _selectedIndex == 3)
                PopupMenuButton<ParticipantSort>(
                  tooltip: 'Сортировка участников',
                  icon: const Icon(Icons.sort),
                  onSelected:
                      _participantsScreenKey.currentState?.setParticipantSort,
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: ParticipantSort.name,
                      child: Text('По имени'),
                    ),
                    PopupMenuItem(
                      value: ParticipantSort.status,
                      child: Text('По статусу'),
                    ),
                    PopupMenuItem(
                      value: ParticipantSort.role,
                      child: Text('По роли'),
                    ),
                  ],
                ),
              if (selectedTrip != null &&
                  (_selectedIndex == 1 ||
                      _selectedIndex == 2 ||
                      _selectedIndex == 3))
                PopupMenuButton<String>(
                  tooltip: 'Меню',
                  icon: const Icon(Icons.menu),
                  onSelected: (action) {
                    if (action == 'users') {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const UsersDirectoryScreen(),
                        ),
                      );
                    } else if (action == 'edit') {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AddTripScreen(trip: selectedTrip),
                        ),
                      );
                    } else if (action == 'switch') {
                      _switchTrip(tripsProvider.trips);
                    } else if (action == 'profile') {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const ProfileSettingsScreen(),
                        ),
                      );
                    } else if (action == 'add' &&
                        (_selectedIndex == 3
                            ? canInviteTripMembers
                            : canAddTripRecord)) {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) {
                            if (_selectedIndex == 1) {
                              return AddActivityScreen(tripId: selectedTrip.id);
                            }
                            if (_selectedIndex == 2) {
                              return AddExpenseScreen(tripId: selectedTrip.id);
                            }
                            return UserPickerScreen(
                              tripId: selectedTrip.id,
                            );
                          },
                        ),
                      );
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'users',
                      child: ListTile(
                        leading: Icon(Icons.people_outline),
                        title: Text('Все пользователи'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    if (isTripOrganizer)
                      const PopupMenuItem(
                        value: 'edit',
                        child: ListTile(
                          leading: Icon(Icons.edit_outlined),
                          title: Text('Изменить поездку'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'switch',
                      child: ListTile(
                        leading: Icon(Icons.swap_horiz),
                        title: Text('Сменить поездку'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'profile',
                      child: ListTile(
                        leading: Icon(Icons.account_circle_outlined),
                        title: Text('Профиль'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    if (_selectedIndex == 3
                        ? canInviteTripMembers
                        : canAddTripRecord)
                      PopupMenuItem(
                        value: 'add',
                        child: ListTile(
                          leading: const Icon(Icons.add),
                          title: Text(switch (_selectedIndex) {
                            1 => 'Добавить активность',
                            2 => 'Добавить расход',
                            _ => 'Добавить участника',
                          }),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                  ],
                ),
            ],
          );

    return Scaffold(
      body: PopScope<Object?>(
        canPop: !isCurrentRoute || _selectedIndex == 0,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && _selectedIndex != 0) _goHome();
        },
        child: Scaffold(
          appBar: appBar,
          body: Column(
            children: [
              if (_selectedIndex != 0) const SyncStatusBanner(),
              Expanded(child: body),
            ],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.home_outlined), label: 'Главная'),
          NavigationDestination(
              icon: Icon(Icons.flight_takeoff), label: 'Поездка'),
          NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined), label: 'Расходы'),
          NavigationDestination(
              icon: Icon(Icons.group_outlined), label: 'Участники'),
        ],
      ),
    );
  }
}

class _NoTripSelected extends StatelessWidget {
  const _NoTripSelected();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Сначала выберите поездку на главной странице.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
