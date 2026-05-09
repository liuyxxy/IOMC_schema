import psycopg2


def connect():
    return psycopg2.connect(
        host="awsprddbs4836.shared.sydney.edu.au",
        database="y26s1c9120_rsye0123",
        user="y26s1c9120_rsye0123",
        password="qWXRUad4"
    )


# ---------------- LOGIN ---------------- #

def validate_login(username, password):
    conn = connect()
    cursor = conn.cursor()

    cursor.execute("""
        SELECT *
        FROM users
        WHERE LOWER(username) = LOWER(%s)
        AND password = %s
    """, (username, password))

    result = cursor.fetchone()

    cursor.close()
    conn.close()

    return result


# ---------------- SUMMARY ---------------- #

def get_athlete_summary():
    conn = connect()
    cursor = conn.cursor()

    query = """
    SELECT 
        a.athlete_id,
        a.first_name,
        a.last_name,
        a.nationality,
        a.athlete_type,

        COUNT(DISTINCT CASE 
            WHEN t.trial_date > CURRENT_DATE THEN t.trial_id 
        END) AS trials_scheduled,

        COUNT(DISTINCT CASE 
            WHEN t.trial_date <= CURRENT_DATE THEN t.trial_id 
        END) AS trials_completed,

        COUNT(DISTINCT CASE 
            WHEN t.winner_id = a.athlete_id THEN t.trial_id 
        END) AS wins,

        COUNT(DISTINCT CASE 
            WHEN e.rating IN ('good', 'very good', 'excellent') 
            THEN e.equipment_id 
        END) AS eligible_equipment,

        COALESCE(SUM(DISTINCT s.amount), 0) AS total_sponsorship,

        MAX(t.trial_date) AS last_trial_date

    FROM athlete a
    LEFT JOIN trial_participation tp 
        ON a.athlete_id = tp.athlete_id
    LEFT JOIN trial t 
        ON tp.trial_id = t.trial_id
    LEFT JOIN equipment e 
        ON a.athlete_id = e.athlete_id
    LEFT JOIN sponsorship s 
        ON a.athlete_id = s.athlete_id

    GROUP BY 
        a.athlete_id,
        a.first_name,
        a.last_name,
        a.nationality,
        a.athlete_type

    ORDER BY 
        a.last_name ASC, 
        a.first_name ASC;
    """

    cursor.execute(query)
    results = cursor.fetchall()

    cursor.close()
    conn.close()

    return results