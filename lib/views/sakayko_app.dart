import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../controllers/app_controller.dart';
import '../models/reservation_models.dart';
import '../models/sakayko_api.dart';

// SakayKo brand palette (based on the Ceres-style yellow/black mockup)
const ink = Color(0xFF111111);
const brandYellow = Color(0xFFFFD600);
const brandYellowDark = Color(0xFFF5B800);
const ceresRed = Color(0xFFD92D20);
const muted = Color(0xFF6B6B6B);
const canvas = Color(0xFFFFFFFF);
const surface = Color(0xFFFFFFFF);
const surface2 = Color(0xFFF1F1F3);
const lineColor = Color(0xFFE4E4E7);
const busTypes = ['Tours', 'Economy'];
const economyMaxDistanceKm = 150.0;

class SakayKoApp extends StatelessWidget {
  const SakayKoApp({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: controller.config.appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: canvas,
        colorScheme: ColorScheme.fromSeed(
          seedColor: brandYellow,
          brightness: Brightness.light,
        ).copyWith(
          primary: brandYellow,
          onPrimary: ink,
          secondary: ink,
          onSecondary: surface,
          surface: surface,
          onSurface: ink,
        ),
        fontFamily: 'Arial',
        chipTheme: const ChipThemeData(
          backgroundColor: surface2,
          selectedColor: brandYellow,
          checkmarkColor: ink,
          labelStyle:
              TextStyle(color: ink, fontSize: 14, fontWeight: FontWeight.w600),
          secondaryLabelStyle: TextStyle(color: ink),
          side: BorderSide.none,
          shape: StadiumBorder(),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: brandYellow,
            foregroundColor: ink,
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: ink,
            side: const BorderSide(color: lineColor),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: surface,
          labelStyle: const TextStyle(color: ink, fontSize: 14),
          hintStyle: const TextStyle(color: muted),
          prefixIconColor: ink,
          suffixIconColor: ink,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: lineColor),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: lineColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: ink, width: 1.5),
          ),
        ),
        dialogTheme: const DialogThemeData(
          backgroundColor: surface,
          surfaceTintColor: Colors.transparent,
          titleTextStyle:
              TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 20),
        ),
        snackBarTheme: const SnackBarThemeData(
          backgroundColor: ink,
          contentTextStyle: TextStyle(color: surface),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(10))),
          behavior: SnackBarBehavior.floating,
        ),
        dataTableTheme: const DataTableThemeData(
          headingTextStyle:
              TextStyle(color: ink, fontWeight: FontWeight.w700, fontSize: 12),
          dataTextStyle: TextStyle(color: ink, fontSize: 12),
          headingRowColor: WidgetStatePropertyAll(surface2),
        ),
        listTileTheme: const ListTileThemeData(
          iconColor: ink,
          textColor: ink,
        ),
      ),
      home: ReservationShell(controller: controller),
    );
  }
}

class ReservationShell extends StatefulWidget {
  const ReservationShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<ReservationShell> createState() => _ReservationShellState();
}

class _ReservationShellState extends State<ReservationShell> {
  static const _storedSessionKey = 'sakayko.auth_session';

  SakayKoApi get _api => widget.controller.api;
  bool isAdmin = false;
  int selectedPage = 0;
  String busTypeFilter = 'All';
  String origin = 'Manila';
  String destination = 'Baguio';
  DateTime tripDate = DateTime.now().add(const Duration(days: 1));
  final List<Booking> bookings = [];
  final List<BusRoute> routes = [];
  List<String> cities = const [
    'Manila',
    'Baguio',
    'La Union',
    'Cebu City',
    'Dumaguete',
    'Iloilo City',
    'Bacolod City',
    'Bago City',
    'Cadiz City',
    'Escalante City',
    'Himamaylan City',
    'Kabankalan City',
    'La Carlota City',
    'Sagay City',
    'San Carlos City',
    'Silay City',
    'Sipalay City',
    'Talisay City',
    'Victorias City',
  ];
  AuthSession? session;
  bool loadingRoutes = true;
  String? routesError;
  int _scheduleRequest = 0;
  bool loadingBookings = false;
  String? bookingsError;
  Map<String, dynamic> adminSummary = {};
  List<Map<String, dynamic>> adminRoutes = [];
  List<Map<String, dynamic>> adminBuses = [];
  List<Map<String, dynamic>> adminSchedules = [];
  List<Map<String, dynamic>> passengers = [];
  List<Map<String, dynamic>> adminUsers = [];
  String? adminError;

  List<String> get pages => isAdmin
      ? const [
          'Overview',
          'Routes',
          'Buses',
          'Schedules',
          'Reservations',
          'Passengers',
          'Administrators',
          'Reports'
        ]
      : const ['Explore trips', 'My bookings', 'Travel history', 'Profile'];

  @override
  void initState() {
    super.initState();
    unawaited(_restoreSession());
    unawaited(_loadInitialTrip());
  }

  Future<void> _restoreSession() async {
    late final SharedPreferences preferences;
    try {
      preferences = await SharedPreferences.getInstance();
    } on Exception catch (error) {
      if (mounted) {
        setState(
            () => bookingsError = 'Could not load the saved sign-in: $error');
      }
      return;
    }

    final storedSession = preferences.getString(_storedSessionKey);
    if (storedSession == null) return;

    late final AuthSession restoredSession;
    try {
      final decoded = jsonDecode(storedSession);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Saved sign-in is not a JSON object.');
      }
      restoredSession = AuthSession.fromJson(decoded);
    } on FormatException {
      await preferences.remove(_storedSessionKey);
      return;
    } on TypeError {
      await preferences.remove(_storedSessionKey);
      return;
    }

