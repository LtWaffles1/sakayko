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

class SakayKoApi {
  SakayKoApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const _configuredUrl = String.fromEnvironment('SAKAYKO_API_URL');

  Uri get _endpoint {
    if (_configuredUrl.isNotEmpty) {
      return Uri.parse(_configuredUrl);
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return Uri.parse('http://10.0.2.2/SakayKo/api/index.php');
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

  Future<List<String>> getCities() async {
    final data = await _request('GET', 'cities');
    return (data as List<dynamic>).cast<String>();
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
}
