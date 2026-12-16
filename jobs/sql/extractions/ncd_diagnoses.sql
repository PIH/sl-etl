-- Set up locale and encounter type variables
SET @locale = GLOBAL_PROPERTY_VALUE('default_locale', 'en');

set @ncd_intake = (SELECT encounter_type_id FROM encounter_type et WHERE uuid = 'ae06d311-1866-455b-8a64-126a9bd74171');
set @ncd_followup = (SELECT encounter_type_id FROM encounter_type et WHERE uuid = '5cbfd6a2-92d9-4ad0-b526-9d29bfe1d10c');
set @NCDFollowupPart1 = (SELECT encounter_type_id FROM encounter_type where uuid = 'e02a8c32-4f14-4ff7-a4e9-2f087d9a1cf7'); 
set @NCDFollowupPart2 = (SELECT encounter_type_id FROM encounter_type where uuid = '6a3afa6f-8f78-44a9-80c9-3f4f3b6ad8f2'); 
set @NCDInitialPart1 = (SELECT encounter_type_id FROM encounter_type where uuid = '48c413c4-e7f6-491a-8431-900451fe8a32'); 
set @NCDInitialPart2 = (SELECT encounter_type_id FROM encounter_type where uuid = '43423212-6f70-4df8-a9f7-2aef88df1ee2'); 


SET @partition = '${partitionNum}';

-- Diagnoses table
DROP TEMPORARY TABLE IF EXISTS temp_ncd_diagnoses;
CREATE TEMPORARY TABLE temp_ncd_diagnoses (
    obs_id                  INT(11),
    obs_group_id            INT(11),
    patient_id              INT(11),
    emr_id                  VARCHAR(50),
    ncd_program_id          INT(11),
    encounter_id            INT(11),
    encounter_datetime      DATETIME,
    encounter_location_id   INT(11),
    encounter_location      VARCHAR(255),
    datetime_entered        DATE,
    creator                 INT(11),
    user_entered            VARCHAR(255),
    provider                VARCHAR(255),
    encounter_type_id       INT(11),
    encounter_type          VARCHAR(255),
    dx_order                VARCHAR(255),
    certainty               VARCHAR(255),
    coded                   BIT,
    diagnosis_concept_id    INT(11),
    coded_diagnosis         VARCHAR(255),
    non_coded_diagnosis     VARCHAR(255),
    diagnosis_entered       VARCHAR(255),
    icd10_code              varchar(255),
    index_asc               INT,
    index_desc              INT
);

SET @dx_coded_concept_id    = concept_from_mapping('PIH','3064');
SET @dx_non_coded_concept_id= concept_from_mapping('PIH','7416');

-- Insert coded diagnoses
INSERT INTO temp_ncd_diagnoses (
	obs_id,
	obs_group_id,
    patient_id,
    encounter_id,
    encounter_type_id,
    encounter_datetime,
    encounter_location_id,
    datetime_entered,
    creator,
    diagnosis_concept_id,
    coded
)
SELECT
    obs_id,
    obs_group_id,
    patient_id,
    o.encounter_id,
    e.encounter_type,
    encounter_datetime,
    e.location_id,
    o.date_created,
    o.creator,
    o.value_coded,
    1
FROM obs o
INNER JOIN encounter e
    ON o.encounter_id = e.encounter_id
    AND e.encounter_type IN (@ncd_intake, @ncd_followup, @NCDInitialPart1, @NCDInitialPart2, @NCDFollowupPart1, @NCDFollowupPart2)
WHERE o.concept_id = @dx_coded_concept_id
  AND o.voided = 0
  AND e.voided = 0;

-- Insert non-coded diagnoses
INSERT INTO temp_ncd_diagnoses (
    obs_id,
    obs_group_id,
    patient_id,
    encounter_id,
    encounter_type_id,
    encounter_datetime,
    encounter_location_id,
    datetime_entered,
    creator,
    non_coded_diagnosis,
    coded
)
SELECT
    obs_id,
    obs_group_id,
    patient_id,
    o.encounter_id,
    e.encounter_type,
    encounter_datetime,
    e.location_id,
    o.date_created,
    o.creator,
    o.value_text,
    0
FROM obs o
INNER JOIN encounter e
    ON o.encounter_id = e.encounter_id
    AND e.encounter_type IN (@ncd_intake, @ncd_followup)
WHERE o.concept_id = @dx_non_coded_concept_id
  AND o.voided = 0
  AND e.voided = 0;

CREATE INDEX temp_ncd_diagnoses_ei ON temp_ncd_diagnoses(encounter_id);
CREATE INDEX temp_ncd_diagnoses_ogi ON temp_ncd_diagnoses(obs_group_id);

