CREATE TABLE staging_crime (
    incident_number TEXT,
    offense_code INT,
    offense_code_group TEXT,
    offense_description TEXT,
    district TEXT,
    reporting_area TEXT,
    shooting INT,
    occurred_on_date TIMESTAMP,
    year INT,
    month INT,
    day_of_week TEXT,
    hour INT,
    ucr_part TEXT,
    street TEXT,
    lat FLOAT,
    long FLOAT,
    full_date DATE,
    quarter INT
);



--loaded the data through my csv which was cleaned now checking the data 

SELECT * FROM staging_crime LIMIT 10;


CREATE TABLE offense_group (
    offense_group_id SERIAL PRIMARY KEY,
    offense_code_group TEXT
);

CREATE TABLE offense (
    offense_code INT PRIMARY KEY,
    offense_description TEXT,
    offense_group_id INT,
    FOREIGN KEY (offense_group_id)
    REFERENCES offense_group(offense_group_id)
);

CREATE TABLE district (
    district_id SERIAL PRIMARY KEY,
    district_name TEXT UNIQUE
);

CREATE TABLE reporting_area (
    reporting_area_id SERIAL PRIMARY KEY,
    reporting_area TEXT UNIQUE
);

CREATE TABLE street (
    street_id SERIAL PRIMARY KEY,
    street_name TEXT UNIQUE
);

CREATE TABLE ucr_part (
    ucr_part_id SERIAL PRIMARY KEY,
    ucr_part TEXT UNIQUE
);

CREATE TABLE shooting_status (
    shooting_id SERIAL PRIMARY KEY,
    shooting_flag INT
);

CREATE TABLE crime_date (
    date_id SERIAL PRIMARY KEY,
    occurred_date TIMESTAMP,
    year INT,
    month INT,
    day_of_week TEXT
);

CREATE TABLE incident (
    incident_id SERIAL PRIMARY KEY,
    incident_number TEXT UNIQUE,
    offense_code INT,
    district_id INT,
    reporting_area_id INT,
    street_id INT,
    date_id INT,
    ucr_part_id INT,
    shooting_id INT,
	FOREIGN KEY (offense_code) REFERENCES offense(offense_code),
    FOREIGN KEY (district_id) REFERENCES district(district_id),
    FOREIGN KEY (reporting_area_id) REFERENCES reporting_area(reporting_area_id),
    FOREIGN KEY (street_id) REFERENCES street(street_id),
    FOREIGN KEY (date_id) REFERENCES crime_date(date_id),
    FOREIGN KEY (ucr_part_id) REFERENCES ucr_part(ucr_part_id),
    FOREIGN KEY (shooting_id) REFERENCES shooting_status(shooting_id)
);


--verifying the tables 
SELECT table_name 
FROM information_schema.tables 
WHERE table_schema = 'public';



-- RESET OLTP TABLE DATA

TRUNCATE TABLE incident, offense, offense_group, district, reporting_area, street, ucr_part, shooting_status, crime_date RESTART IDENTITY CASCADE;


-- 1 Loading OFFENSE GROUP

INSERT INTO offense_group (offense_code_group)
SELECT DISTINCT COALESCE(offense_code_group, 'Unknown') AS offense_code_group
FROM staging_crime;


--2 LOAD OFFENSE

INSERT INTO offense (offense_code, offense_description, offense_group_id)
SELECT
    s.offense_code,
    MIN(COALESCE(s.offense_description, 'Unknown')) AS offense_description,
    MIN(og.offense_group_id) AS offense_group_id
FROM staging_crime s
JOIN offense_group og
    ON COALESCE(s.offense_code_group, 'Unknown') = og.offense_code_group
WHERE s.offense_code IS NOT NULL
GROUP BY s.offense_code;


-- 3) LOAD DISTRICT

INSERT INTO district (district_name)
SELECT DISTINCT district
FROM staging_crime
WHERE district IS NOT NULL;


