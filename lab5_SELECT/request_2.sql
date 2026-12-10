--лицензии которые действовали хотя бы один день в первом квартале 25
WITH active_license AS (
	SELECT * FROM license l 
	WHERE l.status = 'valid' AND l.start_date <= date '2025-03-31'
	AND (l.end_date IS NULL OR  l.end_date >= '2025-01-01')
),
--Истекли в этом же квартале
expired_license AS (
	SELECT * FROM license l 
	WHERE l.end_date >= date '2025-01-01' AND l.end_date <= DATE '2025-03-31'
),
--сколько у каждого территорий
territoires AS (
	SELECT al.rightsholder_id, COUNT(DISTINCT lt.country_id) AS cnt
	FROM active_license al JOIN license_territories lt ON lt.license_id = al.license_id
	GROUP BY al.rightsholder_id
),
--эпизоды и произведения в лиценз
episodes_lic AS (
	SELECT DISTINCT al.rightsholder_id, al.license_id, se.film_id, ep.season_id, ep.episode_number
	FROM active_license al JOIN license_links ll ON ll.license_id = al.license_id
	JOIN seasone se ON se.season_id = ll.season_id
	JOIN episode ep ON ep.season_id = ll.season_id
	AND (ll.episode IS NULL OR ep.episode_number = ll.episode)
),
--счёт
content_stats AS (
	SELECT rightsholder_id,
	COUNT(DISTINCT film_id) AS productions,
	COUNT(DISTINCT (season_id, episode_number)) AS episodes_cnt 
	FROM episodes_lic GROUP BY rightsholder_id
),
--лицензии зарегестрированные в этом квартале
new_license AS (
	SELECT * FROM license l 
	WHERE l.start_date >= DATE '2025-01-01' AND l.start_date <= DATE '2025-03-31'
),
--Сколько сессий просмотра у каждого правообладателя за квартал
session_lic AS (
	SELECT el.rightsholder_id, COUNT(DISTINCT s.session_id) AS sessions_cnt
	FROM episodes_lic el JOIN session s ON s.season_id = el.season_id AND s.episode_number = el.episode_number
	WHERE s.start_date < TIMESTAMPTZ '2025-04-01 00:00:00'
	AND (s.end_date IS NULL OR s.end_date >= TIMESTAMPTZ '2025-01-01 00:00:00')
	GROUP BY el.rightsholder_id
),
--дат ближайшего окончания и подсчёт
license_stats AS (
	SELECT r.rightsholder_id,
	COUNT(DISTINCT al.license_id) AS active_cnt,
	COUNT(DISTINCT el.license_id) AS expiring_cnt,
	COUNT(DISTINCT nl.license_id) AS new_cnt,
	MIN(el.end_date) AS nearest_expiration
	FROM rightsholder r LEFT JOIN active_license al ON al.rightsholder_id = r.rightsholder_id
	LEFT JOIN expired_license el ON el.rightsholder_id = r.rightsholder_id
	LEFT JOIN new_license nl ON nl.rightsholder_id = r.rightsholder_id
	GROUP BY r.rightsholder_id
)

SELECT r.name AS name, r.status AS status,
COALESCE(ls.active_cnt, 0) AS active,
COALESCE(ls.expiring_cnt, 0) AS expiring,
COALESCE(ts.cnt, 0) AS territories,
COALESCE(cs.productions, 0) AS productions,
COALESCE(cs.episodes_cnt, 0) AS episodes,
COALESCE(ls.new_cnt, 0) AS new_licenses,
COALESCE(sl.sessions_cnt, 0) AS sessions,
ls.nearest_expiration
FROM rightsholder r
LEFT JOIN license_stats ls ON ls.rightsholder_id = r.rightsholder_id
LEFT JOIN territoires ts ON ts.rightsholder_id = r.rightsholder_id
LEFT JOIN content_stats cs ON cs.rightsholder_id = r.rightsholder_id
LEFT JOIN session_lic sl ON sl.rightsholder_id = r.rightsholder_id
ORDER BY expiring DESC, r.rightsholder_id;