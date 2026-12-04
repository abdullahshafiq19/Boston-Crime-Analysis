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
    lat DOUBLE PRECISION,
    long DOUBLE PRECISION,
    full_date DATE,
    quarter INT
);

SELECT COUNT(*) FROM staging_crime;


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

CREATE TABLE date_dim (
    date_id SERIAL PRIMARY KEY,
    occurred_date TIMESTAMP,
    year INT,
    month INT,
    day_of_week TEXT
);

CREATE TABLE time_dim (
    time_id SERIAL PRIMARY KEY,
    hour INT UNIQUE
);

CREATE TABLE ucr_part (
    ucr_part_id SERIAL PRIMARY KEY,
    ucr_part TEXT UNIQUE
);

CREATE TABLE shooting_status (
    shooting_id SERIAL PRIMARY KEY,
    shooting_flag INT UNIQUE
);

CREATE TABLE incident (
    incident_id SERIAL PRIMARY KEY,
    incident_number TEXT UNIQUE,
    offense_code INT,
    district_id INT,
    reporting_area_id INT,
    street_id INT,
    date_id INT,
    time_id INT,
    ucr_part_id INT,
    shooting_id INT,
	FOREIGN KEY (offense_code) REFERENCES offense(offense_code),
    FOREIGN KEY (district_id) REFERENCES district(district_id),
    FOREIGN KEY (reporting_area_id) REFERENCES reporting_area(reporting_area_id),
    FOREIGN KEY (street_id) REFERENCES street(street_id),
    FOREIGN KEY (date_id) REFERENCES date_dim(date_id),
    FOREIGN KEY (time_id) REFERENCES time_dim(time_id),
    FOREIGN KEY (ucr_part_id) REFERENCES ucr_part(ucr_part_id),
    FOREIGN KEY (shooting_id) REFERENCES shooting_status(shooting_id)
);


TRUNCATE TABLE incident, offense, offense_group, district, reporting_area, street, date_dim, time_dim, ucr_part, shooting_status
RESTART IDENTITY CASCADE;

INSERT INTO offense_group (offense_code_group)
SELECT DISTINCT COALESCE(offense_code_group, 'Unknown')
FROM staging_crime;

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

INSERT INTO district (district_name)
SELECT DISTINCT district
FROM staging_crime
WHERE district IS NOT NULL;

INSERT INTO reporting_area (reporting_area)
SELECT DISTINCT COALESCE(reporting_area, 'Unknown')
FROM staging_crime;

INSERT INTO street (street_name)
SELECT DISTINCT COALESCE(street, 'Unknown')
FROM staging_crime;

INSERT INTO date_dim (occurred_date, year, month, day_of_week)
SELECT DISTINCT occurred_on_date, year, month, day_of_week
FROM staging_crime
WHERE occurred_on_date IS NOT NULL;

INSERT INTO time_dim (hour)
SELECT DISTINCT hour
FROM staging_crime
WHERE hour IS NOT NULL;

INSERT INTO ucr_part (ucr_part)
SELECT DISTINCT COALESCE(ucr_part, 'Unknown')
FROM staging_crime;

INSERT INTO shooting_status (shooting_flag)
SELECT DISTINCT COALESCE(shooting, 0)
FROM staging_crime;


TRUNCATE TABLE incident RESTART IDENTITY CASCADE;

INSERT INTO incident (
    incident_number,
    offense_code,
    district_id,
    reporting_area_id,
    street_id,
    date_id,
    time_id,
    ucr_part_id,
    shooting_id
)
SELECT DISTINCT ON (s.incident_number)
    s.incident_number,
    s.offense_code,
    d.district_id,
    ra.reporting_area_id,
    st.street_id,
    dt.date_id,
    tm.time_id,
    u.ucr_part_id,
    ss.shooting_id
FROM staging_crime s
JOIN offense o ON s.offense_code = o.offense_code
JOIN district d ON s.district = d.district_name
JOIN reporting_area ra ON COALESCE(s.reporting_area, 'Unknown') = ra.reporting_area
JOIN street st ON COALESCE(s.street, 'Unknown') = st.street_name
JOIN date_dim dt ON s.occurred_on_date = dt.occurred_date
JOIN time_dim tm ON s.hour = tm.hour
JOIN ucr_part u ON COALESCE(s.ucr_part, 'Unknown') = u.ucr_part
JOIN shooting_status ss ON COALESCE(s.shooting, 0) = ss.shooting_flag
WHERE s.incident_number IS NOT NULL
  AND s.offense_code IS NOT NULL