    if (!mounted) return;
    setState(() {
      session = restoredSession;
      isAdmin = restoredSession.role == 'admin';
    });
    if (isAdmin) {
      await _loadAdminSection('overview');
    } else {
      await _loadBookings();
    }
  }

  Future<void> _storeSession(AuthSession currentSession) async {
    final preferences = await SharedPreferences.getInstance();
    final stored = await preferences.setString(
      _storedSessionKey,
      jsonEncode(currentSession.toJson()),
    );
    if (!stored) {
      throw StateError('The saved sign-in could not be written.');
    }
  }

  Future<void> _removeStoredSession() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(_storedSessionKey);
    } on Exception catch (error) {
      _showError('Could not clear the saved sign-in from this device: $error');
    }
  }

  Future<void> _handleApiError(SakayKoApiException error) async {
    if (error.statusCode == 401) {
      await _expireSession(error);
    } else {
      _showError(error.message);
    }
  }

  Future<void> _expireSession(SakayKoApiException error) async {
    if (!mounted) return;
    setState(() {
      session = null;
      isAdmin = false;
      selectedPage = 0;
      bookings.clear();
      loadingBookings = false;
    });
    await _removeStoredSession();
    _showError('${error.message} Please sign in again.');
  }

  Future<void> _loadInitialTrip() async {
    if (!await _loadCities() || !mounted) return;
    try {
      final nextTrip = await _api.getNextTrip();
      if (!mounted) return;
      if (nextTrip != null) {
        final departure =
            DateTime.parse(nextTrip['departure_datetime'] as String);
        setState(() {
          origin = nextTrip['origin'] as String;
          destination = nextTrip['destination'] as String;
          tripDate = DateTime(departure.year, departure.month, departure.day);
        });
      }
    } on SakayKoApiException catch (error) {
      if (!mounted) return;
      setState(() {
        routesError = error.message;
        loadingRoutes = false;
      });
      return;
    } on FormatException catch (error) {
      if (!mounted) return;
      setState(() {
        routesError = 'Could not read the next scheduled trip date: $error';
        loadingRoutes = false;
      });
      return;
    }
    await _loadSchedules();
  }

  Future<bool> _loadCities() async {
    try {
      final result = await _api.getCities();
      if (!mounted) return false;
      if (result.isEmpty) {
        setState(() {
          routesError = 'No cities are available from the SakayKo API.';
          loadingRoutes = false;
        });
        return false;
      }
      setState(() {
        cities = result;
        if (!cities.contains(origin)) origin = cities.first;
        if (!cities.contains(destination)) {
          destination = cities.length > 1 ? cities[1] : cities.first;
        }
        routesError = null;
      });
      return true;
    } on SakayKoApiException catch (error) {
      if (mounted) {
        setState(() {
          routesError = error.message;
          loadingRoutes = false;
        });
      }
      return false;
    }
  }

  Future<void> _loadSchedules() async {
    final request = ++_scheduleRequest;
    final requestedOrigin = origin;
    final requestedDestination = destination;
    final requestedDate = tripDate;
    setState(() {
      loadingRoutes = true;
      routesError = null;
    });
    try {
      final result = await _api.getSchedules(
        origin: requestedOrigin,
        destination: requestedDestination,
        date: requestedDate,
      );
      if (!mounted || request != _scheduleRequest) return;
      setState(() {
        routes
          ..clear()
          ..addAll(result.map(BusRoute.fromJson));
        loadingRoutes = false;
      });
    } on SakayKoApiException catch (error) {
      if (!mounted || request != _scheduleRequest) return;
      setState(() {
        routesError = error.message;
        loadingRoutes = false;
      });
    }
  }

  Future<void> _loadBookings() async {
    final currentSession = session;
    if (currentSession == null) return;
    setState(() {
      loadingBookings = true;
      bookingsError = null;
    });
    try {
      final result = await _api.getReservations(
        token: currentSession.token,
        all: currentSession.role == 'admin' && isAdmin,
      );
      if (!mounted) return;
      setState(() {
        bookings
          ..clear()
          ..addAll(result.map(Booking.fromJson));
        loadingBookings = false;
      });
    } on SakayKoApiException catch (error) {
      if (!mounted) return;
      if (error.statusCode == 401) {
        await _expireSession(error);
        return;
      }
      setState(() {
        bookingsError = error.message;
        loadingBookings = false;
      });
    }
  }

  Future<void> _loadAdminSection(String section) async {
    final currentSession = session;
    if (currentSession == null || currentSession.role != 'admin') return;
    setState(() => adminError = null);
    try {
      final result = await _api.getAdminSection(
        token: currentSession.token,
        section: section,
      );
      if (!mounted) return;
      setState(() {
        switch (section) {
          case 'overview':
            adminSummary = Map<String, dynamic>.from(result as Map);
            break;
          case 'routes':
            adminRoutes = (result as List<dynamic>)
                .map((item) => Map<String, dynamic>.from(item as Map))
                .toList();
            break;
          case 'buses':
            adminBuses = (result as List<dynamic>)
                .map((item) => Map<String, dynamic>.from(item as Map))
                .toList();
            break;
          case 'schedules':
            adminSchedules = (result as List<dynamic>)
                .map((item) => Map<String, dynamic>.from(item as Map))
                .toList();
            break;
          case 'passengers':
            passengers = (result as List<dynamic>)
                .map((item) => Map<String, dynamic>.from(item as Map))
                .toList();
            break;
          case 'admins':
            adminUsers = (result as List<dynamic>)
                .map((item) => Map<String, dynamic>.from(item as Map))
                .toList();
            break;
        }
      });
      if (section == 'overview') await _loadBookings();
    } on SakayKoApiException catch (error) {
      if (!mounted) return;
      if (error.statusCode == 401) {
        await _expireSession(error);
      } else {
        setState(() => adminError = error.message);
      }
    }
  }

  void _selectPage(int index) {
    setState(() => selectedPage = index);
    if (isAdmin) {
      switch (pages[index]) {
        case 'Routes':
          _loadAdminSection('routes');
          break;
        case 'Buses':
          _loadAdminSection('buses');
          break;
        case 'Schedules':
          _loadAdminSection('routes');
          _loadAdminSection('buses');
          _loadAdminSection('schedules');
          break;
        case 'Passengers':
          _loadAdminSection('passengers');
          break;
        case 'Administrators':
          _loadAdminSection('admins');
          break;
        case 'Reservations':
          _loadBookings();
          break;
        default:
          _loadAdminSection('overview');
      }
    } else if (pages[index] == 'My bookings' ||
        pages[index] == 'Travel history') {
      _loadBookings();
    }
  }

  void _switchRole() {
    if (session?.role != 'admin') {
      _showAccountDialog();
      return;
    }
    setState(() {
      isAdmin = !isAdmin;
      selectedPage = 0;
    });
    if (isAdmin) {
      _loadAdminSection('overview');
      _loadBookings();
    }
  }

  Future<void> _refreshAdminPage() async {
    switch (pages[selectedPage]) {
      case 'Routes':
        await _loadAdminSection('routes');
        break;
      case 'Buses':
        await _loadAdminSection('buses');
        break;
      case 'Schedules':
        await Future.wait([
          _loadAdminSection('routes'),
          _loadAdminSection('buses'),
          _loadAdminSection('schedules'),
        ]);
        break;
      case 'Passengers':
        await _loadAdminSection('passengers');
        break;
      case 'Administrators':
        await _loadAdminSection('admins');
        break;
      case 'Reservations':
        await _loadBookings();
        break;
      default:
        await _loadAdminSection('overview');
    }
  }

  Future<void> _book(BusRoute route, List<int> seatIds) async {
    final currentSession = session;
    if (currentSession == null) {
      _showError('Sign in before booking a seat.');
      return;
    }
    try {
      await _api.createReservation(
        token: currentSession.token,
        scheduleId: route.scheduleId,
        seatIds: seatIds,
      );
      await _loadSchedules();
      await _loadBookings();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your reservation was saved.')),
      );
    } on SakayKoApiException catch (error) {
      await _handleApiError(error);
    }
  }

  Future<void> _bookEconomy(BusRoute route, int passengerCount) async {
    final currentSession = session;
    if (currentSession == null) {
      _showError('Sign in before booking tickets.');
      return;
    }
    try {
      await _api.createUnassignedReservation(
        token: currentSession.token,
        scheduleId: route.scheduleId,
        passengerCount: passengerCount,
      );
      await _loadSchedules();
      await _loadBookings();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$passengerCount Economy ticket${passengerCount == 1 ? '' : 's'} reserved without assigned seats.',
          ),
        ),
      );
    } on SakayKoApiException catch (error) {
      await _handleApiError(error);
    }
  }

  Future<void> _cancel(Booking booking) async {
    final currentSession = session;
    if (currentSession == null) return;
    try {
      await _api.cancelReservation(
        token: currentSession.token,
        reservationId: booking.reservationId,
      );
      await _loadSchedules();
      if (isAdmin) {
        await _loadAdminSection('overview');
      } else {
        await _loadBookings();
      }
    } on SakayKoApiException catch (error) {
      await _handleApiError(error);
    }
  }

  Future<void> _pay(Booking booking) async {
    final currentSession = session;
    if (currentSession == null) return;
    final paymentMethod = await showDialog<String>(
      context: context,
      builder: (context) {
        var selectedMethod = 'cash';
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Record payment method'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'This records a pending payment only; it does not charge or transfer money.',
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: selectedMethod,
                  decoration: const InputDecoration(labelText: 'Method'),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    DropdownMenuItem(value: 'gcash', child: Text('GCash')),
                    DropdownMenuItem(value: 'maya', child: Text('Maya')),
                    DropdownMenuItem(
                      value: 'bank_transfer',
                      child: Text('Bank transfer'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedMethod = value);
                    }
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, selectedMethod),
                child: const Text('Save pending payment'),
              ),
            ],
          ),
        );
      },
    );
    if (paymentMethod == null) return;

    try {
      await _api.createPayment(
        token: currentSession.token,
        reservationId: booking.reservationId,
        paymentMethod: paymentMethod,
      );
      await _loadBookings();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Payment method saved as pending. No money was charged.'),
        ),
      );
    } on SakayKoApiException catch (error) {
      await _handleApiError(error);
    }
  }

  Future<void> _confirmBooking(Booking booking) async {
    final currentSession = session;
    if (currentSession == null || currentSession.role != 'admin') return;
    try {
      await _api.confirmReservation(
        token: currentSession.token,
        reservationId: booking.reservationId,
      );
      await _loadAdminSection('overview');
    } on SakayKoApiException catch (error) {
      await _handleApiError(error);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            if (wide)
              _Sidebar(
                isAdmin: isAdmin,
                selectedPage: selectedPage,
                pages: pages,
                onSelect: _selectPage,
                onSwitchRole: _switchRole,
              ),
            Expanded(
              child: Column(
                children: [
                  _TopBar(
                    isAdmin: isAdmin,
                    onSwitchRole: _switchRole,
                    onAccount: () {
                      if (session == null) {
                        _showAccountDialog();
                      } else {
                        _logout();
                      }
                    },
                    accountName: session?.fullName ?? 'Sign in or register',
                    signedIn: session != null,
                  ),
                  Expanded(
                    child: _buildPage(wide),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : _MobileNav(
              isAdmin: isAdmin,
              selectedPage: selectedPage,
              pages: pages,
              onSelect: _selectPage,
            ),
    );
  }

  Widget _buildPage(bool wide) {
    if (isAdmin) {
      return _AdminPage(
        page: pages[selectedPage],
        bookings: bookings,
        onCancel: _cancel,
        onConfirm: _confirmBooking,
        onShowReservations: () => _selectPage(4),
        wide: wide,
        summary: adminSummary,
        routes: adminRoutes,
        buses: adminBuses,
        schedules: adminSchedules,
        passengers: passengers,
        admins: adminUsers,
        error: adminError ?? bookingsError,
        onRefresh: _refreshAdminPage,
        onCreateAdmin: _showAdminRegistrationDialog,
        onCreateRoute: _showRouteDialog,
        onCreateBus: _showBusDialog,
        onManageSeats: _showSeatManagementDialog,
        onCreateSchedule: _showScheduleDialog,
      );
    }

    switch (pages[selectedPage]) {
      case 'My bookings':
      case 'Travel history':
        return _BookingsPage(
          bookings: bookings,
          historyOnly: pages[selectedPage] == 'Travel history',
          onCancel: _cancel,
          onPay: _pay,
          wide: wide,
          loading: loadingBookings,
          error: bookingsError,
          onRefresh: _loadBookings,
        );
      case 'Profile':
        return _ProfilePage(
          session: session,
          onAccount: () {
            if (session == null) {
              _showAccountDialog();
            } else {
              _logout();
            }
          },
        );
      default:
        return _ExplorePage(
          routes: routes,
          cities: cities,
          origin: origin,
          destination: destination,
          date: tripDate,
          wide: wide,
          busTypeFilter: busTypeFilter,
          onBusTypeChanged: (value) => setState(() => busTypeFilter = value),
          loading: loadingRoutes,
          error: routesError,
          onRefresh: _loadSchedules,
          onOriginChanged: (value) {
            setState(() => origin = value);
            _loadSchedules();
          },
          onDestinationChanged: (value) {
            setState(() => destination = value);
            _loadSchedules();
          },
          onDateChanged: (value) {
            setState(() => tripDate = value);
            _loadSchedules();
          },
          onBook: (route) => route.busType.toLowerCase() == 'tours'
              ? _showSeatPicker(context, route)
              : _showEconomyTicketDialog(context, route),
        );
    }
  }

  Future<void> _showEconomyTicketDialog(
      BuildContext context, BusRoute route) async {
    final currentSession = session;
    if (currentSession == null) {
      await _showAccountDialog();
      return;
    }
    final maxTickets = route.seats.clamp(1, 8).toInt();
    final passengerCount = await showDialog<int>(
      context: context,
      builder: (context) => _EconomyTicketDialog(maxTickets: maxTickets),
    );
    if (passengerCount != null) {
      await _bookEconomy(route, passengerCount);
    }
  }

  Future<void> _showSeatPicker(BuildContext context, BusRoute route) async {
    final currentSession = session;
    if (currentSession == null) {
      await _showAccountDialog();
      return;
    }
    try {
      final seatRows = await _api.getSeats(route.scheduleId);
      if (!context.mounted) return;
      final seats = seatRows.map(BusSeat.fromJson).toList();
      final selected = await showDialog<List<int>>(
        context: context,
        builder: (context) => _SeatPickerDialog(
          route: route,
          seats: seats,
        ),
      );
      if (selected != null && selected.isNotEmpty) {
        await _book(route, selected);
      }
    } on SakayKoApiException catch (error) {
      await _handleApiError(error);
    }
  }

  Future<void> _showAccountDialog() async {
    final authenticated = await showDialog<AuthSession>(
      context: context,
      builder: (context) => _AccountDialog(api: _api),
    );
    if (authenticated == null || !mounted) return;
    setState(() {
      session = authenticated;
      isAdmin = authenticated.role == 'admin';
      selectedPage = 0;
    });
    try {
      await _storeSession(authenticated);
    } on Exception catch (error) {
      _showError(
          'You are signed in, but this device could not save your sign-in: $error');
    }
    if (isAdmin) {
      await _loadAdminSection('overview');
    } else {
      await _loadBookings();
    }
  }

  Future<void> _showRouteDialog() async {
    final currentSession = session;
    if (currentSession == null || currentSession.role != 'admin') return;
    late final List<String> availableCities;
    try {
      availableCities = await _api.getCities();
    } on SakayKoApiException catch (error) {
      await _handleApiError(error);
      return;
    }
    if (!mounted) return;
    final details = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => _RouteDialog(
        cities: availableCities,
        calculateDistance: (origin, destination) => _api.getRouteDistance(
          origin,
          destination,
          token: currentSession.token,
        ),
      ),
    );
    if (details == null || !mounted) return;
    try {
      await _api.createRoute(
        token: currentSession.token,
        origin: details['origin']!,
        destination: details['destination']!,
        fare: double.parse(details['fare']!),
        estimatedDuration: details['duration'],
      );
      await _loadAdminSection('routes');
      await _loadCities();
      await _loadAdminSection('overview');
      _showError('Route created.');
    } on SakayKoApiException catch (error) {
      await _handleApiError(error);
    } on FormatException {
      _showError('Enter valid numbers for fare and distance.');
    }
  }

  Future<void> _showBusDialog() async {
    final currentSession = session;
    if (currentSession == null || currentSession.role != 'admin') return;
    final details = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => const _BusDialog(),
    );
    if (details == null || !mounted) return;
    final count = int.parse(details['seat_count']!);
    final seats = List.generate(count, (index) {
      final row = index ~/ 4 + 1;
      final column = String.fromCharCode(65 + index % 4);
      return '$row$column';
    });
    try {
      await _api.createBus(
        token: currentSession.token,
        busNumber: details['bus_number']!,
        busName: details['bus_name']!,
        busType: details['bus_type']!,
        seats: seats,
      );
      await _loadAdminSection('buses');
      await _loadAdminSection('overview');
      _showError('Bus and $count seats created.');
    } on SakayKoApiException catch (error) {
      await _handleApiError(error);
    }
  }

  Future<void> _showSeatManagementDialog(
    Map<String, dynamic> bus,
  ) async {
    final currentSession = session;
    if (currentSession == null || currentSession.role != 'admin') return;
    final seats = (bus['seats'] as List<dynamic>).cast<String>();
    final updatedSeats = await showDialog<List<String>>(
      context: context,
      builder: (context) => _SeatsDialog(seats: seats),
    );
    if (updatedSeats == null || !mounted) return;
    try {
      await _api.updateBusSeats(
        token: currentSession.token,
        busId: (bus['bus_id'] as num).toInt(),
        seats: updatedSeats,
      );
      await _loadAdminSection('buses');
      await _loadAdminSection('overview');
      _showError('Bus seats updated.');
    } on SakayKoApiException catch (error) {
      await _handleApiError(error);
    }
  }

  Future<void> _showScheduleDialog() async {
    final currentSession = session;
    if (currentSession == null || currentSession.role != 'admin') return;
    try {
      final results = await Future.wait([
        _api.getAdminSection(
          token: currentSession.token,
          section: 'routes',
        ),
        _api.getAdminSection(
          token: currentSession.token,
          section: 'buses',
        ),
      ]);
      if (!mounted) return;
      setState(() {
        adminRoutes = (results[0] as List<dynamic>)
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
        adminBuses = (results[1] as List<dynamic>)
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
        adminError = null;
      });
    } on SakayKoApiException catch (error) {
      await _handleApiError(error);
      return;
    }

    if (!mounted) return;
    final details = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _ScheduleDialog(
        routes: adminRoutes,
        buses: adminBuses,
        calculateDistance: (origin, destination) => _api.getRouteDistance(
          origin,
          destination,
          token: currentSession.token,
        ),
      ),
    );
    if (details == null || !mounted) return;
    try {
      await _api.createSchedule(
        token: currentSession.token,
        routeId: details['route_id'] as int,
        busId: details['bus_id'] as int,
        departure: details['departure'] as DateTime,
        arrival: details['arrival'] as DateTime,
        availableEveryday: details['available_everyday'] as bool,
      );
      await _loadAdminSection('schedules');
      await _loadAdminSection('overview');
      _showError('Schedule created.');
    } on SakayKoApiException catch (error) {
      await _handleApiError(error);
    }
  }

  Future<void> _showAdminRegistrationDialog() async {
    final currentSession = session;
    if (currentSession == null || currentSession.role != 'admin') return;

    final details = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => const _AdminRegistrationDialog(),
    );
    if (details == null || !mounted) return;

    try {
      await _api.createAdmin(
        token: currentSession.token,
        fullName: details['fullname']!,
        email: details['email']!,
        password: details['password']!,
      );
      await _loadAdminSection('admins');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Administrator account created.')),
      );
    } on SakayKoApiException catch (error) {
      await _handleApiError(error);
    }
  }

  void _logout() {
    setState(() {
      session = null;
      isAdmin = false;
      selectedPage = 0;
      bookings.clear();
    });
    unawaited(_removeStoredSession());
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.isAdmin,
    required this.selectedPage,
    required this.pages,
    required this.onSelect,
    required this.onSwitchRole,
  });

  final bool isAdmin;
  final int selectedPage;
  final List<String> pages;
  final ValueChanged<int> onSelect;
  final VoidCallback onSwitchRole;

  IconData _iconFor(String page) {
    switch (page) {
      case 'Explore trips':
        return Icons.search_rounded;
      case 'My bookings':
      case 'Reservations':
        return Icons.confirmation_number_outlined;
      case 'Travel history':
        return Icons.history_rounded;
      case 'Profile':
      case 'Passengers':
        return Icons.people_outline_rounded;
      case 'Routes':
        return Icons.alt_route_rounded;
      case 'Schedules':
        return Icons.calendar_month_outlined;
      case 'Reports':
        return Icons.bar_chart_rounded;
      default:
        return Icons.grid_view_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 248,
      decoration: const BoxDecoration(
        color: surface,
        border: Border(right: BorderSide(color: lineColor)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 22, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Brand(),
          const SizedBox(height: 37),
          Text(
            isAdmin ? 'ADMIN WORKSPACE' : 'PASSENGER MENU',
            style: const TextStyle(
              color: muted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 13),
          ...List.generate(
            pages.length,
            (index) => _NavItem(
              label: pages[index],
              icon: _iconFor(pages[index]),
              active: selectedPage == index,
              onTap: () => onSelect(index),
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4C2),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAdmin ? 'Passenger preview' : 'Managing SakayKo?',
                  style: const TextStyle(
                    color: ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  isAdmin
                      ? 'Switch back to passenger view.'
                      : 'Open the admin workspace.',
                  style:
                      const TextStyle(color: muted, fontSize: 11, height: 1.4),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: onSwitchRole,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    foregroundColor: ink,
                  ),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                  label: Text(isAdmin ? 'Passenger view' : 'Admin view'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          height: compact ? 46 : 48,
          width: compact ? 46 : 48,
          decoration: BoxDecoration(
            color: brandYellow,
            borderRadius: BorderRadius.circular(compact ? 14 : 15),
          ),
          child: Icon(Icons.directions_bus_rounded,
              color: ink, size: compact ? 28 : 29),
        ),
        SizedBox(width: compact ? 9 : 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text.rich(
              const TextSpan(
                children: [
                  TextSpan(text: 'Sakay'),
                  TextSpan(
                    text: 'Ko',
                    style: TextStyle(color: brandYellowDark),
                  ),
                ],
              ),
              style: TextStyle(
                color: ink,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                letterSpacing: -0.5,
                fontSize: compact ? 26 : 27,
              ),
            ),
            if (!compact)
              const Text('BUS RESERVATION',
                  style: TextStyle(
                      color: muted,
                      fontSize: 8,
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w700)),
          ],
        ),
      ],
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: active ? brandYellow : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(icon,
                    size: 19, color: active ? const Color(0xFF111111) : muted),
                const SizedBox(width: 11),
                Text(
                  label,
                  style: TextStyle(
                    color: active ? ink : muted,
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.isAdmin,
    required this.onSwitchRole,
    required this.onAccount,
    required this.accountName,
    required this.signedIn,
  });

  final bool isAdmin;
  final VoidCallback onSwitchRole;
  final VoidCallback onAccount;
  final String accountName;
  final bool signedIn;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;
    return Container(
      height: 74,
      padding: EdgeInsets.symmetric(horizontal: wide ? 34 : 18),
      decoration: const BoxDecoration(color: surface),
      child: Row(
        children: [
          if (!wide) ...[
            const Expanded(child: _Brand(compact: true)),
          ] else
            Text(
              isAdmin ? 'Admin workspace' : 'Passenger portal',
              style: const TextStyle(
                  color: ink, fontWeight: FontWeight.w700, fontSize: 14),
            ),
          const Spacer(),
          if (!wide)
            IconButton(
              tooltip:
                  isAdmin ? 'Switch to passenger view' : 'Switch to admin view',
              onPressed: onSwitchRole,
              style: IconButton.styleFrom(
                foregroundColor: ink,
                minimumSize: const Size(44, 44),
              ),
              icon: const Icon(Icons.swap_horiz_rounded, size: 26),
            )
          else
            TextButton.icon(
              onPressed: onSwitchRole,
              icon: const Icon(Icons.swap_horiz_rounded, size: 17),
              label: Text(isAdmin ? 'Passenger view' : 'Admin view'),
              style: TextButton.styleFrom(foregroundColor: muted),
            ),
          const SizedBox(width: 8),
          InkWell(
            onTap: onAccount,
            borderRadius: BorderRadius.circular(22),
            child: const CircleAvatar(
              radius: 23,
              backgroundColor: brandYellow,
              child: Icon(Icons.person_rounded, size: 25, color: ink),
            ),
          ),
          if (wide) ...[
            const SizedBox(width: 9),
            InkWell(
              onTap: onAccount,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(accountName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: ink)),
                  Text(signedIn ? 'Sign out' : 'Sign in or register',
                      style: const TextStyle(fontSize: 10, color: muted)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MobileNav extends StatelessWidget {
  const _MobileNav({
    required this.isAdmin,
    required this.selectedPage,
    required this.pages,
    required this.onSelect,
  });

  final bool isAdmin;
  final int selectedPage;
  final List<String> pages;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final labels = isAdmin
        ? const ['Overview', 'Routes', 'Schedules', 'Reservations']
        : const ['Explore', 'Bookings', 'History', 'Profile'];
    final icons = isAdmin
        ? const [
            Icons.grid_view_rounded,
            Icons.alt_route_rounded,
            Icons.calendar_month_outlined,
            Icons.confirmation_number_outlined,
          ]
        : const [
            Icons.search_rounded,
            Icons.confirmation_number_outlined,
            Icons.history_rounded,
            Icons.person_outline_rounded,
          ];
    final pageIndices = isAdmin ? const [0, 1, 3, 4] : const [0, 1, 2, 3];
    final selectedIndex = pageIndices.indexOf(selectedPage);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        child: Container(
          height: 76,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: lineColor),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: List.generate(
              labels.length,
              (index) {
                final selected = index == selectedIndex;
                return Expanded(
                  child: InkWell(
                    onTap: () => onSelect(pageIndices[index]),
                    borderRadius: BorderRadius.circular(23),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      decoration: BoxDecoration(
                        color: selected ? brandYellow : Colors.transparent,
                        borderRadius: BorderRadius.circular(23),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(icons[index],
                              size: 24,
                              color: selected ? ink : const Color(0xFF222222)),
                          const SizedBox(height: 3),
                          Text(
                            labels[index],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: ink,
                              fontSize: 12,
                              fontWeight:
                                  selected ? FontWeight.w800 : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ExplorePage extends StatelessWidget {
  const _ExplorePage({
    required this.routes,
    required this.cities,
    required this.origin,
    required this.destination,
    required this.date,
    required this.wide,
    required this.busTypeFilter,
    required this.onBusTypeChanged,
    required this.onOriginChanged,
    required this.onDestinationChanged,
    required this.onDateChanged,
    required this.loading,
    required this.error,
    required this.onRefresh,
    required this.onBook,
  });

  final List<BusRoute> routes;
  final List<String> cities;
  final String origin;
  final String destination;
  final DateTime date;
  final bool wide;
  final String busTypeFilter;
  final ValueChanged<String> onBusTypeChanged;
  final ValueChanged<String> onOriginChanged;
  final ValueChanged<String> onDestinationChanged;
  final ValueChanged<DateTime> onDateChanged;
  final bool loading;
  final String? error;
  final VoidCallback onRefresh;
  final ValueChanged<BusRoute> onBook;

  @override
  Widget build(BuildContext context) {
    const filterOptions = ['All', ...busTypes];
    final visibleRoutes = busTypeFilter == 'All'
        ? routes
        : routes
            .where((route) =>
                route.busType.toLowerCase() == busTypeFilter.toLowerCase())
            .toList();
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: _BackdropWavesPainter()),
          ),
        ),
        Positioned(
          right: wide ? 40 : 20,
          bottom: 12,
          child: IgnorePointer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  const TextSpan(
                    children: [
                      TextSpan(text: 'Sakay'),
                      TextSpan(text: 'Ko'),
                    ],
                  ),
                  style: TextStyle(
                    color: ink,
                    fontSize: wide ? 34 : 30,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                    letterSpacing: -0.5,
                  ),
                ),
                Container(
                  width: wide ? 130 : 112,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ink,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ),
        SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(wide ? 34 : 18, 16, wide ? 34 : 18, 120),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _HeroCard(wide: wide),
                  const SizedBox(height: 20),
                  _SearchCard(
                    origin: origin,
                    destination: destination,
                    date: date,
                    cities: cities,
                    wide: wide,
                    onOriginChanged: onOriginChanged,
                    onDestinationChanged: onDestinationChanged,
                    onDateChanged: onDateChanged,
                  ),
                  const SizedBox(height: 25),
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          color: brandYellow,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.directions_bus_filled_rounded,
                            color: ink, size: 23),
                      ),
                      const SizedBox(width: 11),
                      const Expanded(
                        child: Text('Available trips',
                            style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                                color: ink)),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('${visibleRoutes.length} trips',
                              style: const TextStyle(
                                  color: ink,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800)),
                          Container(
                            width: 72,
                            height: 5,
                            margin: const EdgeInsets.only(top: 3),
                            decoration: BoxDecoration(
                              color: brandYellow,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 13),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: filterOptions
                        .map((type) => ChoiceChip(
                              label: Text(type),
                              selected: busTypeFilter == type,
                              selectedColor: brandYellow,
                              checkmarkColor: ink,
                              backgroundColor: surface2,
                              side: BorderSide.none,
                              shape: const StadiumBorder(),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 9),
                              labelStyle: const TextStyle(
                                  color: ink,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600),
                              onSelected: (selected) {
                                if (selected) onBusTypeChanged(type);
                              },
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 14),
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (error != null)
                    _LoadError(message: error!, onRetry: onRefresh)
                  else if (routes.isEmpty)
                    const _EmptyState(
                      icon: Icons.route_outlined,
                      title: 'No trips found',
                      message:
                          'Try a different route to see available schedules.',
                    )
                  else if (visibleRoutes.isEmpty)
                    _EmptyState(
                      icon: Icons.directions_bus_outlined,
                      title: 'No $busTypeFilter trips',
                      message:
                          'Choose another bus type to see available trips.',
                    )
                  else
                    ...visibleRoutes.map((route) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _RouteCard(
                              route: route, onBook: () => onBook(route)),
                        )),
                  const SizedBox(height: 13),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BackdropWavesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w == 0 || h == 0) return;

    // Yellow swoosh sweeping in from the top-right corner (behind the hero).
    final topSwoosh = Path()
      ..moveTo(w * 0.52, 0)
      ..quadraticBezierTo(w * 0.78, h * 0.06, w, h * 0.16)
      ..lineTo(w, 0)
      ..close();
    canvas.drawPath(topSwoosh, Paint()..color = brandYellow);

    // Thin black sliver along the right edge, echoing the mockup.
    final sliver = Path()
      ..moveTo(w, h * 0.30)
      ..quadraticBezierTo(w * 0.94, h * 0.34, w, h * 0.42)
      ..lineTo(w, h * 0.30)
      ..close();
    canvas.drawPath(sliver, Paint()..color = ink);

    // Bottom waves: black band riding over a yellow base.
    final waveTop = h - 118;
    final blackWave = Path()
      ..moveTo(0, waveTop + 26)
      ..quadraticBezierTo(w * 0.30, waveTop - 26, w * 0.58, waveTop + 22)
      ..quadraticBezierTo(w * 0.82, waveTop + 62, w, waveTop + 18)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(blackWave, Paint()..color = ink);

    final yellowWave = Path()
      ..moveTo(0, waveTop + 48)
      ..quadraticBezierTo(w * 0.30, waveTop + 2, w * 0.58, waveTop + 46)
      ..quadraticBezierTo(w * 0.82, waveTop + 84, w, waveTop + 42)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(yellowWave, Paint()..color = brandYellow);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.wide});
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: wide ? 260 : 232,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: ink,
        borderRadius: BorderRadius.circular(wide ? 28 : 26),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: Transform.translate(
              offset: Offset(wide ? 240 : 76, 0),
              child: Image.asset(
                'assets/images/hero_bus.jpg',
                fit: BoxFit.cover,
                alignment: wide
                    ? const Alignment(0.25, 0.12)
                    : const Alignment(0.15, 0.0),
              ),
            ),
          ),
          // Fade the photo to black on the left so the headline stays readable,
          // while the bus on the right remains fully visible.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: wide
                      ? const [0.0, 0.36, 0.60, 0.84]
                      : const [0.0, 0.48, 0.70, 0.94],
                  colors: const [
                    Color(0xF2000000),
                    Color(0xE6000000),
                    Color(0x59000000),
                    Color(0x00000000),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.10),
                    Colors.black.withValues(alpha: 0.0),
                    Colors.black.withValues(alpha: 0.22),
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.fromLTRB(wide ? 30 : 20, 22, 0, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: brandYellow,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text('YOUR NEXT TRIP STARTS HERE',
                        style: TextStyle(
                            color: ink,
                            fontSize: 10,
                            letterSpacing: 0.4,
                            fontWeight: FontWeight.w900)),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: wide ? 570 : 208,
                    child: Text(
                      'The journey is better\nwhen it starts with',
                      style: TextStyle(
                        color: surface,
                        fontSize: wide ? 31 : 21,
                        height: 1.12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Sakay',
                          style: TextStyle(
                            color: surface,
                            fontSize: wide ? 42 : 34,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        TextSpan(
                          text: 'Ko.',
                          style: TextStyle(
                            color: brandYellow,
                            fontSize: wide ? 42 : 34,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  SizedBox(
                    width: wide ? 400 : 210,
                    child: const Text(
                      'Find your route, choose your seat, and go.',
                      maxLines: 2,
                      style: TextStyle(color: Color(0xFFE5E5E5), fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchCard extends StatelessWidget {
  const _SearchCard({
    required this.origin,
    required this.destination,
    required this.date,
    required this.cities,
    required this.wide,
    required this.onOriginChanged,
    required this.onDestinationChanged,
    required this.onDateChanged,
  });

  final String origin;
  final String destination;
  final DateTime date;
  final List<String> cities;
  final bool wide;
  final ValueChanged<String> onOriginChanged;
  final ValueChanged<String> onDestinationChanged;
  final ValueChanged<DateTime> onDateChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(wide ? 23 : 19),
      decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: lineColor),
          boxShadow: const [
            BoxShadow(
                color: Color(0x14000000),
                blurRadius: 24,
                offset: Offset(0, 10)),
          ]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: brandYellow,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.search_rounded, color: ink, size: 26),
              ),
              const SizedBox(width: 12),
              const Text('Plan your trip',
                  style: TextStyle(
                      color: ink, fontSize: 23, fontWeight: FontWeight.w900)),
            ],
          ),
          const SizedBox(height: 20),
          if (wide)
            Row(
              children: [
                Expanded(
                    child: _cityField('From', origin, cities, onOriginChanged)),
                const SizedBox(width: 10),
                _swapButton(
                    origin, destination, onOriginChanged, onDestinationChanged),
                const SizedBox(width: 10),
                Expanded(
                    child: _cityField(
                        'To', destination, cities, onDestinationChanged)),
                const SizedBox(width: 10),
                Expanded(child: _dateField(context, date, onDateChanged)),
              ],
            )
          else ...[
            Row(
              children: [
                Expanded(
                    child: _cityField('From', origin, cities, onOriginChanged)),
                const SizedBox(width: 8),
                _swapButton(
                    origin, destination, onOriginChanged, onDestinationChanged),
              ],
            ),
            const SizedBox(height: 14),
            _cityField('To', destination, cities, onDestinationChanged),
            const SizedBox(height: 14),
            _dateField(context, date, onDateChanged),
          ],
        ],
      ),
    );
  }

  Widget _cityField(String label, String value, List<String> cities,
      ValueChanged<String> onChanged) {
    return DropdownButtonFormField<String>(
      key: ValueKey('$label-$value'),
      initialValue: value,
      isExpanded: true,
      style: const TextStyle(
          color: ink, fontSize: 19, fontWeight: FontWeight.w600),
      dropdownColor: surface,
      icon: const Icon(Icons.arrow_drop_down, color: ink, size: 28),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(
          Icons.location_on_rounded,
          size: 26,
          color: ink,
        ),
      ),
      items: cities
          .map((city) => DropdownMenuItem(
              value: city, child: Text(city, overflow: TextOverflow.ellipsis)))
          .toList(),
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    );
  }

  Widget _swapButton(String from, String to, ValueChanged<String> onFrom,
      ValueChanged<String> onTo) {
    return Tooltip(
      message: 'Swap cities',
      child: InkWell(
        onTap: () {
          onFrom(to);
          onTo(from);
        },
        borderRadius: BorderRadius.circular(27),
        child: Container(
          width: 54,
          height: 54,
          decoration: const BoxDecoration(
            color: brandYellow,
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.swap_horiz_rounded, color: ink, size: 27),
        ),
      ),
    );
  }

  Widget _dateField(
      BuildContext context, DateTime date, ValueChanged<DateTime> onChanged) {
    return InkWell(
      onTap: () async {
        final selected = await showDatePicker(
          context: context,
          initialDate: date.isBefore(DateTime.now()) ? DateTime.now() : date,
          firstDate: DateTime.now(),
          lastDate: DateTime.now().add(const Duration(days: 365)),
        );
        if (selected != null) onChanged(selected);
      },
      borderRadius: BorderRadius.circular(18),
      child: InputDecorator(
        decoration: const InputDecoration(
            labelText: 'Travel date',
            prefixIcon:
                Icon(Icons.calendar_today_outlined, size: 26, color: ink)),
        child: Text(_formatDate(date),
            style: const TextStyle(
                color: ink, fontSize: 19, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({required this.route, required this.onBook});

  final BusRoute route;
  final VoidCallback? onBook;

  @override
  Widget build(BuildContext context) {
    final isEconomy = route.busType.toLowerCase() == 'economy';
    final canReserve = isEconomy || route.busType.toLowerCase() == 'tours';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: lineColor)),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: _timePoint(route.departure, route.from, true)),
              Expanded(
                child: Column(
                  children: [
                    Text(route.duration,
                        style: const TextStyle(color: muted, fontSize: 10)),
                    const SizedBox(height: 6),
                    const Row(children: [
                      Expanded(child: Divider(color: Color(0xFFDCE4EF))),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 5),
                        child: Icon(Icons.directions_bus_filled_rounded,
                            color: brandYellow, size: 16),
                      ),
                      Expanded(child: Divider(color: Color(0xFFDCE4EF))),
                    ]),
                  ],
                ),
              ),
              Expanded(child: _timePoint(route.arrival, route.to, false)),
            ],
          ),
          const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Divider(height: 1, color: Color(0xFFEDF0F5))),
          Row(
            children: [
              const Icon(Icons.directions_bus_outlined, color: muted, size: 17),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(route.bus,
                        style: const TextStyle(color: muted, fontSize: 11),
                        overflow: TextOverflow.ellipsis),
                    Text(route.busType,
                        style: const TextStyle(
                            color: ink,
                            fontSize: 10,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Icon(
                isEconomy
                    ? Icons.confirmation_number_outlined
                    : Icons.event_seat_outlined,
                color: muted,
                size: 16,
              ),
              const SizedBox(width: 5),
              Text('${route.seats} ${isEconomy ? 'tickets' : 'seats'} left',
                  style: const TextStyle(color: muted, fontSize: 11)),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('₱${route.fare}',
                      style: const TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w800,
                          fontSize: 18)),
                  Text(isEconomy ? 'per ticket' : 'per seat',
                      style: const TextStyle(color: muted, fontSize: 9)),
                ],
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: route.seats > 0 && canReserve ? onBook : null,
                style: FilledButton.styleFrom(
                    backgroundColor: brandYellow,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 11)),
                child: Text(isEconomy ? 'Book tickets' : 'Select seats',
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _timePoint(String time, String city, bool left) {
    return Column(
      crossAxisAlignment:
          left ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: [
        Text(time,
            style: const TextStyle(
                color: ink, fontSize: 15, fontWeight: FontWeight.w800)),
        const SizedBox(height: 3),
        Text(city, style: const TextStyle(color: muted, fontSize: 11)),
      ],
    );
  }
}

class _EconomyTicketDialog extends StatefulWidget {
  const _EconomyTicketDialog({required this.maxTickets});

  final int maxTickets;

  @override
  State<_EconomyTicketDialog> createState() => _EconomyTicketDialogState();
}

class _EconomyTicketDialogState extends State<_EconomyTicketDialog> {
  int _passengerCount = 1;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Book Economy tickets',
            style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Economy tickets do not have assigned seats. Choose how many tickets you need.',
              style: TextStyle(color: muted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<int>(
              initialValue: _passengerCount,
              decoration: const InputDecoration(labelText: 'Tickets'),
              items: List.generate(
                widget.maxTickets,
                (index) => DropdownMenuItem(
                  value: index + 1,
                  child: Text('${index + 1}'),
                ),
              ),
              onChanged: (count) {
                if (count != null) {
                  setState(() => _passengerCount = count);
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _passengerCount),
            child: const Text('Reserve tickets'),
          ),
        ],
      );
}

class _SeatPickerDialog extends StatefulWidget {
  const _SeatPickerDialog({required this.route, required this.seats});
  final BusRoute route;
  final List<BusSeat> seats;

  @override
  State<_SeatPickerDialog> createState() => _SeatPickerDialogState();
}

class _SeatPickerDialogState extends State<_SeatPickerDialog> {
  final Set<int> selected = {};

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 550;
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(22, 20, 16, 5),
      contentPadding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
      actionsPadding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
      title: Row(
        children: [
          const Expanded(
              child: Text('Choose your seats',
                  style: TextStyle(
                      color: ink, fontWeight: FontWeight.w800, fontSize: 17))),
          IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close, size: 19)),
        ],
      ),
      content: SizedBox(
        width: wide ? 370 : 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
                '${widget.route.from} → ${widget.route.to}  ·  ${widget.route.departure}',
                style: const TextStyle(color: muted, fontSize: 11)),
            const SizedBox(height: 15),
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                    color: surface2, borderRadius: BorderRadius.circular(7)),
                child: const Icon(Icons.directions_bus_outlined,
                    size: 19, color: muted),
              ),
            ),
            const SizedBox(height: 12),
            if (widget.seats.isEmpty)
              const Text(
                'Seat availability has not been configured for this bus.',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted, fontSize: 11),
              )
            else
              ..._seatRows().map(
                (row) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: _rowChildren(row),
                  ),
                ),
              ),
            const SizedBox(height: 9),
            const Wrap(
              spacing: 15,
              runSpacing: 7,
              alignment: WrapAlignment.center,
              children: [
                _SeatLegend(
                    color: surface,
                    border: Color(0xFFD7DFEA),
                    text: 'Available'),
                _SeatLegend(
                    color: brandYellow, border: brandYellow, text: 'Selected'),
                _SeatLegend(
                    color: Color(0xFFE7EBF1),
                    border: Color(0xFFE7EBF1),
                    text: 'Taken'),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: selected.isEmpty
              ? null
              : () => Navigator.pop(context, selected.toList()..sort()),
          child: Text(selected.isEmpty
              ? 'Select a seat'
              : 'Continue · ₱${selected.length * widget.route.fare}'),
        ),
      ],
    );
  }

  List<List<BusSeat>> _seatRows() {
    final rows = <List<BusSeat>>[];
    for (var index = 0; index < widget.seats.length; index += 4) {
      rows.add(widget.seats.skip(index).take(4).toList());
    }
    return rows;
  }

  List<Widget> _rowChildren(List<BusSeat> row) {
    final children = <Widget>[];
    for (var index = 0; index < row.length; index++) {
      if (index == 2) {
        children.add(const SizedBox(width: 27));
      } else if (index > 0) {
        children.add(const SizedBox(width: 7));
      }
      children.add(_seat(row[index]));
    }
    return children;
  }

  Widget _seat(BusSeat seat) {
    final isOccupied = !seat.available;
    final isSelected = selected.contains(seat.id);
    return InkWell(
      onTap: isOccupied
          ? null
          : () => setState(() {
                if (isSelected) {
                  selected.remove(seat.id);
                } else {
                  selected.add(seat.id);
                }
              }),
      borderRadius: BorderRadius.circular(7),
      child: Container(
        width: 34,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isOccupied
              ? surface2
              : isSelected
                  ? brandYellow
                  : surface,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
              color: isOccupied
                  ? surface2
                  : isSelected
                      ? brandYellow
                      : lineColor),
        ),
        child: Text(
          seat.label,
          style: TextStyle(
              color: isOccupied ? muted : ink,
              fontSize: 10,
              fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _SeatLegend extends StatelessWidget {
  const _SeatLegend(
      {required this.color, required this.border, required this.text});
  final Color color;
  final Color border;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
                color: color,
                border: Border.all(color: border),
                borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 5),
        Text(text, style: const TextStyle(color: muted, fontSize: 9)),
      ],
    );
  }
}