-- Encounter-level columns
DROP TEMPORARY TABLE IF EXISTS  temp_ncd_dx_encounters;
CREATE TEMPORARY TABLE  temp_ncd_dx_encounters (
    patient_id              INT(11),
    encounter_id            INT(11),
    encounter_datetime      DATETIME,
    ncd_program_id          INT(11),
    encounter_location_id   INT(11),
    encounter_location      VARCHAR(255),
    creator                 INT(11),
    user_entered            VARCHAR(255),
    provider      VARCHAR(255),
    encounter_type_id       INT(11),
    encounter_type          VARCHAR(255)
);

INSERT INTO  temp_ncd_dx_encounters (
    patient_id,
    encounter_id,
    encounter_datetime,
    encounter_location_id,
    creator,
    encounter_type_id
)
SELECT DISTINCT
    patient_id,
    encounter_id,
    encounter_datetime,
    encounter_location_id,
    creator,
    encounter_type_id
FROM temp_ncd_diagnoses;

CREATE INDEX  temp_ncd_dx_encounters_ei ON  temp_ncd_dx_encounters(encounter_id, creator);

UPDATE  temp_ncd_dx_encounters n
INNER JOIN location l on l.location_id = n.encounter_location_id
SET n.encounter_location = l.name;

-- the creators' non-voided names, then the preferred, then latest, as person_name_of_user() picks it (P6)
DROP TEMPORARY TABLE IF EXISTS temp_ncd_dx_user_names;
CREATE TEMPORARY TABLE temp_ncd_dx_user_names (index (user_id, preferred, date_created, person_name_id))
SELECT u.user_id, pn.preferred, pn.date_created, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as name
FROM users u
INNER JOIN (select distinct creator from temp_ncd_dx_encounters) c on c.creator = u.user_id
INNER JOIN person_name pn on pn.person_id = u.person_id and pn.voided = 0;

UPDATE  temp_ncd_dx_encounters n
SET user_entered = (select un.name from temp_ncd_dx_user_names un where un.user_id = n.creator
	order by un.preferred desc, un.date_created desc, un.person_name_id desc limit 1);

UPDATE  temp_ncd_dx_encounters n
INNER JOIN encounter_type et
    ON et.encounter_type_id = n.encounter_type_id
SET encounter_type = et.name;

-- the encounters' providers' names, then the first encounter provider, as provider() picks it (P6)
DROP TEMPORARY TABLE IF EXISTS temp_ncd_dx_providers;
CREATE TEMPORARY TABLE temp_ncd_dx_providers (index (encounter_id, encounter_provider_id, person_name_id))
SELECT ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as name
FROM encounter_provider ep
INNER JOIN (select distinct encounter_id from temp_ncd_dx_encounters) e on e.encounter_id = ep.encounter_id
INNER JOIN provider pv on pv.provider_id = ep.provider_id
INNER JOIN person_name pn on pn.person_id = pv.person_id and pn.voided = 0
WHERE ep.voided = 0;

UPDATE  temp_ncd_dx_encounters n
SET provider = (select p.name from temp_ncd_dx_providers p where p.encounter_id = n.encounter_id
	order by p.encounter_provider_id, p.person_name_id limit 1);

-- the patients' NCD programs read once, then the latest enrolled one the encounter falls in,
-- as patient_program_id_from_encounter() picks it (P6)
SET @ncdProgramId = program('NCD');
DROP TEMPORARY TABLE IF EXISTS temp_ncd_dx_programs;
CREATE TEMPORARY TABLE temp_ncd_dx_programs (index (patient_id, date_enrolled, patient_program_id))
SELECT pp.patient_id, pp.patient_program_id, pp.date_enrolled, pp.date_completed
FROM patient_program pp
INNER JOIN (select distinct patient_id from temp_ncd_dx_encounters) p on p.patient_id = pp.patient_id
WHERE pp.program_id = @ncdProgramId;

UPDATE  temp_ncd_dx_encounters n
SET ncd_program_id = (select pp.patient_program_id from temp_ncd_dx_programs pp
	where pp.patient_id = n.patient_id
	and date(pp.date_enrolled) <= date(n.encounter_datetime)
	and (date(pp.date_completed) >= date(n.encounter_datetime) or pp.date_completed is null)
	order by pp.date_enrolled desc, pp.patient_program_id desc limit 1);

UPDATE temp_ncd_diagnoses d
INNER JOIN  temp_ncd_dx_encounters de
    ON de.encounter_id = d.encounter_id
    AND de.creator = d.creator
SET d.encounter_location = de.encounter_location,
    d.user_entered = de.user_entered,
    d.encounter_type = de.encounter_type,
    d.provider = de.provider,
    d.ncd_program_id = de.ncd_program_id;

