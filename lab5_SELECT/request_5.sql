WITH sessions_by_tariff AS (
	SELECT DISTINCT s.tariff_id, p.type AS film_type, se.profile_id
	FROM session se JOIN profile pr ON pr.profile_id = se.profile_id
	JOIN production p ON p.film_id = se.film_id
	JOIN subscription s ON s.user_id = pr.user_id
	AND s.start_date <= ((se.start_date AT TIME ZONE 'UTC')::DATE)
	AND (s.end_date IS NULL OR s.end_date >= ((se.start_date AT TIME ZONE 'UTC')::DATE))
	WHERE se.start_date >= TIMESTAMPTZ '2025-01-01 00:00'
	AND se.start_date < TIMESTAMPTZ '2025-07-01 00:00:00'
	AND se.profile_id IS NOT NULL AND p.type IN ('film', 'series')
)
SELECT t.name AS tariff_name,
COALESCE(COUNT(DISTINCT s.profile_id) FILTER (WHERE s.film_type = 'film'), 0) AS film_profiles,
COALESCE(COUNT(DISTINCT s.profile_id) FILTER (WHERE s.film_type = 'series'), 0) AS series_profiles
FROM tariff t LEFT JOIN sessions_by_tariff s ON s.tariff_id = t.tariff_id
GROUP BY t.tariff_id, t.name 
ORDER BY t.tariff_id;