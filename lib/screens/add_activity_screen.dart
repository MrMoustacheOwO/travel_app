import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/activity.dart';
import '../models/expense.dart';
import '../models/spending_category.dart';
import '../models/ticket_info.dart';
import '../models/participant.dart';
import '../providers/activities_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/expenses_provider.dart';
import '../providers/participants_provider.dart';
import '../providers/trips_provider.dart';
import '../utils/trip_access.dart';
import '../widgets/category_dropdown.dart';
import '../widgets/confirm_delete.dart';
import '../widgets/expense_tile.dart';
import '../widgets/ticket_form.dart';
import 'add_expense_screen.dart';
import 'activity_participant_picker_screen.dart';

class AddActivityScreen extends StatefulWidget {
  final String tripId;
  final TripActivity? activity;
  final SpendingCategory? initialCategory;
  final bool readOnly;

  const AddActivityScreen({
    super.key,
    required this.tripId,
    this.activity,
    this.initialCategory,
    this.readOnly = false,
  });

  @override
  State<AddActivityScreen> createState() => _AddActivityScreenState();
}

class _AddActivityScreenState extends State<AddActivityScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _locationController;
  late final TextEditingController _descriptionController;
  late SpendingCategory _category;
  late DateTime _dateTime;
  DateTime? _endDateTime;
  late TicketInfo _ticket;
  late bool _isMain;
  Set<String> _participantIds = {};
  final List<Expense> _draftExpenses = [];
  bool _saving = false;
  late final TabController _tabController;
  String? _draftActivityId;

  bool get _isEditing => widget.activity != null;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this)
      ..addListener(_onTabChanged);
    final activity = widget.activity;
    _nameController = TextEditingController(text: activity?.name ?? '');
    _locationController = TextEditingController(text: activity?.location ?? '');
    _descriptionController =
        TextEditingController(text: activity?.description ?? '');
    final initialCategory = activity?.category ?? widget.initialCategory;
    _category = activityExpenseCategories.contains(initialCategory)
        ? initialCategory!
        : SpendingCategory.food;
    _dateTime = activity?.dateTime ?? DateTime.now();
    _endDateTime = activity?.endDateTime;
    _ticket = activity?.ticket.copy() ?? TicketInfo();
    final userId = context.read<AuthProvider>().currentUser?.id;
    final trip = context.read<TripsProvider>().tripById(widget.tripId);
    final isOrganizer = isTripOrganizer(trip, userId);
    _isMain = activity?.isMain ?? isOrganizer;
    _participantIds = {...?activity?.participantIds};
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ParticipantsProvider>().loadForTrip(widget.tripId);
      context.read<ExpensesProvider>().loadForTrip(widget.tripId);
    });
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    _nameController.dispose();
    _locationController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _dateTime,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_dateTime),
    );
    if (time == null) return;
    setState(() {
      _dateTime =
          DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _pickEndDateTime() async {
    final initial = _endDateTime ?? _dateTime.add(const Duration(days: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return;
    setState(() {
      _endDateTime =
          DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  String? _validateTicketDates() {
    if (_category == SpendingCategory.accommodation) {
      if (_endDateTime == null) return 'Укажите дату выезда';
      if (!_endDateTime!.isAfter(_dateTime)) {
        return 'Дата выезда должна быть позже даты заезда';
      }
    }
    if (_category != SpendingCategory.tickets) return null;
    if (_ticket.origin.trim().isEmpty) return 'Укажите пункт отправления';
    if (_ticket.destination.trim().isEmpty) return 'Укажите пункт прибытия';
    if (_ticket.departureDate == null) return 'Укажите дату убывания';
    if (_ticket.arrivalDate == null) return 'Укажите дату прибытия';
    if (_ticket.arrivalDate!.isBefore(_ticket.departureDate!)) {
      return 'Дата прибытия не может быть раньше убывания';
    }
    return null;
  }

  void _onTabChanged() => setState(() {});

  TripActivity? _buildActivity({bool complete = false}) {
    if (_category != SpendingCategory.tickets &&
        _nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Заполните название активности.')),
      );
      return null;
    }
    if (_formKey.currentState?.validate() == false) return null;
    final ticketError = _validateTicketDates();
    if (ticketError != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(ticketError)));
      return null;
    }
    final user = context.read<AuthProvider>().currentUser;
    final participants = context.read<ParticipantsProvider>().participants;
    final self = participantForUser(
      participants,
      userId: user?.id,
      email: user?.email,
    );
    final isOrganizer = isTripOrganizer(
      context.read<TripsProvider>().tripById(widget.tripId),
      user?.id,
    );
    if (isOrganizer && _participantIds.isEmpty && !_isEditing) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Выберите хотя бы одного участника поездки.'),
        ),
      );
      return null;
    }
    if (!isOrganizer && self == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Ваш аккаунт не связан с участником поездки.')),
      );
      return null;
    }
    final ticket =
        _category == SpendingCategory.tickets ? _ticket : TicketInfo();
    final activityName = _category == SpendingCategory.tickets
        ? '${ticket.origin.trim()} → ${ticket.destination.trim()}'
        : _nameController.text.trim();
    final effectiveParticipants =
        isOrganizer ? _participantIds.toList() : [self!.id];
    final oldActivity = widget.activity;
    return TripActivity(
      id: oldActivity?.id ?? (_draftActivityId ??= const Uuid().v4()),
      tripId: widget.tripId,
      name: activityName,
      category: _category,
      dateTime: _category == SpendingCategory.tickets
          ? ticket.departureDate ?? _dateTime
          : _dateTime,
      endDateTime:
          _category == SpendingCategory.accommodation ? _endDateTime : null,
      location: _locationController.text.trim(),
      description: _descriptionController.text.trim(),
      cost: oldActivity?.cost ?? 0,
      isMain: _isMain,
      isCompleted: (oldActivity?.isCompleted ?? false) || complete,
      ticket: ticket,
      participantIds: effectiveParticipants,
      synced: oldActivity?.synced ?? false,
      remoteId: oldActivity?.remoteId,
      createdBy: user?.id,
      scope: isOrganizer ? 'shared' : 'private',
    );
  }

  Future<void> _addExpense() async {
    final activity = _buildActivity();
    if (activity == null || !mounted) return;
    final expense = await Navigator.of(context).push<Expense>(
      MaterialPageRoute(
        builder: (_) => AddExpenseScreen(
          tripId: widget.tripId,
          linkedActivity: activity,
          draftMode: true,
        ),
      ),
    );
    if (expense != null && mounted) {
      setState(() => _draftExpenses.add(expense));
    }
  }

  Future<void> _confirmSave({bool complete = false}) async {
    final activity = _buildActivity(complete: complete);
    if (activity == null || !mounted) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final activities = context.read<ActivitiesProvider>();
    final expenses = context.read<ExpensesProvider>();
    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Сохранить активность?'),
        content: Text(
          _draftExpenses.isEmpty
              ? 'Активность будет сохранена.'
              : 'Активность и ${_draftExpenses.length} расход(а) будут сохранены.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Да'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (shouldSave == false) {
      navigator.pop();
      return;
    }
    if (shouldSave != true) return;

    setState(() => _saving = true);
    try {
      TripActivity? savedActivity;
      if (_isEditing) {
        await activities.updateActivity(activity);
        savedActivity = activity;
      } else {
        savedActivity = await activities.addActivity(
          name: activity.name,
          category: activity.category,
          dateTime: activity.dateTime,
          endDateTime: activity.endDateTime,
          location: activity.location,
          description: activity.description,
          cost: activity.cost,
          isMain: activity.isMain,
          ticket: activity.ticket,
          participantIds: activity.participantIds,
          createdBy: activity.createdBy,
          scope: activity.scope,
        );
      }
      if (savedActivity == null) {
        throw StateError('Не удалось сохранить активность.');
      }
      for (final expense in _draftExpenses) {
        await expenses.addExpense(
          activityId: savedActivity.id,
          category: expense.category,
          name: expense.name,
          amount: expense.amount,
          quantity: expense.quantity,
          unitPrice: expense.unitPrice,
          date: expense.date,
          comment: expense.comment,
          paymentType: expense.paymentType,
          paidByParticipantId: expense.paidByParticipantId,
          participantIds: expense.participantIds,
          ticket: expense.ticket,
          confirmation: expense.confirmation,
          createdBy: expense.createdBy,
          scope: expense.scope,
        );
      }
      if (mounted) navigator.pop();
    } catch (error) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Не удалось сохранить данные: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickParticipants(List<Participant> participants) async {
    final result = await Navigator.of(context).push<Set<String>>(
      MaterialPageRoute(
        builder: (_) => ActivityParticipantPickerScreen(
          participants: participants,
          selectedIds: _participantIds,
        ),
      ),
    );
    if (result != null && mounted) setState(() => _participantIds = result);
  }

  Future<void> _deleteExpense(Expense expense) async {
    final confirmed = await confirmDelete(
      context,
      title: 'Удалить расход?',
      content: 'Расход «${expense.name}» будет удален.',
    );
    if (!confirmed || !mounted) return;
    await context.read<ExpensesProvider>().deleteExpense(expense.id);
  }

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('dd.MM.yyyy HH:mm');
    final participants = context.watch<ParticipantsProvider>().participants;
    final expensesProvider = context.watch<ExpensesProvider>();
    final user = context.watch<AuthProvider>().currentUser;
    final self = participantForUser(
      participants,
      userId: user?.id,
      email: user?.email,
    );
    final isOrganizer = isTripOrganizer(
      context.watch<TripsProvider>().tripById(widget.tripId),
      user?.id,
    );
    final trip = context.watch<TripsProvider>().tripById(widget.tripId);
    final organizerId = trip?.organizerId ?? trip?.userId;
    final tripParticipants = [...participants];
    if (organizerId != null &&
        !tripParticipants.any((participant) =>
            participant.userId == organizerId ||
            participant.id == organizerId)) {
      tripParticipants.insert(
        0,
        Participant(
          id: organizerId,
          tripId: widget.tripId,
          userId: organizerId,
          name: organizerId == user?.id ? 'Вы (организатор)' : 'Организатор',
          contact: organizerId == user?.id ? user?.email ?? '' : '',
          role: TripParticipantRole.organizer,
        ),
      );
    }
    final readOnly = widget.readOnly || (!isOrganizer && self == null);
    final existingExpenses = expensesProvider.expenses
        .where((expense) =>
            expense.activityId == widget.activity?.id &&
            isRecordVisibleToUser(
              isOrganizer: isOrganizer,
              participantIds: expense.participantIds,
              currentParticipantId: self?.id,
              currentUserId: user?.id,
              organizerId: organizerId,
              createdBy: expense.createdBy,
              scope: expense.scope,
            ))
        .toList()
      ..sort((left, right) => right.date.compareTo(left.date));
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: Text(_isEditing
            ? 'Редактирование активности'
            : 'Форма добавления активности'),
        centerTitle: true,
        actions: [
          if (!readOnly)
            IconButton(
              tooltip: 'Сохранить',
              onPressed: _saving ? null : _confirmSave,
              icon: const Icon(Icons.check),
            ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Активность'),
            Tab(text: 'Участники'),
            Tab(text: 'Расход'),
          ],
        ),
      ),
      floatingActionButton: readOnly ||
              _tabController.index == 0 ||
              (_tabController.index == 1 && !isOrganizer)
          ? null
          : FloatingActionButton(
              tooltip: _tabController.index == 1
                  ? 'Добавить участников'
                  : 'Добавить расход',
              onPressed: _saving
                  ? null
                  : _tabController.index == 1
                      ? () => _pickParticipants(tripParticipants)
                      : _addExpense,
              child: const Icon(Icons.add),
            ),
      body: Form(
        key: _formKey,
        child: TabBarView(
          controller: _tabController,
          children: [
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (widget.readOnly)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'Просмотр справочной информации: редактирование и изменение недоступны для участника без роли организатора.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                CategoryDropdown(
                  value: _category,
                  onChanged:
                      readOnly ? (_) {} : (c) => setState(() => _category = c),
                ),
                const SizedBox(height: 16),
                if (_category != SpendingCategory.tickets) ...[
                  TextFormField(
                    enabled: !readOnly,
                    controller: _nameController,
                    decoration: InputDecoration(
                      labelText: switch (_category) {
                        SpendingCategory.accommodation => 'Название жилья',
                        SpendingCategory.excursions => 'Название экскурсии',
                        SpendingCategory.food => 'Заведение или блюдо',
                        _ => 'Название активности',
                      },
                      border: const OutlineInputBorder(),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Заполните название'
                        : null,
                  ),
                  const SizedBox(height: 16),
                ],
                if (_category == SpendingCategory.accommodation) ...[
                  OutlinedButton.icon(
                    onPressed: readOnly ? null : _pickEndDateTime,
                    icon: const Icon(Icons.logout),
                    label: Text(_endDateTime == null
                        ? 'Дата и время выезда'
                        : 'Выезд: ${df.format(_endDateTime!)}'),
                  ),
                  const SizedBox(height: 16),
                ],
                if (_category == SpendingCategory.tickets) ...[
                  TicketForm(
                    ticket: _ticket,
                    onChanged: readOnly
                        ? (_) {}
                        : (ticket) => setState(() => _ticket = ticket),
                  ),
                  const SizedBox(height: 16),
                ],
                if (isOrganizer)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Главная активность поездки'),
                    value: _isMain,
                    onChanged: readOnly
                        ? null
                        : (value) => setState(() => _isMain = value),
                  ),
                const SizedBox(height: 8),
                if (_category != SpendingCategory.tickets) ...[
                  OutlinedButton.icon(
                    onPressed: readOnly ? null : _pickDateTime,
                    icon: const Icon(Icons.event),
                    label: Text('Дата и время: ${df.format(_dateTime)}'),
                  ),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  enabled: !readOnly,
                  controller: _locationController,
                  decoration: InputDecoration(
                    labelText: _category == SpendingCategory.accommodation
                        ? 'Адрес жилья'
                        : _category == SpendingCategory.food
                            ? 'Адрес заведения'
                            : 'Место проведения',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  enabled: !readOnly,
                  controller: _descriptionController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Примечание',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                if (_isEditing && widget.activity!.isCompleted) ...[
                  const SizedBox(height: 12),
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.check_circle_outline),
                    title: Text('Активность завершена'),
                  ),
                ] else if (_isEditing) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: readOnly || _saving
                        ? null
                        : () => _confirmSave(complete: true),
                    icon: const Icon(Icons.task_alt),
                    label: const Text('Завершить активность'),
                  ),
                ],
              ],
            ),
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (!isOrganizer)
                  ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(self?.name ?? 'Вы'),
                    subtitle: const Text('Вы участвуете в этой активности'),
                  )
                else ...[
                  Text('Выбрано участников: ${_participantIds.length}'),
                  if (_participantIds.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: Text('Нажмите +, чтобы добавить участников.'),
                    ),
                  for (final participant in tripParticipants.where(
                    (participant) => _participantIds.contains(participant.id),
                  ))
                    ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: Text(participant.name),
                    ),
                ],
              ],
            ),
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (expensesProvider.loading &&
                    existingExpenses.isEmpty &&
                    _draftExpenses.isEmpty)
                  const Center(child: CircularProgressIndicator())
                else if (existingExpenses.isEmpty && _draftExpenses.isEmpty)
                  Text(readOnly
                      ? 'Связанных расходов пока нет.'
                      : 'Нажмите +, чтобы добавить расход к активности.')
                else ...[
                  for (final expense in existingExpenses)
                    ExpenseTile(
                      expense: expense,
                      paidAmount:
                          expensesProvider.amountPaidForExpense(expense.id),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AddExpenseScreen(
                            tripId: widget.tripId,
                            expense: expense,
                            readOnly: !canManageTripRecord(
                              isOrganizer: isOrganizer,
                              currentUserId: user?.id,
                              createdBy: expense.createdBy,
                              scope: expense.scope,
                            ),
                          ),
                        ),
                      ),
                      onDelete: canManageTripRecord(
                        isOrganizer: isOrganizer,
                        currentUserId: user?.id,
                        createdBy: expense.createdBy,
                        scope: expense.scope,
                      )
                          ? () => _deleteExpense(expense)
                          : null,
                    ),
                  for (final expense in _draftExpenses)
                    ListTile(
                      leading: const Icon(Icons.receipt_long_outlined),
                      title: Text(expense.name),
                      subtitle: Text(
                        '${expense.category.label} · ${DateFormat('dd.MM.yyyy').format(expense.date)}',
                      ),
                      trailing: Text('${expense.amount.toStringAsFixed(2)} ₽'),
                    ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