-- Patient-level columns
DROP TEMPORARY TABLE IF EXISTS temp_emrids;
CREATE TEMPORARY TABLE temp_emrids (
    patient_id              INT(11),
    emr_id                  VARCHAR(50)
);

INSERT INTO temp_emrids(patient_id)
SELECT DISTINCT patient_id
FROM temp_ncd_diagnoses;

CREATE INDEX temp_emrids_patient_id ON temp_emrids(patient_id);

-- the patients' identifiers of the type read once (P6), then the preferred, then latest, as patient_identifier() picks it
SET @primary_emr_id_type = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
DROP TEMPORARY TABLE IF EXISTS temp_ncd_dx_identifiers;
CREATE TEMPORARY TABLE temp_ncd_dx_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
SELECT i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
FROM patient_identifier i
INNER JOIN patient_identifier_type pit on pit.patient_identifier_type_id = i.identifier_type
INNER JOIN temp_emrids t on t.patient_id = i.patient_id
WHERE (pit.name = @primary_emr_id_type or pit.uuid = @primary_emr_id_type)
AND i.voided = 0;

UPDATE temp_emrids t
SET emr_id = (select i.identifier from temp_ncd_dx_identifiers i where i.patient_id = t.patient_id
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

UPDATE temp_ncd_diagnoses n
INNER JOIN temp_emrids e
    ON e.patient_id = n.patient_id
SET n.emr_id = e.emr_id;

-- Diagnosis-level columns
DROP TEMPORARY TABLE IF EXISTS temp_obs;
CREATE TEMPORARY TABLE temp_obs AS
SELECT
    o.obs_id,
    o.voided,
    o.obs_group_id,
    o.encounter_id,
    o.person_id,
    o.concept_id,
    o.value_coded,
    o.value_numeric,
    o.value_text,
    o.value_datetime,
    o.value_coded_name_id,
    o.comments
FROM obs o
INNER JOIN temp_ncd_diagnoses n
    ON n.obs_group_id = o.obs_group_id
WHERE o.voided = 0;

CREATE INDEX temp_obs_ogi ON temp_obs(obs_group_id);

UPDATE temp_ncd_diagnoses
SET coded_diagnosis = concept_name(diagnosis_concept_id, @locale);

UPDATE temp_ncd_diagnoses
SET certainty = obs_from_group_id_value_coded_list_from_temp(obs_group_id, 'PIH','1379', @locale);

UPDATE temp_ncd_diagnoses
SET dx_order= obs_from_group_id_value_coded_list_from_temp(obs_group_id, 'PIH','7537', @locale); 

UPDATE temp_ncd_diagnoses
SET diagnosis_entered =
CASE
	when coded = 1 then coded_diagnosis 
	else non_coded_diagnosis
END;

-- ICD-10 codes of the diagnoses' concepts read once, then "SAME-AS" first, then the lowest code, as retrieveICD10() picks it (P6)
DROP TEMPORARY TABLE IF EXISTS temp_ncd_dx_icd10;
CREATE TEMPORARY TABLE temp_ncd_dx_icd10 (index (concept_id, same_as, code, concept_map_id))
SELECT crm.concept_id, if(cmt.uuid = '35543629-7d8c-11e1-909d-c80aa9edcf4e', 0, 1) as same_as, crt.code, crm.concept_map_id
FROM concept_reference_term crt
INNER JOIN concept_reference_map crm on crm.concept_reference_term_id = crt.concept_reference_term_id
INNER JOIN concept_reference_source crs on crt.concept_source_id = crs.concept_source_id and crs.retired = 0
INNER JOIN concept_map_type cmt on cmt.concept_map_type_id = crm.concept_map_type_id
INNER JOIN (select distinct diagnosis_concept_id from temp_ncd_diagnoses) d on d.diagnosis_concept_id = crm.concept_id
WHERE crt.retired = 0
AND crs.name = 'ICD-10-WHO';

UPDATE temp_ncd_diagnoses t
SET icd10_code = (select i.code from temp_ncd_dx_icd10 i where i.concept_id = t.diagnosis_concept_id
	order by i.same_as, i.code, i.concept_map_id limit 1);

-- Final output
SELECT
    CONCAT(@partition, '-', obs_id)         AS "obs_id",
    CONCAT(@partition, '-', patient_id)        AS "patient_id",
    emr_id,
    CONCAT(@partition, '-', ncd_program_id)    AS "ncd_program_id",
    CONCAT(@partition, '-', encounter_id)      AS "encounter_id",
    encounter_datetime,
    encounter_location,
    datetime_entered,
    user_entered,
    provider,
    encounter_type,
    diagnosis_entered,
    dx_order,
    certainty,
    coded,
    icd10_code,
    index_asc,
    index_desc
FROM temp_ncd_diagnoses;
