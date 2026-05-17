#!/usr/bin/env python3
import psycopg2
import os
from dotenv import load_dotenv

# load the env file for your host/userid/password. REMOVE BEFORE SUBMISSION
# to use this, add .env to the PythonSkeletonCode folder. contents should be:
# DB_HOST=YOURHOST
# DB_USER=YOURUSER
# DB_PASS=YOURPASSWORD
load_dotenv()

#####################################################
##  Database Connection
#####################################################

'''
Connect to the database using the connection string
'''
def openConnection():
    # connection parameters - ENTER YOUR LOGIN AND PASSWORD HERE
    myHost = os.getenv("DB_HOST")
    userid = os.getenv("DB_USER")
    passwd = os.getenv("DB_PASS")
    
    # Create a connection to the database
    conn = None

    try:
        # Parses the config file and connects using the connect string
        conn = psycopg2.connect(database=userid,
                                    user=userid,
                                    password=passwd,
                                    host=myHost)

    except psycopg2.Error as sqle:
        print("psycopg2.Error : " + sqle.pgerror)
    
    # return the connection to use
    return conn

"""
    Checks the login credentials for an official user
"""
def checkLogin(login, password):
    try:
        conn = openConnection()
        cursor = conn.cursor()

        cursor.execute("""
            SELECT *
            FROM OFFICIAL
            WHERE LOWER(username) = LOWER(%s)
            AND password = %s
        """, (login, password))

        result = cursor.fetchone()

        cursor.close()
        conn.close()

        return result
    except psycopg2.Error as e:
        print("error logging in:")
        print(e.pgerror)
        print(e.pgcode)
        if 'conn' in locals() and conn is not None:
            conn.close()
"""
    Retrieves a summary of each athlete's trials, including scheduled and completed trials, wins, equipment, sponsorship, and most recent trial date.
"""
def getAthleteTrialsSummary():
    try:
        conn = openConnection()
        cursor = conn.cursor()

        query = """
        SELECT
            a.athlete_id,
            a.username,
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

            COALESCE(TO_CHAR(MAX(CASE
                WHEN part.status = 'completed'
                THEN t.trial_date
            END), 'DD-MM-YYYY'), 'N/A') AS last_trial_date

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
            a.username,
            a.firstname,
            a.lastname,
            a.nationality,
            p2.athlete_id

        ORDER BY
            a.lastname ASC,
            a.firstname ASC;
        """

        cursor.execute(query)

        results = cursor.fetchall()

        cursor.close()
        conn.close()

        r = []
        for row in results:
            r.append({
                'athlete_username': row[1].lower(),
                'athlete_info': f"{row[2]} {row[3]}, {row[4]}, {row[5]}",
                'trials_scheduled': row[6],
                'trials_completed': row[7],
                'trials_wins': row[8],
                'equipment_count': row[9],
                'sponsorship': row[10],
                'last_trial_date': row[11]
            })

        return r
    except psycopg2.Error as e:
        print("error viewing summary:")
        print(e.pgerror)
        print(e.pgcode)
        if 'conn' in locals() and conn is not None:
            conn.close()

"""
    Search for trials.

    If search_by_username is False:
        - Perform a case-insensitive search on athlete full name, official full name, event/trial name, or trial date (DD-MM-YYYY).

    If search_by_username is True:
        - Perform a case-insensitive search by athlete username only.
"""
def findTrials(keyword, search_by_username=False):
    try:
        conn = openConnection()
        curs = conn.cursor()
        
        curs.execute('SELECT * FROM FindTrials(%s, %s)', 
                     [keyword, search_by_username])
        
        rows = curs.fetchall()
        
        # Convert to list of dictionaries for template rendering
        results = []
        for row in rows:
            results.append({
                'trial_id': row[0],
                'trial_name': row[1],
                'trial_date': row[2],
                'athlete': row[3],
                'athlete_username': row[4],
                'is_winner': row[5],
                'official': row[6],
                'official_username': row[7],
                'performance_note': row[8]
            })
        
        curs.close()
        conn.close()
        return results
        
    except psycopg2.Error as e:
        print("Problem finding trials in database:")
        print(e.pgerror)
        print(e.pgcode)
        if 'conn' in locals() and conn is not None:
            conn.close()
        return None
    
"""
    Adds a new trial participation record to the database.
    Insert the participation; enforce “one event per day per athlete” ; enforce “one
    participation per trial”. Reject invalid input.
    Users may add a new trial participation by clicking on the Add Trial tab. In the New Trial
    Participation page, they must enter details and then click Add Trial Participation (Figure 5). A new
    participation is created with status scheduled
        • Athlete Username: A valid athlete identifier from the database. (case insensitive)
        • Official Username: A valid official identifier from the database. (case insensitive)
        • Trial Name: The trial name. The system will verify if this specific trial event already exists for
        the selected date in the database; if it does not, a new trial event record would be created.
        • Date: The scheduled date of the trial. An athlete can only sign up for one event per day
        (enforce this).
"""
def addTrialParticipation(athlete_username, trial_name, trial_date, official_username):
    try:
        conn = openConnection()
        curs = conn.cursor()
        curs.execute('CALL AddTrialParticipation(%s, %s, %s, %s)', 
                     [athlete_username, trial_name, trial_date, official_username])
        conn.commit()
        curs.close()
        conn.close()
        return True
    except psycopg2.Error as e:
        print("Problem adding trials to database:")
        print(e.pgerror)
        print(e.pgcode)
        if 'conn' in locals() and conn is not None:
            conn.rollback()
            conn.close()
        return False
    
"""
    Updates a trial participation record in the database.
    Update performance/outcome; enforce single winner per trial. Reject invalid input.
    Users can update a trial record by modifying the data in the trial details screen (Figure 6), by clicking on
    Update Trial. A trial result cannot be recorded with a future date/time (from today’s date).
        • Is Winner: Mark winner (if applicable). A trial can only be won by a single athlete; enforce
        this.
        • Official Username: A valid official identifier from the database. (case insensitive).
        • Performance Note: A quick record of observations the official noted down about the athlete.
"""
def updateTrialParticipation(trial_id, athlete_username, is_winner, officials_update, performance_note):
    try:
        conn = openConnection()
        curs = conn.cursor()
        curs.execute('CALL UpdateTrialParticipation(%s, %s, %s, %s, %s)',
                     [trial_id, athlete_username, is_winner, officials_update, performance_note])
        conn.commit()
        curs.close()
        conn.close()
        return True
    except psycopg2.Error as e:
        print("Problem updating trials to database:")
        print(e.pgerror)
        print(e.pgcode)
        if 'conn' in locals() and conn is not None:
            conn.rollback()
            conn.close()
        return False