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
    PERFORMANCE_NOTE TEXT DEFAULT NULL,                 -- ADD THIS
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

-- FIND TRIALS
CREATE OR REPLACE FUNCTION FindTrials(
    p_keyword           VARCHAR,
    p_search_by_username BOOLEAN DEFAULT FALSE
)
RETURNS TABLE (
    trial_id           INT,
    trial_name         VARCHAR,
    trial_date         TEXT,
    athlete            TEXT,
    athlete_username   VARCHAR,
    is_winner          TEXT,
    official           TEXT,
    official_username  VARCHAR,
    performance_note   TEXT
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
			a.USERNAME::VARCHAR,
			CASE WHEN p.IS_WINNER THEN 'Yes' ELSE 'No' END,
			COALESCE(o.NAME, 'N/A')::TEXT,
			COALESCE(o.USERNAME, 'N/A')::VARCHAR,
			COALESCE(NULLIF(p.PERFORMANCE_NOTE, ''), 'N/A')::TEXT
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
			a.USERNAME::VARCHAR,
			CASE WHEN p.IS_WINNER = TRUE THEN 'Yes'::TEXT ELSE 'No'::TEXT END,
			COALESCE(o.NAME, 'N/A')::TEXT,
			COALESCE(o.USERNAME, 'N/A')::VARCHAR,
			COALESCE(NULLIF(p.PERFORMANCE_NOTE, ''), 'N/A')::TEXT
        FROM TRIALS t
        JOIN PARTICIPATION p ON t.TRIAL_ID = p.TRIAL_ID
        JOIN ATHLETE a ON p.ATHLETE_ID = a.ATHLETE_ID
        LEFT JOIN OVERSEES ov ON t.TRIAL_ID = ov.TRIAL_ID
        LEFT JOIN OFFICIAL o ON ov.OFFICIAL_ID = o.OFFICIAL_ID
        WHERE (
            LOWER(a.FIRSTNAME || ' ' || a.LASTNAME) LIKE v_search_term
            OR LOWER(o.NAME) LIKE v_search_term
            OR LOWER(t.TRIAL_NAME) LIKE v_search_term
            OR TO_CHAR(t.TRIAL_DATE, 'DD-MM-YYYY') LIKE v_search_term
            OR LOWER(COALESCE(p.PERFORMANCE_NOTE, '')) LIKE v_search_term
        )
        AND NOT (
            p.STATUS = 'completed' 
            AND t.TRIAL_DATE < CURRENT_DATE - INTERVAL '3 years'
        )
        ORDER BY 
            CASE WHEN p.STATUS = 'scheduled' THEN 0 ELSE 1 END,
            t.TRIAL_DATE ASC,
            t.TRIAL_NAME ASC;
    END IF;
END;
$$;

-- adding a trial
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
    INSERT INTO PARTICIPATION (ATHLETE_ID, TRIAL_ID, DATE)
    VALUES (v_athlete_id, v_trial_id, p_trial_date);

	INSERT INTO OVERSEES (OFFICIAL_ID, TRIAL_ID)
	VALUES (v_official_id, v_trial_id)
	ON CONFLICT DO NOTHING; 

END;
$$;

-- updating a trial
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

	-- if the official is not overseeing the trial, add them
	IF NOT EXISTS (
        SELECT 1 FROM OVERSEES WHERE OFFICIAL_ID = v_official_id AND TRIAL_ID = p_trial_id
    ) THEN
        INSERT INTO OVERSEES (OFFICIAL_ID, TRIAL_ID)
		VALUES (
			v_official_id, p_trial_id
		);
    END IF;

	-- Update the participation
	UPDATE PARTICIPATION
	SET IS_WINNER        = p_is_winner,
		PERFORMANCE_NOTE = p_performance_note,
		STATUS           = 'completed'
	WHERE TRIAL_ID = p_trial_id AND ATHLETE_ID = v_athlete_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Participation record not found for this athlete and trial';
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

-- ============================================================
-- EXTRA POPULATION DATA
-- ============================================================

BEGIN;

-- ============================================================
-- ADDITIONAL OFFICIALS (need to oversee at least one trial)
-- ============================================================
INSERT INTO OFFICIAL (OFFICIAL_ID, USERNAME, PASSWORD, NAME, EMAIL, MOBILE, SPECIALTY, PERFORMANCE)
VALUES
    (103, 'ref4', 'pass4', 'Ref Four',  'ref4@example.com', '0400000004', 'Track',    'Good'),
    (104, 'ref5', 'pass5', 'Ref Five',  'ref5@example.com', '0400000005', 'Cycling',  'Excellent'),
    (105, 'ref6', 'pass6', 'Ref Six',   'ref6@example.com', '0400000006', 'Track',    'Very Good'),
    (106, 'ref7', 'pass7', 'Ref Seven', 'ref7@example.com', '0400000007', 'Boxing',   'Good');

-- ============================================================
-- ADDITIONAL ATHLETES (with travel stipends inserted first)
-- ============================================================

INSERT INTO ATHLETE (ATHLETE_ID, USERNAME, FIRSTNAME, LASTNAME, DOB, HEIGHT, WEIGHT, NATIONALITY, EMAIL, PASSPORT_NUMBER, MOBILE_NUMBER, TSDATE, BIO)
VALUES
    (4,  'DJ',  'Diana',   'Jumper',   '2000-06-15', 168.00, 58.00,  'Australia',    'diana@example.com',  10004, 410000004, '2024-01-15', 'Long jumper'),
    (5,  'EL',  'Ethan',   'Lifter',   '1997-11-03', 182.00, 95.00,  'Canada',       'ethan@example.com',  10005, 410000005, '2024-01-15', 'Powerlifter'),
    (6,  'FC',  'Fatima',  'Cyclist',  '1993-07-22', 165.00, 62.00,  'Kenya',        'fatima@example.com', 10006, 410000006, '2024-01-15', 'Road cyclist'),
    (7,  'GH',  'George',  'Hurdles',  '2001-03-08', 180.00, 74.00,  'UK',           'george@example.com', 10007, 410000007, '2024-01-15', 'Hurdler'),
    (8,  'HT',  'Hana',    'Thrower',  '1999-08-17', 172.00, 70.00,  'Japan',        'hana@example.com',   10008, 410000008, '2024-01-15', 'Shot putter'),
    (9,  'IR',  'Ivan',    'Rower',    '1996-12-25', 190.00, 88.00,  'Russia',       'ivan@example.com',   10009, 410000009, '2024-01-15', 'Single sculls rower'),
    (10, 'JD',  'Jess',    'Diver',    '2002-05-30', 160.00, 55.00,  'Australia',    'jess@example.com',   10010, 410000010, '2024-01-15', 'Platform diver');

-- Travel stipends first (deferred FK: TSDATE must exist in TRAVEL_STIPEND)
INSERT INTO TRAVEL_STIPEND (ATHLETE_ID, BASE_AMOUNT, BONUS, DATE)
VALUES
    (4,  700,  100, '2024-01-15'),
    (5,  450,   25, '2024-01-15'),
    (6,  800,  200, '2024-01-15'),
    (7,  520,   80, '2024-01-15'),
    (8,  610,   90, '2024-01-15'),
    (9,  480,   40, '2024-01-15'),
    (10, 750,  150, '2024-01-15');

-- ISA: disjoint — some Amateur, some Professional (no overlap)
INSERT INTO AMATEUR (ATHLETE_ID, TRAINING_CLUB, CLUB_LOCATION)
VALUES
    (4,  'Melbourne Athletics Club', 'Melbourne'),
    (7,  'London Harriers',          'London'),
    (10, 'Brisbane Diving Club',     'Brisbane');

INSERT INTO PROFESSIONAL (ATHLETE_ID)
VALUES
    (5),
    (6),
    (8),
    (9);

-- Medical packages for new professionals (1–5 each, enforced by trigger/check)
INSERT INTO MEDICAL_PACKAGE (PACKAGE_ID, PACKAGE_NAME, DESCRIPTION)
VALUES
    (7, 'Hydration Protocol',   'Electrolyte and hydration management for endurance athletes.'),
    (8, 'Mental Performance',   'Sports psychology sessions targeting focus, resilience, and race-day anxiety.');

INSERT INTO PROFESSIONAL_MEDICAL_SELECTION (ATHLETE_ID, PACKAGE_ID)
VALUES
    (5, 1),                   -- Ethan: 1 package (minimum allowed)
    (6, 2), (6, 5), (6, 7),  -- Fatima: 3 packages
	(9, 2), (9, 7),           -- Ivan: 2 packages
    (8, 1), (8, 3), (8, 4), (8, 6), (8, 8);  -- Hana: 5 packages (maximum allowed)

-- ============================================================
-- ADDITIONAL TRIALS
-- Scenario coverage:
--   A) Multiple trials for one athlete (Alice: trials 10, 13, 14)
--   B) Trial with multiple athletes (trial 13: Alice + Diana + George)
--   C) Trial with multiple officials (trial 13: ref1 + ref4 + ref5)
--   D) Officials overseeing multiple trials (ref1: 10 + 13; ref4: 13 + 15)
-- ============================================================
INSERT INTO TRIALS (TRIAL_ID, TRIAL_NAME, TRIAL_DATE, TRIAL_TIME, PERFORMANCE_DATA)
VALUES
    -- Multi-athlete, multi-official sprint event
    (13, '200m Sprint Final',      '2024-03-10', '09:00:00', '200m sprint final'),

    -- Alice's second trial (different day — one trial per athlete per day)
    (14, 'Long Jump Qualifier',    '2024-03-11', '11:00:00', 'Long jump qualifying round'),

    -- Cycling time trial — single athlete, single official
    (15, 'Cycling Time Trial',     '2024-03-12', '08:00:00', 'Cycling TT 40km'),

    -- Shot put open — Hana + Ivan (different disciplines, same event day)
    (16, 'Shot Put Open',          '2024-03-13', '13:00:00', 'Shot put open heat'),

    -- Rowing heat — Ivan's second trial
    (17, 'Rowing 1000m Heat',      '2024-03-15', '07:30:00', 'Rowing 1000m'),

    -- Boxing rematch — Carlos's second trial (he lost trial 12)
    (18, 'Boxing Semi-Final',      '2024-03-14', '16:00:00', 'Boxing semi-final bout'),

    -- Diving final — Jess's only trial (completed, per requirement)
    (19, 'Platform Diving Final',  '2024-03-16', '10:00:00', 'Platform diving 10m'),

    -- Future scheduled trial — tests that future trials are excluded from old-record pruning
    (20, '100m Sprint Heats',      '2026-08-01', '09:00:00', 'Upcoming Olympic heats'),

    -- EDGE CASE: Trial on the same date as an existing trial for a different athlete
    -- (tests UNIQUE (ATHLETE_ID, DATE) — each athlete can only have one trial per day)
    (21, 'Powerlifting Qualifier', '2024-02-01', '15:00:00', 'Powerlifting qualifying total');
    -- Note: trial 21 is on 2024-02-01, same as trial 10 (Alice). Ethan participates here — valid.
    -- Alice cannot also participate in trial 21 (same day as trial 10) — that would be caught.

