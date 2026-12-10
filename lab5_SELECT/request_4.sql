WITH months AS (
	SELECT EXTRACT(MONTH FROM gs)::INT AS month_num,
	CASE EXTRACT(MONTH FROM gs)::INT
			WHEN 1 THEN 'Январь'
			WHEN 2 THEN 'Февраль'
			WHEN 3 THEN 'Март'
			WHEN 4 THEN 'Апрель'
			WHEN 5 THEN 'Май'
			WHEN 6 THEN 'Июнь'
			WHEN 7 THEN 'Июль'
			WHEN 8 THEN 'Август'
			WHEN 9 THEN 'Сентябрь'
			WHEN 10 THEN 'Октябрь'
			WHEN 11 THEN 'Ноябрь'
			WHEN 12 THEN 'Декабрь'
		END AS month_name,
		gs::DATE AS month_start,
		(gs + INTERVAL '1 month')::DATE AS next_month_start
	FROM generate_series(
		DATE '2025-01-01',
		DATE '2025-12-01',
		INTERVAL '1 month') AS gs
),
--подписки по дате
new_subs AS (
	SELECT m.month_num, COUNT(s.sub_id) AS subs_cnt
	FROM months m
	LEFT JOIN subscription s ON s.start_date >= m.month_start
	AND s.start_date <  m.next_month_start
	GROUP BY m.month_num
),
--разовые аренды по дате
new_rentals AS (
	SELECT m.month_num, COUNT(r.rental_id) AS rentals_cnt
	FROM months m  LEFT JOIN rental r
	  ON r.purchase_date >= m.month_start  AND r.purchase_date <  m.next_month_start
	GROUP BY m.month_num
),
--начатые/заверш сессии
session_monthly AS (
	SELECT m.month_num, COUNT(se.session_id) AS started_sessions, 
	COUNT(se.session_id) FILTER (WHERE se.status = 'completed') AS completed_sessions
	FROM months m LEFT JOIN session se
	ON se.start_date >= (m.month_start::TIMESTAMPTZ)
	AND se.start_date <  (m.next_month_start::TIMESTAMPTZ)
	GROUP BY m.month_num
),
--месяц и лицензии которые заканчиваются в нём
expiring_licenses AS (
	SELECT m.month_num, COUNT(l.license_id) AS expiring_cnt
	FROM months m LEFT JOIN license l
	ON l.end_date >= m.month_start
	AND l.end_date <  m.next_month_start
	GROUP BY m.month_num
),
--
ratings_monthly AS (
	SELECT m.month_num, COUNT(ra.grade_id) AS ratings_cnt
	FROM months m LEFT JOIN rating ra
	ON ra.grade_date >= (m.month_start::TIMESTAMPTZ)
	AND ra.grade_date <  (m.next_month_start::TIMESTAMPTZ)
	GROUP BY m.month_num
),
--сессии по фильмам
film_sessions_ranked AS (
	SELECT m.month_num, p.name AS film_name,
	COUNT(se.session_id) AS film_sessions_cnt,
	ROW_NUMBER() OVER ( PARTITION BY m.month_num ORDER BY COUNT(se.session_id) DESC, p.film_id ASC
	) AS rn
	FROM months m JOIN session se
	ON se.start_date >= (m.month_start::TIMESTAMPTZ)
	AND se.start_date <  (m.next_month_start::TIMESTAMPTZ)
	
	
	JOIN production p ON p.film_id = se.film_id
	GROUP BY m.month_num, p.film_id, p.name
),
top_film_per_month AS (
	SELECT month_num, film_name AS top_production,
	film_sessions_cnt AS top_sessions
	FROM film_sessions_ranked
	WHERE rn = 1
),

sessions_lag AS (
	SELECT s.month_num, s.started_sessions,
	LAG(s.started_sessions) OVER (ORDER BY s.month_num) AS prev_started_sessions
	FROM session_monthly s
)
SELECT m.month_name, m.month_num, 
ns.subs_cnt AS new_subscriptions,
nr.rentals_cnt,
sm.started_sessions,
sm.completed_sessions,
rm.ratings_cnt,
el.expiring_cnt,
tf.top_production,
COALESCE(tf.top_sessions, 0) AS top_sessions,
round((sl.started_sessions - sl.prev_started_sessions)::NUMERIC * 100.0  / NULLIF(sl.prev_started_sessions, 0), 2)  
FROM months m JOIN new_subs ns ON ns.month_num = m.month_num
JOIN new_rentals nr ON nr.month_num = m.month_num
JOIN session_monthly sm ON sm.month_num = m.month_num
JOIN sessions_lag sl ON sl.month_num = m.month_num
JOIN expiring_licenses el ON el.month_num = m.month_num
JOIN ratings_monthly rm ON rm.month_num = m.month_num
LEFT JOIN top_film_per_month tf ON tf.month_num = m.month_num
ORDER BY m.month_num;


