import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class SakayKoApiException implements Exception {
  const SakayKoApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class AuthSession {
  const AuthSession({
    required this.token,
    required this.userId,
    required this.fullName,
    required this.email,
    required this.role,
  });

  final String token;
  final int userId;
  final String fullName;
  final String email;
  final String role;

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final user = Map<String, dynamic>.from(json['user'] as Map);
    return AuthSession(
      token: json['token'] as String,
      userId: (user['user_id'] as num).toInt(),
      fullName: user['fullname'] as String,
      email: user['email'] as String,
      role: user['role'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
        'token': token,
        'user': {
          'user_id': userId,
          'fullname': fullName,
          'email': email,
          'role': role,
        },
      };
}

class RoadRouteDistance {
  const RoadRouteDistance({
    required this.distanceKm,
    required this.economyLimitKm,
  });

  final double distanceKm;
  final double economyLimitKm;

  factory RoadRouteDistance.fromJson(Map<String, dynamic> json) =>
      RoadRouteDistance(
        distanceKm: (json['distance_km'] as num).toDouble(),
        economyLimitKm: (json['economy_limit_km'] as num).toDouble(),
      );
}

class SakayKoApi {
  SakayKoApi({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _configuredUrl = baseUrl;

  final http.Client _client;
  final String? _configuredUrl;

  Uri get _endpoint {
    final browserUri = Uri.base;
    if (kIsWeb && browserUri.path.toLowerCase().contains('/sakayko/')) {
      return Uri(
        scheme: browserUri.scheme,
        host: browserUri.host,
        port: browserUri.hasPort ? browserUri.port : null,
        path: '/SakayKo/api/index.php',
      );
    }

    final configuredUrl =
        _configuredUrl ?? const String.fromEnvironment('SAKAYKO_API_URL');
    if (configuredUrl.isNotEmpty) {
      return Uri.parse(configuredUrl);
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return Uri.parse('http://192.168.254.103/SakayKo/api/index.php');
    }
    return Uri.parse('http://localhost/SakayKo/api/index.php');
  }

  Future<AuthSession> login(String email, String password) async {
    final data = await _request(
      'POST',
      'login',
      body: {'email': email, 'password': password},
    );
    return AuthSession.fromJson(data as Map<String, dynamic>);
  }

  Future<AuthSession> register(
    String fullName,
    String email,
    String password,
  ) async {
    final data = await _request(
      'POST',
      'register',
      body: {
        'fullname': fullName,
        'email': email,
        'password': password,
      },
    );
    return AuthSession.fromJson(data as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> createAdmin({
    required String token,
    required String fullName,
    required String email,
    required String password,
  }) async {
    final data = await _request(
      'POST',
      'admin-register',
      token: token,
      body: {
        'fullname': fullName,
        'email': email,
        'password': password,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> createRoute({
    required String token,
    required String origin,
    required String destination,
    required double fare,
    String? estimatedDuration,
  }) async {
    await _request(
      'POST',
      'admin-create-route',
      token: token,
      body: {
        'origin': origin,
        'destination': destination,
        'fare': fare,
        'estimated_duration': estimatedDuration,
      },
    );
  }

  Future<RoadRouteDistance> getRouteDistance(String origin, String destination,
      {required String token}) async {
    final data = await _request(
      'GET',
      'route-distance',
      token: token,
      query: {'origin': origin, 'destination': destination},
    );
    return RoadRouteDistance.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> createBus({
    required String token,
    required String busNumber,
    required String busName,
    required String busType,
    required List<String> seats,
  }) async {
    await _request(
      'POST',
      'admin-create-bus',
      token: token,
      body: {
        'bus_number': busNumber,
        'bus_name': busName,
        'bus_type': busType,
        'seats': seats,
      },
    );
  }

  Future<void> updateBusSeats({
    required String token,
    required int busId,
    required List<String> seats,
  }) async {
    await _request(
      'POST',
      'admin-update-bus-seats',
      token: token,
      body: {'bus_id': busId, 'seats': seats},
    );
  }

  Future<void> createSchedule({
    required String token,
    required int routeId,
    required int busId,
    required DateTime departure,
    required DateTime arrival,
    required bool availableEveryday,
  }) async {
    await _request(
      'POST',
      'admin-create-schedule',
      token: token,
      body: {
        'route_id': routeId,
        'bus_id': busId,
        'departure_datetime': _dateTime(departure),
        'arrival_datetime': _dateTime(arrival),
        'available_everyday': availableEveryday,
      },
    );
  }

  Future<List<String>> getCities() async {
    final data = await _request('GET', 'cities');
    return (data as List<dynamic>).cast<String>();
  }

  Future<Map<String, dynamic>?> getNextTrip() async {
    final data = await _request('GET', 'next-trip');
    return data == null ? null : Map<String, dynamic>.from(data as Map);
  }

  Future<List<Map<String, dynamic>>> getSchedules({
    required String origin,
    required String destination,
    required DateTime date,
  }) async {
    final data = await _request(
      'GET',
      'schedules',
      query: {
        'origin': origin,
        'destination': destination,
        'date': _dateOnly(date),
      },
    );
    return (data as List<dynamic>)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  Future<List<Map<String, dynamic>>> getSeats(int scheduleId) async {
    final data = await _request(
      'GET',
      'seats',
      query: {'schedule_id': '$scheduleId'},
    );
    return (data as List<dynamic>)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  Future<Map<String, dynamic>> createReservation({
    required String token,
    required int scheduleId,
    required List<int> seatIds,
  }) async {
    final data = await _request(
      'POST',
      'reservations',
      token: token,
      body: {'schedule_id': scheduleId, 'seat_ids': seatIds},
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> createPayment({
    required String token,
    required int reservationId,
    required String paymentMethod,
  }) async {
    final data = await _request(
      'POST',
      'payments',
      token: token,
      body: {
        'reservation_id': reservationId,
        'payment_method': paymentMethod,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> createUnassignedReservation({
    required String token,
    required int scheduleId,
    required int passengerCount,
  }) async {
    await _request(
      'POST',
      'reservations',
      token: token,
      body: {
        'schedule_id': scheduleId,
        'passenger_count': passengerCount,
      },
    );
  }

  Future<List<Map<String, dynamic>>> getReservations({
    required String token,
    bool all = false,
  }) async {
    final data = await _request(
      'GET',
      'reservations',
      token: token,
      query: {'all': all ? '1' : '0'},
    );
    return (data as List<dynamic>)
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
  }

  Future<void> cancelReservation({
    required String token,
    required int reservationId,
  }) async {
    await _request(
      'POST',
      'cancel',
      token: token,
      body: {'reservation_id': reservationId},
    );
  }

  Future<void> confirmReservation({
    required String token,
    required int reservationId,
  }) async {
    await _request(
      'POST',
      'confirm',
      token: token,
      body: {'reservation_id': reservationId},
    );
  }

  Future<dynamic> getAdminSection({
    required String token,
    required String section,
  }) {
    return _request(
      'GET',
      'admin',
      token: token,
      query: {'section': section},
    );
  }

  Future<dynamic> _request(
    String method,
    String action, {
    String? token,
    Map<String, String> query = const {},
    Map<String, dynamic>? body,
  }) async {
    final uri = _endpoint.replace(queryParameters: {
      'action': action,
      ...query,
    });
    final headers = <String, String>{'Accept': 'application/json'};
    if (body != null) {
      headers['Content-Type'] = 'application/json';
    }
    if (token != null) {
      headers['Authorization'] = 'Bearer $token';
    }

    late final http.Response response;
    try {
      if (method == 'GET') {
        response = await _client.get(uri, headers: headers);
      } else {
        response = await _client.post(
          uri,
          headers: headers,
          body: jsonEncode(body),
        );
      }
    } on http.ClientException catch (error) {
      throw SakayKoApiException(
        'Could not connect to SakayKo API. Check that Apache is running and the API URL is correct. (${error.message})',
      );
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw SakayKoApiException(
        'The SakayKo API returned an invalid response (HTTP ${response.statusCode}).',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map<String, dynamic>
          ? decoded['error'] as String? ?? 'Request failed.'
          : 'Request failed.';
      throw SakayKoApiException(message, statusCode: response.statusCode);
    }
    if (decoded is! Map<String, dynamic> || !decoded.containsKey('data')) {
      throw const SakayKoApiException(
        'The SakayKo API response is missing its data field.',
      );
    }
    return decoded['data'];
  }

  String _dateOnly(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  String _dateTime(DateTime date) {
    final datePart = _dateOnly(date);
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    final second = date.second.toString().padLeft(2, '0');
    return '$datePart $hour:$minute:$second';
  }
}
