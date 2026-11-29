enum TransportKind {
  plane('Самолет'),
  train('Поезд'),
  bus('Автобус'),
  ship('Корабль / паром'),
  taxi('Такси / трансфер');

  final String label;
  const TransportKind(this.label);

  static TransportKind fromStorageKey(String? key) {
    if (key == null || key.isEmpty) return TransportKind.plane;
    return TransportKind.values.firstWhere(
      (e) => e.name == key,
      orElse: () => TransportKind.plane,
    );
  }
}

/// Данные билета для активности или расхода категории «Билеты».
class TicketInfo {
  TransportKind transportKind;
  String ticketNumber;
  String transportNumber;
  String origin;
  String destination;
  DateTime? departureDate;
  DateTime? arrivalDate;

  TicketInfo({
    this.transportKind = TransportKind.plane,
    this.ticketNumber = '',
    this.transportNumber = '',
    this.origin = '',
    this.destination = '',
    this.departureDate,
    this.arrivalDate,
  });

  bool get hasData =>
      transportNumber.trim().isNotEmpty ||
      origin.trim().isNotEmpty ||
      destination.trim().isNotEmpty ||
      departureDate != null ||
      arrivalDate != null;

  Map<String, Object?> toMap() {
    return {
      'transport_type': transportKind.name,
      'ticket_number': ticketNumber,
      'transport_number': transportNumber,
      'origin': origin,
      'destination': destination,
      'departure_date': departureDate?.toIso8601String(),
      'arrival_date': arrivalDate?.toIso8601String(),
    };
  }

  factory TicketInfo.fromMap(Map<String, Object?> map) {
    return TicketInfo(
      transportKind:
          TransportKind.fromStorageKey(map['transport_type'] as String?),
      ticketNumber: map['ticket_number'] as String? ?? '',
      transportNumber: map['transport_number'] as String? ?? '',
      origin: map['origin'] as String? ?? '',
      destination: map['destination'] as String? ?? '',
      departureDate: _parseDate(map['departure_date']),
      arrivalDate: _parseDate(map['arrival_date']),
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  TicketInfo copy() {
    return TicketInfo(
      transportKind: transportKind,
      ticketNumber: ticketNumber,
      transportNumber: transportNumber,
      origin: origin,
      destination: destination,
      departureDate: departureDate,
      arrivalDate: arrivalDate,
    );
  }
}
