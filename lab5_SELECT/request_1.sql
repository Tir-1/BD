--создано подписок
WITH created_subs AS (
	SELECT *
	FROM subscription s
	WHERE s.start_date >= DATE '2025-01-01' AND s.start_date < DATE '2026-01-01'
	),
count_created AS (
	SELECT tariff_id, COUNT(*) AS number_created
	FROM created_subs GROUP BY tariff_id
),
	
--действуют на ласт день	
last_day_subs AS (
	SELECT *
	FROM created_subs c
	WHERE c.status = 'active' AND (c.end_date IS NULL OR c.end_date >= DATE '2025-12-31')
),
count_last AS (
	SELECT tariff_id, COUNT(*) AS number_last
	FROM last_day_subs GROUP BY tariff_id
),

--профилей у каждого пользователя
profiles AS (
	SELECT user_id, COUNT(profile_id) AS "cnt" FROM profile GROUP BY user_id
),
--
t1 AS (
	SELECT DISTINCT tariff_id, user_id FROM last_day_subs WHERE user_id IS NOT NULL
),

--Тариф и сколько по нему в среднем аккаунтов. Только те где подписка с ласт днём
avg_profile AS (
	SELECT t1.tariff_id, AVG(cnt) AS avg_profiles
	FROM t1 JOIN profiles p ON p.user_id = t1.user_id
	GROUP BY t1.tariff_id
),
--сессии которые начались в 25 году
session_25 AS (
	SELECT s.tariff_id, se.session_id, se.end_date, se.start_date, s.user_id, se.status
	FROM session se JOIN subscription s ON s.sub_id = se.sub_id
	WHERE se.start_date < TIMESTAMPTZ '2026-01-01 00:00:00+00' 
	AND (se.end_date IS NULL OR se.end_date  >= TIMESTAMPTZ '2025-01-01 00:00:00+00')
),
--тарифы и Просмотры по ним по подпискам за 25
session_for_sub AS (
	SELECT tariff_id, COUNT(session_id) AS total_session
	FROM session_25
	GROUP BY tariff_id
),
--Сколько из завершённых
ended_session AS (
	SELECT tariff_id, COUNT(session_id) AS completed_sessions
	FROM session_25
	WHERE end_date  <= TIMESTAMPTZ '2026-01-01 00:00:00+00' AND status = 'completed'
	GROUP BY tariff_id
),
--Создаём таблицу событий, старт и завершения сессий
events AS (
	SELECT tariff_id, user_id, start_date AS event_date, 1 AS counter
	FROM session_25
	UNION ALL --флаг all оставляет дубликаты
	SELECT tariff_id, user_id, end_date AS event_date, -1 AS counter
	FROM session_25
	WHERE end_date IS NOT null
),
--текущие потоки через оконные функции 
streams AS (
	SELECT tariff_id, user_id, counter,
	SUM(counter) OVER (PARTITION BY tariff_id, user_id ORDER BY event_date, counter ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS stream_now
	FROM events
),
--сколько было максимум одновременно
max_streams AS (
	SELECT tariff_id, COALESCE(MAX(stream_now), 0) AS parallel_stream 
	FROM streams
	GROUP BY tariff_id
), 
--Сколько раз лимит был нарушен
wrong_limit AS (
	SELECT s.tariff_id,
	COUNT(*) FILTER (WHERE t.stream_limit IS NOT NULL AND s.stream_now > t.stream_limit AND s.counter = 1 ) AS exceeding_limit
	FROM streams s JOIN tariff t ON s.tariff_id = t.tariff_id
	GROUP BY s.tariff_id
),
--транзакции за тот год
transact AS (
	SELECT s.tariff_id, t.amount, t.currency 
	FROM transactions t JOIN SUBSCRIPTION s ON s.sub_id = t.sub_id 
	WHERE t.transaction_date >= TIMESTAMPTZ '2025-01-01 00:00:00+00' AND t.transaction_date < TIMESTAMPTZ '2026-01-01 00:00:00+00' 
	AND t.type = 'payment'
),
--прибыль 
income AS (
	SELECT tariff_id, 
	COALESCE(SUM(amount) FILTER (WHERE currency = 'RUB' ), 0) AS rub_income,
	COALESCE(SUM(amount) FILTER (WHERE currency = 'USD'), 0) AS usd_income,
	COALESCE(SUM(amount) FILTER (WHERE currency = 'EUR' ), 0) AS eur_income
	FROM transact GROUP BY tariff_id
) 
SELECT 
	t.name AS tariff_name,
	t.stream_limit, cc.number_created, cl.number_last, --лимит, число купленных подписок за 25, число действующих на конец 25
	COALESCE(ap.avg_profiles, 0) AS avg_profiles,
	COALESCE(sf.total_session, 0) AS sessions_2025,
	COALESCE(es.completed_sessions, 0) AS completed_sessions_2025,
	COALESCE(ms.parallel_stream, 0) AS max_parallel_sessions,
	COALESCE(wl.exceeding_limit, 0) AS number_limit_exceeded,
	inc.rub_income,
	inc.usd_income,
	inc.eur_income


	FROM tariff t LEFT JOIN count_created  cc ON cc.tariff_id = t.tariff_id
	LEFT JOIN count_last cl ON cl.tariff_id = t.tariff_id
	LEFT JOIN avg_profile ap ON ap.tariff_id = t.tariff_id
	LEFT JOIN session_for_sub sf ON sf.tariff_id = t.tariff_id
	LEFT JOIN ended_session es ON es.tariff_id = t.tariff_id
	LEFT JOIN max_streams ms ON ms.tariff_id = t.tariff_id
	LEFT JOIN wrong_limit wl ON wl.tariff_id = t.tariff_id
	LEFT JOIN income inc ON inc.tariff_id = t.tariff_id
	ORDER BY number_last DESC, t.tariff_id ASC;






