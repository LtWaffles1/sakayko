# SakayKo

SakayKo is a Flutter passenger and admin app backed by the `sakayko_db` MariaDB
database through a PHP API. The Flutter client does not connect directly to
MariaDB.

## Local setup with XAMPP

1. Start Apache and MySQL in the XAMPP Control Panel.
2. In phpMyAdmin, create a database named `sakayko_db`, then import
   [`sakayko_db.sql`](./sakayko_db.sql). The import includes 100 active sample
   buses (`SK-BUS-001` through `SK-BUS-100`) with 40 seats each: 20 Tours
   and 80 Economy. It also includes an upcoming Bacolod City →
   Manila trip on `SK-BUS-002`. Passengers can filter trips by bus type, and
   admins choose a type when adding a bus.
   For an existing installation, run
   [`api/migrations/20261215_economy_unassigned_tickets.sql`](./api/migrations/20261215_economy_unassigned_tickets.sql)
   and [`api/migrations/20261216_daily_schedules_and_bacolod_routes.sql`](./api/migrations/20261216_daily_schedules_and_bacolod_routes.sql)
   once in phpMyAdmin before using the updated API. The latter enables daily
   schedules and adds active, bidirectional Bacolod routes to all 12 component
   cities in Negros Occidental at ₱140 per direction.
3. The API generates a random local token secret on first use and stores it in
   an ignored, web-blocked file under `api/`. The folder must be writable by
   Apache. If it is not writable, set `SAKAYKO_TOKEN_SECRET` to a private value
   of at least 32 characters in Apache's `httpd.conf` and restart Apache.
   Database settings can also be overridden there:

   ```apache
   SetEnv SAKAYKO_DB_HOST "127.0.0.1"
   SetEnv SAKAYKO_DB_NAME "sakayko_db"
   SetEnv SAKAYKO_DB_USER "root"
   SetEnv SAKAYKO_DB_PASSWORD ""
   SetEnv SAKAYKO_CORS_ORIGIN "*"
   ```

   The database defaults in `api/config.php` match a standard local XAMPP
   install. Never use the default root account or wildcard CORS setting in a
   production deployment; configure a restricted database user, HTTPS, a
   private token secret, and the exact web origin instead.
4. Open the API health endpoint in a browser:
   `http://localhost/SakayKo/api/index.php?action=cities`.
5. Set the Flutter client's public settings in the project-root `.env` file:

   ```dotenv
   SAKAYKO_APP_NAME=SakayKo
   SAKAYKO_API_URL=http://192.168.254.103/SakayKo/api/index.php
   ```

   The Flutter app bundles this file, so use it only for public client
   configuration; never put database credentials or token secrets in it. PHP
   database and token settings remain server-side and should be configured
   through Apache environment variables.
6. From the project directory, run `flutter pub get` and build the web bundle:

   ```sh
   flutter build web
   ```

   The relative base URL keeps the bundle's assets working from the XAMPP
   subdirectory without requiring an extra build flag.
   Open `http://localhost/SakayKo/`; the root `index.html` forwards to the
   built app. You can also open `http://localhost/SakayKo/build/web/` directly.
   When served under `/SakayKo/`, the web client uses the API on the same host
   as the app. Android and Chrome dev-server builds use the configured API host,
   `192.168.254.103`; connect the phone and laptop to the same network. If the
   laptop's IP changes, update `.env`. Android emulators can use `10.0.2.2` by
   overriding the URL at launch:

   ```sh
   flutter run -d <device-id> --dart-define=SAKAYKO_API_URL=http://10.0.2.2/SakayKo/api/index.php
   ```

   Allow Apache through the PC firewall if needed. `localhost` and `10.0.2.2`
   do not point to the PC from a physical phone. Use HTTPS rather than local
   HTTP for production deployments.

Route distances are calculated as approximate city-center driving distances
through the public OpenStreetMap OSRM service. La Union is represented by San
Fernando. The configured city points cover Manila, Baguio, La Union, Cebu City,
Dumaguete, Iloilo City, Bacolod City, and the other 12 component cities of
Negros Occidental. The PHP server needs outbound internet access; the public
router has no production uptime guarantee. Economy buses are limited to routes
of 150 km or less, enforced both in the schedule form and by the API.

The Flutter code is organized into `models/`, `controllers/`, `views/`, and
`config/`; `lib/main.dart` loads `.env` and wires the app controller to the view.

The API supports account registration and login, route-city and schedule
search, live seat availability, passenger reservations, cancellations, and
pending payment records. Payment records use the reservation total and selected
method; they do not charge money or integrate with a payment provider. The API
also provides admin dashboard and reservation management. Admins can create routes and buses,
configure bus seat labels, and schedule an active bus on an active route.
Schedules can optionally repeat every day from the selected start date; each
day has its own departure and reservation inventory.
Passenger passwords are stored with PHP's password hashing; admin endpoints
require a signed token for a user whose database role is `admin`.

Public signup creates passenger accounts only. To set up the first
administrator, register a normal account, then change its `role` to `admin` in
phpMyAdmin. After signing in with that account, use the Administrators page to
create additional admin accounts.

Iloilo City, Bacolod City, and all other Negros Occidental component cities are
included in the city selector. From the admin workspace, create routes, add
buses (which creates a default seat layout), customize seat labels, and create
schedules. Seat labels attached to existing reservations cannot be removed.
Booking checks and inserts run in a database transaction to prevent a seat
being reserved twice for the same schedule. Tours trips use assigned seats;
Economy trips reserve a ticket count without assigning seats. On startup, the
app selects the route and date of the first upcoming scheduled trip, when one
exists.
