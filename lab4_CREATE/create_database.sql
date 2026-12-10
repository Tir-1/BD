--enum
CREATE TYPE film_type AS ENUM ('film', 'series');
CREATE TYPE film_status AS ENUM ('released', 'announced', 'cancelled');
CREATE TYPE participation_status AS ENUM ('active', 'finished');
CREATE TYPE desktop_status AS ENUM ('active', 'blocked', 'deleted');
CREATE TYPE acc_status AS ENUM ('active', 'banned', 'deleted');
CREATE TYPE profile_status AS ENUM ('public', 'private');
CREATE TYPE rent_status AS ENUM ('active', 'expired', 'cancelled');
CREATE TYPE session_status AS ENUM ('completed', 'ongoing');
CREATE TYPE transaction_enum AS ENUM ('for_rent', 'payment', 'refund');
CREATE TYPE currency_enum AS ENUM ('RUB', 'USD', 'EUR');
CREATE TYPE subscription_status AS ENUM ('active', 'expired', 'paused');
CREATE TYPE tariff_status AS ENUM ('active', 'old');
CREATE TYPE rightsholder_status AS ENUM ('active', 'unactive');
CREATE TYPE license_status AS ENUM ('valid', 'expired', 'canceled');
CREATE TYPE usage_type AS ENUM ('view', 'for_all');


CREATE TABLE person (
	person_id SERIAL PRIMARY KEY,
	full_name TEXT NOT NULL,
	birth_year DATE,
	description TEXT
);
--фильм = сериал с одним сезоном и серикй
CREATE TABLE production (
    film_id SERIAL PRIMARY KEY,
    name TEXT NOT NULL,
    type film_type,
    release_year SMALLINT,
    age_rating SMALLINT CHECK (age_rating >= 0 AND age_rating <= 21),
    status film_status
);

CREATE TABLE person_participation (
    person_id INT REFERENCES person(person_id) ON DELETE CASCADE,
    film_id INT REFERENCES production(film_id) ON DELETE CASCADE,
    role TEXT,
    start_date DATE,
    end_date DATE,
    status participation_status,
    PRIMARY KEY (person_id, film_id),
    CHECK (end_date IS NULL OR start_date <= end_date)
);

CREATE TABLE seasone (
    season_id SERIAL PRIMARY KEY,
    film_id INT NOT NULL REFERENCES production(film_id) ON DELETE CASCADE,
    season_number SMALLINT NOT NULL,
    name TEXT,
    publication_date DATE,
    UNIQUE (film_id, season_number) 
);

CREATE TABLE episode (
    season_id INT NOT NULL REFERENCES seasone(season_id) ON DELETE CASCADE,
    episode_number SMALLINT NOT null,
    name TEXT,
    duration INTERVAL,
    publication_date DATE,
    PRIMARY KEY (season_id, episode_number)
);

CREATE TABLE territorie (
    country_id SERIAL PRIMARY KEY,
    name TEXT NOT NULL,
    phone_code SMALLINT,
    currency currency_enum
);
CREATE TABLE account (
    user_id SERIAL PRIMARY KEY,
    country_id INT REFERENCES territorie(country_id),
    contact TEXT,
    registration_date DATE NOT NULL,
    status acc_status
);
CREATE TABLE profile(
    profile_id SERIAL PRIMARY KEY,
    user_id INT NOT NULL REFERENCES account(user_id) ON DELETE CASCADE,
    name TEXT,
    age_setting VARCHAR(3),
    registration_date DATE NOT NULL,
    status profile_status
);


CREATE TABLE rightsholder (
    rightsholder_id SERIAL PRIMARY KEY,
    name TEXT NOT NULL,
    bank_details TEXT,
    contact TEXT,
    status rightsholder_status
);

CREATE TABLE license (
    license_id SERIAL PRIMARY KEY,
    rightsholder_id INT NOT NULL REFERENCES rightsholder(rightsholder_id) ON DELETE RESTRICT,
    start_date DATE,
    end_date DATE,
    usage_license usage_type,
    status license_status,
    CHECK (end_date IS NULL OR start_date <= end_date)
);