ORDER BY s.incident_number, s.occurred_on_date;



SELECT COUNT(*) FROM incident;








--untuned



EXPLAIN (ANALYZE, BUFFERS)
SELECT
    d.district_name,
    o.offense_description,
    dd.year,
    dd.month,
    COUNT(i.incident_id) AS total_incidents
FROM incident i
JOIN offense o
    ON i.offense_code = o.offense_code
JOIN offense_group og
    ON o.offense_group_id = og.offense_group_id
JOIN district d
    ON i.district_id = d.district_id
JOIN reporting_area ra
    ON i.reporting_area_id = ra.reporting_area_id
JOIN street s
    ON i.street_id = s.street_id
JOIN date_dim dd
    ON i.date_id = dd.date_id
JOIN time_dim td
    ON i.time_id = td.time_id
JOIN ucr_part u
    ON i.ucr_part_id = u.ucr_part_id
JOIN shooting_status ss
    ON i.shooting_id = ss.shooting_id
WHERE
    dd.year = 2024
    AND d.district_name = 'B2'
    AND ss.shooting_flag = 1
GROUP BY
    d.district_name,
    o.offense_description,
    dd.year,
    dd.month
ORDER BY
    total_incidents DESC;





--tuned




EXPLAIN (ANALYZE, BUFFERS)
WITH filtered_incidents AS (
    SELECT
        i.incident_id,
        i.offense_code,
        i.district_id,
        i.date_id
    FROM incident i
    JOIN date_dim dd
        ON i.date_id = dd.date_id
    JOIN district d
        ON i.district_id = d.district_id
    JOIN shooting_status ss
        ON i.shooting_id = ss.shooting_id
    WHERE
        dd.year = 2024
        AND d.district_name = 'B2'
        AND ss.shooting_flag = 1
)
SELECT
    d.district_name,
    o.offense_description,
    dd.year,
    dd.month,
    COUNT(fi.incident_id) AS total_incidents
FROM filtered_incidents fi
JOIN offense o
    ON fi.offense_code = o.offense_code
JOIN district d
    ON fi.district_id = d.district_id
JOIN date_dim dd
    ON fi.date_id = dd.date_id
GROUP BY
    d.district_name,
    o.offense_description,
    dd.year,
    dd.month
ORDER BY
    total_incidents DESC;












--------------------
--------------------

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
FROM date_dim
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




SELECT COUNT(*) FROM dim_offense;
SELECT COUNT(*) FROM fact_incident;








CREATE TABLE stg_dim_date (
    full_date DATE,
    year INT,
    month INT,
    day_of_week TEXT
);

CREATE TABLE stg_dim_offense (
    offense_code INT,
    offense_description TEXT,
    offense_group TEXT
);

CREATE TABLE stg_dim_location (
    district_name TEXT,
    reporting_area TEXT,
    street_name TEXT,
    lat DOUBLE PRECISION,
    long DOUBLE PRECISION
);

CREATE TABLE stg_dim_ucr_part (
    ucr_part TEXT
);

CREATE TABLE stg_dim_shooting_status (
    shooting_flag INT
);

CREATE TABLE stg_fact_incident (
    full_date DATE,
    offense_code INT,
    district_name TEXT,
    reporting_area TEXT,
    street_name TEXT,
    lat DOUBLE PRECISION,
    long DOUBLE PRECISION,
    ucr_part TEXT,
    shooting_flag INT
);




