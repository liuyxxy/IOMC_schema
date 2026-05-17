SET
	DATESTYLE = 'ISO, DMY';

DROP TABLE IF EXISTS ATHLETE CASCADE;

DROP TABLE IF EXISTS ATHLETE_IMAGES CASCADE;

DROP TABLE IF EXISTS EQUIPMENT CASCADE;

DROP TABLE IF EXISTS TRAVEL_STIPEND CASCADE;

DROP TABLE IF EXISTS MEDICAL_PACKAGE CASCADE;

--DROP TABLE IF EXISTS MEDICAL_PACKAGES CASCADE;

DROP TABLE IF EXISTS TRIALS CASCADE;

DROP TABLE IF EXISTS AMATEUR CASCADE;

DROP TABLE IF EXISTS PROFESSIONAL CASCADE;

DROP TABLE IF EXISTS OFFICIAL CASCADE;

DROP TABLE IF EXISTS PARTICIPATION CASCADE;

DROP TABLE IF EXISTS OVERSEES CASCADE;

DROP TABLE IF EXISTS SPONSORSHIP_PAYMENT CASCADE;

DROP TABLE IF EXISTS PROFESSIONAL_MEDICAL_SELECTION CASCADE;

CREATE TABLE ATHLETE (
	ATHLETE_ID INT PRIMARY KEY,
	USERNAME VARCHAR(100) NOT NULL,
	FIRSTNAME VARCHAR(100) NOT NULL,
	LASTNAME VARCHAR(100) NOT NULL,
	DOB DATE NOT NULL,
	HEIGHT DECIMAL(5, 2),
	WEIGHT DECIMAL(5, 2),
	NATIONALITY VARCHAR(50),
	EMAIL TEXT NOT NULL,
	PASSPORT_NUMBER INT NOT NULL UNIQUE,
	MOBILE_NUMBER INT NOT NULL,
	TSDATE DATE NOT NULL,
	UNIQUE (ATHLETE_ID, TSDATE),
	BIO TEXT
);

-- Multi-valued attribute for Images
CREATE TABLE ATHLETE_IMAGES (
	ATHLETE_ID INT REFERENCES ATHLETE (ATHLETE_ID) ON DELETE CASCADE,
	IMAGE_URL TEXT NOT NULL,
	PRIMARY KEY (ATHLETE_ID, IMAGE_URL)
);

-- Subtypes (Generalization)
CREATE TABLE AMATEUR (
	ATHLETE_ID INT PRIMARY KEY REFERENCES ATHLETE (ATHLETE_ID),
	CLUB_LOCATION VARCHAR (100) NOT NULL,
	TRAINING_CLUB VARCHAR(100) NOT NULL
);

CREATE TABLE PROFESSIONAL (
	ATHLETE_ID INT PRIMARY KEY REFERENCES ATHLETE (ATHLETE_ID)
);

-- Travel Stipend
CREATE TABLE TRAVEL_STIPEND (
	ATHLETE_ID INT UNIQUE REFERENCES ATHLETE (ATHLETE_ID) ON DELETE CASCADE,
	BASE_AMOUNT DECIMAL(10, 2) DEFAULT 0,
	BONUS DECIMAL(10, 2) DEFAULT 0,
	DATE DATE,
	PRIMARY KEY (ATHLETE_ID, DATE)
);

ALTER TABLE ATHLETE
ADD CONSTRAINT TSFK FOREIGN KEY (ATHLETE_ID, TSDATE) REFERENCES TRAVEL_STIPEND (ATHLETE_ID, DATE) DEFERRABLE INITIALLY DEFERRED;

-- Officials and Trials
CREATE TABLE OFFICIAL (
	OFFICIAL_ID INT PRIMARY KEY,
	USERNAME      VARCHAR(50) UNIQUE NOT NULL,   -- ADD THIS
    PASSWORD      VARCHAR(100) NOT NULL,          -- ADD THIS
	NAME VARCHAR(100),
	EMAIL VARCHAR(100) UNIQUE,
	MOBILE VARCHAR(20),
	SPECIALTY VARCHAR(50),
	PERFORMANCE TEXT
);

CREATE TABLE TRIALS (
	TRIAL_ID INT PRIMARY KEY,
	TRIAL_NAME VARCHAR(100) NOT NULL,   -- ADD THIS
	TRIAL_TIME TIME NOT NULL,
	TRIAL_DATE DATE NOT NULL,
	PERFORMANCE_DATA TEXT NOT NULL
);

-- Many-to-Many: Athletes participate in Trials but at most one trials per athlete on any single day
CREATE TABLE PARTICIPATION (
	ATHLETE_ID INT REFERENCES ATHLETE (ATHLETE_ID),
	DATE DATE,
	TRIAL_ID INT,
	STATUS           VARCHAR(20) DEFAULT 'scheduled'   -- ADD THIS ('scheduled' or 'completed')
                     CHECK (STATUS IN ('scheduled', 'completed')),
    IS_WINNER        BOOLEAN DEFAULT FALSE,             -- ADD THIS
    PERFORMANCE_NOTE TEXT,                              -- ADD THIS
	FOREIGN KEY (TRIAL_ID) REFERENCES TRIALS (TRIAL_ID),
	PRIMARY KEY (ATHLETE_ID, TRIAL_ID), -- fix
	UNIQUE (ATHLETE_ID, DATE) -- fix constraint for one trials per athlete on any single day
);

-- Many-to-Many: Officials participate in Trials
CREATE TABLE OVERSEES (
	OFFICIAL_ID INT REFERENCES OFFICIAL (OFFICIAL_ID),
	TRIAL_ID INT REFERENCES TRIALS (TRIAL_ID),
	PRIMARY KEY (OFFICIAL_ID, TRIAL_ID)
);

-- Equipment (No serial number used)
CREATE TABLE EQUIPMENT (
	AID INT REFERENCES ATHLETE ON DELETE CASCADE,
	MANUFACTURER VARCHAR(100),
	CONDITION_STATUS VARCHAR(9) NOT NULL,
	CONSTRAINT CHK_CONDITION_STATUS CHECK (
		CONDITION_STATUS IN ('poor', 'fair', 'good', 'very good', 'excellent')
	),
	NAME VARCHAR(100),
	MODEL VARCHAR(100),
	YEAR DATE,
	PRIMARY KEY (AID, NAME)
);