enum _BookingSort { tripDateSoonest, tripDateLatest, busType }

class _BookingsPage extends StatefulWidget {
  const _BookingsPage({
    required this.bookings,
    required this.historyOnly,
    required this.onCancel,
    required this.onPay,
    required this.wide,
    required this.loading,
    required this.error,
    required this.onRefresh,
  });

  final List<Booking> bookings;
  final bool historyOnly;
  final ValueChanged<Booking> onCancel;
  final ValueChanged<Booking> onPay;
  final bool wide;
  final bool loading;
  final String? error;
  final VoidCallback onRefresh;

  @override
  State<_BookingsPage> createState() => _BookingsPageState();
}

class _BookingsPageState extends State<_BookingsPage> {
  _BookingSort _sort = _BookingSort.tripDateSoonest;

  @override
  Widget build(BuildContext context) {
    final filtered = widget.historyOnly
        ? widget.bookings.where((booking) => booking.cancelled).toList()
        : widget.bookings.where((booking) => !booking.cancelled).toList();
    filtered.sort((a, b) {
      switch (_sort) {
        case _BookingSort.tripDateSoonest:
          return a.date.compareTo(b.date);
        case _BookingSort.tripDateLatest:
          return b.date.compareTo(a.date);
        case _BookingSort.busType:
          final typeOrder = a.route.busType
              .toLowerCase()
              .compareTo(b.route.busType.toLowerCase());
          return typeOrder == 0 ? a.date.compareTo(b.date) : typeOrder;
      }
    });
    return _PageScaffold(
      wide: widget.wide,
      title: widget.historyOnly ? 'Travel history' : 'My bookings',
      subtitle: widget.historyOnly
          ? 'Past and cancelled reservations.'
          : 'Your upcoming bus trips in one place.',
      child: widget.loading
          ? const Center(child: CircularProgressIndicator())
          : widget.error != null
              ? _LoadError(message: widget.error!, onRetry: widget.onRefresh)
              : filtered.isEmpty
                  ? _EmptyState(
                      icon: widget.historyOnly
                          ? Icons.history_rounded
                          : Icons.confirmation_number_outlined,
                      title: widget.historyOnly
                          ? 'No past trips yet'
                          : 'No bookings yet',
                      message: widget.historyOnly
                          ? 'Cancelled trips will show up here.'
                          : 'Your confirmed reservations will appear here.',
                    )
                  : Column(
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: SizedBox(
                            width: 270,
                            child: DropdownButtonFormField<_BookingSort>(
                              initialValue: _sort,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                  labelText: 'Sort bookings'),
                              items: const [
                                DropdownMenuItem(
                                  value: _BookingSort.tripDateSoonest,
                                  child: Text('Travel date · soonest'),
                                ),
                                DropdownMenuItem(
                                  value: _BookingSort.tripDateLatest,
                                  child: Text('Travel date · latest'),
                                ),
                                DropdownMenuItem(
                                  value: _BookingSort.busType,
                                  child: Text('Bus type · A–Z'),
                                ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _sort = value);
                                }
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        ...filtered.map((booking) => Padding(
                              padding: const EdgeInsets.only(bottom: 13),
                              child: _BookingCard(
                                booking: booking,
                                onPay: booking.paymentStatus == null ||
                                        booking.paymentStatus == 'failed'
                                    ? () => widget.onPay(booking)
                                    : null,
                                onCancel: () => _confirmCancel(
                                    context, booking, widget.onCancel),
                              ),
                            )),
                      ],
                    ),
    );
  }

