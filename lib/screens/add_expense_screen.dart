import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/expense.dart';
import '../models/activity.dart';
import '../models/spending_category.dart';
import '../models/ticket_info.dart';
import '../providers/activities_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/expenses_provider.dart';
import '../providers/participants_provider.dart';
import '../providers/trips_provider.dart';
import '../utils/trip_access.dart';
import 'add_contribution_screen.dart';
import '../widgets/category_dropdown.dart';
import '../widgets/participant_multi_select.dart';
import '../widgets/ticket_form.dart';

class AddExpenseScreen extends StatefulWidget {
  final String tripId;
  final Expense? expense;
  final TripActivity? linkedActivity;
  final bool readOnly;

  const AddExpenseScreen({
    super.key,
    required this.tripId,
    this.expense,
    this.linkedActivity,
    this.readOnly = false,
  });

  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _commentController;
  late final TextEditingController _quantityController;
  late SpendingCategory _category;
  String? _activityId;
  ExpensePaymentType _paymentType = ExpensePaymentType.additional;
  late DateTime _date;
  late TicketInfo _ticket;
  Set<String> _participantIds = {};
  bool _saving = false;

  bool get _isEditing => widget.expense != null;

  @override
  void initState() {
    super.initState();
    final expense = widget.expense;
    final activity = widget.linkedActivity;
    _nameController = TextEditingController(
      text: expense?.name ?? activity?.displayName ?? '',
    );
    _amountController = TextEditingController(
      text: expense == null ? '' : expense.unitPrice.toStringAsFixed(2),
    );
    _commentController = TextEditingController(text: expense?.comment ?? '');
    _quantityController = TextEditingController(
      text: (expense?.quantity ?? 1).toString(),
    );
    final initialCategory = expense?.category ?? activity?.category;
    _category = activityExpenseCategories.contains(initialCategory)
        ? initialCategory!
        : SpendingCategory.food;
    _activityId = expense?.activityId ?? activity?.id;
    _paymentType = expense?.paymentType ?? ExpensePaymentType.additional;
    _date = expense?.date ??
        activity?.ticket.departureDate ??
        activity?.dateTime ??
        DateTime.now();
    _ticket = expense?.ticket.copy() ?? activity?.ticket.copy() ?? TicketInfo();
    _participantIds = {
      ...?expense?.participantIds,
      if (expense == null && activity != null) ...activity.participantIds,
    };

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ActivitiesProvider>().loadForTrip(widget.tripId);
      context.read<ParticipantsProvider>().loadForTrip(widget.tripId);
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _commentController.dispose();
    _quantityController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _onActivityChanged(String? activityId) {
    final activities = context.read<ActivitiesProvider>().activities;
    setState(() {
      _activityId = activityId;
      if (activityId == null) return;

      TripActivityMatch? match;
      for (final a in activities) {
        if (a.id == activityId) {
          match = (a.displayName, a.category, a.ticket);
          break;
        }
      }

      if (match == null) return;
      if (_nameController.text.trim().isEmpty) {
        _nameController.text = match.$1;
      }
      _category = match.$2;
      if (match.$2 == SpendingCategory.tickets) {
        _ticket = match.$3.copy();
        _date = _ticket.departureDate ?? _date;
      }
    });
  }

  String? _validateTicketDates() {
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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final ticketError = _validateTicketDates();
    if (ticketError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ticketError)),
      );
      return;
    }
    final quantity = _category == SpendingCategory.tickets
        ? int.tryParse(_quantityController.text.trim())
        : 1;
    if (quantity == null || quantity < 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Количество должно быть не меньше 1')),
      );
      return;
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
    if (!isOrganizer && self == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Ваш аккаунт не связан с участником поездки.')),
      );
      return;
    }
    setState(() => _saving = true);
    final ticket =
        _category == SpendingCategory.tickets ? _ticket : TicketInfo();
    final unitPrice =
        double.tryParse(_amountController.text.replaceAll(',', '.')) ?? 0;
    final totalAmount = unitPrice * quantity;
    final expenseName = _category == SpendingCategory.tickets
        ? '${ticket.origin.trim()} → ${ticket.destination.trim()}'
        : _nameController.text.trim();
    final provider = context.read<ExpensesProvider>();

    if (_isEditing) {
      final expense = widget.expense!
        ..activityId = _activityId
        ..category = _category
        ..name = expenseName
        ..amount = totalAmount
        ..quantity = quantity
        ..unitPrice = unitPrice
        ..date = _date
        ..comment = _commentController.text.trim()
        ..paymentType = _paymentType
        ..paidByParticipantId = null
        ..participantIds = isOrganizer ? _participantIds.toList() : [self!.id]
        ..ticket = ticket
        ..createdBy = user?.id
        ..scope = isOrganizer ? 'shared' : 'private';
      await provider.updateExpense(expense);
    } else {
      await provider.addExpense(
        activityId: _activityId,
        category: _category,
        name: expenseName,
        amount: totalAmount,
        quantity: quantity,
        unitPrice: unitPrice,
        date: _date,
        comment: _commentController.text.trim(),
        paymentType: _paymentType,
        participantIds: isOrganizer ? _participantIds.toList() : [self!.id],
        ticket: ticket,
        confirmation: ExpenseConfirmation.confirmed,
        createdBy: user?.id,
        scope: isOrganizer ? 'shared' : 'private',
      );
    }

    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _openContributionForm() async {
    final expense = widget.expense;
    if (expense == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AddContributionScreen(
          tripId: widget.tripId,
          expenses: [expense],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activities = context.watch<ActivitiesProvider>().activities;
    final participants = context.watch<ParticipantsProvider>().participants;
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
    final readOnly = widget.readOnly || (!isOrganizer && self == null);
    final visibleActivities = activities
        .where((activity) => isRecordVisibleToUser(
              isOrganizer: isOrganizer,
              participantIds: activity.participantIds,
              currentParticipantId: self?.id,
              currentUserId: user?.id,
              organizerId: context
                  .read<TripsProvider>()
                  .tripById(widget.tripId)
                  ?.organizerId,
              createdBy: activity.createdBy,
              scope: activity.scope,
            ))
        .toList();
    final df = DateFormat('dd.MM.yyyy');

    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: Text(
          _isEditing ? 'Редактирование расхода' : 'Форма добавления расхода',
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (readOnly)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Просмотр справочной информации: редактирование недоступно.',
                  textAlign: TextAlign.center,
                ),
              ),
            if (_isEditing) ...[
              OutlinedButton.icon(
                onPressed: _openContributionForm,
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Добавить взнос'),
              ),
              const SizedBox(height: 16),
            ],
            CategoryDropdown(
              value: _category,
              onChanged:
                  readOnly ? (_) {} : (c) => setState(() => _category = c),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<ExpensePaymentType>(
              initialValue: _paymentType,
              decoration: const InputDecoration(
                labelText: 'Вид оплаты',
                border: OutlineInputBorder(),
              ),
              items: ExpensePaymentType.values
                  .map((type) => DropdownMenuItem(
                        value: type,
                        child: Text(type.label),
                      ))
                  .toList(),
              onChanged: readOnly
                  ? null
                  : (type) {
                      if (type != null) setState(() => _paymentType = type);
                    },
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
                    _ => 'Название расхода',
                  },
                  border: const OutlineInputBorder(),
                ),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Заполните название'
                    : null,
              ),
              const SizedBox(height: 16),
            ],
            DropdownButtonFormField<String?>(
              key: ValueKey('${_activityId}_${visibleActivities.length}'),
              initialValue: visibleActivities.any((a) => a.id == _activityId)
                  ? _activityId
                  : null,
              decoration: const InputDecoration(
                labelText: 'Связанная активность (необязательно)',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Не выбрано'),
                ),
                for (final activity in visibleActivities)
                  DropdownMenuItem<String?>(
                    value: activity.id,
                    child: Text(activity.displayName),
                  ),
              ],
              onChanged: readOnly ? null : _onActivityChanged,
            ),
            const SizedBox(height: 16),
            TextFormField(
              enabled: !readOnly,
              controller: _amountController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: _category == SpendingCategory.tickets
                    ? 'Цена за билет'
                    : 'Сумма расхода',
                border: OutlineInputBorder(),
                suffixText: '₽',
              ),
              validator: (v) {
                final n = double.tryParse((v ?? '').replaceAll(',', '.'));
                if (n == null || n <= 0) return 'Укажите сумму больше нуля';
                return null;
              },
            ),
            const SizedBox(height: 16),
            if (_category == SpendingCategory.tickets) ...[
              TextFormField(
                enabled: !readOnly,
                controller: _quantityController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Количество билетов',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final count = int.tryParse((value ?? '').trim());
                  return count == null || count < 1
                      ? 'Укажите количество от 1'
                      : null;
                },
              ),
              const SizedBox(height: 16),
              TicketForm(
                ticket: _ticket,
                onChanged: readOnly
                    ? (_) {}
                    : (ticket) => setState(() => _ticket = ticket),
              ),
              const SizedBox(height: 16),
            ],
            OutlinedButton.icon(
              onPressed: readOnly ? null : _pickDate,
              icon: const Icon(Icons.calendar_today),
              label: Text('Дата расхода: ${df.format(_date)}'),
            ),
            if (isOrganizer) ...[
              const SizedBox(height: 16),
              ParticipantMultiSelect(
                participants: participants,
                selectedIds: _participantIds,
                onChanged: readOnly
                    ? (_) {}
                    : (ids) => setState(() => _participantIds = ids),
              ),
            ],
            const SizedBox(height: 16),
            TextFormField(
              enabled: !readOnly,
              controller: _commentController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Комментарий к расходу',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: readOnly || _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(),
                    )
                  : Text(
                      readOnly
                          ? 'Только просмотр'
                          : (_isEditing
                              ? 'Сохранить изменения'
                              : 'Сохранить расход'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef TripActivityMatch = (String, SpendingCategory, TicketInfo);