--SELECT EXTRACT(YEAR FROM year) FROM Equipment;
-- Sponsorships
CREATE TABLE SPONSORSHIP_PAYMENT (
	ATHLETE_ID INT REFERENCES ATHLETE (ATHLETE_ID) ON DELETE CASCADE,
	AMOUNT DECIMAL(10, 2),
	PAYMENT_DATE DATE,
	PAYMENT_TYPE VARCHAR(50) NOT NULL, -- e.g., 'Wire', 'Check', 'Credit'
	PRIMARY KEY (ATHLETE_ID, PAYMENT_DATE)
);

-- Medical Packages
CREATE TABLE MEDICAL_PACKAGE (
	PACKAGE_ID SERIAL PRIMARY KEY,
	PACKAGE_NAME VARCHAR(100),
	DESCRIPTION VARCHAR(100)
);

-- Junction table for Professional Medical Selection
CREATE TABLE PROFESSIONAL_MEDICAL_SELECTION (
	ATHLETE_ID INT REFERENCES PROFESSIONAL (ATHLETE_ID),
	PACKAGE_ID INT REFERENCES MEDICAL_PACKAGE (PACKAGE_ID),
	PRIMARY KEY (ATHLETE_ID, PACKAGE_ID)
);

CREATE OR REPLACE FUNCTION enforce_minimum_medical_package_limits()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    pkg_count INTEGER;
BEGIN
    --------------------------------------------------------------------
    -- AFTER INSERT on Professional: must have at least 1 package
    --------------------------------------------------------------------
        SELECT COUNT(*)
        INTO pkg_count
        FROM Professional_Medical_Selection
        WHERE athlete_id = NEW.athlete_id;

        IF pkg_count < 1 THEN
            RAISE EXCEPTION
                'Professional % must have at least one medical package.',
                NEW.athlete_id;
        END IF;
        RETURN NEW;
END;
$$;

CREATE CONSTRAINT TRIGGER trg_professional_min_package
AFTER INSERT ON Professional
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION enforce_minimum_medical_package_limits();

-- Check constraint to enforce "each professional may have up to 5 medical packages." WE USE STORED PROCEDURES.
DROP FUNCTION IF EXISTS limit_medical_packages() CASCADE;
CREATE OR REPLACE FUNCTION limit_medical_packages()
RETURNS BOOLEAN
LANGUAGE plpgsql AS $$
BEGIN
   IF NOT EXISTS (SELECT athlete_id FROM Professional NATURAL JOIN Professional_Medical_Selection GROUP BY athlete_id HAVING ((COUNT(athlete_id) > 4))) THEN
       PERFORM 'Professional exceeds 5 medical packages.';
           RETURN TRUE;
    ELSE
    RETURN FALSE;
	END IF;
END;
$$;
ALTER TABLE Professional_Medical_Selection ADD CONSTRAINT CHECK_LIMIT_MEDICAL_PACKAGES CHECK(limit_medical_packages());



-- select * from Professional_Medical_Selection;
-- Check constraint to enforce total participation between Athlete and Participates
CREATE
OR REPLACE FUNCTION CHECK_ATHLETE_PARTICIPATION () RETURNS TRIGGER AS $$
BEGIN
    -- Check if the athlete exists in the Participation table
    IF NOT EXISTS (
        SELECT 1 FROM Participation WHERE athlete_id = NEW.athlete_id
    ) THEN
        RAISE EXCEPTION 'Total Participation Violated: Athlete % must be associated with a Trials.', NEW.athlete_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE PLPGSQL;

CREATE CONSTRAINT TRIGGER TRIGGER_CHECK_ATHLETE_PARTICIPATION
AFTER INSERT ON ATHLETE DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
EXECUTE FUNCTION CHECK_ATHLETE_PARTICIPATION ();

-- Check constraint to enforce total participation between Trials and Participates
CREATE
OR REPLACE FUNCTION CHECK_TRIALS_PARTICIPATION () RETURNS TRIGGER AS $$
BEGIN
    -- Check if the athlete exists in the Participation table
    IF NOT EXISTS (
        SELECT 1 FROM Participation WHERE trial_id = NEW.trial_id
    ) THEN
        RAISE EXCEPTION 'Total Participation Violated: A trial % must be associated with athletes.', NEW.trial_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE PLPGSQL;

-- 2. Create a CONSTRAINT TRIGGER
-- This MUST be "AFTER INSERT" and "DEFERRABLE" to allow you to 
-- insert the Athlete and Participation in the same transaction.
CREATE CONSTRAINT TRIGGER TRIGGER_TOTAL_PARTICIPATION_TRIALS
AFTER INSERT ON TRIALS DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
EXECUTE FUNCTION CHECK_TRIALS_PARTICIPATION ();

-- Check constraint to enforce total participation between Trials and Oversees
CREATE
OR REPLACE FUNCTION CHECK_TRIALS_OVERSEES () RETURNS TRIGGER AS $$
BEGIN
    -- Check if the athlete exists in the Participation table
    IF NOT EXISTS (
        SELECT 1 FROM Oversees WHERE trial_id = NEW.trial_id
    ) THEN
        RAISE EXCEPTION 'Total Participation Violated: A trial % must be associated with athletes.', NEW.trial_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE PLPGSQL;

-- 2. Create a CONSTRAINT TRIGGER
-- This MUST be "AFTER INSERT" and "DEFERRABLE" to allow you to 
-- insert the Trials and Oversees in the same transaction.
CREATE CONSTRAINT TRIGGER TRIGGER_TOTAL_PARTICIPATION_TRIALSOVERSEES
AFTER INSERT ON TRIALS DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
EXECUTE FUNCTION CHECK_TRIALS_OVERSEES ();

-- Check constraint to enforce total participation between Officials and Oversees
CREATE
OR REPLACE FUNCTION CHECK_OFFICIALS_OVERSEES () RETURNS TRIGGER AS $$
BEGIN
    -- Check if the athlete exists in the Participation table
    IF NOT EXISTS (
        SELECT 1 FROM Oversees WHERE official_id = NEW.official_id
    ) THEN
        RAISE EXCEPTION 'Total Participation Violated: Every offical % must be associated with a trial.', NEW.official_id;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE PLPGSQL;