  Future<void> _confirmCancel(BuildContext context, Booking booking,
      ValueChanged<Booking> onCancel) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this reservation?'),
        content: const Text('This will mark the booking as cancelled.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep booking')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cancel reservation')),
        ],
      ),
    );
    if (confirm == true) onCancel(booking);
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({
    required this.booking,
    required this.onCancel,
    this.onPay,
    this.onConfirm,
  });
  final Booking booking;
  final VoidCallback onCancel;
  final VoidCallback? onPay;
  final VoidCallback? onConfirm;

  @override
  Widget build(BuildContext context) {
    final route = booking.route;
    final seatSummary = booking.seats.isEmpty
        ? '${booking.passengerCount} unassigned ticket${booking.passengerCount == 1 ? '' : 's'}'
        : 'Seat${booking.seats.length > 1 ? 's' : ''} ${booking.seats.join(', ')}';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: lineColor)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.confirmation_number_outlined,
                  color: ink, size: 19),
              const SizedBox(width: 8),
              Text(booking.reference,
                  style: const TextStyle(
                      color: ink, fontWeight: FontWeight.w800, fontSize: 13)),
              const Spacer(),
              _StatusPill(
                  label: _statusLabel(booking.status),
                  color: booking.cancelled
                      ? ceresRed
                      : booking.status == 'pending'
                          ? brandYellow
                          : const Color(0xFF4CAF50)),
            ],
          ),
          const SizedBox(height: 14),
          Text('${route.from}  →  ${route.to}',
              style: const TextStyle(
                  color: ink, fontWeight: FontWeight.w800, fontSize: 18)),
          const SizedBox(height: 6),
          Text('Bus type: ${route.busType}',
              style: const TextStyle(
                  color: ink, fontSize: 11, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
              '${_formatDate(booking.date)}  ·  ${route.departure}  ·  $seatSummary',
              style: const TextStyle(color: muted, fontSize: 11)),
          if (booking.paymentStatus != null) ...[
            const SizedBox(height: 8),
            Text(
              'Payment: ${booking.paymentStatus} · ${booking.paymentMethod}',
              style: const TextStyle(
                  color: muted, fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Text('₱${booking.totalAmount.toStringAsFixed(0)}',
                  style: const TextStyle(
                      color: ink, fontWeight: FontWeight.w800, fontSize: 16)),
              const Spacer(),
              if (onPay != null &&
                  !booking.cancelled &&
                  (booking.status == 'pending' ||
                      booking.status == 'confirmed')) ...[
                OutlinedButton(
                  onPressed: onPay,
                  child: Text(booking.paymentStatus == 'failed'
                      ? 'Retry payment record'
                      : 'Add payment record'),
                ),
                const SizedBox(width: 8),
              ],
              if (!booking.cancelled &&
                  (booking.status == 'pending' ||
                      booking.status == 'confirmed')) ...[
                if (booking.status == 'pending' && onConfirm != null) ...[
                  FilledButton(
                    onPressed: onConfirm,
                    child: const Text('Confirm'),
                  ),
                  const SizedBox(width: 8),
                ],
                OutlinedButton(
                  onPressed: onCancel,
                  style: OutlinedButton.styleFrom(
                      foregroundColor: ceresRed,
                      side: const BorderSide(color: Color(0xFFE8C9C9))),
                  child: const Text('Cancel trip'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _AdminPage extends StatelessWidget {
  const _AdminPage({
    required this.page,
    required this.bookings,
    required this.onCancel,
    required this.onConfirm,
    required this.onShowReservations,
    required this.wide,
    required this.summary,
    required this.routes,
    required this.buses,
    required this.schedules,
    required this.passengers,
    required this.admins,
    required this.error,
    required this.onRefresh,
    required this.onCreateAdmin,
    required this.onCreateRoute,
    required this.onCreateBus,
    required this.onManageSeats,
    required this.onCreateSchedule,
  });

  final String page;
  final List<Booking> bookings;
  final ValueChanged<Booking> onCancel;
  final ValueChanged<Booking> onConfirm;
  final VoidCallback onShowReservations;
  final bool wide;
  final Map<String, dynamic> summary;
  final List<Map<String, dynamic>> routes;
  final List<Map<String, dynamic>> buses;
  final List<Map<String, dynamic>> schedules;
  final List<Map<String, dynamic>> passengers;
  final List<Map<String, dynamic>> admins;
  final String? error;
  final VoidCallback onRefresh;
  final VoidCallback onCreateAdmin;
  final VoidCallback onCreateRoute;
  final VoidCallback onCreateBus;
  final ValueChanged<Map<String, dynamic>> onManageSeats;
  final VoidCallback onCreateSchedule;

  @override
  Widget build(BuildContext context) {
    final activeBookings =
        bookings.where((booking) => !booking.cancelled).toList();
    final title = page == 'Overview' ? 'Dashboard overview' : page;
    return _PageScaffold(
      wide: wide,
      title: title,
      subtitle: page == 'Overview'
          ? 'Here’s what’s happening across your bus service.'
          : 'Manage your ${page.toLowerCase()} from one place.',
      child: error != null
          ? _LoadError(message: error!, onRetry: onRefresh)
          : switch (page) {
              'Overview' => _overview(activeBookings, onCancel, onConfirm),
              'Reservations' => _reservations(bookings, wide),
              'Routes' => _manageRoutes(routes, onCreateRoute),
              'Buses' => _manageBuses(buses, onCreateBus, onManageSeats),
              'Schedules' => _manageSchedules(schedules, onCreateSchedule),
              'Passengers' => _manageList(
                  icon: Icons.person_outline_rounded,
                  items: passengers
                      .map((passenger) => passenger['fullname'] as String)
                      .toList(),
                  detail: passengers
                      .map((passenger) =>
                          '${passenger['email']} · ${passenger['reservations']} reservations')
                      .toList(),
                ),
              'Administrators' => _adminUsers(admins, onCreateAdmin),
              _ => _reports(),
            },
    );
  }

  Widget _overview(
    List<Booking> activeBookings,
    ValueChanged<Booking> onCancel,
    ValueChanged<Booking> onConfirm,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 13,
          runSpacing: 13,
          children: [
            _StatCard(
                label: 'Active reservations',
                value: '${summary['active_reservations'] ?? 0}',
                icon: Icons.confirmation_number_outlined,
                color: brandYellow),
            _StatCard(
                label: 'Active routes',
                value: '${summary['active_routes'] ?? 0}',
                icon: Icons.alt_route_rounded,
                color: ceresRed),
            _StatCard(
                label: 'Today’s departures',
                value: '${summary['today_departures'] ?? 0}',
                icon: Icons.directions_bus_outlined,
                color: brandYellow),
            _StatCard(
                label: 'Seats available',
                value: '${summary['seats_available'] ?? 0}',
                icon: Icons.event_seat_outlined,
                color: const Color(0xFFFF8A3D)),
          ],
        ),
        const SizedBox(height: 23),
        Row(
          children: [
            const Expanded(
                child: Text('Recent reservations',
                    style: TextStyle(
                        color: ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 16))),
            TextButton(
                onPressed: onShowReservations, child: const Text('View all')),
          ],
        ),
        const SizedBox(height: 7),
        if (activeBookings.isEmpty)
          const _EmptyState(
              icon: Icons.inbox_outlined,
              title: 'No reservations yet',
              message: 'New passenger reservations will appear here.')
        else
          ...activeBookings.take(4).map((booking) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _BookingCard(
                  booking: booking,
                  onCancel: () => onCancel(booking),
                  onConfirm: booking.status == 'pending'
                      ? () => onConfirm(booking)
                      : null,
                ),
              )),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _reservations(List<Booking> activeBookings, bool wide) {
    if (activeBookings.isEmpty) {
      return const _EmptyState(
          icon: Icons.confirmation_number_outlined,
          title: 'No reservations',
          message: 'Passenger reservations will be listed here.');
    }
    if (!wide) {
      return Column(
        children: activeBookings
            .map((booking) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _BookingCard(
                    booking: booking,
                    onCancel: () => onCancel(booking),
                    onConfirm: booking.status == 'pending'
                        ? () => onConfirm(booking)
                        : null,
                  ),
                ))
            .toList(),
      );
    }
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: lineColor)),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columns: const [
            DataColumn(label: Text('REFERENCE')),
            DataColumn(label: Text('ROUTE')),
            DataColumn(label: Text('BUS TYPE')),
            DataColumn(label: Text('DATE')),
            DataColumn(label: Text('SEATS / TICKETS')),
            DataColumn(label: Text('FARE')),
            DataColumn(label: Text('STATUS')),
            DataColumn(label: Text('ACTION')),
          ],
          rows: activeBookings
              .map((booking) => DataRow(cells: [
                    DataCell(Text(booking.reference)),
                    DataCell(
                        Text('${booking.route.from} → ${booking.route.to}')),
                    DataCell(Text(booking.route.busType)),
                    DataCell(Text(_formatDate(booking.date))),
                    DataCell(Text(booking.seats.isEmpty
                        ? '${booking.passengerCount} unassigned'
                        : booking.seats.join(', '))),
                    DataCell(
                        Text('₱${booking.totalAmount.toStringAsFixed(0)}')),
                    DataCell(_StatusPill(
                        label: _statusLabel(booking.status),
                        color: _statusColor(booking.status))),
                    DataCell(Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (booking.status == 'pending')
                          TextButton(
                            onPressed: () => onConfirm(booking),
                            child: const Text('Confirm'),
                          ),
                        if (!booking.cancelled)
                          TextButton(
                            onPressed: () => onCancel(booking),
                            child: const Text('Cancel'),
                          ),
                      ],
                    )),
                  ]))
              .toList(),
        ),
      ),
    );
  }

  Widget _manageList({
    required IconData icon,
    required List<String> items,
    required List<String> detail,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (items.isEmpty)
          const _EmptyState(
              icon: Icons.inbox_outlined,
              title: 'No records found',
              message: 'Records added to the database will appear here.')
        else
          ...List.generate(
              items.length,
              (index) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: lineColor)),
                    child: Row(
                      children: [
                        Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                                color: const Color(0xFFFFF4C2),
                                borderRadius: BorderRadius.circular(11)),
                            child: Icon(icon, color: ink, size: 19)),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(items[index],
                                  style: const TextStyle(
                                      color: ink,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13)),
                              const SizedBox(height: 4),
                              Text(detail[index],
                                  style: const TextStyle(
                                      color: muted, fontSize: 10)),
                            ])),
                      ],
                    ),
                  )),
      ],
    );
  }

  Widget _manageRoutes(
    List<Map<String, dynamic>> routes,
    VoidCallback onCreateRoute,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AdminActionButton(
          label: 'Add route',
          icon: Icons.add_road_rounded,
          onPressed: onCreateRoute,
        ),
        const SizedBox(height: 14),
        if (routes.isEmpty)
          const _EmptyState(
            icon: Icons.alt_route_rounded,
            title: 'No routes yet',
            message: 'Add a route to make it available for bus schedules.',
          )
        else
          ...routes.map((route) {
            final distance = route['distance'];
            return _AdminRecordCard(
              icon: Icons.alt_route_rounded,
              title: '${route['origin']} → ${route['destination']}',
              detail:
                  '₱${route['fare']} · ${distance == null ? 'distance pending' : '$distance km'} · ${route['schedules']} schedules · ${route['route_status']}',
            );
          }),
      ],
    );
  }

  Widget _manageBuses(
    List<Map<String, dynamic>> buses,
    VoidCallback onCreateBus,
    ValueChanged<Map<String, dynamic>> onManageSeats,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AdminActionButton(
          label: 'Add bus',
          icon: Icons.add_rounded,
          onPressed: onCreateBus,
        ),
        const SizedBox(height: 14),
        if (buses.isEmpty)
          const _EmptyState(
            icon: Icons.directions_bus_outlined,
            title: 'No buses yet',
            message: 'Add a bus and configure the seats available for booking.',
          )
        else
          ...buses.map((bus) => _AdminRecordCard(
                icon: Icons.directions_bus_outlined,
                title:
                    '${bus['bus_number']} · ${bus['bus_name'] ?? bus['bus_type'] ?? 'Bus'}',
                detail:
                    '${bus['bus_type']} · ${bus['total_seats']} seats · ${bus['bus_status']}',
                action: TextButton.icon(
                  onPressed: () => onManageSeats(bus),
                  icon: const Icon(Icons.event_seat_outlined, size: 17),
                  label: const Text('Manage seats'),
                ),
              )),
      ],
    );
  }

  Widget _manageSchedules(
    List<Map<String, dynamic>> schedules,
    VoidCallback onCreateSchedule,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _AdminActionButton(
          label: 'Add schedule',
          icon: Icons.add_rounded,
          onPressed: onCreateSchedule,
        ),
        const SizedBox(height: 14),
        if (schedules.isEmpty)
          const _EmptyState(
            icon: Icons.calendar_month_outlined,
            title: 'No schedules yet',
            message: 'Create a schedule using an active route and bus.',
          )
        else
          ...schedules.map((schedule) => _AdminRecordCard(
                icon: Icons.calendar_month_outlined,
                title: '${schedule['origin']} → ${schedule['destination']}',
                detail:
                    '${schedule['is_daily'] == true ? 'Every day · starts ' : ''}${schedule['departure_datetime']} · ${schedule['bus_name'] ?? schedule['bus_type'] ?? schedule['bus_number']} · ${schedule['available_seats']} seats available',
              )),
      ],
    );
  }

  Widget _adminUsers(
    List<Map<String, dynamic>> admins,
    VoidCallback onCreateAdmin,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: onCreateAdmin,
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: const Text('Register admin'),
          ),
        ),
        const SizedBox(height: 14),
        if (admins.isEmpty)
          const _EmptyState(
            icon: Icons.admin_panel_settings_outlined,
            title: 'No administrator accounts',
            message:
                'Register an administrator account to grant dashboard access.',
          )
        else
          ...admins.map(
            (admin) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: lineColor),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF4C2),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.admin_panel_settings_outlined,
                      color: ink,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          admin['fullname'] as String,
                          style: const TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${admin['email']} · ${admin['account_status']}',
                          style: const TextStyle(color: muted, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _reports() {
    return Column(
      children: [
        _StatCard(
            label: 'Active reservations',
            value: '${summary['active_reservations'] ?? bookings.length}',
            icon: Icons.confirmation_number_outlined,
            color: brandYellow),
        const SizedBox(height: 13),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: lineColor)),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Reservation summary',
                  style: TextStyle(
                      color: ink, fontWeight: FontWeight.w800, fontSize: 14)),
              SizedBox(height: 8),
              Text('Reservation totals are updated from the SakayKo database.',
                  style: TextStyle(color: muted, fontSize: 11, height: 1.5)),
            ],
          ),
        ),
        const SizedBox(height: 13),
      ],
    );
  }
}

