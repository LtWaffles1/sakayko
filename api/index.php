<?php
declare(strict_types=1);

$config = require __DIR__ . '/config.php';
header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: ' . $config['cors_origin']);
header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
header('Access-Control-Allow-Headers: Content-Type, Authorization');

if ($_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(204);
    exit;
}

final class ApiError extends RuntimeException
{
    public function __construct(public readonly int $status, string $message)
    {
        parent::__construct($message);
    }
}

const ECONOMY_MAX_DISTANCE_KM = 150.0;

function respond(array $body, int $status = 200): never
{
    http_response_code($status);
    echo json_encode($body, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

function fail(int $status, string $message): never
{
    throw new ApiError($status, $message);
}

function database(array $config): PDO
{
    static $connection;
    if ($connection instanceof PDO) {
        return $connection;
    }

    $dsn = sprintf(
        'mysql:host=%s;dbname=%s;charset=utf8mb4',
        $config['db_host'],
        $config['db_name']
    );
    $connection = new PDO($dsn, $config['db_user'], $config['db_password'], [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
        PDO::ATTR_EMULATE_PREPARES => false,
    ]);
    return $connection;
}

function roadRouteDistanceKm(string $origin, string $destination): float
{
    // La Union uses San Fernando as its representative city-center point.
    $cityCoordinates = [
        'bacolod city' => [122.9509, 10.6765],
        'bago city' => [122.8386, 10.5378],
        'baguio' => [120.5960, 16.4023],
        'cadiz city' => [123.2880, 10.9465],
        'cebu city' => [123.8854, 10.3157],
        'dumaguete' => [123.3054, 9.3068],
        'escalante city' => [123.4990, 10.8406],
        'himamaylan city' => [122.8700, 10.0985],
        'iloilo city' => [122.5621, 10.7202],
        'kabankalan city' => [122.8140, 9.9907],
        'la carlota city' => [122.9216, 10.4245],
        'la union' => [120.3209, 16.6159],
        'manila' => [120.9842, 14.5995],
        'sagay city' => [123.4170, 10.8888],
        'san carlos city' => [123.4110, 10.4812],
        'silay city' => [122.9770, 10.7970],
        'sipalay city' => [122.4050, 9.7517],
        'talisay city' => [122.9673, 10.7377],
        'victorias city' => [123.0710, 10.9017],
    ];
    $originKey = mb_strtolower(trim($origin));
    $destinationKey = mb_strtolower(trim($destination));
    if (!isset($cityCoordinates[$originKey], $cityCoordinates[$destinationKey])) {
        fail(400, 'Road distance is not configured for one of these cities.');
    }
    if ($originKey === $destinationKey) {
        fail(400, 'Origin and destination must be different cities.');
    }

    [$originLongitude, $originLatitude] = $cityCoordinates[$originKey];
    [$destinationLongitude, $destinationLatitude] = $cityCoordinates[$destinationKey];
    $url = sprintf(
        'https://router.project-osrm.org/route/v1/driving/%s,%s;%s,%s?overview=false&steps=false',
        $originLongitude,
        $originLatitude,
        $destinationLongitude,
        $destinationLatitude
    );
    $curl = curl_init($url);
    if ($curl === false) {
        fail(502, 'Could not start the road distance service request.');
    }
    curl_setopt_array($curl, [
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_CONNECTTIMEOUT => 5,
        CURLOPT_TIMEOUT => 15,
        CURLOPT_USERAGENT => 'SakayKo/1.0 (road distance lookup)',
        CURLOPT_HTTPHEADER => ['Accept: application/json'],
    ]);
    $response = curl_exec($curl);
    $status = (int)curl_getinfo($curl, CURLINFO_RESPONSE_CODE);
    $error = curl_error($curl);
    curl_close($curl);

    if (!is_string($response) || $status < 200 || $status >= 300) {
        error_log('SakayKo road distance service failed: ' . ($error ?: 'HTTP ' . $status));
        fail(502, 'The road distance service is unavailable. Please try again.');
    }
    $result = json_decode($response, true);
    if (!is_array($result)) {
        fail(502, 'The road distance service returned an invalid response.');
    }
    $meters = $result['routes'][0]['distance'] ?? null;
    if (($result['code'] ?? null) !== 'Ok' || !is_numeric($meters) || (float)$meters <= 0) {
        fail(422, 'No driving route was found between these cities.');
    }

    return round((float)$meters / 1000, 1);
}

function requestBody(): array
{
    $body = json_decode(file_get_contents('php://input') ?: '', true);
    if (!is_array($body)) {
        fail(400, 'Request body must be valid JSON.');
    }
    return $body;
}

function bearerToken(): ?string
{
    $header = $_SERVER['HTTP_AUTHORIZATION']
        ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION']
        ?? '';
    if ($header === '' && function_exists('getallheaders')) {
        $headers = getallheaders();
        $header = $headers['Authorization'] ?? $headers['authorization'] ?? '';
    }
    if (!preg_match('/^Bearer\s+([A-Za-z0-9._~-]+)$/i', $header, $matches)) {
        return null;
    }
    return $matches[1];
}

function base64UrlEncode(string $value): string
{
    return rtrim(strtr(base64_encode($value), '+/', '-_'), '=');
}

function base64UrlDecode(string $value): string|false
{
    return base64_decode(strtr($value, '-_', '+/'), true);
}

function issueToken(array $user, string $secret): string
{
    if (strlen($secret) < 32) {
        fail(503, 'Token signing secret is unavailable. Allow the API folder to write its local key or set SAKAYKO_TOKEN_SECRET to at least 32 characters.');
    }

    $payload = base64UrlEncode(json_encode([
        'sub' => (int)$user['user_id'],
        'role' => $user['role'],
        'exp' => time() + 43200,
    ], JSON_THROW_ON_ERROR));
    $signature = base64UrlEncode(hash_hmac('sha256', $payload, $secret, true));
    return $payload . '.' . $signature;
}

function authenticatedUser(PDO $pdo, string $secret, bool $adminOnly = false): array
{
    if (strlen($secret) < 32) {
        fail(503, 'Token signing secret is unavailable. Allow the API folder to write its local key or set SAKAYKO_TOKEN_SECRET to at least 32 characters.');
    }

    $token = bearerToken();
    if ($token === null) {
        fail(401, 'Sign in to continue.');
    }
    $parts = explode('.', $token);
    if (count($parts) !== 2) {
        fail(401, 'Your session is invalid. Sign in again.');
    }
    [$payload, $signature] = $parts;
    $expected = base64UrlEncode(hash_hmac('sha256', $payload, $secret, true));
    $decoded = base64UrlDecode($payload);
    $claims = $decoded === false ? null : json_decode($decoded, true);
    if (!hash_equals($expected, $signature)
        || !is_array($claims)
        || !isset($claims['sub'], $claims['exp'])
        || (int)$claims['exp'] <= time()) {
        fail(401, 'Your session has expired. Sign in again.');
    }

    $statement = $pdo->prepare(
        'SELECT user_id, fullname, email, role
         FROM users WHERE user_id = ? AND account_status = "active"'
    );
    $statement->execute([(int)$claims['sub']]);
    $user = $statement->fetch();
    if (!$user || ($adminOnly && $user['role'] !== 'admin')) {
        fail(403, 'You do not have permission to access this resource.');
    }
    return $user;
}

function parseDate(string $date): string
{
    $parsed = DateTimeImmutable::createFromFormat('!Y-m-d', $date);
    if (!$parsed || $parsed->format('Y-m-d') !== $date) {
        fail(400, 'Travel date must use YYYY-MM-DD format.');
    }
    return $date;
}

function parseAdminSeats(mixed $value): array
{
    if (!is_array($value) || count($value) < 1 || count($value) > 100) {
        fail(400, 'Enter between 1 and 100 seat labels.');
    }

    $seats = [];
    $seen = [];
    foreach ($value as $label) {
        if (!is_string($label)) {
            fail(400, 'Seat labels must be text.');
        }
        $label = trim($label);
        $key = strtolower($label);
        if (!preg_match('/^[A-Za-z0-9-]{1,10}$/', $label) || isset($seen[$key])) {
            fail(400, 'Seat labels must be unique and use 1 to 10 letters, numbers, or hyphens.');
        }
        $seen[$key] = true;
        $seats[] = $label;
    }
    return $seats;
}

function parseAdminDateTime(mixed $value, string $field): string
{
    if (!is_string($value)) {
        fail(400, "$field must use YYYY-MM-DD HH:MM format.");
    }
    $normalized = strlen($value) === 16 ? $value . ':00' : $value;
    $parsed = DateTimeImmutable::createFromFormat('!Y-m-d H:i:s', $normalized);
    $errors = DateTimeImmutable::getLastErrors();
    if (!$parsed
        || ($errors !== false && ($errors['warning_count'] || $errors['error_count']))
        || $parsed->format('Y-m-d H:i:s') !== $normalized) {
        fail(400, "$field must use YYYY-MM-DD HH:MM format.");
    }
    return $normalized;
}

function scheduleRows(PDO $pdo, array $filters = []): array
{
    $sql = '
        SELECT s.schedule_id, s.route_id, s.is_daily, r.origin, r.destination,
               r.estimated_duration, r.fare, s.departure_datetime,
               s.arrival_datetime, b.bus_id, b.bus_number, b.bus_name,
               b.bus_type, b.total_seats,
               COUNT(DISTINCT bs.seat_id) AS registered_seats,
               MAX(CASE
                   WHEN LOWER(b.bus_type) = "economy"
                   THEN COALESCE(reserved_passengers.reserved_passengers, 0)
                   ELSE COALESCE(reserved_seats.reserved_seats, 0)
               END) AS reserved_seats
        FROM schedules s
        JOIN routes r ON r.route_id = s.route_id
        JOIN buses b ON b.bus_id = s.bus_id
        LEFT JOIN bus_seats bs ON bs.bus_id = b.bus_id
        LEFT JOIN (
            SELECT schedule_id, SUM(passenger_count) AS reserved_passengers
            FROM reservations
            WHERE reservation_status IN ("pending", "confirmed")
            GROUP BY schedule_id
        ) reserved_passengers ON reserved_passengers.schedule_id = s.schedule_id
        LEFT JOIN (
            SELECT res.schedule_id,
                   COUNT(DISTINCT rs.seat_id) AS reserved_seats
            FROM reservations res
            JOIN reservation_seats rs
              ON rs.reservation_id = res.reservation_id
            WHERE res.reservation_status IN ("pending", "confirmed")
            GROUP BY res.schedule_id
        ) reserved_seats ON reserved_seats.schedule_id = s.schedule_id
        WHERE r.route_status = "active"
          AND s.schedule_status = "scheduled"
          AND b.bus_status = "active"';
    if (!empty($filters['admin'])) {
        $sql .= ' AND (s.is_daily = 1 OR s.daily_template_id IS NULL)';
    } else {
        $sql .= ' AND s.is_daily = 0';
    }
    $params = [];

    if (isset($filters['origin'])) {
        $sql .= ' AND r.origin = ?';
        $params[] = $filters['origin'];
    }
    if (isset($filters['destination'])) {
        $sql .= ' AND r.destination = ?';
        $params[] = $filters['destination'];
    }
    if (isset($filters['date'])) {
        $sql .= ' AND DATE(s.departure_datetime) = ?';
        $params[] = $filters['date'];
    } elseif (empty($filters['admin'])) {
        $sql .= ' AND s.departure_datetime >= NOW()';
    }

    $sql .= '
        GROUP BY s.schedule_id, s.route_id, s.is_daily, r.origin, r.destination,
                 r.estimated_duration, r.fare, s.departure_datetime,
                 s.arrival_datetime, b.bus_id, b.bus_number, b.bus_name,
                 b.bus_type, b.total_seats
        ORDER BY s.departure_datetime ASC';

    $statement = $pdo->prepare($sql);
    $statement->execute($params);
    $rows = $statement->fetchAll();
    foreach ($rows as &$row) {
        $registered = (int)$row['registered_seats'];
        $row['available_seats'] = max(
            0,
            $registered - (int)$row['reserved_seats']
        );
        $row['fare'] = (float)$row['fare'];
        $row['schedule_id'] = (int)$row['schedule_id'];
        $row['route_id'] = (int)$row['route_id'];
        $row['bus_id'] = (int)$row['bus_id'];
        $row['is_daily'] = (bool)$row['is_daily'];
        unset($row['registered_seats'], $row['reserved_seats']);
    }
    return $rows;
}

function createDailyOccurrences(
    PDO $pdo,
    string $date,
    ?string $origin = null,
    ?string $destination = null
): void {
    $sql = '
        INSERT INTO schedules
            (bus_id, route_id, departure_datetime, arrival_datetime,
             schedule_status, is_daily, daily_template_id, occurrence_date)
        SELECT template.bus_id, template.route_id,
               TIMESTAMP(?, TIME(template.departure_datetime)),
               TIMESTAMP(
                   DATE_ADD(
                       ?,
                       INTERVAL DATEDIFF(
                           DATE(template.arrival_datetime),
                           DATE(template.departure_datetime)
                       ) DAY
                   ),
                   TIME(template.arrival_datetime)
               ),
               "scheduled", 0, template.schedule_id, ?
        FROM schedules template
        JOIN routes r ON r.route_id = template.route_id
        JOIN buses b ON b.bus_id = template.bus_id
        WHERE template.is_daily = 1
          AND template.schedule_status = "scheduled"
          AND r.route_status = "active"
          AND b.bus_status = "active"
          AND DATE(template.departure_datetime) <= ?';
    $params = [$date, $date, $date, $date];
    if ($origin !== null) {
        $sql .= ' AND r.origin = ?';
        $params[] = $origin;
    }
    if ($destination !== null) {
        $sql .= ' AND r.destination = ?';
        $params[] = $destination;
    }
    $sql .= '
        ON DUPLICATE KEY UPDATE
            occurrence_date = VALUES(occurrence_date)';

    $pdo->prepare($sql)->execute($params);
}

function dailyInterval(
    string $departure,
    string $arrival,
    string $date
): array {
    $templateDeparture = new DateTimeImmutable($departure);
    $templateArrival = new DateTimeImmutable($arrival);
    $duration = $templateArrival->getTimestamp() - $templateDeparture->getTimestamp();
    $start = new DateTimeImmutable(
        $date . ' ' . $templateDeparture->format('H:i:s')
    );
    return [$start, $start->modify('+' . $duration . ' seconds')];
}

function intervalsOverlap(
    DateTimeImmutable $firstStart,
    DateTimeImmutable $firstEnd,
    DateTimeImmutable $secondStart,
    DateTimeImmutable $secondEnd
): bool {
    return $firstStart < $secondEnd && $firstEnd > $secondStart;
}

function dailyPatternsOverlap(
    string $firstDeparture,
    string $firstArrival,
    string $secondDeparture,
    string $secondArrival
): bool {
    $firstStart = new DateTimeImmutable($firstDeparture);
    $firstEnd = new DateTimeImmutable($firstArrival);
    $secondStart = new DateTimeImmutable($secondDeparture);
    $secondEnd = new DateTimeImmutable($secondArrival);
    $firstDuration = $firstEnd->getTimestamp() - $firstStart->getTimestamp();
    $secondDuration = $secondEnd->getTimestamp() - $secondStart->getTimestamp();
    $secondsPerDay = 86400;
    $firstTime = (int)$firstStart->format('G') * 3600
        + (int)$firstStart->format('i') * 60
        + (int)$firstStart->format('s');
    $secondTime = (int)$secondStart->format('G') * 3600
        + (int)$secondStart->format('i') * 60
        + (int)$secondStart->format('s');
    $delta = ($secondTime - $firstTime + $secondsPerDay) % $secondsPerDay;

    return $firstDuration >= $secondsPerDay
        || $secondDuration >= $secondsPerDay
        || $delta < $firstDuration
        || $secondsPerDay - $delta < $secondDuration;
}

function assertDailyScheduleAvailable(
    PDO $pdo,
    int $busId,
    string $departure,
    string $arrival
): void {
    $startDate = substr($departure, 0, 10);
    $statement = $pdo->prepare(
        'SELECT departure_datetime, arrival_datetime
         FROM schedules
         WHERE bus_id = ? AND schedule_status = "scheduled" AND is_daily = 1'
    );
    $statement->execute([$busId]);
    foreach ($statement->fetchAll() as $existing) {
        if (dailyPatternsOverlap(
            $departure,
            $arrival,
            (string)$existing['departure_datetime'],
            (string)$existing['arrival_datetime']
        )) {
            fail(409, 'This bus already has a schedule during that time.');
        }
    }

    $statement = $pdo->prepare(
        'SELECT departure_datetime, arrival_datetime
         FROM schedules
         WHERE bus_id = ? AND schedule_status = "scheduled"
           AND is_daily = 0 AND daily_template_id IS NULL
           AND arrival_datetime > ?'
    );
    $statement->execute([$busId, $startDate . ' 00:00:00']);
    foreach ($statement->fetchAll() as $existing) {
        $existingDeparture = new DateTimeImmutable(
            (string)$existing['departure_datetime']
        );
        $existingArrival = new DateTimeImmutable(
            (string)$existing['arrival_datetime']
        );
        $date = max($startDate, $existingDeparture->format('Y-m-d'));
        $lastDate = $existingArrival->format('Y-m-d');
        while ($date <= $lastDate) {
            [$newStart, $newEnd] = dailyInterval($departure, $arrival, $date);
            if (intervalsOverlap(
                $newStart,
                $newEnd,
                $existingDeparture,
                $existingArrival
            )) {
                fail(409, 'This bus already has a schedule during that time.');
            }
            $date = (new DateTimeImmutable($date))->modify('+1 day')->format('Y-m-d');
        }
    }
}

function reservationRows(PDO $pdo, ?int $userId): array
{
    $sql = '
        SELECT res.reservation_id, res.reference_number, res.schedule_id,
               res.booking_date, res.total_amount, res.reservation_status,
               res.passenger_count,
               (SELECT payment_method FROM payments
                WHERE reservation_id = res.reservation_id
                ORDER BY payment_id DESC LIMIT 1) AS payment_method,
               (SELECT payment_status FROM payments
                WHERE reservation_id = res.reservation_id
                ORDER BY payment_id DESC LIMIT 1) AS payment_status,
               r.origin, r.destination, r.estimated_duration, r.fare,
               s.departure_datetime, s.arrival_datetime, b.bus_name, b.bus_type,
               GROUP_CONCAT(bs.seat_number ORDER BY bs.seat_number SEPARATOR ",") AS seat_numbers
        FROM reservations res
        JOIN schedules s ON s.schedule_id = res.schedule_id
        JOIN routes r ON r.route_id = s.route_id
        JOIN buses b ON b.bus_id = s.bus_id
        LEFT JOIN reservation_seats rs ON rs.reservation_id = res.reservation_id
        LEFT JOIN bus_seats bs ON bs.seat_id = rs.seat_id';
    $params = [];
    if ($userId !== null) {
        $sql .= ' WHERE res.user_id = ?';
        $params[] = $userId;
    }
    $sql .= '
        GROUP BY res.reservation_id, res.reference_number, res.schedule_id,
                 res.booking_date, res.total_amount, res.reservation_status,
                 res.passenger_count,
                 r.origin, r.destination, r.estimated_duration, r.fare,
                 s.departure_datetime, s.arrival_datetime, b.bus_name, b.bus_type
        ORDER BY res.booking_date DESC';
    $statement = $pdo->prepare($sql);
    $statement->execute($params);
    $rows = $statement->fetchAll();
    foreach ($rows as &$row) {
        $row['reservation_id'] = (int)$row['reservation_id'];
        $row['schedule_id'] = (int)$row['schedule_id'];
        $row['total_amount'] = (float)$row['total_amount'];
        $row['fare'] = (float)$row['fare'];
        $row['passenger_count'] = (int)$row['passenger_count'];
        $row['seats'] = $row['seat_numbers'] === null || $row['seat_numbers'] === ''
            ? []
            : explode(',', $row['seat_numbers']);
        unset($row['seat_numbers']);
    }
    return $rows;
}

try {
    $pdo = database($config);
    $method = $_SERVER['REQUEST_METHOD'];
    $action = $_GET['action'] ?? '';

    if ($method === 'GET' && $action === 'route-distance') {
        authenticatedUser($pdo, $config['token_secret'], true);
        $origin = trim((string)($_GET['origin'] ?? ''));
        $destination = trim((string)($_GET['destination'] ?? ''));
        if ($origin === '' || $destination === '') {
            fail(400, 'Select both an origin and destination.');
        }
        respond(['data' => [
            'distance_km' => roadRouteDistanceKm($origin, $destination),
            'economy_limit_km' => ECONOMY_MAX_DISTANCE_KM,
        ]]);
    }

    if ($method === 'GET' && $action === 'cities') {
        $statement = $pdo->query(
            'SELECT city FROM (
                SELECT origin AS city FROM routes WHERE route_status = "active"
                UNION
                SELECT destination AS city FROM routes WHERE route_status = "active"
            ) route_cities ORDER BY city'
        );
        $cities = array_column($statement->fetchAll(), 'city');
        $cities = array_values(array_unique(array_merge(
            $cities,
            [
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
            ]
        )));
        sort($cities, SORT_NATURAL | SORT_FLAG_CASE);
        respond(['data' => $cities]);
    }

    if ($method === 'GET' && $action === 'next-trip') {
        $today = new DateTimeImmutable('today');
        createDailyOccurrences($pdo, $today->format('Y-m-d'));
        createDailyOccurrences($pdo, $today->modify('+1 day')->format('Y-m-d'));
        $statement = $pdo->query(
            'SELECT r.origin, r.destination, s.departure_datetime
             FROM schedules s
             JOIN routes r ON r.route_id = s.route_id
             JOIN buses b ON b.bus_id = s.bus_id
             WHERE s.schedule_status = "scheduled"
               AND r.route_status = "active"
               AND b.bus_status = "active"
               AND s.departure_datetime >= NOW()
             ORDER BY s.departure_datetime, s.schedule_id
             LIMIT 1'
        );
        $trip = $statement->fetch();
        respond(['data' => $trip ?: null]);
    }

    if ($method === 'GET' && $action === 'schedules') {
        $origin = trim((string)($_GET['origin'] ?? ''));
        $destination = trim((string)($_GET['destination'] ?? ''));
        $date = parseDate((string)($_GET['date'] ?? ''));
        if ($origin === '' || $destination === '') {
            fail(400, 'Select both an origin and destination.');
        }
        createDailyOccurrences($pdo, $date, $origin, $destination);
        respond(['data' => scheduleRows($pdo, [
            'origin' => $origin,
            'destination' => $destination,
            'date' => $date,
        ])]);
    }

    if ($method === 'GET' && $action === 'seats') {
        $scheduleId = filter_var($_GET['schedule_id'] ?? null, FILTER_VALIDATE_INT);
        if (!$scheduleId) {
            fail(400, 'A valid schedule_id is required.');
        }
        $statement = $pdo->prepare(
            'SELECT b.bus_id, b.bus_type
             FROM schedules s JOIN buses b ON b.bus_id = s.bus_id
             WHERE s.schedule_id = ? AND s.schedule_status = "scheduled"
               AND b.bus_status = "active"'
        );
        $statement->execute([$scheduleId]);
        $bus = $statement->fetch();
        if (!$bus) {
            fail(404, 'This schedule is no longer available.');
        }
        if (strtolower((string)$bus['bus_type']) !== 'tours') {
            fail(400, 'Only Tours trips support seat selection.');
        }
        $busId = (int)$bus['bus_id'];
        $statement = $pdo->prepare(
            'SELECT bs.seat_id, bs.seat_number,
                    CASE WHEN occupied.seat_id IS NULL THEN 1 ELSE 0 END AS is_available
             FROM bus_seats bs
             LEFT JOIN (
                 SELECT DISTINCT rs.seat_id
                 FROM reservation_seats rs
                 JOIN reservations res ON res.reservation_id = rs.reservation_id
                 WHERE res.schedule_id = ?
                   AND res.reservation_status IN ("pending", "confirmed")
             ) occupied ON occupied.seat_id = bs.seat_id
             WHERE bs.bus_id = ?
             ORDER BY bs.seat_number'
        );
        $statement->execute([$scheduleId, $busId]);
        $seats = $statement->fetchAll();
        foreach ($seats as &$seat) {
            $seat['seat_id'] = (int)$seat['seat_id'];
            $seat['is_available'] = (bool)$seat['is_available'];
        }
        respond(['data' => $seats]);
    }

    if ($method === 'POST' && $action === 'register') {
        if (strlen($config['token_secret']) < 32) {
            fail(503, 'Token signing secret is unavailable. Allow the API folder to write its local key or set SAKAYKO_TOKEN_SECRET to at least 32 characters.');
        }
        $body = requestBody();
        $name = trim((string)($body['fullname'] ?? ''));
        $email = strtolower(trim((string)($body['email'] ?? '')));
        $password = (string)($body['password'] ?? '');
        if ($name === '' || mb_strlen($name) > 100) {
            fail(400, 'Enter your full name (up to 100 characters).');
        }
        if (!filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 100) {
            fail(400, 'Enter a valid email address.');
        }
        $passwordLength = mb_strlen($password, 'UTF-8');
        if ($passwordLength < 8 || $passwordLength > 16) {
            fail(400, 'Password must be between 8 and 16 characters.');
        }
        $statement = $pdo->prepare(
            'INSERT INTO users (fullname, email, password, role, account_status)
             VALUES (?, ?, ?, "passenger", "active")'
        );
        try {
            $statement->execute([$name, $email, password_hash($password, PASSWORD_DEFAULT)]);
        } catch (PDOException $error) {
            if ($error->getCode() === '23000') {
                fail(409, 'An account with this email already exists.');
            }
            throw $error;
        }
        $user = [
            'user_id' => (int)$pdo->lastInsertId(),
            'fullname' => $name,
            'email' => $email,
            'role' => 'passenger',
        ];
        respond(['data' => [
            'token' => issueToken($user, $config['token_secret']),
            'user' => $user,
        ]], 201);
    }

    if ($method === 'POST' && $action === 'admin-register') {
        authenticatedUser($pdo, $config['token_secret'], true);
        $body = requestBody();
        $name = trim((string)($body['fullname'] ?? ''));
        $email = strtolower(trim((string)($body['email'] ?? '')));
        $password = (string)($body['password'] ?? '');
        if ($name === '' || mb_strlen($name) > 100) {
            fail(400, 'Enter the administrator’s full name (up to 100 characters).');
        }
        if (!filter_var($email, FILTER_VALIDATE_EMAIL) || strlen($email) > 100) {
            fail(400, 'Enter a valid email address.');
        }
        $passwordLength = mb_strlen($password, 'UTF-8');
        if ($passwordLength < 8 || $passwordLength > 16) {
            fail(400, 'Password must be between 8 and 16 characters.');
        }
        $statement = $pdo->prepare(
            'INSERT INTO users (fullname, email, password, role, account_status)
             VALUES (?, ?, ?, "admin", "active")'
        );
        try {
            $statement->execute([$name, $email, password_hash($password, PASSWORD_DEFAULT)]);
        } catch (PDOException $error) {
            if ($error->getCode() === '23000') {
                fail(409, 'An account with this email already exists.');
            }
            throw $error;
        }
        respond(['data' => [
            'user_id' => (int)$pdo->lastInsertId(),
            'fullname' => $name,
            'email' => $email,
            'role' => 'admin',
        ]], 201);
    }

    if ($method === 'POST' && in_array($action, [
        'admin-create-route',
        'admin-create-bus',
        'admin-update-bus-seats',
        'admin-create-schedule',
    ], true)) {
        authenticatedUser($pdo, $config['token_secret'], true);
        $body = requestBody();

        if ($action === 'admin-create-route') {
            $origin = trim((string)($body['origin'] ?? ''));
            $destination = trim((string)($body['destination'] ?? ''));
            $fare = $body['fare'] ?? null;
            $duration = trim((string)($body['estimated_duration'] ?? ''));
            if ($origin === '' || mb_strlen($origin) > 100
                || $destination === '' || mb_strlen($destination) > 100
                || mb_strtolower($origin) === mb_strtolower($destination)) {
                fail(400, 'Enter two different route cities (up to 100 characters each).');
            }
            if (!is_numeric($fare) || !is_finite((float)$fare) || (float)$fare <= 0) {
                fail(400, 'Enter a route fare greater than zero.');
            }
            if (mb_strlen($duration) > 50) {
                fail(400, 'Estimated duration must be 50 characters or fewer.');
            }
            $distance = roadRouteDistanceKm($origin, $destination);
            $statement = $pdo->prepare(
                'INSERT INTO routes
                    (origin, destination, distance, estimated_duration, fare, route_status)
                 VALUES (?, ?, ?, ?, ?, "active")'
            );
            $statement->execute([
                $origin,
                $destination,
                $distance,
                $duration === '' ? null : $duration,
                $fare,
            ]);
            respond(['data' => ['route_id' => (int)$pdo->lastInsertId()]], 201);
        }

        if ($action === 'admin-create-bus') {
            $number = trim((string)($body['bus_number'] ?? ''));
            $name = trim((string)($body['bus_name'] ?? ''));
            $type = trim((string)($body['bus_type'] ?? ''));
            $seats = parseAdminSeats($body['seats'] ?? null);
            if ($number === '' || mb_strlen($number) > 30
                || mb_strlen($name) > 100 || mb_strlen($type) > 50) {
                fail(400, 'Enter a bus number (up to 30 characters); name and type must be 100 and 50 characters or fewer.');
            }
            $type = strtolower($type);
            if (!in_array($type, ['tours', 'economy'], true)) {
                fail(400, 'Bus type must be Tours or Economy.');
            }
            $type = ucfirst($type);
            $pdo->beginTransaction();
            try {
                $statement = $pdo->prepare(
                    'INSERT INTO buses (bus_number, bus_name, bus_type, total_seats, bus_status)
                     VALUES (?, ?, ?, ?, "active")'
                );
                $statement->execute([
                    $number,
                    $name === '' ? null : $name,
                    $type === '' ? null : $type,
                    count($seats),
                ]);
                $busId = (int)$pdo->lastInsertId();
                $statement = $pdo->prepare(
                    'INSERT INTO bus_seats (bus_id, seat_number) VALUES (?, ?)'
                );
                foreach ($seats as $seat) {
                    $statement->execute([$busId, $seat]);
                }
                $pdo->commit();
                respond(['data' => ['bus_id' => $busId]], 201);
            } catch (Throwable $error) {
                if ($pdo->inTransaction()) {
                    $pdo->rollBack();
                }
                if ($error instanceof PDOException && $error->getCode() === '23000') {
                    fail(409, 'A bus with this number already exists.');
                }
                throw $error;
            }
        }

        if ($action === 'admin-update-bus-seats') {
            $busId = filter_var($body['bus_id'] ?? null, FILTER_VALIDATE_INT);
            if (!$busId || $busId < 1) {
                fail(400, 'A valid bus_id is required.');
            }
            $seats = parseAdminSeats($body['seats'] ?? null);
            $pdo->beginTransaction();
            try {
                $statement = $pdo->prepare(
                    'SELECT seat_id, seat_number FROM bus_seats
                     WHERE bus_id = ? FOR UPDATE'
                );
                $statement->execute([$busId]);
                $existing = $statement->fetchAll();
                if (!$existing) {
                    $statement = $pdo->prepare('SELECT bus_id FROM buses WHERE bus_id = ? FOR UPDATE');
                    $statement->execute([$busId]);
                    if (!$statement->fetchColumn()) {
                        fail(404, 'Bus not found.');
                    }
                }
                $wanted = array_fill_keys(array_map('strtolower', $seats), true);
                $existingLabels = [];
                $removeIds = [];
                foreach ($existing as $seat) {
                    $key = strtolower($seat['seat_number']);
                    $existingLabels[$key] = true;
                    if (!isset($wanted[$key])) {
                        $removeIds[] = (int)$seat['seat_id'];
                    }
                }
                if ($removeIds) {
                    $placeholders = implode(',', array_fill(0, count($removeIds), '?'));
                    $statement = $pdo->prepare(
                        "SELECT COUNT(*) FROM reservation_seats
                         WHERE seat_id IN ($placeholders)"
                    );
                    $statement->execute($removeIds);
                    if ((int)$statement->fetchColumn() > 0) {
                        fail(409, 'Seats attached to reservations cannot be removed.');
                    }
                    $statement = $pdo->prepare(
                        "DELETE FROM bus_seats WHERE seat_id IN ($placeholders)"
                    );
                    $statement->execute($removeIds);
                }
                $statement = $pdo->prepare(
                    'INSERT INTO bus_seats (bus_id, seat_number) VALUES (?, ?)'
                );
                foreach ($seats as $seat) {
                    if (!isset($existingLabels[strtolower($seat)])) {
                        $statement->execute([$busId, $seat]);
                    }
                }
                $statement = $pdo->prepare(
                    'UPDATE buses SET total_seats = ? WHERE bus_id = ?'
                );
                $statement->execute([count($seats), $busId]);
                $pdo->commit();
                respond(['data' => ['bus_id' => (int)$busId, 'total_seats' => count($seats)]]);
            } catch (Throwable $error) {
                if ($pdo->inTransaction()) {
                    $pdo->rollBack();
                }
                throw $error;
            }
        }

        $routeId = filter_var($body['route_id'] ?? null, FILTER_VALIDATE_INT);
        $busId = filter_var($body['bus_id'] ?? null, FILTER_VALIDATE_INT);
        if (!$routeId || $routeId < 1 || !$busId || $busId < 1) {
            fail(400, 'Select a valid route and bus.');
        }
        $departure = parseAdminDateTime($body['departure_datetime'] ?? null, 'Departure');
        $arrival = parseAdminDateTime($body['arrival_datetime'] ?? null, 'Arrival');
        $availableEveryday = ($body['available_everyday'] ?? false) === true;
        if ($arrival <= $departure || $departure <= date('Y-m-d H:i:s')) {
            fail(400, 'Departure must be in the future and arrival must be after departure.');
        }
        $statement = $pdo->prepare(
            'SELECT route_id, origin, destination, distance
             FROM routes WHERE route_id = ? AND route_status = "active"'
        );
        $statement->execute([$routeId]);
        $route = $statement->fetch();
        if (!$route) {
            fail(400, 'Select an active route.');
        }
        if (!is_numeric($route['distance']) || (float)$route['distance'] <= 0) {
            $route['distance'] = roadRouteDistanceKm(
                (string)$route['origin'],
                (string)$route['destination']
            );
            $statement = $pdo->prepare(
                'UPDATE routes SET distance = ? WHERE route_id = ? AND distance IS NULL'
            );
            $statement->execute([$route['distance'], $routeId]);
        }
        $pdo->beginTransaction();
        try {
            $statement = $pdo->prepare(
                'SELECT bus_id, bus_type FROM buses
                 WHERE bus_id = ? AND bus_status = "active" FOR UPDATE'
            );
            $statement->execute([$busId]);
            $bus = $statement->fetch();
            if (!$bus) {
                fail(400, 'Select an active bus.');
            }
            if (strtolower((string)$bus['bus_type']) === 'economy'
                && (float)$route['distance'] > ECONOMY_MAX_DISTANCE_KM) {
                fail(
                    400,
                    sprintf(
                        'Economy buses are limited to routes of %.0f km or less. This route is %.1f km.',
                        ECONOMY_MAX_DISTANCE_KM,
                        (float)$route['distance']
                    )
                );
            }
            if ($availableEveryday) {
                assertDailyScheduleAvailable(
                    $pdo,
                    $busId,
                    $departure,
                    $arrival
                );
            } else {
                createDailyOccurrences($pdo, substr($departure, 0, 10));
            }
            $statement = $pdo->prepare(
                'SELECT schedule_id FROM schedules
                 WHERE bus_id = ? AND schedule_status = "scheduled"
                   AND departure_datetime < ? AND arrival_datetime > ?
                 LIMIT 1'
            );
            $statement->execute([$busId, $arrival, $departure]);
            if ($statement->fetchColumn()) {
                fail(409, 'This bus already has a schedule during that time.');
            }
            if ($availableEveryday) {
                $statement = $pdo->prepare(
                    'INSERT INTO schedules
                        (bus_id, route_id, departure_datetime, arrival_datetime,
                         schedule_status, is_daily)
                     VALUES (?, ?, ?, ?, "scheduled", 1)'
                );
                $statement->execute([$busId, $routeId, $departure, $arrival]);
                $scheduleId = (int)$pdo->lastInsertId();
                createDailyOccurrences($pdo, substr($departure, 0, 10));
            } else {
                $statement = $pdo->prepare(
                    'INSERT INTO schedules
                        (bus_id, route_id, departure_datetime, arrival_datetime,
                         schedule_status)
                     VALUES (?, ?, ?, ?, "scheduled")'
                );
                $statement->execute([$busId, $routeId, $departure, $arrival]);
                $scheduleId = (int)$pdo->lastInsertId();
            }
            $pdo->commit();
            respond(['data' => ['schedule_id' => $scheduleId]], 201);
        } catch (Throwable $error) {
            if ($pdo->inTransaction()) {
                $pdo->rollBack();
            }
            throw $error;
        }
    }

    if ($method === 'POST' && $action === 'login') {
        $body = requestBody();
        $email = strtolower(trim((string)($body['email'] ?? '')));
        $password = (string)($body['password'] ?? '');
        $statement = $pdo->prepare(
            'SELECT user_id, fullname, email, password, role
             FROM users WHERE email = ? AND account_status = "active"'
        );
        $statement->execute([$email]);
        $user = $statement->fetch();
        if (!$user || !password_verify($password, $user['password'])) {
            fail(401, 'Email or password is incorrect.');
        }
        unset($user['password']);
        $user['user_id'] = (int)$user['user_id'];
        respond(['data' => [
            'token' => issueToken($user, $config['token_secret']),
            'user' => $user,
        ]]);
    }

    if ($method === 'GET' && $action === 'reservations') {
        $user = authenticatedUser($pdo, $config['token_secret']);
        $all = $user['role'] === 'admin' && ($_GET['all'] ?? '') === '1';
        respond(['data' => reservationRows($pdo, $all ? null : (int)$user['user_id'])]);
    }

    if ($method === 'POST' && $action === 'reservations') {
        $user = authenticatedUser($pdo, $config['token_secret']);
        $body = requestBody();
        $scheduleId = filter_var($body['schedule_id'] ?? null, FILTER_VALIDATE_INT);
        $hasSeatIds = array_key_exists('seat_ids', $body);
        $seatIds = $body['seat_ids'] ?? [];
        $passengerCount = filter_var(
            $body['passenger_count'] ?? null,
            FILTER_VALIDATE_INT
        );
        if (!$scheduleId) {
            fail(400, 'A valid schedule_id is required.');
        }

        $pdo->beginTransaction();
        try {
            $statement = $pdo->prepare(
                'SELECT s.schedule_id, s.bus_id, r.fare, b.bus_type
                 FROM schedules s
                 JOIN routes r ON r.route_id = s.route_id
                 JOIN buses b ON b.bus_id = s.bus_id
                 WHERE s.schedule_id = ? AND s.schedule_status = "scheduled"
                   AND r.route_status = "active" AND b.bus_status = "active"
                   AND s.departure_datetime > NOW()
                 FOR UPDATE'
            );
            $statement->execute([$scheduleId]);
            $schedule = $statement->fetch();
            if (!$schedule) {
                fail(404, 'This schedule is no longer available.');
            }
            $busType = strtolower((string)$schedule['bus_type']);
            if (!in_array($busType, ['tours', 'economy'], true)) {
                fail(409, 'This bus type is not available for reservations.');
            }
            if ($busType === 'tours') {
                if (!$hasSeatIds || !is_array($seatIds)
                    || count($seatIds) < 1 || count($seatIds) > 8
                    || array_key_exists('passenger_count', $body)) {
                    fail(400, 'Choose between 1 and 8 seats for this Tours trip.');
                }
                foreach ($seatIds as $seatId) {
                    if (!is_int($seatId) || $seatId < 1) {
                        fail(400, 'Seat selection is invalid.');
                    }
                }
                $seatIds = array_values(array_unique($seatIds));
                if (count($seatIds) !== count($body['seat_ids'])) {
                    fail(400, 'A seat can only be selected once.');
                }
                $passengerCount = count($seatIds);
            } else {
                if ($hasSeatIds || $passengerCount === false
                    || $passengerCount < 1 || $passengerCount > 8) {
                    fail(400, 'Choose between 1 and 8 Economy tickets without seat selection.');
                }
                $seatIds = [];
            }

            $statement = $pdo->prepare(
                'SELECT seat_id, seat_number FROM bus_seats
                 WHERE bus_id = ? ORDER BY seat_id FOR UPDATE'
            );
            $statement->execute([(int)$schedule['bus_id']]);
            $busSeats = $statement->fetchAll();
            $seatLabels = [];
            foreach ($busSeats as $seat) {
                $seatLabels[(int)$seat['seat_id']] = $seat['seat_number'];
            }
            if ($busType === 'economy') {
                $statement = $pdo->prepare(
                    'SELECT COALESCE(SUM(passenger_count), 0)
                     FROM reservations
                     WHERE schedule_id = ?
                       AND reservation_status IN ("pending", "confirmed")'
                );
                $statement->execute([$scheduleId]);
                $reservedPassengers = (int)$statement->fetchColumn();
                if ($reservedPassengers + $passengerCount > count($busSeats)) {
                    fail(409, 'There are not enough Economy tickets available for this trip.');
                }
            }
            foreach ($seatIds as $seatId) {
                if (!array_key_exists($seatId, $seatLabels)) {
                    fail(400, 'One or more selected seats do not belong to this bus.');
                }
            }

            $statement = $pdo->prepare(
                'SELECT DISTINCT rs.seat_id
                 FROM reservation_seats rs
                 JOIN reservations res ON res.reservation_id = rs.reservation_id
                 WHERE res.schedule_id = ?
                   AND res.reservation_status IN ("pending", "confirmed")'
            );
            $statement->execute([$scheduleId]);
            $occupied = array_map('intval', array_column($statement->fetchAll(), 'seat_id'));
            if (array_intersect($seatIds, $occupied)) {
                fail(409, 'One or more selected seats have just been reserved. Choose different seats.');
            }

            $fare = (float)$schedule['fare'];
            $reference = 'SK' . strtoupper(bin2hex(random_bytes(5)));
            $statement = $pdo->prepare(
                'INSERT INTO reservations
                    (reference_number, user_id, schedule_id, total_amount,
                     reservation_status, passenger_count)
                 VALUES (?, ?, ?, ?, "pending", ?)'
            );
            $statement->execute([
                $reference,
                (int)$user['user_id'],
                (int)$scheduleId,
                $fare * $passengerCount,
                $passengerCount,
            ]);
            $reservationId = (int)$pdo->lastInsertId();
            if ($seatIds) {
                $statement = $pdo->prepare(
                    'INSERT INTO reservation_seats (reservation_id, seat_id, seat_price)
                     VALUES (?, ?, ?)'
                );
                foreach ($seatIds as $seatId) {
                    $statement->execute([$reservationId, $seatId, $fare]);
                }
            }
            $pdo->commit();
            respond(['data' => [
                'reservation_id' => $reservationId,
                'reference_number' => $reference,
                'schedule_id' => (int)$scheduleId,
                'total_amount' => $fare * $passengerCount,
                'reservation_status' => 'pending',
                'passenger_count' => $passengerCount,
                'seats' => array_map(
                    static fn(int $id): string => $seatLabels[$id],
                    $seatIds
                ),
            ]], 201);
        } catch (Throwable $error) {
            if ($pdo->inTransaction()) {
                $pdo->rollBack();
            }
            throw $error;
        }
    }

    if ($method === 'POST' && $action === 'payments') {
        $user = authenticatedUser($pdo, $config['token_secret']);
        $body = requestBody();
        $reservationId = filter_var(
            $body['reservation_id'] ?? null,
            FILTER_VALIDATE_INT
        );
        $paymentMethod = $body['payment_method'] ?? null;
        if (!$reservationId || !is_string($paymentMethod)
            || !in_array($paymentMethod, ['cash', 'gcash', 'maya', 'bank_transfer'], true)) {
            fail(400, 'A valid reservation_id and payment_method are required.');
        }

        $pdo->beginTransaction();
        try {
            $statement = $pdo->prepare(
                'SELECT reservation_id, user_id, total_amount, reservation_status
                 FROM reservations WHERE reservation_id = ? FOR UPDATE'
            );
            $statement->execute([$reservationId]);
            $reservation = $statement->fetch();
            if (!$reservation) {
                fail(404, 'Reservation not found.');
            }
            if ($user['role'] !== 'admin'
                && (int)$reservation['user_id'] !== (int)$user['user_id']) {
                fail(403, 'You can only record payments for your own reservations.');
            }
            if (!in_array($reservation['reservation_status'], ['pending', 'confirmed'], true)) {
                fail(409, 'This reservation can no longer receive a payment.');
            }

            $statement = $pdo->prepare(
                'SELECT payment_id, payment_method, amount, payment_status
                 FROM payments
                 WHERE reservation_id = ? AND payment_status IN ("pending", "paid")
                 ORDER BY payment_id DESC LIMIT 1'
            );
            $statement->execute([$reservationId]);
            $existingPayment = $statement->fetch();
            if ($existingPayment) {
                if ($existingPayment['payment_status'] === 'paid') {
                    fail(409, 'This reservation has already been paid.');
                }
                if ($existingPayment['payment_method'] !== $paymentMethod) {
                    fail(409, 'A pending payment already exists for this reservation.');
                }
                $pdo->commit();
                respond(['data' => [
                    'payment_id' => (int)$existingPayment['payment_id'],
                    'reservation_id' => (int)$reservationId,
                    'payment_method' => $existingPayment['payment_method'],
                    'amount' => (float)$existingPayment['amount'],
                    'payment_status' => $existingPayment['payment_status'],
                ]]);
            }

            $statement = $pdo->prepare(
                'INSERT INTO payments
                    (reservation_id, payment_method, amount, payment_status)
                 VALUES (?, ?, ?, "pending")'
            );
            $statement->execute([
                $reservationId,
                $paymentMethod,
                $reservation['total_amount'],
            ]);
            $paymentId = (int)$pdo->lastInsertId();
            $pdo->commit();
            respond(['data' => [
                'payment_id' => $paymentId,
                'reservation_id' => (int)$reservationId,
                'payment_method' => $paymentMethod,
                'amount' => (float)$reservation['total_amount'],
                'payment_status' => 'pending',
            ]], 201);
        } catch (Throwable $error) {
            if ($pdo->inTransaction()) {
                $pdo->rollBack();
            }
            throw $error;
        }
    }

    if ($method === 'POST' && $action === 'cancel') {
        $user = authenticatedUser($pdo, $config['token_secret']);
        $body = requestBody();
        $reservationId = filter_var($body['reservation_id'] ?? null, FILTER_VALIDATE_INT);
        if (!$reservationId) {
            fail(400, 'A valid reservation_id is required.');
        }
        $pdo->beginTransaction();
        try {
            $statement = $pdo->prepare(
                'SELECT reservation_id, user_id, reservation_status
                 FROM reservations WHERE reservation_id = ? FOR UPDATE'
            );
            $statement->execute([$reservationId]);
            $reservation = $statement->fetch();
            if (!$reservation) {
                fail(404, 'Reservation not found.');
            }
            if ($user['role'] !== 'admin' && (int)$reservation['user_id'] !== (int)$user['user_id']) {
                fail(403, 'You can only cancel your own reservations.');
            }
            if (!in_array($reservation['reservation_status'], ['pending', 'confirmed'], true)) {
                fail(409, 'This reservation can no longer be cancelled.');
            }
            $statement = $pdo->prepare(
                'UPDATE reservations SET reservation_status = "cancelled"
                 WHERE reservation_id = ?'
            );
            $statement->execute([$reservationId]);
            $statement = $pdo->prepare(
                'INSERT INTO cancellations (reservation_id, cancelled_by, cancellation_reason)
                 VALUES (?, ?, ?)'
            );
            $statement->execute([
                $reservationId,
                (int)$user['user_id'],
                trim((string)($body['reason'] ?? 'Cancelled by passenger')),
            ]);
            $pdo->commit();
            respond(['data' => ['reservation_id' => (int)$reservationId, 'reservation_status' => 'cancelled']]);
        } catch (Throwable $error) {
            if ($pdo->inTransaction()) {
                $pdo->rollBack();
            }
            throw $error;
        }
    }

    if ($method === 'POST' && $action === 'confirm') {
        $user = authenticatedUser($pdo, $config['token_secret'], true);
        $body = requestBody();
        $reservationId = filter_var($body['reservation_id'] ?? null, FILTER_VALIDATE_INT);
        if (!$reservationId) {
            fail(400, 'A valid reservation_id is required.');
        }
        $pdo->beginTransaction();
        try {
            $statement = $pdo->prepare(
                'SELECT reservation_status
                 FROM reservations WHERE reservation_id = ? FOR UPDATE'
            );
            $statement->execute([$reservationId]);
            $status = $statement->fetchColumn();
            if ($status === false) {
                fail(404, 'Reservation not found.');
            }
            if ($status !== 'pending') {
                fail(409, 'Only pending reservations can be confirmed.');
            }
            $statement = $pdo->prepare(
                'UPDATE reservations SET reservation_status = "confirmed"
                 WHERE reservation_id = ?'
            );
            $statement->execute([$reservationId]);
            $pdo->commit();
            respond(['data' => [
                'reservation_id' => (int)$reservationId,
                'reservation_status' => 'confirmed',
            ]]);
        } catch (Throwable $error) {
            if ($pdo->inTransaction()) {
                $pdo->rollBack();
            }
            throw $error;
        }
    }

    if ($method === 'GET' && $action === 'admin') {
        authenticatedUser($pdo, $config['token_secret'], true);
        $section = (string)($_GET['section'] ?? 'overview');
        if ($section === 'routes') {
            $statement = $pdo->query(
                'SELECT r.route_id, r.origin, r.destination, r.distance,
                        r.estimated_duration, r.fare, r.route_status,
                        COUNT(DISTINCT s.schedule_id) AS schedules
                 FROM routes r LEFT JOIN schedules s ON s.route_id = r.route_id
                 GROUP BY r.route_id, r.origin, r.destination, r.distance,
                          r.estimated_duration, r.fare, r.route_status
                 ORDER BY r.origin, r.destination'
            );
            respond(['data' => $statement->fetchAll()]);
        }
        if ($section === 'buses') {
            $buses = $pdo->query(
                'SELECT bus_id, bus_number, bus_name, bus_type, total_seats, bus_status
                 FROM buses ORDER BY bus_number'
            )->fetchAll();
            $statement = $pdo->prepare(
                'SELECT seat_number FROM bus_seats WHERE bus_id = ? ORDER BY seat_number'
            );
            foreach ($buses as &$bus) {
                $statement->execute([(int)$bus['bus_id']]);
                $bus['bus_id'] = (int)$bus['bus_id'];
                $bus['total_seats'] = (int)$bus['total_seats'];
                $bus['seats'] = array_column($statement->fetchAll(), 'seat_number');
            }
            unset($bus);
            respond(['data' => $buses]);
        }
        if ($section === 'schedules') {
            respond(['data' => scheduleRows($pdo, ['admin' => true])]);
        }
        if ($section === 'passengers') {
            $statement = $pdo->query(
                'SELECT u.user_id, u.fullname, u.email, u.contact_number,
                        COUNT(r.reservation_id) AS reservations
                 FROM users u LEFT JOIN reservations r ON r.user_id = u.user_id
                 WHERE u.role = "passenger"
                 GROUP BY u.user_id, u.fullname, u.email, u.contact_number
                 ORDER BY u.fullname'
            );
            respond(['data' => $statement->fetchAll()]);
        }
        if ($section === 'admins') {
            $statement = $pdo->query(
                'SELECT user_id, fullname, email, account_status, created_at
                 FROM users WHERE role = "admin"
                 ORDER BY fullname'
            );
            respond(['data' => $statement->fetchAll()]);
        }
        if ($section !== 'overview') {
            fail(400, 'Unknown admin section.');
        }
        $data = [];
        $data['active_routes'] = (int)$pdo->query(
            'SELECT COUNT(*) FROM routes WHERE route_status = "active"'
        )->fetchColumn();
        $data['today_departures'] = (int)$pdo->query(
            'SELECT COUNT(*) FROM schedules
             WHERE schedule_status = "scheduled"
               AND ((is_daily = 0 AND DATE(departure_datetime) = CURDATE())
                    OR (is_daily = 1 AND DATE(departure_datetime) <= CURDATE()))'
        )->fetchColumn();
        $data['active_reservations'] = (int)$pdo->query(
            'SELECT COUNT(*) FROM reservations
             WHERE reservation_status IN ("pending", "confirmed")'
        )->fetchColumn();
        $data['seats_available'] = (int)$pdo->query(
            '                        SELECT COALESCE(SUM(GREATEST(
              COALESCE(seat_counts.registered_seats, 0)
                   - CASE WHEN LOWER(b.bus_type) = "economy"
                          THEN COALESCE(reserved_passengers.reserved_passengers, 0)
                          ELSE COALESCE(reserved_seats.reserved_seats, 0)
                     END, 0
            )), 0)
             FROM schedules s
             JOIN buses b ON b.bus_id = s.bus_id
             LEFT JOIN (
                 SELECT bus_id, COUNT(*) AS registered_seats
                 FROM bus_seats GROUP BY bus_id
             ) seat_counts ON seat_counts.bus_id = b.bus_id
             LEFT JOIN (
                 SELECT schedule_id,
                        SUM(passenger_count) AS reserved_passengers
                 FROM reservations
                 WHERE reservation_status IN ("pending", "confirmed")
                 GROUP BY schedule_id
             ) reserved_passengers ON reserved_passengers.schedule_id = s.schedule_id
             LEFT JOIN (
                 SELECT res.schedule_id,
                        COUNT(DISTINCT rs.seat_id) AS reserved_seats
                 FROM reservations res
                 JOIN reservation_seats rs
                   ON rs.reservation_id = res.reservation_id
                 WHERE res.reservation_status IN ("pending", "confirmed")
                 GROUP BY res.schedule_id
             ) reserved_seats ON reserved_seats.schedule_id = s.schedule_id
             WHERE s.schedule_status = "scheduled" AND s.departure_datetime >= NOW()'
        )->fetchColumn();
        $data['recent_reservations'] = array_slice(reservationRows($pdo, null), 0, 5);
        respond(['data' => $data]);
    }

    fail(404, 'API endpoint not found.');
} catch (ApiError $error) {
    respond(['error' => $error->getMessage()], $error->status);
} catch (PDOException $error) {
    error_log('SakayKo database error: ' . $error->getMessage());
    respond(['error' => 'Unable to access the SakayKo database. Check the API database configuration.'], 503);
} catch (Throwable $error) {
    error_log('SakayKo API error: ' . $error->getMessage());
    respond(['error' => 'An unexpected server error occurred.'], 500);
}