-- 2. Create a CONSTRAINT TRIGGER
-- This MUST be "AFTER INSERT" and "DEFERRABLE" to allow you to 
-- insert the Officials and Oversees in the same transaction.
-- Check constraint to enforce total and disjoint constraints on Athele IsA
CREATE CONSTRAINT TRIGGER TRIGGER_TOTAL_PARTICIPATION_OFFICIALSOVERSEES
AFTER INSERT ON OFFICIAL DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
EXECUTE FUNCTION CHECK_OFFICIALS_OVERSEES ();

-- Check constraint to enforce total and disjoint constraints on Athele IsA
CREATE
OR REPLACE FUNCTION CHECK_ATHLETEISA () RETURNS TRIGGER LANGUAGE PLPGSQL AS $$ 
BEGIN 
IF EXISTS (
        SELECT athlete_id FROM Athlete
        EXCEPT
        (SELECT athlete_id FROM Amateur UNION SELECT athlete_id FROM Professional)
    ) THEN 
        RAISE EXCEPTION 'Total Participation Violated: Some athletes are neither Amateur nor Professional';
    END IF;

-- 2. Check for Disjoint Participation (Is an athlete in BOTH?)
    IF EXISTS (
        SELECT athlete_id FROM Amateur
        INTERSECT
        SELECT athlete_id FROM Professional
    ) THEN 
        RAISE EXCEPTION 'Disjoint Participation Violated: An athlete cannot be both Amateur and Professional';
    END IF;
RETURN NEW;
END $$;

-- 2. Create a CONSTRAINT TRIGGER
-- This MUST be "AFTER INSERT" and "DEFERRABLE" to allow you to 
-- insert the Athlete, Amateur, and Professional in the same transaction.
CREATE CONSTRAINT TRIGGER TOTAL_DISJOINT_PARTICIPATION_ISA
AFTER INSERT ON ATHLETE DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
EXECUTE FUNCTION CHECK_ATHLETEISA ();

-- 2. Create a CONSTRAINT TRIGGER
-- This MUST be "AFTER INSERT" and "DEFERRABLE" to allow you to 
-- insert the Athlete, Amateur, and Professional in the same transaction.
CREATE CONSTRAINT TRIGGER TOTAL_DISJOINT_PARTICIPATION_ISA
AFTER INSERT ON AMATEUR DEFERRABLE INITIALLY DEFERRED FOR EACH ROW
EXECUTE FUNCTION CHECK_ATHLETEISA ();

CREATE OR REPLACE PROCEDURE AddTrialParticipation(
    p_athlete_username VARCHAR,
    p_trial_name       VARCHAR,
    p_trial_date       DATE,
    p_official_username VARCHAR
)
LANGUAGE plpgsql AS $$
DECLARE
    v_athlete_id  INT;
    v_official_id INT;
    v_trial_id    INT;
BEGIN
    -- Look up athlete by username (case insensitive)
    SELECT ATHLETE_ID INTO v_athlete_id
    FROM ATHLETE WHERE LOWER(USERNAME) = LOWER(p_athlete_username);
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Athlete % not found', p_athlete_username;
    END IF;

    -- Look up official by username (case insensitive)
    SELECT OFFICIAL_ID INTO v_official_id
    FROM OFFICIAL WHERE LOWER(USERNAME) = LOWER(p_official_username);
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Official % not found', p_official_username;
    END IF;

    -- Enforce one event per day per athlete
    IF EXISTS (
        SELECT 1 FROM PARTICIPATION
        WHERE ATHLETE_ID = v_athlete_id AND DATE = p_trial_date
    ) THEN
        RAISE EXCEPTION 'Athlete already has a trial on %', p_trial_date;
    END IF;

    -- Check if trial event exists for that date, create if not
    SELECT TRIAL_ID INTO v_trial_id
    FROM TRIALS WHERE LOWER(TRIAL_NAME) = LOWER(p_trial_name) AND TRIAL_DATE = p_trial_date;

    IF NOT FOUND THEN
        INSERT INTO TRIALS (TRIAL_ID, TRIAL_NAME, TRIAL_DATE, TRIAL_TIME, PERFORMANCE_DATA)
        VALUES (
            COALESCE((SELECT MAX(TRIAL_ID) FROM TRIALS), 0) + 1,
            p_trial_name, p_trial_date, '00:00:00', ''
        )
        RETURNING TRIAL_ID INTO v_trial_id;
    END IF;

    -- Enforce one participation per trial per athlete
    IF EXISTS (
        SELECT 1 FROM PARTICIPATION
        WHERE ATHLETE_ID = v_athlete_id AND TRIAL_ID = v_trial_id
    ) THEN
        RAISE EXCEPTION 'Athlete is already registered for this trial';
    END IF;

    -- Insert the participation
    INSERT INTO PARTICIPATION (ATHLETE_ID, TRIAL_ID, DATE, STATUS, IS_WINNER, PERFORMANCE_NOTE, OFFICIAL_ID)
    VALUES (v_athlete_id, v_trial_id, p_trial_date, 'scheduled', FALSE, NULL, v_official_id);

END;
$$;

CREATE OR REPLACE PROCEDURE UpdateTrialParticipation(
    p_trial_id          INT,
    p_athlete_username  VARCHAR,
    p_is_winner         BOOLEAN,
    p_official_username VARCHAR,
    p_performance_note  TEXT
)
LANGUAGE plpgsql AS $$
DECLARE
    v_athlete_id  INT;
    v_official_id INT;