-- ============================================================
-- OVERSEES — officials assigned to trials
-- ref1 oversees: 10 (existing), 13, 20
-- ref4 oversees: 13, 15
-- ref5 oversees: 13        <-- three officials for trial 13
-- ref2 oversees: 11 (existing), 17
-- ref3 oversees: 12 (existing), 18
-- ref6 oversees: 16, 19
-- ref7 oversees: 14, 21
-- ============================================================
INSERT INTO OVERSEES (OFFICIAL_ID, TRIAL_ID)
VALUES
    (100, 13),  -- ref1 co-officiates the 200m Sprint Final
    (104, 13),  -- ref4 co-officiates
    (105, 13),  -- ref5 co-officiates  → trial 13 has 3 officials
    (104, 15),  -- ref4 oversees Cycling TT
    (101, 17),  -- ref2 oversees Rowing heat
    (102, 18),  -- ref3 oversees Boxing Semi
    (106, 16),  -- ref6 oversees Shot Put
    (106, 19),  -- ref6 oversees Diving Final
    (103, 14),  -- ref4 oversees Long Jump
    (103, 21),  -- ref7 oversees Powerlifting
    (100, 20);  -- ref1 oversees upcoming future trial

-- ============================================================
-- PARTICIPATION
-- ============================================================
INSERT INTO PARTICIPATION (ATHLETE_ID, TRIAL_ID, DATE, STATUS, IS_WINNER, PERFORMANCE_NOTE)
VALUES
    -- Trial 13: 200m Sprint Final — 3 athletes, Alice wins
    (1,  13, '2024-03-10', 'completed', TRUE,  'Personal best, dominant lead from the gun'),
    (4,  13, '2024-03-10', 'completed', FALSE, 'Strong second place, slight hamstring tightness'),
    (7,  13, '2024-03-10', 'completed', FALSE, 'Finished third, clipped a hurdle on exit'),

    -- Trial 14: Long Jump — Alice's second trial on a different day
    (1,  14, '2024-03-11', 'completed', FALSE, 'Fouled on best attempt, qualified on second'),

    -- Trial 15: Cycling TT — Fatima only
    (6,  15, '2024-03-12', 'completed', TRUE,  'Fastest time of the day by 45 seconds'),

    -- Trial 16: Shot Put — Hana and Ivan compete together
    (8,  16, '2024-03-13', 'completed', TRUE,  'New personal record, 18.4m throw'),
    (9,  16, '2024-03-13', 'completed', FALSE, 'Solid effort, 17.1m — wind affected'),

    -- Trial 17: Rowing — Ivan's second trial
    (9,  17, '2024-03-15', 'completed', TRUE,  'Wire-to-wire lead, smooth stroke rate'),

    -- Trial 18: Boxing Semi-Final — Carlos's second trial
    (3,  18, '2024-03-14', 'completed', TRUE,  'Won by split decision after three rounds'),

    -- Trial 19: Diving Final — Jess's only trial
    (10, 19, '2024-03-16', 'completed', TRUE,  'Near-perfect entry, 9.5 average from judges'),

    -- Trial 20: Future scheduled trial — Alice and George
    -- Status 'scheduled', is_winner = FALSE (no result yet), performance_note NULL
    (1,  20, '2026-08-01', 'scheduled', FALSE, NULL),
    (7,  20, '2026-08-01', 'scheduled', FALSE, NULL),

    -- Trial 21: Powerlifting Qualifier — Ethan only
    -- Same calendar date as trial 10 (Alice's trial) — valid because Ethan wasn't in trial 10
    (5,  21, '2024-02-01', 'completed', TRUE,  'Clean total, no failed attempts');

-- ============================================================
-- ATHLETE IMAGES (new athletes)
-- ============================================================
INSERT INTO ATHLETE_IMAGES (ATHLETE_ID, IMAGE_URL)
VALUES
    (4,  'http://example.com/diana1.jpg'),
    (5,  'http://example.com/ethan1.jpg'),
    (6,  'http://example.com/fatima1.jpg'),
    (7,  'http://example.com/george1.jpg'),
    (8,  'http://example.com/hana1.jpg'),
    (9,  'http://example.com/ivan1.jpg'),
    (10, 'http://example.com/jess1.jpg'),
    -- Edge case: athlete with multiple images
    (1,  'http://example.com/alice2.jpg'),
    (6,  'http://example.com/fatima2.jpg'),
    (6,  'http://example.com/fatima3.jpg');

-- ============================================================
-- EQUIPMENT (new athletes)
-- ============================================================
INSERT INTO EQUIPMENT (AID, MANUFACTURER, CONDITION_STATUS, NAME, MODEL, YEAR)
VALUES
    (4,  'Adidas',  'excellent', 'Jumping Spikes',   'Adizero',    '2023-01-01'),
    (5,  'Eleiko',  'very good', 'Barbell',          'IWF Competition', '2022-01-01'),
    (6,  'Trek',    'good',      'Road Bike',        'Emonda SLR', '2023-01-01'),
    (7,  'Nike',    'good',      'Hurdle Spikes',    'Rival D 10', '2021-01-01'),
    (8,  'Nishi',   'excellent', 'Shot Put Ball',    '4kg Steel',  '2022-01-01'),
    (9,  'Concept2','very good', 'Rowing Oar',       'Macon Blade','2020-01-01'),
    (10, 'Arena',   'excellent', 'Swim Suit',        'Carbon Air',  '2023-01-01'),
    -- Edge case: same athlete, two different pieces of equipment
    (5,  'Rehband', 'fair',      'Knee Sleeve',      'RX Series',  '2021-01-01');

-- ============================================================
-- SPONSORSHIP PAYMENTS
-- Edge case: same athlete, multiple payments (different dates)
-- ============================================================
INSERT INTO SPONSORSHIP_PAYMENT (ATHLETE_ID, AMOUNT, PAYMENT_DATE, PAYMENT_TYPE)
VALUES
    (4,  1500, '2024-04-01', 'Wire'),
    (5,  3000, '2024-04-01', 'Credit'),
    (6,  5000, '2024-04-01', 'Wire'),
    (7,   800, '2024-04-01', 'Check'),
    (8,  2200, '2024-04-01', 'Wire'),
    (9,  1900, '2024-04-01', 'Credit'),
    (10,  950, '2024-04-01', 'Check'),
    -- Edge case: Alice receives a second payment on a different date
    (1,  2500, '2024-06-01', 'Wire'),
    -- Edge case: zero-bonus sponsorship
    (5,     0, '2024-06-15', 'Check');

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