-- 4) LOAD REPORTING AREA

INSERT INTO reporting_area (reporting_area)
SELECT DISTINCT COALESCE(reporting_area, 'Unknown')
FROM staging_crime;


-- 5) LOAD STREET

INSERT INTO street (street_name)
SELECT DISTINCT COALESCE(street, 'Unknown')
FROM staging_crime;


-- 6) LOAD UCR PART

INSERT INTO ucr_part (ucr_part)
SELECT DISTINCT COALESCE(ucr_part, 'Unknown')
FROM staging_crime;


-- 7) LOAD SHOOTING STATUS

INSERT INTO shooting_status (shooting_flag)
SELECT DISTINCT COALESCE(shooting, 0)
FROM staging_crime;


-- 8) LOAD CRIME DATE

INSERT INTO crime_date (occurred_date, year, month, day_of_week)
SELECT DISTINCT
    occurred_on_date,
    year,
    month,
    day_of_week
FROM staging_crime
WHERE occurred_on_date IS NOT NULL;


-- 9) LOAD INCIDENT

INSERT INTO incident (
    incident_number,
    offense_code,
    district_id,
    reporting_area_id,
    street_id,
    date_id,
    ucr_part_id,
    shooting_id
)
SELECT
    s.incident_number,
    s.offense_code,
    d.district_id,
    ra.reporting_area_id,
    st.street_id,
    cd.date_id,
    u.ucr_part_id,
    ss.shooting_id
FROM staging_crime s
JOIN offense o
    ON s.offense_code = o.offense_code
JOIN district d
    ON s.district = d.district_name
JOIN reporting_area ra
    ON COALESCE(s.reporting_area, 'Unknown') = ra.reporting_area
JOIN street st
    ON COALESCE(s.street, 'Unknown') = st.street_name
JOIN crime_date cd
    ON s.occurred_on_date = cd.occurred_date
JOIN ucr_part u
    ON COALESCE(s.ucr_part, 'Unknown') = u.ucr_part
JOIN shooting_status ss
    ON COALESCE(s.shooting, 0) = ss.shooting_flag
WHERE s.incident_number IS NOT NULL
  AND s.offense_code IS NOT NULL;




SELECT COUNT(*) FROM staging_crime;
SELECT COUNT(*) FROM offense;
SELECT COUNT(*) FROM district;
SELECT COUNT(*) FROM reporting_area;
SELECT COUNT(*) FROM street;
SELECT COUNT(*) FROM crime_date;
SELECT COUNT(*) FROM ucr_part;
SELECT COUNT(*) FROM shooting_status;


-- 10) QUICK CHECKS

SELECT 'offense_group' AS table_name, COUNT(*) AS row_count FROM offense_group
UNION ALL
SELECT 'offense', COUNT(*) FROM offense
UNION ALL
SELECT 'district', COUNT(*) FROM district
UNION ALL
SELECT 'reporting_area', COUNT(*) FROM reporting_area
UNION ALL
SELECT 'street', COUNT(*) FROM street
UNION ALL
SELECT 'ucr_part', COUNT(*) FROM ucr_part
UNION ALL
SELECT 'shooting_status', COUNT(*) FROM shooting_status
UNION ALL
SELECT 'crime_date', COUNT(*) FROM crime_date
UNION ALL
SELECT 'incident', COUNT(*) FROM incident;









-- DIMENSION TABLES


CREATE TABLE dim_date (
    date_key SERIAL PRIMARY KEY,
    full_date DATE NOT NULL,
    year INT,
    month INT,
    day_of_week TEXT
);

CREATE TABLE dim_offense (
    offense_sk SERIAL PRIMARY KEY,
    offense_code INT NOT NULL,
    offense_description TEXT,
    offense_group TEXT,
    effective_start_date DATE NOT NULL,
    effective_end_date DATE,
    is_current BOOLEAN NOT NULL
);