BEGIN
    -- Look up athlete
    SELECT ATHLETE_ID INTO v_athlete_id
    FROM ATHLETE WHERE LOWER(USERNAME) = LOWER(p_athlete_username);
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Athlete % not found', p_athlete_username;
    END IF;

    -- Look up official
    SELECT OFFICIAL_ID INTO v_official_id
    FROM OFFICIAL WHERE LOWER(USERNAME) = LOWER(p_official_username);
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Official % not found', p_official_username;
    END IF;

    -- Enforce trial date cannot be in the future
    IF (SELECT TRIAL_DATE FROM TRIALS WHERE TRIAL_ID = p_trial_id) > CURRENT_DATE THEN
        RAISE EXCEPTION 'Cannot record result for a future trial';
    END IF;

    -- Enforce single winner per trial
    IF p_is_winner = TRUE AND EXISTS (
        SELECT 1 FROM PARTICIPATION
        WHERE TRIAL_ID = p_trial_id AND IS_WINNER = TRUE
        AND ATHLETE_ID != v_athlete_id
    ) THEN
        RAISE EXCEPTION 'Trial % already has a winner', p_trial_id;
    END IF;

    -- Update the participation
    UPDATE PARTICIPATION
    SET IS_WINNER        = p_is_winner,
        OFFICIAL_ID      = v_official_id,
        PERFORMANCE_NOTE = p_performance_note,
        STATUS           = 'completed'
    WHERE TRIAL_ID = p_trial_id AND ATHLETE_ID = v_athlete_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Participation record not found for this athlete and trial';
    END IF;

END;
$$;

-- ============================================
-- FIND TRIALS
-- ============================================

CREATE OR REPLACE FUNCTION FindTrials(
    p_keyword           VARCHAR,
    p_search_by_username BOOLEAN DEFAULT FALSE
)
RETURNS TABLE (
    trial_id          INT,
    trial_name        VARCHAR,
    trial_date        TEXT,
    athlete           TEXT,
    is_winner         TEXT,
    official          TEXT,
    performance_note  TEXT
)
LANGUAGE plpgsql AS $$
DECLARE
    v_search_term VARCHAR;
BEGIN
    IF p_search_by_username THEN
        -- Search by athlete username only, order by trial_id
        RETURN QUERY
        SELECT 
            t.TRIAL_ID,
            t.TRIAL_NAME::VARCHAR,
            TO_CHAR(t.TRIAL_DATE, 'DD-MM-YYYY')::TEXT,
            (a.FIRSTNAME || ' ' || a.LASTNAME)::TEXT,
            CASE WHEN p.IS_WINNER = TRUE THEN 'Yes'::TEXT ELSE 'No'::TEXT END,
            COALESCE(o.NAME, 'N/A')::TEXT,
            COALESCE(p.PERFORMANCE_NOTE, 'N/A')::TEXT
        FROM TRIALS t
        JOIN PARTICIPATION p ON t.TRIAL_ID = p.TRIAL_ID
        JOIN ATHLETE a ON p.ATHLETE_ID = a.ATHLETE_ID
        LEFT JOIN OVERSEES ov ON t.TRIAL_ID = ov.TRIAL_ID
        LEFT JOIN OFFICIAL o ON ov.OFFICIAL_ID = o.OFFICIAL_ID
        WHERE LOWER(a.USERNAME) = LOWER(p_keyword)
        ORDER BY t.TRIAL_ID;

    ELSE
        -- General search across multiple fields
        v_search_term := '%' || LOWER(p_keyword) || '%';

        RETURN QUERY
        SELECT 
            t.TRIAL_ID,
            t.TRIAL_NAME::VARCHAR,
            TO_CHAR(t.TRIAL_DATE, 'DD-MM-YYYY')::TEXT,
            (a.FIRSTNAME || ' ' || a.LASTNAME)::TEXT,
            CASE WHEN p.IS_WINNER = TRUE THEN 'Yes'::TEXT ELSE 'No'::TEXT END,
            COALESCE(o.NAME, 'N/A')::TEXT,
            COALESCE(p.PERFORMANCE_NOTE, 'N/A')::TEXT
        FROM TRIALS t
        JOIN PARTICIPATION p ON t.TRIAL_ID = p.TRIAL_ID
        JOIN ATHLETE a ON p.ATHLETE_ID = a.ATHLETE_ID
        LEFT JOIN OVERSEES ov ON t.TRIAL_ID = ov.TRIAL_ID
        LEFT JOIN OFFICIAL o ON ov.OFFICIAL_ID = o.OFFICIAL_ID
        WHERE (
            LOWER(a.FIRSTNAME || ' ' || a.LASTNAME) LIKE v_search_term
            OR LOWER(COALESCE(o.NAME, '')) LIKE v_search_term
            OR LOWER(t.TRIAL_NAME) LIKE v_search_term
            OR TO_CHAR(t.TRIAL_DATE, 'DD-MM-YYYY') LIKE v_search_term
            OR LOWER(COALESCE(p.PERFORMANCE_NOTE, '')) LIKE v_search_term
        )
        AND NOT (
            p.STATUS = 'completed' 
            AND t.TRIAL_DATE < CURRENT_DATE - INTERVAL '3 years'
        )
        ORDER BY 
            CASE WHEN t.TRIAL_DATE >= CURRENT_DATE THEN 0 ELSE 1 END,
            t.TRIAL_DATE ASC,
            t.TRIAL_NAME ASC;
    END IF;
END;
$$;

-- ============================ -- 1. ATHLETES -- ============================ 
BEGIN;

INSERT INTO
	ATHLETE (
		ATHLETE_ID,
		USERNAME,
		FIRSTNAME,
		LASTNAME,
		DOB,
		HEIGHT,
		WEIGHT,
		NATIONALITY,
		EMAIL,
		PASSPORT_NUMBER,
		MOBILE_NUMBER,
		TSDATE,
		BIO
	)
VALUES
	(
		1,
		'AR',
		'Alice',
		'Runner',
		'1998-04-12',
		170.00,
		60.00,
		'Australia',
		'alice@example.com',
		10001,
		410000001,
		'2024-01-01',
		'Sprinter'
	),
	(
		2,
		'BS',
		'Bob',
		'Swimmer',
		'1995-09-20',
		185.00,
		78.00,
		'USA',
		'bob@example.com',
		10002,
		410000002,
		'2024-01-01',
		'Freestyle swimmer'
	),
	(
		3,
		'CB',
		'Carlos',
		'Boxer',
		'1992-02-10',
		178.00,
		82.00,
		'Spain',
		'carlos@example.com',
		10003,
		410000003,
		'2024-01-01',
		'Lightweight boxer'
	);

-- ============================ -- 2. TRAVEL STIPENDS (must match tsdate) -- ============================ 
INSERT INTO
	TRAVEL_STIPEND (ATHLETE_ID, BASE_AMOUNT, BONUS, DATE)
