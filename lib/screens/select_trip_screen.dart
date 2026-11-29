import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/trip.dart';

class SelectTripScreen extends StatelessWidget {
  final List<Trip> trips;
  final String? selectedTripId;

  const SelectTripScreen({
    super.key,
    required this.trips,
    this.selectedTripId,
  });

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd.MM.yyyy');
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const Text('Выбрать поездку'),
      ),
      body: trips.isEmpty
          ? const Center(child: Text('Нет доступных поездок'))
          : ListView.separated(
              itemCount: trips.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final trip = trips[index];
                return ListTile(
                  leading: Icon(
                    selectedTripId == trip.id
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                  ),
                  title: Text(trip.name),
                  subtitle: Text(
                    '${dateFormat.format(trip.startDate)} — '
                    '${dateFormat.format(trip.endDate)} · ${trip.status.label}',
                  ),
                  onTap: () => Navigator.of(context).pop(trip),
                );
              },
            ),
    );
  }
}