CREATE TABLE dim_location (
    location_key SERIAL PRIMARY KEY,
    district_name TEXT,
    reporting_area TEXT,
    street_name TEXT,
    lat FLOAT,
    long FLOAT
);

CREATE TABLE dim_ucr_part (
    ucr_part_key SERIAL PRIMARY KEY,
    ucr_part TEXT
);

CREATE TABLE dim_shooting_status (
    shooting_key SERIAL PRIMARY KEY,
    shooting_flag INT
);


-- FACT TABLES


CREATE TABLE fact_incident (
    incident_key SERIAL PRIMARY KEY,
    date_key INT,
    offense_sk INT,
    location_key INT,
    ucr_part_key INT,
    shooting_key INT,
    incident_count INT DEFAULT 1,
	FOREIGN KEY (date_key) REFERENCES dim_date(date_key),
    FOREIGN KEY (offense_sk) REFERENCES dim_offense(offense_sk),
    FOREIGN KEY (location_key) REFERENCES dim_location(location_key),
    FOREIGN KEY (ucr_part_key) REFERENCES dim_ucr_part(ucr_part_key),
    FOREIGN KEY (shooting_key) REFERENCES dim_shooting_status(shooting_key)
);

CREATE TABLE fact_district_monthly_snapshot (
    district_monthly_snapshot_key SERIAL PRIMARY KEY,
    date_key INT,
    location_key INT,
    total_incidents INT,
    total_shootings INT,

    FOREIGN KEY (date_key) REFERENCES dim_date(date_key),
    FOREIGN KEY (location_key) REFERENCES dim_location(location_key)
);

CREATE TABLE fact_offense_monthly_snapshot (
    offense_monthly_snapshot_key SERIAL PRIMARY KEY,
    date_key INT,
    offense_sk INT,
    total_incidents INT,

    FOREIGN KEY (date_key) REFERENCES dim_date(date_key),
    FOREIGN KEY (offense_sk) REFERENCES dim_offense(offense_sk)
);

CREATE TABLE fact_location_cumulative (
    cumulative_key SERIAL PRIMARY KEY,
    date_key INT,
    location_key INT,
    cumulative_incidents INT,
    cumulative_shootings INT,

    FOREIGN KEY (date_key) REFERENCES dim_date(date_key),
    FOREIGN KEY (location_key) REFERENCES dim_location(location_key)
);






TRUNCATE TABLE 
    fact_location_cumulative,
    fact_offense_monthly_snapshot,
    fact_district_monthly_snapshot,
    fact_incident,
    dim_shooting_status,
    dim_ucr_part,
    dim_location,
    dim_offense,
    dim_date
RESTART IDENTITY CASCADE;


-- 1) LOAD DIM_DATE

INSERT INTO dim_date (full_date, year, month, day_of_week)
SELECT DISTINCT
    DATE(occurred_date) AS full_date,
    year,
    month,
    day_of_week
FROM crime_date
WHERE occurred_date IS NOT NULL;


-- 2) LOAD DIM_OFFENSE  (SCD TYPE 2 INITIAL LOAD)

INSERT INTO dim_offense (
    offense_code,
    offense_description,
    offense_group,
    effective_start_date,
    effective_end_date,
    is_current
)
SELECT DISTINCT
    o.offense_code,
    o.offense_description,
    COALESCE(og.offense_code_group, 'Unknown') AS offense_group,
    CURRENT_DATE AS effective_start_date,
    NULL::DATE AS effective_end_date,
    TRUE AS is_current
FROM offense o
LEFT JOIN offense_group og
    ON o.offense_group_id = og.offense_group_id;


-- 3) LOAD DIM_LOCATION

INSERT INTO dim_location (
    district_name,
    reporting_area,
    street_name,
    lat,
    long
)
SELECT DISTINCT
    d.district_name,
    ra.reporting_area,
    st.street_name,
    s.lat,
    s.long