class _AdminActionButton extends StatelessWidget {
  const _AdminActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerRight,
        child: FilledButton.icon(
          onPressed: onPressed,
          icon: Icon(icon),
          label: Text(label),
        ),
      );
}

class _AdminRecordCard extends StatelessWidget {
  const _AdminRecordCard({
    required this.icon,
    required this.title,
    required this.detail,
    this.action,
  });

  final IconData icon;
  final String title;
  final String detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: lineColor),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4C2),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: ink, size: 19),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(detail,
                      style: const TextStyle(color: muted, fontSize: 10)),
                ],
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: 8),
              action!,
            ],
          ],
        ),
      );
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 215,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: lineColor)),
      child: Row(
        children: [
          Container(
              width: 39,
              height: 39,
              decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(11)),
              child: Icon(icon,
                  size: 19,
                  color: color == brandYellow ? brandYellowDark : color)),
          const SizedBox(width: 11),
          Expanded(
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value,
                  style: const TextStyle(
                      color: ink, fontWeight: FontWeight.w800, fontSize: 20)),
              const SizedBox(height: 3),
              Text(label,
                  style: const TextStyle(color: muted, fontSize: 10),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ],
          )),
        ],
      ),
    );
  }
}

class _ProfilePage extends StatelessWidget {
  const _ProfilePage({required this.session, required this.onAccount});
  final AuthSession? session;
  final VoidCallback onAccount;