--Create DW staging tables
CREATE OR REPLACE PROCEDURE load_dw_staging()
LANGUAGE plpgsql
AS $$
BEGIN
    TRUNCATE TABLE
        stg_dim_date,
        stg_dim_offense,
        stg_dim_location,
        stg_dim_ucr_part,
        stg_dim_shooting_status,
        stg_fact_incident;

    INSERT INTO stg_dim_date (full_date, year, month, day_of_week)
    SELECT DISTINCT
        DATE(occurred_date),
        year,
        month,
        day_of_week
    FROM date_dim
    WHERE occurred_date IS NOT NULL;

    INSERT INTO stg_dim_offense (offense_code, offense_description, offense_group)
    SELECT DISTINCT
        o.offense_code,
        o.offense_description,
        COALESCE(og.offense_code_group, 'Unknown')
    FROM offense o
    LEFT JOIN offense_group og
        ON o.offense_group_id = og.offense_group_id;

    INSERT INTO stg_dim_location (district_name, reporting_area, street_name, lat, long)
    SELECT DISTINCT
        d.district_name,
        ra.reporting_area,
        st.street_name,
        sc.lat,
        sc.long
    FROM staging_crime sc
    JOIN district d
        ON sc.district = d.district_name
    JOIN reporting_area ra
        ON COALESCE(sc.reporting_area, 'Unknown') = ra.reporting_area
    JOIN street st
        ON COALESCE(sc.street, 'Unknown') = st.street_name;

    INSERT INTO stg_dim_ucr_part (ucr_part)
    SELECT DISTINCT ucr_part
    FROM ucr_part;

    INSERT INTO stg_dim_shooting_status (shooting_flag)
    SELECT DISTINCT shooting_flag
    FROM shooting_status;

    INSERT INTO stg_fact_incident (
        full_date,
        offense_code,
        district_name,
        reporting_area,
        street_name,
        lat,
        long,
        ucr_part,
        shooting_flag
    )
    SELECT
        DATE(sc.occurred_on_date),
        sc.offense_code,
        sc.district,
        COALESCE(sc.reporting_area, 'Unknown'),
        COALESCE(sc.street, 'Unknown'),
        sc.lat,
        sc.long,
        COALESCE(sc.ucr_part, 'Unknown'),
        COALESCE(sc.shooting, 0)
    FROM staging_crime sc
    WHERE sc.incident_number IS NOT NULL
      AND sc.offense_code IS NOT NULL
      AND sc.occurred_on_date IS NOT NULL;
END;
$$;




CALL load_dw_staging();




SELECT 'stg_dim_date' AS table_name, COUNT(*) FROM stg_dim_date
UNION ALL SELECT 'stg_dim_offense', COUNT(*) FROM stg_dim_offense
UNION ALL SELECT 'stg_dim_location', COUNT(*) FROM stg_dim_location
UNION ALL SELECT 'stg_fact_incident', COUNT(*) FROM stg_fact_incident;







--STAGING → DIMENSIONS
CREATE OR REPLACE PROCEDURE load_dw_dimensions()
LANGUAGE plpgsql
AS $$
BEGIN

    -- DIM DATE
    INSERT INTO dim_date (full_date, year, month, day_of_week)
    SELECT DISTINCT
        full_date,
        year,
        month,
        day_of_week
    FROM stg_dim_date
    ON CONFLICT DO NOTHING;


    -- DIM UCR PART
    INSERT INTO dim_ucr_part (ucr_part)
    SELECT DISTINCT ucr_part
    FROM stg_dim_ucr_part
    ON CONFLICT DO NOTHING;


    -- DIM SHOOTING
    INSERT INTO dim_shooting_status (shooting_flag)
    SELECT DISTINCT shooting_flag
    FROM stg_dim_shooting_status
    ON CONFLICT DO NOTHING;


    -- DIM LOCATION
    INSERT INTO dim_location (district_name, reporting_area, street_name, lat, long)
    SELECT DISTINCT
        district_name,
        reporting_area,
        street_name,
        lat,
        long
    FROM stg_dim_location;


    -- SCD TYPE 2 FOR OFFENSE

    -- 1. Expire old records if changed
    UPDATE dim_offense d
    SET
        effective_end_date = CURRENT_DATE,
        is_current = FALSE
    FROM stg_dim_offense s
    WHERE d.offense_code = s.offense_code
      AND d.is_current = TRUE
      AND (
            d.offense_description <> s.offense_description
         OR d.offense_group <> s.offense_group
      );

    -- 2. Insert new records
    INSERT INTO dim_offense (
        offense_code,
        offense_description,
        offense_group,
        effective_start_date,
        effective_end_date,
        is_current
    )
    SELECT
        s.offense_code,
        s.offense_description,
        s.offense_group,
        CURRENT_DATE,
        NULL,
        TRUE
    FROM stg_dim_offense s
    WHERE NOT EXISTS (
        SELECT 1
        FROM dim_offense d
        WHERE d.offense_code = s.offense_code
          AND d.is_current = TRUE
    );

END;
$$;


CALL load_dw_dimensions();



SELECT COUNT(*) FROM dim_offense;
SELECT COUNT(*) FROM dim_location;
SELECT COUNT(*) FROM dim_date;