VALUES
	(1, 500, 50, '2024-01-01'),
	(2, 600, 75, '2024-01-01'),
	(3, 550, 60, '2024-01-01');

-- ============================ -- 3. ATHLETE SUBTYPES (total + disjoint) -- ============================ 
INSERT INTO
	AMATEUR (ATHLETE_ID, TRAINING_CLUB, CLUB_LOCATION)
VALUES
	(1, 'Sydney Track Club', 'SYDNEY');

INSERT INTO
	PROFESSIONAL (ATHLETE_ID)
VALUES
	(2),
	(3);
INSERT INTO TRIALS (TRIAL_ID, TRIAL_NAME, TRIAL_DATE, TRIAL_TIME, PERFORMANCE_DATA)
VALUES
    (10, '100m Sprint', '2024-02-01', '10:15:00', '100m sprint'),
    (11, 'Swimming 200m Heat',  '2024-02-03', '12:15:00', 'Swimming 200m'),
    (12, 'Boxing Qualifier',    '2024-02-02', '14:15:00', 'Boxing qualifier');

INSERT INTO OFFICIAL (OFFICIAL_ID, USERNAME, PASSWORD, NAME, EMAIL, MOBILE, SPECIALTY, PERFORMANCE)
VALUES
    (100, 'ref1', 'pass1', 'Ref One',   'ref1@example.com', '0400000001', 'Track',    'Excellent'),
    (101, 'ref2', 'pass2', 'Ref Two',   'ref2@example.com', '0400000002', 'Swimming', 'Very Good'),
    (102, 'ref3', 'pass3', 'Ref Three', 'ref3@example.com', '0400000003', 'Boxing',   'Fair');

INSERT INTO
	OVERSEES (OFFICIAL_ID, TRIAL_ID)
VALUES
	(100, 10),
	(101, 11),
	(102, 12);

INSERT INTO PARTICIPATION (ATHLETE_ID, TRIAL_ID, DATE, STATUS, IS_WINNER, PERFORMANCE_NOTE)
VALUES
    (1, 10, '2024-02-01', 'completed', TRUE,  'Strong finish'),
    (2, 11, '2024-02-03', 'completed', TRUE,  'Excellent endurance'),
    (3, 12, '2024-02-02', 'completed', FALSE, NULL);
--END;

--BEGIN;

-- ============================ -- 8. MEDICAL PACKAGES -- ============================ 
INSERT INTO MEDICAL_PACKAGE (PACKAGE_ID, PACKAGE_NAME, DESCRIPTION) VALUES
    (1, 'Basic Physio', 'Initial assessment and foundational mobility exercises for injury recovery.'),
    (2, 'Advanced Rehab', 'Post-operative recovery focused on intensive muscle strengthening and joint stability.'),
    (3, 'Nutrition Plan', 'Customized dietary guidance tailored to metabolic health and fitness goals.'),
    (4, 'Strength Program', 'Resistance training protocols designed to increase bone density and lean mass.'),
    (5, 'Cardio Program', 'Endurance-based routines focused on heart health and respiratory efficiency.'),
    (6, 'Intermediate', 'A balanced transition program combining mobility, strength, and aerobic conditioning.');

-- ============================ -- 9. PROFESSIONAL MEDICAL SELECTION -- (each professional must have 1–5 packages) -- ============================ I
INSERT INTO
	PROFESSIONAL_MEDICAL_SELECTION (ATHLETE_ID, PACKAGE_ID)
VALUES
	(2, 1),
	(2, 2),
	(3, 1),
	(3, 3),
	(3, 4);

-- ============================ -- 10. ATHLETE IMAGES (optional but valid) -- ============================ 
INSERT INTO
	ATHLETE_IMAGES (ATHLETE_ID, IMAGE_URL)
VALUES
	(1, 'http://example.com/alice1.jpg'),
	(2, 'http://example.com/bob1.jpg'),
	(3, 'http://example.com/carlos1.jpg');

-- ============================ -- 11. EQUIPMENT (optional but valid) -- ============================ 
INSERT INTO
	EQUIPMENT (
		AID,
		MANUFACTURER,
		CONDITION_STATUS,
		NAME,
		MODEL,
		YEAR
	)
VALUES
	(
		1,
		'Nike',
		'good',
		'Running Shoes',
		'ZoomX',
		'2023-01-01'
	),
	(
		2,
		'Speedo',
		'excellent',
		'Swim Goggles',
		'AquaPro',
		'2022-01-01'
	),
	(
		3,
		'Everlast',
		'very good',
		'Gloves',
		'Elite',
		'2021-01-01'
	);

-- ============================ -- 12. SPONSORSHIP PAYMENTS (optional but valid) -- ============================ 
INSERT INTO
	SPONSORSHIP_PAYMENT (ATHLETE_ID, AMOUNT, PAYMENT_DATE, PAYMENT_TYPE)
VALUES
	(1, 2000, '2024-03-01', 'Wire'),
	(2, 2500, '2024-03-01', 'Credit'),
	(3, 1800, '2024-03-01', 'Check');

END;

-- AI INSERT STATEMENTS FOR TESTING --

BEGIN;

-- ============================ 
-- NEW ATHLETES (4–9)
-- ============================
INSERT INTO ATHLETE (ATHLETE_ID, USERNAME, FIRSTNAME, LASTNAME, DOB, HEIGHT, WEIGHT, NATIONALITY, EMAIL, PASSPORT_NUMBER, MOBILE_NUMBER, TSDATE, BIO)
VALUES
    (4, 'DJ',  'Diana',   'Jumper',   '2000-06-15', 168.00, 58.00, 'Kenya',     'diana@example.com',   10004, 410000004, '2024-01-15', 'Long jumper'),
    (5, 'ET',  'Ethan',   'Thrower',  '1997-11-03', 190.00, 95.00, 'Germany',   'ethan@example.com',   10005, 410000005, '2024-01-15', 'Shot put specialist'),
    (6, 'FM',  'Fiona',   'Marathoner','1993-03-22', 162.00, 52.00, 'Ethiopia',  'fiona@example.com',   10006, 410000006, '2024-01-15', 'Marathon runner'),
    (7, 'GC',  'George',  'Cyclist',  '2001-08-09', 175.00, 70.00, 'France',    'george@example.com',  10007, 410000007, '2024-01-15', 'Road cyclist'),
    (8, 'HK',  'Hannah',  'Kayaker',  '1999-01-27', 165.00, 63.00, 'Norway',    'hannah@example.com',  10008, 410000008, '2024-01-15', 'Sprint kayaker'),
    (9, 'IW',  'Ivan',    'Wrestler', '1996-07-14', 182.00, 88.00, 'Russia',    'ivan@example.com',    10009, 410000009, '2024-01-15', 'Greco-Roman wrestler');

