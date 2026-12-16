SET @locale = GLOBAL_PROPERTY_VALUE('default_locale', 'en');
SET @partition = '${partitionNum}';

-- Get patient identifier types
SET @identifier_type = (SELECT patient_identifier_type_id FROM patient_identifier_type pit WHERE uuid = '1a2acce0-7426-11e5-a837-0800200c9a66');
SET @kgh_identifier_type = (SELECT patient_identifier_type_id FROM patient_identifier_type pit WHERE uuid = 'c09a1d24-7162-11eb-8aa6-0242ac110002');

-- Drop and create temporary table
DROP TEMPORARY TABLE IF EXISTS temp_all_programs;

CREATE TEMPORARY TABLE temp_all_programs (
	patient_program_id    INT,
    patient_id            INT,
    wellbody_emr_id       VARCHAR(50),
    kgh_emr_id            VARCHAR(50),
    program_name          VARCHAR(50),
    date_enrolled         DATE,
    date_completed        DATE,
    program_outcome_concept_id INT(11),
    program_outcome       VARCHAR(255),
    creator               INT(11),
    user_entered          TEXT,
    index_asc             INT,
    index_desc            INT
);

-- Insert program data
INSERT INTO temp_all_programs (
	patient_program_id,
    patient_id,
    program_name,
    date_enrolled,
    date_completed,
    program_outcome_concept_id,
    creator
)
SELECT 
    pp.patient_program_id,
	pp.patient_id,
    p.name AS program_name,
    pp.date_enrolled,
    pp.date_completed,
    pp.outcome_concept_id,
    pp.creator
FROM 
    patient_program pp
    LEFT JOIN program p ON pp.program_id = p.program_id
WHERE 
    pp.voided = 0;

UPDATE temp_all_programs ap 
set program_outcome = concept_name(program_outcome_concept_id, @locale);

-- the users' names read once (P6), then each user's preferred, then latest, as person_name_of_user() picks it
DROP TEMPORARY TABLE IF EXISTS temp_user_names;
CREATE TEMPORARY TABLE temp_user_names (index (user_id, preferred, date_created, person_name_id))
SELECT u.user_id, pn.preferred, pn.date_created, pn.person_name_id, pn.given_name, pn.family_name
FROM users u
INNER JOIN person_name pn ON pn.person_id = u.person_id AND pn.voided = 0
WHERE u.user_id IN (SELECT creator FROM temp_all_programs);

UPDATE temp_all_programs t
SET t.user_entered = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_user_names n WHERE n.user_id = t.creator
                    ORDER BY n.preferred DESC, n.date_created DESC, n.person_name_id DESC LIMIT 1);

-- Update identifiers: the patients' Wellbody and KGH identifiers read once (P6), then each patient's preferred,
-- then latest, as patient_identifier() picks it
DROP TEMPORARY TABLE IF EXISTS temp_patient_identifiers;
CREATE TEMPORARY TABLE temp_patient_identifiers (index (patient_id, identifier_type, preferred, date_created, patient_identifier_id))
SELECT i.patient_id, i.identifier_type, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
FROM patient_identifier i
WHERE i.voided = 0
AND i.identifier_type IN (@identifier_type, @kgh_identifier_type)
AND i.patient_id IN (SELECT patient_id FROM temp_all_programs);

UPDATE temp_all_programs ae
SET ae.wellbody_emr_id = (SELECT i.identifier FROM temp_patient_identifiers i WHERE i.patient_id = ae.patient_id AND i.identifier_type = @identifier_type
                          ORDER BY i.preferred DESC, i.date_created DESC, i.patient_identifier_id DESC LIMIT 1);

UPDATE temp_all_programs ae
SET ae.kgh_emr_id = (SELECT i.identifier FROM temp_patient_identifiers i WHERE i.patient_id = ae.patient_id AND i.identifier_type = @kgh_identifier_type
                     ORDER BY i.preferred DESC, i.date_created DESC, i.patient_identifier_id DESC LIMIT 1);

-- Remove rows with no EMR IDs
DELETE FROM temp_all_programs 
WHERE wellbody_emr_id IS NULL 
  AND kgh_emr_id IS NULL;

-- Final output
SELECT 
    CONCAT(@partition, "-", patient_program_id) AS patient_program_id,
    CONCAT(@partition, "-", patient_id) AS patient_id,
    wellbody_emr_id,
    kgh_emr_id,
    COALESCE(wellbody_emr_id, kgh_emr_id) AS emr_id,
    program_name,
    date_enrolled,
    date_completed,
    program_outcome,
    user_entered,
    index_asc,
    index_desc
FROM 
    temp_all_programs;