---dim_offense = 131 means SCD Type 2 added extra rows, which is okay if some offense values changed or duplicates were detected as new versions.


--Load STAGING → FACT tables

CREATE OR REPLACE PROCEDURE load_dw_facts()
LANGUAGE plpgsql
AS $$
BEGIN
    TRUNCATE TABLE
        fact_location_cumulative,
        fact_offense_monthly_snapshot,
        fact_district_monthly_snapshot,
        fact_incident
    RESTART IDENTITY CASCADE;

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
        1
    FROM stg_fact_incident s
    JOIN dim_date dd
        ON s.full_date = dd.full_date
    JOIN dim_offense dof
        ON s.offense_code = dof.offense_code
       AND dof.is_current = TRUE
    JOIN dim_location dl
        ON s.district_name = dl.district_name
       AND s.reporting_area = dl.reporting_area
       AND s.street_name = dl.street_name
       AND ((s.lat = dl.lat) OR (s.lat IS NULL AND dl.lat IS NULL))
       AND ((s.long = dl.long) OR (s.long IS NULL AND dl.long IS NULL))
    JOIN dim_ucr_part du
        ON s.ucr_part = du.ucr_part
    JOIN dim_shooting_status ds
        ON s.shooting_flag = ds.shooting_flag;

END;
$$;



CALL load_dw_facts();



SELECT COUNT(*) FROM fact_incident;




CREATE OR REPLACE PROCEDURE run_dw_pipeline()
LANGUAGE plpgsql
AS $$
BEGIN
    CALL load_dw_staging();
    CALL load_dw_dimensions();
    CALL load_dw_facts();
END;
$$;




CALL run_dw_pipeline();



--scd example -------------------------------------------------

SELECT *
FROM dim_offense
WHERE offense_code = 111
ORDER BY offense_sk;
--in oltp
SELECT *
FROM offense
WHERE offense_code = 111;


UPDATE stg_dim_offense
SET offense_description = 'MURDER - UPDATED DESCRIPTION'
WHERE offense_code = 111;


CALL load_dw_dimensions();


SELECT
    offense_sk,
    offense_code,
    offense_description,
    effective_start_date,
    effective_end_date,
    is_current
FROM dim_offense
WHERE offense_code = 111
ORDER BY offense_sk;







select incident_id, count(*) AS ifDuplicate from incident group by incident_id having count(*) > 1;


select incident_number, count(*) AS ifDuplicate from incident group by incident_number having count(*) > 1;


select District_id, COUNT(distinct offense_code) as DiffOff from incident
group by district_id 
having count(distinct offense_code) >1;




 
select offense_code, COUNT(distinct district_id) as DiffOff from incident
group by offense_code 
having count(distinct  district_id) >1;
































select * from incident;



select incident_id, COUNT(*) as dupli from incident group by incident_id having count(*) > 1;



select incident_number, COUNT(*) as dupli from incident group by incident_number having count(*) > 1;



select district_id, count(distinct offense_code) as diff_OFFENSE from incident group by district_id having count(distinct offense_code) > 1;


select offense_code, count(distinct district_id) as diff_OFFENSE from incident group by offense_code having count(distinct district_id) > 1;



-- basic joins

select * from offense;


select * from District;


select incident.incident_number, offense.offense_description, district.district_name
from incident 
join offense on incident.offence_code = offense.offense_code
join district on incident.district_id = district.district_id;




select incident.incident_number, offense.offense_description, district.district_name
from incident
join offense on incident.offense_code = offense.offense_code
join district on incident.district_id = district.district_id;
































--basics join queries 

select incident.incident_number, offense.offense_description, district.district_name 
from incident 
join offense incident.offense_code = offense.offense_code
join district on incident.district_id = district.district_id;























































SELECT 
    incident.incident_number,
    offense.offense_description,
    district.district_name
FROM incident
JOIN offense
    ON incident.offense_code = offense.offense_code
JOIN district
    ON incident.district_id = district.district_id
LIMIT 10;































select * from incident;



select incident_id, COUNT(*) as dupli from incident group by incident_id having count(*) > 1;


select district_id, count(distinct offense_code) as different_offense from incident group by district_id having count(distinct offense_code) > 1;





select offense_code, count(distinct district_id) as different_district from incident group by offense_code having count(distinct district_id) > 1;





--joins

select incident.incident_number, offense.offense_description, district.district_name
from incident
join offense on incident.offense_code = offense.offense_code
join district on incident.district_id = district.district_id;


