-- Travel stipends for new athletes (must match TSDATE)
INSERT INTO TRAVEL_STIPEND (ATHLETE_ID, BASE_AMOUNT, BONUS, DATE)
VALUES
    (4, 480, 40, '2024-01-15'),
    (5, 620, 80, '2024-01-15'),
    (6, 510, 55, '2024-01-15'),
    (7, 530, 65, '2024-01-15'),
    (8, 490, 45, '2024-01-15'),
    (9, 570, 70, '2024-01-15');

-- Subtypes: athletes 4, 6, 8 are Amateur; 5, 7, 9 are Professional
INSERT INTO AMATEUR (ATHLETE_ID, TRAINING_CLUB, CLUB_LOCATION)
VALUES
    (4, 'Nairobi Athletics Club', 'Nairobi'),
    (6, 'Addis Road Runners',     'Addis Ababa'),
    (8, 'Oslo Paddle Club',       'Oslo');

INSERT INTO PROFESSIONAL (ATHLETE_ID)
VALUES (5), (7), (9);

-- ============================ 
-- NEW TRIALS (20–25)
-- ============================
-- Trial 20: multi-athlete sprint heat (athletes 1, 4, 6 — all on 2024-03-10)
-- Trial 21: multi-athlete field event (athletes 5, 7    — 2024-03-11)
-- Trial 22: co-overseen aquatics heat (athlete 2, 8     — 2024-03-12)
-- Trial 23: solo trial for athlete 9                     — 2024-03-10
-- Trial 24: large multi-athlete event (3,5,7,9          — 2024-03-13)
-- Trial 25: all-official showcase (athlete 6             — 2024-03-14)
INSERT INTO TRIALS (TRIAL_ID, TRIAL_NAME, TRIAL_DATE, TRIAL_TIME, PERFORMANCE_DATA)
VALUES
    (20, '400m Sprint Heat',        '2024-03-10', '09:00:00', '400m sprint preliminary round'),
    (21, 'Field Events Day',        '2024-03-11', '11:00:00', 'Shot put and discus combined'),
    (22, 'Aquatics Qualifier',      '2024-03-12', '08:30:00', 'Mixed aquatic disciplines'),
    (23, 'Wrestling Qualifier',     '2024-03-10', '15:00:00', 'Greco-Roman qualifying bout'),
    (24, 'Multi-Sport Invitational','2024-03-13', '10:00:00', 'Cross-discipline invitational'),
    (25, 'Elite Showcase',          '2024-03-14', '13:00:00', 'Invitation-only elite event');

-- ============================ 
-- NEW OFFICIALS (103–106)
-- ============================
INSERT INTO OFFICIAL (OFFICIAL_ID, USERNAME, PASSWORD, NAME, EMAIL, MOBILE, SPECIALTY, PERFORMANCE)
VALUES
    (103, 'ref4', 'pass4', 'Ref Four', 'ref4@example.com', '0400000004', 'Field',     'Excellent'),
    (104, 'ref5', 'pass5', 'Ref Five', 'ref5@example.com', '0400000005', 'Aquatics',  'Good'),
    (105, 'ref6', 'pass6', 'Ref Six',  'ref6@example.com', '0400000006', 'Cycling',   'Very Good'),
    (106, 'ref7', 'pass7', 'Ref Seven','ref7@example.com', '0400000007', 'Wrestling', 'Excellent');

-- ============================ 
-- OVERSEES — multiple officials per trial
-- ============================
-- Trial 20 overseen by ref1 + ref4 (track specialists)
-- Trial 21 overseen by ref3 + ref4 + ref5
-- Trial 22 overseen by ref2 + ref4 + ref5 (aquatics + field mix)
-- Trial 23 overseen by ref6 + ref7
-- Trial 24 overseen by all new officials (103–106)
-- Trial 25 overseen by ref1 + ref2 + ref3 + ref4 + ref5 + ref6 + ref7
INSERT INTO OVERSEES (OFFICIAL_ID, TRIAL_ID)
VALUES
    -- Trial 20: two officials
    (100, 20), (103, 20),
    -- Trial 21: three officials
    (102, 21), (103, 21), (104, 21),
    -- Trial 22: three officials
    (101, 22), (104, 22), (105, 22),
    -- Trial 23: two officials
    (105, 23), (106, 23),
    -- Trial 24: four officials
    (103, 24), (104, 24), (105, 24), (106, 24),
    -- Trial 25: five officials
    (100, 25), (101, 25), (102, 25), (103, 25), (106, 25);

-- ============================ 
-- PARTICIPATION — multiple athletes per trial
-- ============================
-- Note: UNIQUE(ATHLETE_ID, DATE) means each athlete only once per calendar day.
-- Athletes assigned to days they aren't already booked.
INSERT INTO PARTICIPATION (ATHLETE_ID, TRIAL_ID, DATE, STATUS, IS_WINNER, PERFORMANCE_NOTE)
VALUES
    -- Trial 20 (2024-03-10): athletes 1, 4, 6
    (1, 20, '2024-03-10', 'completed', TRUE,  'Personal best — dominated the bend'),
    (4, 20, '2024-03-10', 'completed', FALSE, 'Strong start, faded in final 100m'),
    (6, 20, '2024-03-10', 'completed', FALSE, 'Consistent pace, narrowly missed podium'),

    -- Trial 21 (2024-03-11): athletes 5, 7
    (5, 21, '2024-03-11', 'scheduled', FALSE,  'Record throw in shot put'),
    (7, 21, '2024-03-11', 'scheduled', FALSE, 'Solid discus performance'),

    -- Trial 22 (2024-03-12): athletes 2, 8
    (2, 22, '2024-03-12', 'scheduled', FALSE,  'First in butterfly leg'),
    (8, 22, '2024-03-12', 'scheduled', FALSE, 'Kayak sprint segment strong'),

    -- Trial 23 (2024-03-10): athlete 9 (different trial same day as 1/4/6 — allowed, different athlete)
    (9, 23, '2024-03-10', 'completed', TRUE,  'Dominant pin in second round'),

    -- Trial 24 (2024-03-13): athletes 3, 5, 7, 9
    (3, 24, '2024-03-13', 'completed', FALSE, 'Competed outside primary discipline'),
    (5, 24, '2024-03-13', 'completed', FALSE, 'Second attempt disqualified'),
    (7, 24, '2024-03-13', 'completed', TRUE,  'Cycling leg won the invitational'),
    (9, 24, '2024-03-13', 'completed', FALSE, 'Strong but outpointed'),

    -- Trial 25 (2024-03-14): athlete 6
    (6, 25, '2024-03-14', 'completed', TRUE,  'Showcase winner — flawless run');