  @override
  Widget build(BuildContext context) {
    return _PageScaffold(
      title: 'Your profile',
      subtitle: 'Manage your SakayKo passenger account.',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: lineColor)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const CircleAvatar(
                radius: 28,
                backgroundColor: Color(0xFFFFF4C2),
                child:
                    Icon(Icons.person_outline_rounded, color: ink, size: 26)),
            const SizedBox(height: 13),
            Text(session?.fullName ?? 'Guest passenger',
                style: const TextStyle(
                    color: ink, fontWeight: FontWeight.w800, fontSize: 17)),
            const SizedBox(height: 5),
            Text(
                session?.email ??
                    'Sign in or create an account to manage your details.',
                style: const TextStyle(color: muted, fontSize: 12)),
            const SizedBox(height: 18),
            FilledButton.icon(
                onPressed: onAccount,
                icon: Icon(
                    session == null
                        ? Icons.login_rounded
                        : Icons.logout_rounded,
                    size: 17),
                label:
                    Text(session == null ? 'Sign in / Register' : 'Sign out')),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }
}

class _RouteDialog extends StatefulWidget {
  const _RouteDialog({
    required this.cities,
    required this.calculateDistance,
  });

  final List<String> cities;
  final Future<RoadRouteDistance> Function(String, String) calculateDistance;

