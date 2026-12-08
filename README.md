# SakayKo

SakayKo is a Flutter passenger and admin app backed by the `sakayko_db` MariaDB
database through a PHP API. The Flutter client does not connect directly to
MariaDB.

## Local setup with XAMPP

1. Start Apache and MySQL in the XAMPP Control Panel.
2. In phpMyAdmin, create a database named `sakayko_db`, then import
   [`sakayko_db.sql`](./sakayko_db.sql).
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
5. From the project directory, run `flutter pub get`, then build the web
   bundle for its XAMPP subdirectory:

   ```sh
   flutter build web --base-href /SakayKo/build/web/
   ```

   Open `http://localhost/SakayKo/`; the root `index.html` forwards to the
   built app. You can also open `http://localhost/SakayKo/build/web/` directly.
   The browser client uses the local XAMPP API by default. For local development with Chrome instead, use
   `flutter run -d chrome`. Android emulator builds use `10.0.2.2` to reach the
   host machine. For a physical device or a different server, set
   `--dart-define=SAKAYKO_API_URL=http://YOUR_HOST/SakayKo/api/index.php`.

The API supports account registration and login, route-city and schedule
search, live seat availability, passenger reservations and cancellations, and
admin dashboard and reservation management. Route, schedule, and passenger
sections currently provide read views. Passenger passwords are stored with
PHP's password hashing; admin endpoints require a signed token for a user
whose database role is `admin`.

Public signup creates passenger accounts only. To set up the first
administrator, register a normal account, then change its `role` to `admin` in
phpMyAdmin. After signing in with that account, use the Administrators page to
create additional admin accounts.

`Iloilo City` and `Bacolod City` are included in the city selector. Schedule
results are read from the database, so add routes, buses, schedules, and
`bus_seats` records in phpMyAdmin before those routes can be booked. Booking
checks and inserts run in a database transaction to prevent a seat being
reserved twice for the same schedule.
