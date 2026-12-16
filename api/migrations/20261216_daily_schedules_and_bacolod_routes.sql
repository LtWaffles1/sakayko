ALTER TABLE `schedules`
  ADD COLUMN `is_daily` tinyint(1) NOT NULL DEFAULT 0 AFTER `schedule_status`,
  ADD COLUMN `daily_template_id` int(11) DEFAULT NULL AFTER `is_daily`,
  ADD COLUMN `occurrence_date` date DEFAULT NULL AFTER `daily_template_id`,
  ADD UNIQUE KEY `uq_daily_schedule_occurrence` (`daily_template_id`, `occurrence_date`),
  ADD CONSTRAINT `schedules_daily_template_fk`
    FOREIGN KEY (`daily_template_id`) REFERENCES `schedules` (`schedule_id`);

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
