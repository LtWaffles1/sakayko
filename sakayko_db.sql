-- phpMyAdmin SQL Dump
-- version 5.2.1
-- https://www.phpmyadmin.net/
--
-- Host: 127.0.0.1
-- Generation Time: Dec 08, 2026 at 06:42 AM
-- Server version: 10.4.32-MariaDB
-- PHP Version: 8.2.12

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";


/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

--
-- Database: `sakayko_db`
--

-- --------------------------------------------------------

--
-- Table structure for table `buses`
--

CREATE TABLE `buses` (
  `bus_id` int(11) NOT NULL,
  `bus_number` varchar(30) NOT NULL,
  `bus_name` varchar(100) DEFAULT NULL,
  `bus_type` varchar(50) DEFAULT NULL,
  `total_seats` int(11) NOT NULL,
  `bus_status` enum('active','maintenance','inactive') DEFAULT 'active',
  `created_at` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `bus_seats`
--

CREATE TABLE `bus_seats` (
  `seat_id` int(11) NOT NULL,
  `bus_id` int(11) NOT NULL,
  `seat_number` varchar(10) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `cancellations`
--

CREATE TABLE `cancellations` (
  `cancellation_id` int(11) NOT NULL,
  `reservation_id` int(11) NOT NULL,
  `cancelled_by` int(11) NOT NULL,
  `cancellation_reason` text DEFAULT NULL,
  `cancellation_date` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `payments`
--

CREATE TABLE `payments` (
  `payment_id` int(11) NOT NULL,
  `reservation_id` int(11) NOT NULL,
  `payment_method` enum('cash','gcash','maya','bank_transfer') NOT NULL,
  `amount` decimal(10,2) NOT NULL,
  `payment_status` enum('pending','paid','failed','refunded') DEFAULT 'pending',
  `payment_date` timestamp NOT NULL DEFAULT current_timestamp(),
  `transaction_reference` varchar(100) DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `reservations`
--

CREATE TABLE `reservations` (
  `reservation_id` int(11) NOT NULL,
  `reference_number` varchar(30) NOT NULL,
  `user_id` int(11) NOT NULL,
  `schedule_id` int(11) NOT NULL,
  `booking_date` timestamp NOT NULL DEFAULT current_timestamp(),
  `total_amount` decimal(10,2) NOT NULL,
  `passenger_count` int(11) unsigned NOT NULL DEFAULT 1,
  `reservation_status` enum('pending','confirmed','cancelled','completed') DEFAULT 'pending'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `reservation_seats`
--

CREATE TABLE `reservation_seats` (
  `reservation_seat_id` int(11) NOT NULL,
  `reservation_id` int(11) NOT NULL,
  `seat_id` int(11) NOT NULL,
  `seat_price` decimal(10,2) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `routes`
--

CREATE TABLE `routes` (
  `route_id` int(11) NOT NULL,
  `origin` varchar(100) NOT NULL,
  `destination` varchar(100) NOT NULL,
  `distance` decimal(10,2) DEFAULT NULL,
  `estimated_duration` varchar(50) DEFAULT NULL,
  `fare` decimal(10,2) NOT NULL,
  `route_status` enum('active','inactive') DEFAULT 'active',
  `created_at` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `schedules`
--

CREATE TABLE `schedules` (
  `schedule_id` int(11) NOT NULL,
  `bus_id` int(11) NOT NULL,
  `route_id` int(11) NOT NULL,
  `departure_datetime` datetime NOT NULL,
  `arrival_datetime` datetime NOT NULL,
  `schedule_status` enum('scheduled','departed','cancelled') DEFAULT 'scheduled',
  `is_daily` tinyint(1) NOT NULL DEFAULT 0,
  `daily_template_id` int(11) DEFAULT NULL,
  `occurrence_date` date DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `system_settings`
--

CREATE TABLE `system_settings` (
  `setting_id` int(11) NOT NULL,
  `setting_name` varchar(100) NOT NULL,
  `setting_value` text DEFAULT NULL,
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `system_settings`
--

INSERT INTO `system_settings` (`setting_id`, `setting_name`, `setting_value`, `updated_at`) VALUES
(1, 'system_name', 'SakayKo Bus Reservation System', '2026-12-08 04:48:09'),
(2, 'currency', 'PHP', '2026-12-08 04:48:09'),
(3, 'default_booking_status', 'pending', '2026-12-08 04:48:09');

-- --------------------------------------------------------

--
-- Table structure for table `users`
--

CREATE TABLE `users` (
  `user_id` int(11) NOT NULL,
  `fullname` varchar(100) NOT NULL,
  `email` varchar(100) NOT NULL,
  `password` varchar(255) NOT NULL,
  `contact_number` varchar(20) DEFAULT NULL,
  `address` text DEFAULT NULL,
  `role` enum('passenger','admin') DEFAULT 'passenger',
  `account_status` enum('active','inactive') DEFAULT 'active',
  `created_at` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Indexes for dumped tables
--

--
-- Indexes for table `buses`
--
ALTER TABLE `buses`
  ADD PRIMARY KEY (`bus_id`),
  ADD UNIQUE KEY `bus_number` (`bus_number`);

--
-- Indexes for table `bus_seats`
--
ALTER TABLE `bus_seats`
  ADD PRIMARY KEY (`seat_id`),
  ADD UNIQUE KEY `bus_id` (`bus_id`,`seat_number`);

--
-- Indexes for table `cancellations`
--
ALTER TABLE `cancellations`
  ADD PRIMARY KEY (`cancellation_id`),
  ADD KEY `reservation_id` (`reservation_id`),
  ADD KEY `cancelled_by` (`cancelled_by`);

--
-- Indexes for table `payments`
--
ALTER TABLE `payments`
  ADD PRIMARY KEY (`payment_id`),
  ADD KEY `idx_payment_reservation` (`reservation_id`);

--
-- Indexes for table `reservations`
--
ALTER TABLE `reservations`
  ADD PRIMARY KEY (`reservation_id`),
  ADD UNIQUE KEY `reference_number` (`reference_number`),
  ADD KEY `idx_reservation_user` (`user_id`),
  ADD KEY `idx_reservation_schedule` (`schedule_id`),
  ADD KEY `idx_reservation_status` (`reservation_status`);

--
-- Indexes for table `reservation_seats`
--
ALTER TABLE `reservation_seats`
  ADD PRIMARY KEY (`reservation_seat_id`),
  ADD UNIQUE KEY `reservation_id` (`reservation_id`,`seat_id`),
  ADD KEY `seat_id` (`seat_id`);

--
-- Indexes for table `routes`
--
ALTER TABLE `routes`
  ADD PRIMARY KEY (`route_id`);

--
-- Indexes for table `schedules`
--
ALTER TABLE `schedules`
  ADD PRIMARY KEY (`schedule_id`),
  ADD KEY `bus_id` (`bus_id`),
  ADD KEY `idx_schedule_departure` (`departure_datetime`),
  ADD KEY `idx_schedule_route` (`route_id`),
  ADD UNIQUE KEY `uq_daily_schedule_occurrence` (`daily_template_id`, `occurrence_date`);

--
-- Indexes for table `system_settings`
--
ALTER TABLE `system_settings`
  ADD PRIMARY KEY (`setting_id`),
  ADD UNIQUE KEY `setting_name` (`setting_name`);

--
-- Indexes for table `users`
--
ALTER TABLE `users`
  ADD PRIMARY KEY (`user_id`),
  ADD UNIQUE KEY `email` (`email`);

--
-- AUTO_INCREMENT for dumped tables
--

--
-- AUTO_INCREMENT for table `buses`
--
ALTER TABLE `buses`
  MODIFY `bus_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `bus_seats`
--
ALTER TABLE `bus_seats`
  MODIFY `seat_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `cancellations`
--
ALTER TABLE `cancellations`
  MODIFY `cancellation_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `payments`
--
ALTER TABLE `payments`
  MODIFY `payment_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `reservations`
--
ALTER TABLE `reservations`
  MODIFY `reservation_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `reservation_seats`
--
ALTER TABLE `reservation_seats`
  MODIFY `reservation_seat_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `routes`
--
ALTER TABLE `routes`
  MODIFY `route_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `schedules`
--
ALTER TABLE `schedules`
  MODIFY `schedule_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `system_settings`
--
ALTER TABLE `system_settings`
  MODIFY `setting_id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=4;

--
-- AUTO_INCREMENT for table `users`
--
ALTER TABLE `users`
  MODIFY `user_id` int(11) NOT NULL AUTO_INCREMENT;

--
-- Seed 20 Tours and 80 Economy buses with 40 seats each
--
INSERT INTO `buses`
  (`bus_number`, `bus_name`, `bus_type`, `total_seats`, `bus_status`)
SELECT CONCAT('SK-BUS-', LPAD(numbers.bus_no, 3, '0')),
       CONCAT('Bus ', LPAD(numbers.bus_no, 3, '0')),
       CASE
         WHEN numbers.bus_no <= 20 THEN 'Tours'
         ELSE 'Economy'
       END,
       40,
       'active'
FROM (
  SELECT tens.digit * 10 + ones.digit + 1 AS bus_no
  FROM (
    SELECT 0 AS digit UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL
    SELECT 3 UNION ALL SELECT 4 UNION ALL SELECT 5 UNION ALL
    SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9
  ) tens
  CROSS JOIN (
    SELECT 0 AS digit UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL
    SELECT 3 UNION ALL SELECT 4 UNION ALL SELECT 5 UNION ALL
    SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9
  ) ones
) numbers;

INSERT INTO `bus_seats` (`bus_id`, `seat_number`)
SELECT buses.bus_id,
       CONCAT(seat_rows.row_num, CHAR(65 + seat_columns.column_num))
FROM `buses` buses
CROSS JOIN (
  SELECT 1 AS row_num UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL
  SELECT 4 UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL
  SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9 UNION ALL SELECT 10
) seat_rows
CROSS JOIN (
  SELECT 0 AS column_num UNION ALL SELECT 1 UNION ALL
  SELECT 2 UNION ALL SELECT 3
) seat_columns
WHERE buses.bus_number REGEXP '^SK-BUS-[0-9]{3}$'
  AND CAST(SUBSTRING(buses.bus_number, 8) AS UNSIGNED) BETWEEN 1 AND 100;

--
-- Seed an upcoming sample route and trip
--
INSERT INTO `routes`
  (`origin`, `destination`, `estimated_duration`, `fare`, `route_status`)
VALUES
  ('Bacolod City', 'Manila', '4 hours', 1200.00, 'active');

INSERT INTO `routes`
  (`origin`, `destination`, `fare`, `route_status`)
SELECT new_routes.origin, new_routes.destination, 140.00, 'active'
FROM (
  SELECT 'Bacolod City' AS origin, 'Bago City' AS destination
  UNION ALL SELECT 'Bago City', 'Bacolod City'
  UNION ALL SELECT 'Bacolod City', 'Cadiz City'
  UNION ALL SELECT 'Cadiz City', 'Bacolod City'
  UNION ALL SELECT 'Bacolod City', 'Escalante City'
  UNION ALL SELECT 'Escalante City', 'Bacolod City'
  UNION ALL SELECT 'Bacolod City', 'Himamaylan City'
  UNION ALL SELECT 'Himamaylan City', 'Bacolod City'
  UNION ALL SELECT 'Bacolod City', 'Kabankalan City'
  UNION ALL SELECT 'Kabankalan City', 'Bacolod City'
  UNION ALL SELECT 'Bacolod City', 'La Carlota City'
  UNION ALL SELECT 'La Carlota City', 'Bacolod City'
  UNION ALL SELECT 'Bacolod City', 'Sagay City'
  UNION ALL SELECT 'Sagay City', 'Bacolod City'
  UNION ALL SELECT 'Bacolod City', 'San Carlos City'
  UNION ALL SELECT 'San Carlos City', 'Bacolod City'
  UNION ALL SELECT 'Bacolod City', 'Silay City'
  UNION ALL SELECT 'Silay City', 'Bacolod City'
  UNION ALL SELECT 'Bacolod City', 'Sipalay City'
  UNION ALL SELECT 'Sipalay City', 'Bacolod City'
  UNION ALL SELECT 'Bacolod City', 'Talisay City'
  UNION ALL SELECT 'Talisay City', 'Bacolod City'
  UNION ALL SELECT 'Bacolod City', 'Victorias City'
  UNION ALL SELECT 'Victorias City', 'Bacolod City'
) AS new_routes
WHERE NOT EXISTS (
  SELECT 1 FROM `routes` existing
  WHERE existing.origin = new_routes.origin
    AND existing.destination = new_routes.destination
);

INSERT INTO `schedules`
  (`bus_id`, `route_id`, `departure_datetime`, `arrival_datetime`, `schedule_status`)
SELECT buses.bus_id,
       routes.route_id,
       TIMESTAMP(DATE_ADD(CURDATE(), INTERVAL 1 DAY), '08:00:00'),
       TIMESTAMP(DATE_ADD(CURDATE(), INTERVAL 1 DAY), '12:00:00'),
       'scheduled'
FROM `buses` buses
JOIN `routes` routes
  ON routes.origin = 'Bacolod City'
 AND routes.destination = 'Manila'
WHERE buses.bus_number = 'SK-BUS-002'
LIMIT 1;

--
-- Constraints for dumped tables
--

--
-- Constraints for table `bus_seats`
--
ALTER TABLE `bus_seats`
  ADD CONSTRAINT `bus_seats_ibfk_1` FOREIGN KEY (`bus_id`) REFERENCES `buses` (`bus_id`) ON DELETE CASCADE;

--
-- Constraints for table `cancellations`
--
ALTER TABLE `cancellations`
  ADD CONSTRAINT `cancellations_ibfk_1` FOREIGN KEY (`reservation_id`) REFERENCES `reservations` (`reservation_id`),
  ADD CONSTRAINT `cancellations_ibfk_2` FOREIGN KEY (`cancelled_by`) REFERENCES `users` (`user_id`);

--
-- Constraints for table `payments`
--
ALTER TABLE `payments`
  ADD CONSTRAINT `payments_ibfk_1` FOREIGN KEY (`reservation_id`) REFERENCES `reservations` (`reservation_id`);

--
-- Constraints for table `reservations`
--
ALTER TABLE `reservations`
  ADD CONSTRAINT `reservations_ibfk_1` FOREIGN KEY (`user_id`) REFERENCES `users` (`user_id`),
  ADD CONSTRAINT `reservations_ibfk_2` FOREIGN KEY (`schedule_id`) REFERENCES `schedules` (`schedule_id`);

--
-- Constraints for table `reservation_seats`
--
ALTER TABLE `reservation_seats`
  ADD CONSTRAINT `reservation_seats_ibfk_1` FOREIGN KEY (`reservation_id`) REFERENCES `reservations` (`reservation_id`),
  ADD CONSTRAINT `reservation_seats_ibfk_2` FOREIGN KEY (`seat_id`) REFERENCES `bus_seats` (`seat_id`);

--
-- Constraints for table `schedules`
--
ALTER TABLE `schedules`
  ADD CONSTRAINT `schedules_ibfk_1` FOREIGN KEY (`bus_id`) REFERENCES `buses` (`bus_id`),
  ADD CONSTRAINT `schedules_ibfk_2` FOREIGN KEY (`route_id`) REFERENCES `routes` (`route_id`),
  ADD CONSTRAINT `schedules_daily_template_fk` FOREIGN KEY (`daily_template_id`) REFERENCES `schedules` (`schedule_id`);
COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