-- ============================ 
-- MEDICAL PACKAGES for new professionals (5, 7, 9)
-- Each must have 1–5 packages
-- ============================
INSERT INTO PROFESSIONAL_MEDICAL_SELECTION (ATHLETE_ID, PACKAGE_ID)
VALUES
    (5, 2), (5, 4), (5, 5),         -- Ethan: 3 packages
    (7, 1), (7, 3), (7, 5), (7, 6), -- George: 4 packages
    (9, 1), (9, 2);                  -- Ivan: 2 packages

-- ============================ 
-- ATHLETE IMAGES
-- ============================
INSERT INTO ATHLETE_IMAGES (ATHLETE_ID, IMAGE_URL)
VALUES
    (4, 'http://example.com/diana1.jpg'),
    (5, 'http://example.com/ethan1.jpg'),
    (6, 'http://example.com/fiona1.jpg'),
    (7, 'http://example.com/george1.jpg'),
    (8, 'http://example.com/hannah1.jpg'),
    (9, 'http://example.com/ivan1.jpg');

-- ============================ 
-- EQUIPMENT
-- ============================
INSERT INTO EQUIPMENT (AID, MANUFACTURER, CONDITION_STATUS, NAME, MODEL, YEAR)
VALUES
    (4, 'Adidas',      'excellent', 'Jumping Spikes',  'Adizero',    '2023-01-01'),
    (5, 'Nike',        'good',      'Shot Put Glove',  'PowerGrip',  '2022-01-01'),
    (6, 'Asics',       'very good', 'Marathon Shoes',  'Gel-Nimbus', '2023-01-01'),
    (7, 'Trek',        'excellent', 'Road Bike',       'Madone SL',  '2023-01-01'),
    (8, 'Prijon',      'fair',      'Kayak Paddle',    'Capri',      '2021-01-01'),
    (9, 'Brute Force', 'good',      'Wrestling Shoes', 'Takedown',   '2022-01-01');

-- ============================ 
-- SPONSORSHIP PAYMENTS
-- ============================
INSERT INTO SPONSORSHIP_PAYMENT (ATHLETE_ID, AMOUNT, PAYMENT_DATE, PAYMENT_TYPE)
VALUES
    (4, 1500, '2024-04-01', 'Wire'),
    (5, 3000, '2024-04-01', 'Credit'),
    (6, 1200, '2024-04-01', 'Check'),
    (7, 2800, '2024-04-01', 'Wire'),
    (8, 1600, '2024-04-01', 'Credit'),
    (9, 2200, '2024-04-01', 'Check');

END;

-- 1. BREAK IsA TOTAL PARTICIPATION -- Athlete inserted but NOT added to Amateur or Professional ------------------------------------------------------------ 
BEGIN;

INSERT INTO
	ATHLETE (
		ATHLETE_ID,
		USERNAME,
		FIRSTNAME,
		LASTNAME,
		DOB,
		HEIGHT,
		WEIGHT,
		NATIONALITY,
		EMAIL,
		PASSPORT_NUMBER,
		MOBILE_NUMBER,
		TSDATE,
		BIO
	)
VALUES
	(
		50,
		'no user',
		'IsA',
		'Breaker',
		'2000-01-01',
		180.00,
		70.00,
		'Nowhere',
		'isa.breaker@email.com',
		99999,
		5550100,
		'2024-01-01',
		'TBA'
	);

INSERT INTO
	TRAVEL_STIPEND (ATHLETE_ID, BASE_AMOUNT, BONUS, DATE)
VALUES
	(50, 100, 10, '2024-01-01');

--total_disjoint_participation_isa: Athlete must appear in Amateur or Professional ------------------------------------------------------------ ------------------------------------------------------------ 
END;

-- 2. BREAK PROFESSIONAL MEDICAL PACKAGE LIMIT (>5) ------------------------------------------------------------ 
-- Ensure athlete 2 is a Professional 
BEGIN;
INSERT INTO
	PROFESSIONAL (ATHLETE_ID)
VALUES (2) ON CONFLICT DO NOTHING;
select * from PROFESSIONAL_MEDICAL_SELECTION;
-- Insert 6 packages → violates limit of 5 
INSERT INTO
	 PROFESSIONAL_MEDICAL_SELECTION(ATHLETE_ID, PACKAGE_ID)
VALUES
	(2, 3),
	(2, 4),
	(2, 5),
	(2, 6);
END;
-- This one triggers the violation -- EXPECTED ERROR: -- ERROR: limit of medical packages Violated. ------------------------------------------------------------ ------------------------------------------------------------ 

-- 3. BREAK ATHLETE PARTICIPATION (Athlete with no Participation) ------------------------------------------------------------
BEGIN;
INSERT INTO
	ATHLETE (
		ATHLETE_ID,
		USERNAME,
		FIRSTNAME,
		LASTNAME,
		DOB,
		HEIGHT,
		WEIGHT,
		NATIONALITY,
		EMAIL,
		PASSPORT_NUMBER,
		MOBILE_NUMBER,
		TSDATE,
		BIO
	)
VALUES
	(
		60,
		'nopart',
		'No Participation',
		'Athlete',
		'1999-05-05',
		175,
		65,
		'UK',
		'none@example.com',
		0,
		0,
		'2024-01-01',
		'Will fail'
	);