FROM staging_crime s
JOIN district d
    ON s.district = d.district_name
JOIN reporting_area ra
    ON COALESCE(s.reporting_area, 'Unknown') = ra.reporting_area
JOIN street st
    ON COALESCE(s.street, 'Unknown') = st.street_name;


-- 4) LOAD DIM_UCR_PART

INSERT INTO dim_ucr_part (ucr_part)
SELECT DISTINCT ucr_part
FROM ucr_part;


-- 5) LOAD DIM_SHOOTING_STATUS

INSERT INTO dim_shooting_status (shooting_flag)
SELECT DISTINCT shooting_flag
FROM shooting_status;


-- 6) LOAD FACT_INCIDENT

INSERT INTO fact_incident (
    date_key,
    offense_sk,
    location_key,
    ucr_part_key,
    shooting_key,
    incident_count
)
SELECT
    dd.date_key,
    dof.offense_sk,
    dl.location_key,
    du.ucr_part_key,
    ds.shooting_key,
    1 AS incident_count
FROM staging_crime s
JOIN dim_date dd
    ON DATE(s.occurred_on_date) = dd.full_date
JOIN dim_offense dof
    ON s.offense_code = dof.offense_code
   AND dof.is_current = TRUE
JOIN dim_location dl
    ON s.district = dl.district_name
   AND COALESCE(s.reporting_area, 'Unknown') = dl.reporting_area
   AND COALESCE(s.street, 'Unknown') = dl.street_name
   AND (
        (s.lat = dl.lat) OR (s.lat IS NULL AND dl.lat IS NULL)
       )
   AND (
        (s.long = dl.long) OR (s.long IS NULL AND dl.long IS NULL)
       )
JOIN dim_ucr_part du
    ON COALESCE(s.ucr_part, 'Unknown') = du.ucr_part
JOIN dim_shooting_status ds
    ON COALESCE(s.shooting, 0) = ds.shooting_flag
WHERE s.incident_number IS NOT NULL;


-- 7) LOAD FACT_DISTRICT_MONTHLY_SNAPSHOT
--    one row per month per location

INSERT INTO fact_district_monthly_snapshot (
    date_key,
    location_key,
    total_incidents,
    total_shootings
)
SELECT
    dd.date_key,
    dl.location_key,
    COUNT(*) AS total_incidents,
    SUM(COALESCE(s.shooting, 0)) AS total_shootings
FROM staging_crime s
JOIN dim_date dd
    ON DATE(s.occurred_on_date) = dd.full_date
JOIN dim_location dl
    ON s.district = dl.district_name
   AND COALESCE(s.reporting_area, 'Unknown') = dl.reporting_area
   AND COALESCE(s.street, 'Unknown') = dl.street_name
   AND (
        (s.lat = dl.lat) OR (s.lat IS NULL AND dl.lat IS NULL)
       )
   AND (
        (s.long = dl.long) OR (s.long IS NULL AND dl.long IS NULL)
       )
GROUP BY
    dd.date_key,
    dl.location_key;


-- 8) LOAD FACT_OFFENSE_MONTHLY_SNAPSHOT
--    one row per date per offense

INSERT INTO fact_offense_monthly_snapshot (
    date_key,
    offense_sk,
    total_incidents
)
SELECT
    dd.date_key,
    dof.offense_sk,
    COUNT(*) AS total_incidents
FROM staging_crime s
JOIN dim_date dd
    ON DATE(s.occurred_on_date) = dd.full_date
JOIN dim_offense dof
    ON s.offense_code = dof.offense_code
   AND dof.is_current = TRUE
GROUP BY
    dd.date_key,
    dof.offense_sk;


-- 9) LOAD FACT_LOCATION_CUMULATIVE

