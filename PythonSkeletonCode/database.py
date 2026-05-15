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
"""
    Retrieves a summary of each athlete's trials, including scheduled and completed trials, wins, equipment, sponsorship, and most recent trial date.
"""
def getAthleteTrialsSummary():
    conn = openConnection()
    cursor = conn.cursor()

    # todo: 
    # 0. make it work
    # 1. add whether athlete is professional or amateur
    # 2. add trial winner
    # 3. maybe others i missed out on
    # 4. better query practices. refer to lecture 7.
    query = """
    SELECT 
        a.ATHLETE_ID,
        a.FIRSTNAME,
        a.LASTNAME,
        a.NATIONALITY,

        COUNT(DISTINCT CASE 
            WHEN t.TRIAL_DATE > CURRENT_DATE THEN t.TRIAL_ID 
        END) AS trials_scheduled,

        COUNT(DISTINCT CASE 
            WHEN t.TRIAL_DATE <= CURRENT_DATE THEN t.TRIAL_ID 
        END) AS trials_completed,

        COUNT(DISTINCT CASE 
            WHEN e.CONDITION_STATUS IN ('good', 'very good', 'excellent') 
            THEN e.AID 
        END) AS eligible_equipment,

        COALESCE(SUM(DISTINCT s.AMOUNT), 0) AS total_sponsorship,

        MAX(t.TRIAL_DATE) AS last_trial_date

    FROM athlete a
    LEFT JOIN PARTICIPATION tp 
        ON a.ATHLETE_ID = tp.ATHLETE_ID
    LEFT JOIN TRIALS t 
        ON tp.TRIAL_ID = t.TRIAL_ID
    LEFT JOIN EQUIPMENT e 
        ON a.ATHLETE_ID = e.AID
    LEFT JOIN SPONSORSHIP_PAYMENT s 
        ON a.ATHLETE_ID = s.ATHLETE_ID

    GROUP BY 
        a.ATHLETE_ID,
        a.FIRSTNAME,
        a.LASTNAME,
        a.NATIONALITY

    ORDER BY 
        a.LASTNAME ASC, 
        a.FIRSTNAME ASC;
    """

    cursor.execute(query)
    results = cursor.fetchall()

    cursor.close()
    conn.close()

    return results

"""
    Search for trials.

    If search_by_username is False:
        - Perform a case-insensitive search on athlete full name, official full name, event/trial name, or trial date (DD-MM-YYYY).

    If search_by_username is True:
        - Perform a case-insensitive search by athlete username only.
"""
def findTrials(keyword, search_by_username=False):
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
        return False
    
"""
    Updates a trial participation record in the database.
    Update performance/outcome; enforce single winner per trial. Reject invalid input.
    Users can update a trial record by modifying the data in the trial details screen (Figure 6), by clicking on
    Update Trial. A trial 
    result cannot be recorded with a future date/time (from today’s date).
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
        return False