  @override
  State<_RouteDialog> createState() => _RouteDialogState();
}

class _RouteDialogState extends State<_RouteDialog> {
  final _formKey = GlobalKey<FormState>();
  final _fare = TextEditingController();
  final _distance = TextEditingController();
  final _duration = TextEditingController();
  String? _origin;
  String? _destination;
  String? _distanceError;
  bool _loadingDistance = false;
  int _distanceRequest = 0;

  @override
  void initState() {
    super.initState();
    if (widget.cities.isNotEmpty) _origin = widget.cities.first;
    if (widget.cities.length > 1) _destination = widget.cities[1];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_refreshDistance());
    });
  }

  @override
  void dispose() {
    _fare.dispose();
    _distance.dispose();
    _duration.dispose();
    super.dispose();
  }

  Future<void> _refreshDistance() async {
    final request = ++_distanceRequest;
    final origin = _origin;
    final destination = _destination;
    _distance.clear();
    _distanceError = null;
    if (origin == null || destination == null) {
      setState(() => _loadingDistance = false);
      return;
    }
    if (origin == destination) {
      setState(() {
        _loadingDistance = false;
        _distanceError = 'Choose two different cities.';
      });
      return;
    }

    setState(() => _loadingDistance = true);
    try {
      final estimate = await widget.calculateDistance(origin, destination);
      if (!mounted || request != _distanceRequest) return;
      setState(() {
        _distance.text = estimate.distanceKm.toStringAsFixed(1);
        _distanceError = null;
      });
    } on SakayKoApiException catch (error) {
      if (!mounted || request != _distanceRequest) return;
      setState(() => _distanceError = error.message);
    } finally {
      if (mounted && request == _distanceRequest) {
        setState(() => _loadingDistance = false);
      }
    }
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    if (_loadingDistance || _distance.text.isEmpty || _distanceError != null) {
      return;
    }
    Navigator.pop(context, {
      'origin': _origin!,
      'destination': _destination!,
      'fare': _fare.text.trim(),
      'duration': _duration.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Add route',
            style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 380,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _origin,
                    decoration: const InputDecoration(labelText: 'Origin city'),
                    items: widget.cities
                        .map((city) => DropdownMenuItem(
                              value: city,
                              child: Text(city),
                            ))
                        .toList(),
                    onChanged: widget.cities.isEmpty
                        ? null
                        : (value) {
                            setState(() => _origin = value);
                            unawaited(_refreshDistance());
                          },
                    validator: (value) =>
                        value == null ? 'Select an origin city.' : null,
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _destination,
                    decoration:
                        const InputDecoration(labelText: 'Destination city'),
                    items: widget.cities
                        .map((city) => DropdownMenuItem(
                              value: city,
                              child: Text(city),
                            ))
                        .toList(),
                    onChanged: widget.cities.isEmpty
                        ? null
                        : (value) {
                            setState(() => _destination = value);
                            unawaited(_refreshDistance());
                          },
                    validator: (value) => value == null
                        ? 'Select a destination city.'
                        : value == _origin
                            ? 'Choose a different destination.'
                            : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _fare,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Fare (PHP)'),
                    validator: (value) {
                      final amount = double.tryParse(value?.trim() ?? '');
                      return amount == null || !amount.isFinite || amount <= 0
                          ? 'Enter a fare greater than zero.'
                          : null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _distance,
                    readOnly: true,
                    decoration: InputDecoration(
                      labelText: 'Road distance',
                      suffixText: 'km',
                      helperText:
                          'OSRM road estimate · © OpenStreetMap contributors.',
                      errorText: _distanceError,
                      suffixIcon: _loadingDistance
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : null,
                    ),
                    validator: (_) =>
                        _distanceError ??
                        (_distance.text.isEmpty
                            ? 'Could not calculate this route distance.'
                            : null),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _duration,
                    decoration: const InputDecoration(
                        labelText: 'Estimated duration (optional)'),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed:
                _loadingDistance || _distance.text.isEmpty ? null : _submit,
            child: const Text('Create route'),
          ),
        ],
      );
}

class _BusDialog extends StatefulWidget {
  const _BusDialog();

  @override
  State<_BusDialog> createState() => _BusDialogState();
}

class _BusDialogState extends State<_BusDialog> {
  final _formKey = GlobalKey<FormState>();
  final _number = TextEditingController();
  final _name = TextEditingController();
  String _type = 'Economy';
  final _seatCount = TextEditingController(text: '40');

  @override
  void dispose() {
    _number.dispose();
    _name.dispose();
    _seatCount.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, {
      'bus_number': _number.text.trim(),
      'bus_name': _name.text.trim(),
      'bus_type': _type,
      'seat_count': _seatCount.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Add bus',
            style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 380,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: _number,
                    decoration:
                        const InputDecoration(labelText: 'Bus number / plate'),
                    validator: _requiredText,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _name,
                    decoration:
                        const InputDecoration(labelText: 'Bus name (optional)'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _type,
                    decoration: const InputDecoration(labelText: 'Bus type'),
                    items: busTypes
                        .map((type) => DropdownMenuItem(
                              value: type,
                              child: Text(type),
                            ))
                        .toList(),
                    onChanged: (type) {
                      if (type != null) setState(() => _type = type);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _seatCount,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Number of seats (1–100)'),
                    validator: (value) {
                      final count = int.tryParse(value?.trim() ?? '');
                      return count == null || count < 1 || count > 100
                          ? 'Enter a number from 1 to 100.'
                          : null;
                    },
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Seats are labeled in rows of four (1A, 1B, 1C, 1D…). You can customize them after adding the bus.',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(onPressed: _submit, child: const Text('Create bus')),
        ],
      );
}

class _SeatsDialog extends StatefulWidget {
  const _SeatsDialog({required this.seats});
  final List<String> seats;

  @override
  State<_SeatsDialog> createState() => _SeatsDialogState();
}

class _SeatsDialogState extends State<_SeatsDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _seats;

  @override
  void initState() {
    super.initState();
    _seats = TextEditingController(text: widget.seats.join('\n'));
  }

  @override
  void dispose() {
    _seats.dispose();
    super.dispose();
  }

  List<String> get _seatLabels => _seats.text
      .split(RegExp(r'[\n,]'))
      .map((label) => label.trim())
      .where((label) => label.isNotEmpty)
      .toList();

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, _seatLabels);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Manage bus seats',
            style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 380,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Enter one label per line or separate labels with commas. Seats linked to reservations cannot be removed.',
                  style: TextStyle(color: muted, fontSize: 12, height: 1.4),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _seats,
                  minLines: 5,
                  maxLines: 9,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Seat labels'),
                  validator: (_) {
                    final labels = _seatLabels;
                    if (labels.isEmpty || labels.length > 100) {
                      return 'Enter between 1 and 100 seats.';
                    }
                    final normalized =
                        labels.map((e) => e.toLowerCase()).toSet();
                    if (normalized.length != labels.length) {
                      return 'Seat labels must be unique.';
                    }
                    if (labels.any(
                        (e) => !RegExp(r'^[A-Za-z0-9-]{1,10}$').hasMatch(e))) {
                      return 'Use 1–10 letters, numbers, or hyphens per label.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 6),
                Text('${_seatLabels.length} seats',
                    style: const TextStyle(color: muted, fontSize: 11)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(onPressed: _submit, child: const Text('Save seats')),
        ],
      );
}

class _ScheduleDialog extends StatefulWidget {
  const _ScheduleDialog({
    required this.routes,
    required this.buses,
    required this.calculateDistance,
  });

  final List<Map<String, dynamic>> routes;
  final List<Map<String, dynamic>> buses;
  final Future<RoadRouteDistance> Function(String, String) calculateDistance;

  @override
  State<_ScheduleDialog> createState() => _ScheduleDialogState();
}

class _ScheduleDialogState extends State<_ScheduleDialog> {
  final _formKey = GlobalKey<FormState>();
  late final List<Map<String, dynamic>> _routes;
  late final List<Map<String, dynamic>> _buses;
  int? _routeId;
  int? _busId;
  bool _availableEveryday = false;
  final Map<int, RoadRouteDistance> _calculatedDistances = {};
  bool _distanceLoading = false;
  String? _distanceError;
  int _distanceRequest = 0;
  DateTime _departure = DateTime.now().add(const Duration(days: 1));
  DateTime _arrival = DateTime.now().add(const Duration(days: 1, hours: 4));