INSERT INTO fact_location_cumulative (
    date_key,
    location_key,
    cumulative_incidents,
    cumulative_shootings
)
SELECT
    x.date_key,
    x.location_key,
    SUM(x.daily_incidents) OVER (
        PARTITION BY x.location_key
        ORDER BY x.full_date
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS cumulative_incidents,
    SUM(x.daily_shootings) OVER (
        PARTITION BY x.location_key
        ORDER BY x.full_date
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS cumulative_shootings
FROM (
    SELECT
        dd.date_key,
        dd.full_date,
        dl.location_key,
        COUNT(*) AS daily_incidents,
        SUM(COALESCE(s.shooting, 0)) AS daily_shootings
    FROM staging_crime s
    JOIN dim_date dd
        ON DATE(s.occurred_on_date) = dd.full_date
    JOIN dim_location dl
        ON s.district = dl.district_name
       AND COALESCE(s.reporting_area, 'Unknown') = dl.reporting_area
       AND COALESCE(s.street, 'Unknown') = dl.street_name
       AND (
            (s.lat = dl.lat) OR (s.lat IS NULL AND dl.lat IS NULL)
           )
       AND (
            (s.long = dl.long) OR (s.long IS NULL AND dl.long IS NULL)
           )
    GROUP BY
        dd.date_key,
        dd.full_date,
        dl.location_key
) x;


SELECT 'dim_date' AS table_name, COUNT(*) AS row_count FROM dim_date
UNION ALL
SELECT 'dim_offense', COUNT(*) FROM dim_offense
UNION ALL
SELECT 'dim_location', COUNT(*) FROM dim_location
UNION ALL
SELECT 'dim_ucr_part', COUNT(*) FROM dim_ucr_part
UNION ALL
SELECT 'dim_shooting_status', COUNT(*) FROM dim_shooting_status
UNION ALL
SELECT 'fact_incident', COUNT(*) FROM fact_incident
UNION ALL
SELECT 'fact_district_monthly_snapshot', COUNT(*) FROM fact_district_monthly_snapshot
UNION ALL
SELECT 'fact_offense_monthly_snapshot', COUNT(*) FROM fact_offense_monthly_snapshot
UNION ALL
SELECT 'fact_location_cumulative', COUNT(*) FROM fact_location_cumulative;








SELECT COUNT(*) 
FROM fact_incident fi
JOIN dim_shooting_status ds 
    ON fi.shooting_key = ds.shooting_key
WHERE ds.shooting_flag = 1;




SELECT
    dd.year,
    dd.month,
    dof.offense_description,
    dl.district_name,
    COUNT(*) AS total_incidents,
    SUM(CASE WHEN ds.shooting_flag = 1 THEN 1 ELSE 0 END) AS total_shootings
FROM fact_incident fi
JOIN dim_date dd
    ON fi.date_key = dd.date_key
JOIN dim_offense dof
    ON fi.offense_sk = dof.offense_sk
JOIN dim_location dl
    ON fi.location_key = dl.location_key
JOIN dim_shooting_status ds
    ON fi.shooting_key = ds.shooting_key
WHERE dof.is_current = TRUE
GROUP BY
    dd.year,
    dd.month,
    dof.offense_description,
    dl.district_name
HAVING SUM(CASE WHEN ds.shooting_flag = 1 THEN 1 ELSE 0 END) > 0
ORDER BY
    total_shootings DESC,
    total_incidents DESC;






SELECT
    dd.year,
    dd.month,
    dl.district_name,
    SUM(fi.incident_count) AS total_incidents,
    RANK() OVER (
        PARTITION BY dd.year, dd.month
        ORDER BY SUM(fi.incident_count) DESC
    ) AS district_rank
FROM fact_incident fi
JOIN dim_date dd
    ON fi.date_key = dd.date_key
JOIN dim_location dl
    ON fi.location_key = dl.location_key
GROUP BY
    dd.year,
    dd.month,
    dl.district_name
ORDER BY
    dd.year,
    dd.month,
    district_rank;