--episode = NULL, значит лицензия на весь сезон
CREATE TABLE license_links (
	license_link_id SERIAL PRIMARY KEY,
    license_id INT REFERENCES license(license_id) ON DELETE CASCADE,
    season_id INT REFERENCES seasone(season_id) ON DELETE CASCADE,
    role TEXT,
    parameters TEXT,
    license_duration daterange,
    episode SMALLINT, --n
    FOREIGN KEY (season_id, episode) REFERENCES episode(season_id, episode_number) ON DELETE CASCADE
    
);

CREATE TABLE tariff (
    tariff_id SERIAL PRIMARY KEY,
    name TEXT NOT NULL,
    cost NUMERIC(8, 2) CHECK (cost >= 0),
    currency currency_enum,
    start_date DATE,
    end_date DATE,
    status tariff_status,
    stream_limit INTEGER, --n
    CHECK (end_date IS NULL OR start_date <= end_date)
);



CREATE TABLE rental (
    rental_id SERIAL PRIMARY KEY ,
    film_id INT REFERENCES production(film_id) ON DELETE RESTRICT,
    user_id INT NOT NULL REFERENCES account(user_id) ON DELETE CASCADE,
    purchase_date DATE NOT NULL,
    duration_days INTEGER CHECK (duration_days > 0),
    cost NUMERIC(8, 2) CHECK (cost >= 0),
    status rent_status
);

CREATE TABLE subscription (
	sub_id SERIAL PRIMARY KEY, --n
    user_id INT REFERENCES account(user_id) ON DELETE CASCADE,
    tariff_id INT REFERENCES tariff(tariff_id) ON DELETE RESTRICT,
    status subscription_status,
    start_date DATE,
    end_date DATE,
    --PRIMARY KEY (user_id, tariff_id),
    CHECK (end_date IS NULL OR start_date <= end_date)
);

CREATE TABLE device (
    device_id SERIAL PRIMARY KEY,
    user_id INT NOT NULL REFERENCES account(user_id) ON DELETE CASCADE,
    type TEXT,
    platform TEXT,
    registration_date DATE NOT NULL,
    status desktop_status
);

--если платим за подписку, то rental_id будет null
--Если за ренту, то наоборот 
CREATE TABLE transactions (
    transaction_id SERIAL PRIMARY KEY,
    user_id INT NOT NULL REFERENCES account(user_id) ON DELETE CASCADE,
    rental_id INT REFERENCES rental(rental_id) ON DELETE RESTRICT, 
    sub_id INT REFERENCES subscription(sub_id) on delete restrict, --n
    transaction_date TIMESTAMPTZ NOT NULL DEFAULT NOW(), --n
    type transaction_enum,
    currency currency_enum,
    amount NUMERIC(8, 2) CHECK (amount >= 0)
);


CREATE TABLE session (
    session_id SERIAL PRIMARY KEY,
    season_id INT NOT NULL,
    episode_number SMALLINT NOT NULL,
    film_id INT REFERENCES production(film_id) NOT NULL,
    device_id INT REFERENCES device(device_id) ON DELETE CASCADE,
    profile_id INT REFERENCES profile(profile_id) ON DELETE CASCADE,
    start_date TIMESTAMPTZ NOT NULL,
    time_pos INTERVAL,
    status session_status,
    end_date TIMESTAMPTZ, --n
    sub_id INT REFERENCES subscription(sub_id) on delete set null, --n
    rental_id INT REFERENCES rental(rental_id), --n
    FOREIGN KEY (season_id, episode_number) REFERENCES episode(season_id, episode_number) ON DELETE CASCADE
);

--если в эпизоде NULL, то значит это оценка всего произведения
CREATE TABLE rating (
    grade_id SERIAL PRIMARY KEY,
    season_id INT,
    episode_number SMALLINT,
    profile_id INT NOT NULL REFERENCES profile(profile_id),
    film_id INT REFERENCES production(film_id) NOT NULL, --n
    grade NUMERIC(3, 1) CHECK (grade >= 1 AND grade <= 10),
    grade_date TIMESTAMPTZ DEFAULT NOW(),
    comment TEXT,
    FOREIGN KEY (season_id, episode_number) REFERENCES episode(season_id, episode_number) ON DELETE CASCADE
);


CREATE TABLE license_territories (
    license_id INT REFERENCES license(license_id) ON DELETE CASCADE,
    country_id INT REFERENCES territorie(country_id) ON DELETE CASCADE,
    PRIMARY KEY (license_id, country_id)
);