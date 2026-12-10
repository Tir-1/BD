WITH session_25 AS (
	SELECT s.session_id, s.film_id, s.profile_id, s.sub_id, s.rental_id, s.time_pos, ep.duration,
	CASE
		WHEN ep.duration IS NOT NULL AND s.time_pos IS NOT NULL AND EXTRACT(EPOCH FROM s.time_pos) >= 0.9 * EXTRACT(EPOCH FROM ep.duration)
		THEN 1
		ELSE 0
	END AS is_complete
	FROM session s JOIN episode ep ON ep.season_id = s.season_id AND ep.episode_number = s.episode_number
	WHERE s.status = 'completed'
	AND s.start_date < TIMESTAMPTZ '2026-01-01 00:00:00'
	AND (s.end_date IS NULL OR s.end_date >= TIMESTAMPTZ '2025-07-01 00:00:00')
),
--для каждого фильма статистика, сколько завершённых просмотров, всего
session_stats AS (
	SELECT film_id, COUNT(session_id) AS total_sessions,
	SUM(is_complete) AS completed,
	--NULLif защищает от деления на 0
	ROUND(    SUM(is_complete)::NUMERIC * 100.0 / NULLIF(COUNT(session_id), 0), 2) AS completed_percent,
	COUNT(DISTINCT profile_id) AS unique_profiles,
	COUNT(session_id) FILTER (WHERE rental_id IS NOT NULL) AS rental_sessions,
	COUNT(session_id) FILTER (WHERE sub_id IS NOT NULL AND rental_id IS NULL) AS sub_sessions
	FROM session_25
	GROUP BY film_id
),
--последняя оценка произведению за полугодие
latest_rating AS (
	SELECT DISTINCT ON (r.film_id, r.profile_id) r.film_id, r.profile_id, r.grade
	FROM rating r
	WHERE r.season_id IS NULL AND r.episode_number IS NULL
	AND r.grade_date >= TIMESTAMPTZ '2025-07-01 00:00:00'
	AND r.grade_date <  TIMESTAMPTZ '2026-01-01 00:00:00'
	ORDER BY r.film_id, r.profile_id, r.grade_date DESC, r.grade_id DESC
),
--средняя оценка и количество оценок
rating_stats AS (
	SELECT film_id, COUNT(*) AS ratings_cnt, ROUND(AVG(grade), 2) AS avg_grade
	FROM latest_rating
	GROUP BY film_id
),
--эпизодов в каждом произвед
catalog_episodes AS (
	SELECT se.film_id, COUNT(ep.episode_number) AS catalog_episodes
	FROM seasone se JOIN episode ep ON ep.season_id = se.season_id
	GROUP BY se.film_id

),
--разовые аренды за второе полугодие
rental_stats AS (
	SELECT r.film_id, COUNT(r.rental_id) AS rentals
	FROM rental r
	WHERE r.film_id IS NOT NULL AND r.purchase_date >= DATE '2025-07-01' AND r.purchase_date <= DATE '2025-12-31'
	GROUP BY r.film_id
)
SELECT p.name, p.type, p.release_year, p.age_rating,
COALESCE(ce.catalog_episodes, 0) AS catalog_episodes,
COALESCE(ss.total_sessions, 0) AS total_sessions,
COALESCE(ss.completed, 0) AS completed,
COALESCE(ss.completed_percent, 0) AS completed_percent,
COALESCE(ss.unique_profiles, 0) AS unique_profiles,
rs.avg_grade,
COALESCE(rn.rentals, 0) AS rentals,
COALESCE(ss.rental_sessions, 0) AS rental_sessions,
COALESCE(ss.sub_sessions, 0) AS sub_sessions
FROM production p
LEFT JOIN catalog_episodes ce ON ce.film_id = p.film_id
LEFT JOIN session_stats ss ON ss.film_id = p.film_id
LEFT JOIN rating_stats rs ON rs.film_id = p.film_id
LEFT JOIN rental_stats rn ON rn.film_id = p.film_id
WHERE COALESCE(ss.completed, 0) >= 100 
OR (COALESCE(rs.ratings_cnt, 0) >= 20 AND rs.avg_grade >= 8)
ORDER BY completed_percent DESC, total_sessions DESC, p.film_id;