  @override
  void initState() {
    super.initState();
    _routes = widget.routes
        .where((route) => route['route_status'] == 'active')
        .toList();
    _buses =
        widget.buses.where((bus) => bus['bus_status'] == 'active').toList();
    _routeId =
        _routes.isEmpty ? null : (_routes.first['route_id'] as num).toInt();
    _ensureCompatibleBus(_selectedDistance, _selectedEconomyLimit);
    final selectedRoute = _selectedRoute;
    if (selectedRoute != null && _selectedDistance == null) {
      _distanceLoading = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadRouteDistance(_routeId!));
      });
    }
    _departure = DateTime(
      _departure.year,
      _departure.month,
      _departure.day,
      8,
    );
    _arrival = _departure.add(const Duration(hours: 4));
  }

  Map<String, dynamic>? get _selectedRoute {
    for (final route in _routes) {
      if ((route['route_id'] as num).toInt() == _routeId) return route;
    }
    return null;
  }

  double? _storedDistance(Map<String, dynamic> route) {
    final value = route['distance'];
    final distance = value is num
        ? value.toDouble()
        : value is String
            ? double.tryParse(value)
            : null;
    return distance != null && distance > 0 ? distance : null;
  }

  double? _distanceFor(Map<String, dynamic> route) {
    final stored = _storedDistance(route);
    if (stored != null) return stored;
    final routeId = (route['route_id'] as num).toInt();
    return _calculatedDistances[routeId]?.distanceKm;
  }

  double? get _selectedDistance {
    final route = _selectedRoute;
    return route == null ? null : _distanceFor(route);
  }

  double get _selectedEconomyLimit {
    final route = _selectedRoute;
    if (route == null) return economyMaxDistanceKm;
    final routeId = (route['route_id'] as num).toInt();
    return _calculatedDistances[routeId]?.economyLimitKm ??
        economyMaxDistanceKm;
  }

  bool _isEconomy(Map<String, dynamic> bus) =>
      (bus['bus_type'] as String? ?? '').toLowerCase() == 'economy';

  bool _busIsAllowed(
    Map<String, dynamic> bus,
    double? distance,
    double economyLimit,
  ) =>
      !_isEconomy(bus) || (distance != null && distance <= economyLimit);

  void _ensureCompatibleBus(double? distance, double economyLimit) {
    final selectedBus = _buses.where((bus) =>
        (bus['bus_id'] as num).toInt() == _busId &&
        _busIsAllowed(bus, distance, economyLimit));
    if (selectedBus.isNotEmpty) return;
    for (final bus in _buses) {
      if (_busIsAllowed(bus, distance, economyLimit)) {
        _busId = (bus['bus_id'] as num).toInt();
        return;
      }
    }
    _busId = null;
  }

  void _selectRoute(int? routeId) {
    if (routeId == null) return;
    _distanceRequest++;
    setState(() {
      _routeId = routeId;
      _distanceError = null;
      _distanceLoading = false;
      _ensureCompatibleBus(_selectedDistance, _selectedEconomyLimit);
      if (_selectedDistance == null) _distanceLoading = true;
    });
    if (_selectedDistance == null) unawaited(_loadRouteDistance(routeId));
  }

  Future<void> _loadRouteDistance(int routeId) async {
    Map<String, dynamic>? route;
    for (final candidate in _routes) {
      if ((candidate['route_id'] as num).toInt() == routeId) {
        route = candidate;
        break;
      }
    }
    if (route == null) return;

    final cachedDistance = _distanceFor(route);
    if (cachedDistance != null) {
      if (mounted && _routeId == routeId) {
        setState(() {
          _distanceLoading = false;
          _distanceError = null;
          _ensureCompatibleBus(cachedDistance, _selectedEconomyLimit);
        });
      }
      return;
    }

    final request = ++_distanceRequest;
    try {
      final estimate = await widget.calculateDistance(
        route['origin'] as String,
        route['destination'] as String,
      );
      if (!mounted || request != _distanceRequest) return;
      setState(() {
        _calculatedDistances[routeId] = estimate;
        if (_routeId == routeId) {
          _distanceLoading = false;
          _distanceError = null;
          _ensureCompatibleBus(estimate.distanceKm, estimate.economyLimitKm);
        }
      });
    } on SakayKoApiException catch (error) {
      if (!mounted || request != _distanceRequest) return;
      setState(() {
        if (_routeId == routeId) {
          _distanceLoading = false;
          _distanceError = error.message;
          _ensureCompatibleBus(null, _selectedEconomyLimit);
        }
      });
    }
  }

  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  String _dateTimeLabel(DateTime value) {
    final date = MaterialLocalizations.of(context).formatMediumDate(value);
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(value));
    return '$date · $time';
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    if (!_departure.isAfter(DateTime.now()) || !_arrival.isAfter(_departure)) {
      return;
    }
    Navigator.pop(context, {
      'route_id': _routeId!,
      'bus_id': _busId!,
      'departure': _departure,
      'arrival': _arrival,
      'available_everyday': _availableEveryday,
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Add schedule',
            style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 400,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Schedule frequency',
                      style: TextStyle(
                        color: ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment<bool>(
                        value: false,
                        label: Text('One-time'),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        label: Text('Every day'),
                      ),
                    ],
                    selected: {_availableEveryday},
                    onSelectionChanged: (selection) => setState(
                      () => _availableEveryday = selection.first,
                    ),
                    showSelectedIcon: false,
                  ),
                  if (_availableEveryday)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Repeats daily starting on the selected date.',
                          style: TextStyle(color: muted, fontSize: 11),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: _routeId,
                    decoration: const InputDecoration(
                      labelText: 'Existing route',
                      helperText: 'Origin → destination',
                    ),
                    items: _routes
                        .map((route) => DropdownMenuItem<int>(
                              value: (route['route_id'] as num).toInt(),
                              child: Text(
                                '${route['origin']} → ${route['destination']}'
                                '${_distanceFor(route) == null ? '' : ' · ${_distanceFor(route)!.toStringAsFixed(1)} km'}',
                              ),
                            ))
                        .toList(),
                    onChanged: _routes.isEmpty ? null : _selectRoute,
                    validator: (value) =>
                        value == null ? 'Add an active route first.' : null,
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _distanceLoading
                          ? 'Calculating road distance...'
                          : _selectedDistance != null
                              ? 'Road distance: ${_selectedDistance!.toStringAsFixed(1)} km. Economy limit: ${_selectedEconomyLimit.toStringAsFixed(0)} km.'
                              : _distanceError ??
                                  'Road distance is required to schedule this route.',
                      style: TextStyle(
                        color: _distanceError == null ? muted : ceresRed,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: _busId,
                    decoration: const InputDecoration(
                      labelText: 'Active bus',
                      helperText: 'Economy buses are limited to short routes.',
                    ),
                    items: _buses.map((bus) {
                      final allowed = _busIsAllowed(
                        bus,
                        _selectedDistance,
                        _selectedEconomyLimit,
                      );
                      return DropdownMenuItem<int>(
                        value: (bus['bus_id'] as num).toInt(),
                        enabled: allowed,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${bus['bus_number']} · ${bus['total_seats']} seats',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: _isEconomy(bus)
                                    ? const Color(0xFFFFF3C4)
                                    : const Color(0xFFE8EEF8),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                bus['bus_type'] as String? ?? 'Unknown',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: _buses.isEmpty
                        ? null
                        : (value) {
                            if (value == null) return;
                            setState(() => _busId = value);
                          },
                    validator: (value) => value == null
                        ? _buses.isEmpty
                            ? 'Add an active bus first.'
                            : 'No compatible active bus is selected.'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_availableEveryday ? 'Starts on' : 'Departure'),
                    subtitle: Text(_dateTimeLabel(_departure)),
                    trailing: const Icon(Icons.edit_calendar_outlined),
                    onTap: () async {
                      final value = await _pickDateTime(_departure);
                      if (value != null) setState(() => _departure = value);
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Arrival'),
                    subtitle: Text(_dateTimeLabel(_arrival)),
                    trailing: const Icon(Icons.edit_calendar_outlined),
                    onTap: () async {
                      final value = await _pickDateTime(_arrival);
                      if (value != null) setState(() => _arrival = value);
                    },
                  ),
                  if (!_arrival.isAfter(_departure))
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Arrival must be after departure.',
                          style: TextStyle(color: Color(0xFFB54747))),
                    ),
                  if (!_departure.isAfter(DateTime.now()))
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Departure must be in the future.',
                          style: TextStyle(color: Color(0xFFB54747))),
                    ),
                  if (_routes.isEmpty || _buses.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'You need an active route and bus before creating a schedule.',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: _routes.isEmpty ||
                    _buses.isEmpty ||
                    _busId == null ||
                    _distanceLoading ||
                    _selectedDistance == null ||
                    _distanceError != null ||
                    !_buses.any((bus) =>
                        (bus['bus_id'] as num).toInt() == _busId &&
                        _busIsAllowed(
                          bus,
                          _selectedDistance,
                          _selectedEconomyLimit,
                        )) ||
                    !_departure.isAfter(DateTime.now()) ||
                    !_arrival.isAfter(_departure)
                ? null
                : _submit,
            child: const Text('Create schedule'),
          ),
        ],
      );
}

class _AdminRegistrationDialog extends StatefulWidget {
  const _AdminRegistrationDialog();

  @override
  State<_AdminRegistrationDialog> createState() =>
      _AdminRegistrationDialogState();
}

class _AdminRegistrationDialogState extends State<_AdminRegistrationDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, {
      'fullname': _nameController.text.trim(),
      'email': _emailController.text.trim(),
      'password': _passwordController.text,
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        'Register administrator',
        style: TextStyle(color: ink, fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: 360,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Full name',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a full name.'
                      : value.trim().length > 100
                          ? 'Name must be 100 characters or fewer.'
                          : null,
                ),
                const SizedBox(height: 11),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email address',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter an email address.'
                      : null,
                ),
                const SizedBox(height: 11),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  maxLength: 16,
                  maxLengthEnforcement: MaxLengthEnforcement.enforced,
                  decoration: InputDecoration(
                    labelText: 'Password (8–16 characters)',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: (value) {
                    final length = value?.length ?? 0;
                    if (length < 8 || length > 16) {
                      return 'Password must be 8–16 characters.';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Create admin'),
        ),
      ],
    );
  }
}

class _AccountDialog extends StatefulWidget {
  const _AccountDialog({required this.api});

  final SakayKoApi api;

  @override
  State<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<_AccountDialog> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool registering = false;
  bool obscurePassword = true;
  bool submitting = false;
  String? error;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      submitting = true;
      error = null;
    });
    try {
      final session = registering
          ? await widget.api.register(
              _nameController.text.trim(),
              _emailController.text.trim(),
              _passwordController.text,
            )
          : await widget.api.login(
              _emailController.text.trim(),
              _passwordController.text,
            );
      if (mounted) Navigator.pop(context, session);
    } on SakayKoApiException catch (exception) {
      if (mounted) {
        setState(() {
          error = exception.message;
          submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(registering ? 'Create your account' : 'Welcome back',
          style: const TextStyle(color: ink, fontWeight: FontWeight.w800)),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (registering) ...[
              TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                      labelText: 'Full name',
                      prefixIcon: Icon(Icons.person_outline))),
              const SizedBox(height: 11),
            ],
            TextField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                    labelText: 'Email address',
                    prefixIcon: Icon(Icons.email_outlined))),
            const SizedBox(height: 11),
            TextField(
              controller: _passwordController,
              obscureText: obscurePassword,
              maxLength: 16,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => obscurePassword = !obscurePassword),
                  icon: Icon(obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: submitting
                  ? null
                  : () => setState(() {
                        registering = !registering;
                        error = null;
                      }),
              child: Text(registering
                  ? 'Already have an account? Sign in'
                  : 'New to SakayKo? Create an account'),
            ),
            if (error != null) ...[
              const SizedBox(height: 6),
              Text(error!, style: const TextStyle(color: Color(0xFFB54747))),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
        FilledButton(
          onPressed: submitting ? null : _submit,
          child: submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(registering ? 'Create account' : 'Sign in'),
        ),
      ],
    );
  }
}

class _PageScaffold extends StatelessWidget {
  const _PageScaffold({
    required this.title,
    required this.subtitle,
    required this.child,
    this.wide = false,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final isWide = wide || MediaQuery.sizeOf(context).width >= 960;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(isWide ? 34 : 18, 27, isWide ? 34 : 18, 30),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      color: ink, fontWeight: FontWeight.w800, fontSize: 22)),
              const SizedBox(height: 5),
              Text(subtitle,
                  style: const TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 23),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState(
      {required this.icon, required this.title, required this.message});
  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: lineColor)),
      child: Column(
        children: [
          Icon(icon, color: muted, size: 34),
          const SizedBox(height: 10),
          Text(title,
              style: const TextStyle(
                  color: ink, fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 5),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted, fontSize: 11)),
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: lineColor),
      ),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_outlined, color: muted, size: 30),
          const SizedBox(height: 8),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: muted, fontSize: 11)),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20)),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 9, fontWeight: FontWeight.w700)),
    );
  }
}

String _formatDate(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}

String? _requiredText(String? value) {
  if (value == null || value.trim().isEmpty) return 'This field is required.';
  if (value.trim().length > 100) return 'Use 100 characters or fewer.';
  return null;
}

String _statusLabel(String status) {
  return status[0].toUpperCase() + status.substring(1);
}

Color _statusColor(String status) {
  if (status == 'cancelled' || status == 'completed') {
    return ceresRed;
  }
  if (status == 'pending') return const Color(0xFF9A6B00);
  return const Color(0xFF198754);
}