INSERT INTO
	TRAVEL_STIPEND (ATHLETE_ID, BASE_AMOUNT, BONUS, DATE)
VALUES
	(60, 100, 10, '2024-01-01');

--------------------- ------------------------------------------------------------ 
END;

BEGIN;

INSERT INTO
	ATHLETE (
		ATHLETE_ID,
		USERNAME,
		FIRSTNAME,
		LASTNAME,
		DOB,
		HEIGHT,
		WEIGHT,
		NATIONALITY,
		EMAIL,
		PASSPORT_NUMBER,
		MOBILE_NUMBER,
		TSDATE,
		BIO
	)
VALUES
	(
		60,
		'nopart',
		'No Participation',
		'Athlete',
		'1999-05-05',
		175,
		65,
		'UK',
		'none@example.com',
		0,
		0,
		'2024-01-01',
		'Will fail'
	);

INSERT INTO
	TRAVEL_STIPEND (ATHLETE_ID, BASE_AMOUNT, BONUS, DATE)
VALUES
	(60, 100, 10, '2024-01-01');

--total_disjoint_participation_isa: Athlete must appear in Amateur or Professional ------------------------------------------------------------ ------------------------------------------------------------ 
INSERT INTO
	AMATEUR (ATHLETE_ID, TRAINING_CLUB, CLUB_LOCATION)
VALUES
	(60, 'London Club', 'London');

-- EXPECTED ERROR: -- ERROR: Total Participation Violated: Athlete 60 must be associated with a Trial. ------------------------------------------------------------ ------------------------------------------------------------ 
INSERT INTO
	PARTICIPATION (ATHLETE_ID, TRIAL_ID, DATE)
VALUES
	(61, 10, '2024-02-01');

END;

-- EXPECTED ERROR: -- ERROR: Total Participation Violated: Athlete 60 must be associated with a Trial. ------------------------------------------------------------ ------------------------------------------------------------ 
-- 4. BREAK TRIAL PARTICIPATION (Trial with no Athletes) ------------------------------------------------------------ 
INSERT INTO 
	TRIALS (
		TRIAL_ID, 
		TRIAL_NAME, 
		TRIAL_DATE, 
		TRIAL_TIME, 
		PERFORMANCE_DATA
		)
VALUES 
	(99, 'Empty Trial', '2024-01-01', '15:00', 'Empty trial');

-- EXPECTED ERROR (after transaction ends): -- ERROR: Total Participation Violated: A trial 99 must be associated with athletes. ------------------------------------------------------------ ------------------------------------------------------------ 
-- 5. BREAK TRIAL–OFFICIAL PARTICIPATION (Trial with no Officials) ------------------------------------------------------------ 

INSERT INTO 
	TRIALS (
		TRIAL_ID, 
		TRIAL_NAME, 
		TRIAL_DATE, 
		TRIAL_TIME, 
		PERFORMANCE_DATA
	)
VALUES 
	(98, 'No Officials Trial', '2024-01-01', '16:00', 'No officials');

-- EXPECTED ERROR (after transaction ends): -- ERROR: Total Participation Violated: A trial 98 must be associated with athletes. -- (Your trigger message incorrectly says "athletes" even though it's checking officials.) ------------------------------------------------------------ ------------------------------------------------------------ 
-- 6. BREAK OFFICIALS TOTAL PARTICIPATION (Official with no Oversees) ------------------------------------------------------------ 

INSERT INTO
	OFFICIAL (
		OFFICIAL_ID,
		USERNAME,
		PASSWORD,
		NAME,
		EMAIL,
		MOBILE,
		SPECIALTY,
		PERFORMANCE
	)
VALUES
	(
		500,
		'lonelyref',
		'123',
		'Lonely Ref',
		'lonely@example.com',
		'0400000999',
		'None',
		'OK'
	);

-- EXPECTED ERROR (after transaction ends): -- ERROR: Total Participation Violated: A trial 500 must be associated with athletes. 
------------------------------------------------------------ ------------------------------------------------------------ 
-- 7. BREAK EQUIPMENT CHECK CONSTRAINT ------------------------------------------------------------ 

INSERT INTO
	EQUIPMENT (
		AID,
		MANUFACTURER,
		CONDITION_STATUS,
		NAME,
		MODEL,
		YEAR
	)
VALUES
	(
		1,
		'BadBrand',
		'terrible',
		'Broken Gear',
		'X1',
		'2020-01-01'
	);

-- EXPECTED ERROR: -- ERROR: new row for relation "equipment" violates check constraint "chk_condition_status" ------------------------------------------------------------ ------------------------------------------------------------ 
-- 8. BREAK TRAVEL STIPEND FK (tsdate mismatch) ------------------------------------------------------------ 

INSERT INTO
	ATHLETE (
		ATHLETE_ID,
		USERNAME,
		FIRSTNAME,
		LASTNAME,
		DOB,
		HEIGHT,
		WEIGHT,
		NATIONALITY,
		EMAIL,
		PASSPORT_NUMBER,
		MOBILE_NUMBER,
		TSDATE,
		BIO
	)
VALUES
	(
		70,
		'tsmismatch',
		'TS',
		'Mismatch',
		'1990-01-01',
		180,
		80,
		'USA',
		'none@example.com',
		0,
		0,
		'2024-02-01',
		'Will fail'
	);

INSERT INTO
	TRAVEL_STIPEND (ATHLETE_ID, BASE_AMOUNT, BONUS, DATE)
VALUES
	(70, 300, 30, '2024-01-01');

-- EXPECTED ERROR: -- ERROR: insert or update on table "athlete" violates foreign key constraint "tsfk" 

------------------------------------------------------------ ------------------------------------------------------------ 
-- 9. BREAK PARTICIPATION PRIMARY KEY (duplicate key) ------------------------------------------------------------ 

INSERT INTO 
	PARTICIPATION (ATHLETE_ID, TRIAL_ID, DATE, STATUS, IS_WINNER, PERFORMANCE_NOTE)
VALUES 
	(1, 10, '2024-02-01', 'completed', FALSE, NULL);

-- Duplicate PK if already exists -- EXPECTED ERROR: -- ERROR: duplicate key value violates unique constraint "participation_pkey"