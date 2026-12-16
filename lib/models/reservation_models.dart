class BusRoute {
  const BusRoute({
    required this.scheduleId,
    required this.from,
    required this.to,
    required this.departure,
    required this.arrival,
    required this.duration,
    required this.fare,
    required this.seats,
    required this.bus,
    required this.busType,
  });

  final int scheduleId;
  final String from;
  final String to;
  final String departure;
  final String arrival;
  final String duration;
  final int fare;
  final int seats;
  final String bus;
  final String busType;

  factory BusRoute.fromJson(Map<String, dynamic> json) {
    final departure = DateTime.parse(json['departure_datetime'] as String);
    final arrival = DateTime.parse(json['arrival_datetime'] as String);
    return BusRoute(
      scheduleId: (json['schedule_id'] as num).toInt(),
      from: json['origin'] as String,
      to: json['destination'] as String,
      departure: formatTime(departure),
      arrival: formatTime(arrival),
      duration: json['estimated_duration'] as String? ?? '',
      fare: (json['fare'] as num).round(),
      seats: (json['available_seats'] as num).toInt(),
      bus: (json['bus_name'] as String?)?.trim().isNotEmpty == true
          ? json['bus_name'] as String
          : (json['bus_type'] as String? ?? json['bus_number'] as String),
      busType: json['bus_type'] as String? ?? 'Unknown',
    );
  }
}

class BusSeat {
  const BusSeat({
    required this.id,
    required this.label,
    required this.available,
  });

  final int id;
  final String label;
  final bool available;

  factory BusSeat.fromJson(Map<String, dynamic> json) => BusSeat(
        id: (json['seat_id'] as num).toInt(),
        label: json['seat_number'] as String,
        available: json['is_available'] as bool,
      );
}

class Booking {
  const Booking({
    required this.reservationId,
    required this.reference,
    required this.route,
    required this.seats,
    required this.passengerCount,
    required this.date,
    required this.totalAmount,
    required this.status,
    required this.paymentMethod,
    required this.paymentStatus,
  });

  final int reservationId;
  final String reference;
  final BusRoute route;
  final List<String> seats;
  final int passengerCount;
  final DateTime date;
  final double totalAmount;
  final String status;
  final String? paymentMethod;
  final String? paymentStatus;

  bool get cancelled => status == 'cancelled' || status == 'completed';

  factory Booking.fromJson(Map<String, dynamic> json) {
    final departure = DateTime.parse(json['departure_datetime'] as String);
    final arrival = DateTime.parse(json['arrival_datetime'] as String);
    final fare = (json['fare'] as num).round();
    final seats =
        List<String>.from(json['seats'] as List<dynamic>? ?? const []);
    return Booking(
      reservationId: (json['reservation_id'] as num).toInt(),
      reference: json['reference_number'] as String,
      route: BusRoute(
        scheduleId: (json['schedule_id'] as num).toInt(),
        from: json['origin'] as String,
        to: json['destination'] as String,
        departure: formatTime(departure),
        arrival: formatTime(arrival),
        duration: json['estimated_duration'] as String? ?? '',
        fare: fare,
        seats: 0,
        bus: json['bus_name'] as String? ?? '',
        busType: json['bus_type'] as String? ?? 'Unknown',
      ),
      seats: seats,
      passengerCount: (json['passenger_count'] as num?)?.toInt() ??
          (seats.isEmpty ? 1 : seats.length),
      date: DateTime(departure.year, departure.month, departure.day),
      totalAmount: (json['total_amount'] as num).toDouble(),
      status: json['reservation_status'] as String,
      paymentMethod: json['payment_method'] as String?,
      paymentStatus: json['payment_status'] as String?,
    );
  }
}

String formatTime(DateTime date) {
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  final period = date.hour < 12 ? 'AM' : 'PM';
  return '$hour:$minute $period';
}
