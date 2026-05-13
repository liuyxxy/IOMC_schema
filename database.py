import psycopg2


# ---------------- DATABASE CONNECTION ---------------- #

def connect():
    return psycopg2.connect(
        host="awsprddbs4836.shared.sydney.edu.au",
        database="y26s1c9120_rsye0123",
        user="y26s1c9120_rsye0123",
        password="qWXRUad4"
    )


def openConnection():
    return connect()


# ---------------- LOGIN ---------------- #

def validate_login(username, password):

    conn = openConnection()
    cursor = conn.cursor()

    cursor.execute("""
        SELECT *
        FROM OFFICIAL
        WHERE LOWER(username) = LOWER(%s)
        AND password = %s
    """, (username, password))

    result = cursor.fetchone()

    cursor.close()
    conn.close()

    return result


# ---------------- ATHLETE SUMMARY ---------------- #

def getAthleteTrialsSummary():

    conn = openConnection()
    cursor = conn.cursor()

    query = """
    SELECT
        a.athlete_id,
        a.firstname,
        a.lastname,
        a.nationality,

        CASE
            WHEN p2.athlete_id IS NOT NULL
                THEN 'Professional'
            ELSE 'Amateur'
        END AS athlete_type,

        COUNT(DISTINCT CASE
            WHEN part.status = 'scheduled'
            THEN t.trial_id
        END) AS trials_scheduled,

        COUNT(DISTINCT CASE
            WHEN part.status = 'completed'
            THEN t.trial_id
        END) AS trials_completed,

        COUNT(DISTINCT CASE
            WHEN part.is_winner = TRUE
            THEN t.trial_id
        END) AS wins,

        COUNT(DISTINCT CASE
            WHEN e.condition_status IN
                ('good', 'very good', 'excellent')
            THEN e.name
        END) AS eligible_equipment,

        COALESCE(SUM(DISTINCT sp.amount), 0)
            AS total_sponsorship,

        MAX(t.trial_date) AS last_trial_date

    FROM athlete a

    LEFT JOIN participation part
        ON a.athlete_id = part.athlete_id

    LEFT JOIN trials t
        ON part.trial_id = t.trial_id

    LEFT JOIN professional p2
        ON a.athlete_id = p2.athlete_id

    LEFT JOIN equipment e
        ON a.athlete_id = e.aid

    LEFT JOIN sponsorship_payment sp
        ON a.athlete_id = sp.athlete_id

    GROUP BY
        a.athlete_id,
        a.firstname,
        a.lastname,
        a.nationality,
        p2.athlete_id

    ORDER BY
        a.lastname,
        a.firstname;
    """

    cursor.execute(query)

    results = cursor.fetchall()

    cursor.close()
    conn.close()

    return results


# wrapper for main.py
def get_athlete_summary():
    return getAthleteTrialsSummary()


# ---------------- FIND TRIALS ---------------- #

def findTrials(keyword, search_by_username=False):

    conn = openConnection()
    cursor = conn.cursor()

    if search_by_username:

        query = """
        SELECT
            t.trial_id,
            t.trial_name,
            t.trial_date,
            a.firstname,
            a.lastname
        FROM athlete a
        JOIN participation p
            ON a.athlete_id = p.athlete_id
        JOIN trials t
            ON p.trial_id = t.trial_id
        WHERE LOWER(a.firstname || ' ' || a.lastname)
              LIKE LOWER(%s)
        """

        cursor.execute(query, ('%' + keyword + '%',))

    else:

        query = """
        SELECT
            t.trial_id,
            t.trial_name,
            t.trial_date,
            a.firstname,
            a.lastname,
            o.name
        FROM trials t

        JOIN participation p
            ON t.trial_id = p.trial_id

        JOIN athlete a
            ON p.athlete_id = a.athlete_id

        LEFT JOIN oversees ov
            ON t.trial_id = ov.trial_id

        LEFT JOIN official o
            ON ov.official_id = o.official_id

        WHERE
            LOWER(a.firstname || ' ' || a.lastname)
                LIKE LOWER(%s)

            OR LOWER(o.name)
                LIKE LOWER(%s)

            OR LOWER(t.trial_name)
                LIKE LOWER(%s)

            OR TO_CHAR(t.trial_date, 'DD-MM-YYYY')
                LIKE %s
        """

        cursor.execute(query, (
            '%' + keyword + '%',
            '%' + keyword + '%',
            '%' + keyword + '%',
            '%' + keyword + '%'
        ))

    results = cursor.fetchall()

    cursor.close()
    conn.close()

    return results