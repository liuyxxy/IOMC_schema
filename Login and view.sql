-- =========================
-- LOGIN TABLE
-- =========================

CREATE TABLE IF NOT EXISTS users (
    id SERIAL PRIMARY KEY,
    username TEXT UNIQUE NOT NULL,
    password TEXT NOT NULL
);

INSERT INTO users (username, password)
VALUES ('admin', '1234')
ON CONFLICT (username) DO NOTHING;


-- =========================
-- ADD MORE ATHLETES
-- =========================

INSERT INTO athlete
(first_name, last_name, nationality, athlete_type)
VALUES
('Noah', 'Williams', 'Australia', 'Professional'),
('Sara', 'Johnson', 'USA', 'Amateur'),
('Liam', 'Brown', 'Canada', 'Professional'),
('Olivia', 'Taylor', 'UK', 'Amateur');


-- =========================
-- ATHLETE SUMMARY QUERY
-- =========================

SELECT 
    a.athlete_id,
    a.first_name,
    a.last_name,
    a.nationality,
    a.athlete_type,

    (
        SELECT COUNT(*)
        FROM trial_participation tp
        JOIN trial t
            ON tp.trial_id = t.trial_id
        WHERE tp.athlete_id = a.athlete_id
        AND t.trial_date > CURRENT_DATE
    ) AS trials_scheduled,

    (
        SELECT COUNT(*)
        FROM trial_participation tp
        JOIN trial t
            ON tp.trial_id = t.trial_id
        WHERE tp.athlete_id = a.athlete_id
        AND t.trial_date <= CURRENT_DATE
    ) AS trials_completed,

    (
        SELECT COUNT(*)
        FROM trial t
        WHERE t.winner_id = a.athlete_id
    ) AS wins,

    (
        SELECT COUNT(*)
        FROM equipment e
        WHERE e.athlete_id = a.athlete_id
        AND LOWER(e.rating) IN ('good', 'very good', 'excellent')
    ) AS eligible_equipment,

    (
        SELECT COALESCE(SUM(s.amount), 0)
        FROM sponsorship s
        WHERE s.athlete_id = a.athlete_id
    ) AS total_sponsorship,

    (
        SELECT TO_CHAR(MAX(t.trial_date), 'DD-MM-YYYY')
        FROM trial_participation tp
        JOIN trial t
            ON tp.trial_id = t.trial_id
        WHERE tp.athlete_id = a.athlete_id
    ) AS last_trial_date

FROM athlete a

ORDER BY 
    a.last_name ASC,
    a.first_name ASC;