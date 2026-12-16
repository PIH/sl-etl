-- Set partition parameter
-- set @startDate = '2021-01-01';
-- set @endDate = '2021-01-31';
SET @partition = '${partitionNum}';

-- Create temporary table for all diagnoses
DROP TEMPORARY TABLE IF EXISTS all_diagnosis;
CREATE TEMPORARY TABLE all_diagnosis (
    patient_id           INT,
    patient_primary_id   VARCHAR(50),
    loc_registered       VARCHAR(255),
    unknown_patient      boolean,
    gender               VARCHAR(50),
    age_at_encounter     INT,
    district             VARCHAR(255),
    chiefdom             VARCHAR(255),
    encounter_id         INT,
    encounter_location   VARCHAR(255),
    obs_id               INT,
    obs_group_id         INT,
    value_text           TEXT, 
    obs_datetime         DATETIME,
    entered_by           VARCHAR(255),
    provider             VARCHAR(255),
    diagnosis_entered    TEXT,
    dx_order             VARCHAR(255),
    certainty            VARCHAR(255),
    coded                VARCHAR(255),
    diagnosis_concept    INT,
    diagnosis_coded_en   VARCHAR(255),
    icd10_code           VARCHAR(255),
    notifiable           INT,
    urgent               INT,
    womens_health        INT,
    psychological        INT,
    pediatric            INT,
    outpatient           INT,
    ncd                  INT,
    non_diagnosis        INT,
    ed                   INT,
    age_restricted       INT,
    oncology             INT,
    date_created         DATETIME,
    retrospective        INT,
    visit_id             INT,
    birthdate            DATE,
    birthdate_estimated  BIT,
    encounter_type       VARCHAR(255),
    index_asc            INT,
    index_desc           INT
);

-- Set concept mappings
SET @coded_dx = concept_from_mapping('PIH', '3064');
SET @non_coded_dx = concept_from_mapping('PIH', '7416');

-- Insert into all_diagnosis
INSERT INTO all_diagnosis (
    patient_id,
    encounter_id,
    obs_id,
    diagnosis_concept,
    obs_group_id,
    obs_datetime,
    date_created,
    value_text
)
SELECT
    o.person_id,
    o.encounter_id,
    o.obs_id,
    o.value_coded,
    o.obs_group_id,
    o.obs_datetime,
    o.date_created,
    o.value_text
FROM obs o
WHERE concept_id IN (@coded_dx, @non_coded_dx)
  AND o.voided = 0;

-- Indexes
CREATE INDEX all_diagnosis_e ON all_diagnosis(encounter_id);
CREATE INDEX all_diagnosis_p ON all_diagnosis(patient_id);
CREATE INDEX all_diagnosis_dc ON all_diagnosis(diagnosis_concept);
CREATE INDEX all_diagnosis_ogi ON all_diagnosis(obs_group_id);

-- Patient-level information
DROP TEMPORARY TABLE IF EXISTS temp_dx_patient;
CREATE TEMPORARY TABLE temp_dx_patient (
    patient_id           INT(11),
    patient_primary_id   VARCHAR(50),
    loc_registered       VARCHAR(255),
    unknown_patient      boolean,
    gender               VARCHAR(50),
    district             VARCHAR(255),
    chiefdom             VARCHAR(255),
    birthdate            DATETIME,
    birthdate_estimated  BIT
);

INSERT INTO temp_dx_patient(patient_id)
SELECT DISTINCT patient_id FROM all_diagnosis;

CREATE INDEX temp_dx_patient_pi ON temp_dx_patient(patient_id);

-- Populate patient info
-- primary identifiers read once (P6), then the preferred, then latest, as patient_identifier() picks it
set @primary_emr_id = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
DROP TEMPORARY TABLE IF EXISTS temp_dx_identifiers;
CREATE TEMPORARY TABLE temp_dx_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
SELECT i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
FROM patient_identifier i
INNER JOIN patient_identifier_type it ON it.patient_identifier_type_id = i.identifier_type
INNER JOIN temp_dx_patient t ON t.patient_id = i.patient_id
WHERE (it.name = @primary_emr_id OR it.uuid = @primary_emr_id)
AND i.voided = 0;

UPDATE temp_dx_patient t
SET t.patient_primary_id =
	(SELECT i.identifier FROM temp_dx_identifiers i WHERE i.patient_id = t.patient_id
	ORDER BY i.preferred DESC, i.date_created DESC, i.patient_identifier_id DESC LIMIT 1);

UPDATE temp_dx_patient t
JOIN person p ON p.person_id = t.patient_id AND p.voided = 0
SET t.gender = p.gender;

-- registration location: each patient's first registration encounter, found in one grouped pass, as loc_registered() picks it (P6)
set @registration_enc_type = (select encounter_type_id from encounter_type where uuid = '873f968a-73a8-4f9c-ac78-9f4778b751b6');
drop temporary table if exists temp_first_registration;
create temporary table temp_first_registration (patient_id int primary key, encounter_id int)
select e.patient_id, min(e.encounter_id) as encounter_id
from encounter e
inner join (select distinct patient_id as patient_id from temp_dx_patient) p on p.patient_id = e.patient_id
where e.encounter_type = @registration_enc_type
and e.voided = 0
group by e.patient_id;

update temp_dx_patient t
inner join temp_first_registration r on r.patient_id = t.patient_id
inner join encounter e on e.encounter_id = r.encounter_id
inner join location l on l.location_id = e.location_id
set t.loc_registered = l.name;

-- unknown patients: those with a non-voided "Unknown patient" attribute, read once, as unknown_patient() finds them (P6)
set @unknown_patient_type = (select person_attribute_type_id from person_attribute_type where name = 'Unknown patient');
drop temporary table if exists temp_unknown_patient;
create temporary table temp_unknown_patient (patient_id int primary key)
select distinct person_id as patient_id
from person_attribute
where person_attribute_type_id = @unknown_patient_type
and voided = 0;

update temp_dx_patient t
inner join temp_unknown_patient u on u.patient_id = t.patient_id
set t.unknown_patient = 1;

UPDATE temp_dx_patient t
JOIN person p ON p.person_id = t.patient_id
SET t.birthdate = p.birthdate,
    t.birthdate_estimated = p.birthdate_estimated;

-- addresses read once (P6), then the preferred, then latest, as person_address_county_district()
-- and person_address_state_province() pick it
DROP TEMPORARY TABLE IF EXISTS temp_dx_addresses;
CREATE TEMPORARY TABLE temp_dx_addresses (index (person_id, preferred, date_created, person_address_id))
SELECT a.person_id, a.preferred, a.date_created, a.person_address_id, a.county_district, a.state_province
FROM person_address a
INNER JOIN temp_dx_patient t ON t.patient_id = a.person_id
WHERE a.voided = 0;

-- one update per column: a temporary table can be opened only once per statement
UPDATE temp_dx_patient t
SET t.district =
	(SELECT a.county_district FROM temp_dx_addresses a WHERE a.person_id = t.patient_id
	ORDER BY a.preferred DESC, a.date_created DESC, a.person_address_id DESC LIMIT 1);

UPDATE temp_dx_patient t
SET t.chiefdom =
	(SELECT a.state_province FROM temp_dx_addresses a WHERE a.person_id = t.patient_id
	ORDER BY a.preferred DESC, a.date_created DESC, a.person_address_id DESC LIMIT 1);

UPDATE all_diagnosis d 
inner join temp_dx_patient t on t.patient_id = d.patient_id
set d.patient_primary_id = t.patient_primary_id,
	d.loc_registered = t.loc_registered,
	d.unknown_patient = t.unknown_patient,
	d.gender = t.gender,
	d.district = t.district,
	d.chiefdom = t.chiefdom,
	d.birthdate = t.birthdate,
	d.birthdate_estimated = t.birthdate_estimated;

-- Encounter-level information
DROP TEMPORARY TABLE IF EXISTS temp_dx_encounter;
CREATE TEMPORARY TABLE temp_dx_encounter (
    patient_id           INT(11),
    encounter_id         INT(11),
    encounter_location   VARCHAR(255),
    age_at_encounter     INT(3),
    entered_by           VARCHAR(255),
    provider             VARCHAR(255),
    date_created         DATETIME,
    retrospective        INT(1),
    visit_id             INT(11),
    encounter_type       VARCHAR(255)
);

INSERT INTO temp_dx_encounter(patient_id, encounter_id)
SELECT DISTINCT patient_id, encounter_id FROM all_diagnosis;

CREATE INDEX temp_dx_encounter_ei ON temp_dx_encounter(encounter_id);

-- Populate encounter info
UPDATE temp_dx_encounter t
JOIN encounter e ON e.encounter_id = t.encounter_id
JOIN location l ON l.location_id = e.location_id
SET t.encounter_location = l.name;

-- as age_at_enc() computes it: the encounter's patient, if it is the diagnosis' patient
UPDATE temp_dx_encounter t
JOIN encounter e ON e.encounter_id = t.encounter_id
JOIN person p ON p.person_id = e.patient_id AND p.person_id = t.patient_id
SET t.age_at_encounter = TIMESTAMPDIFF(YEAR, p.birthdate, e.encounter_datetime);

-- provider: the encounter's first provider with a name, then that person's first name, as provider() picks it
DROP TEMPORARY TABLE IF EXISTS temp_dx_providers;
CREATE TEMPORARY TABLE temp_dx_providers (index (encounter_id, encounter_provider_id, person_name_id))
SELECT ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, CONCAT(pn.given_name, ' ', pn.family_name) AS provider_name
FROM (SELECT DISTINCT encounter_id FROM temp_dx_encounter) x
INNER JOIN encounter_provider ep ON ep.encounter_id = x.encounter_id
INNER JOIN provider pv ON pv.provider_id = ep.provider_id
INNER JOIN person_name pn ON pn.person_id = pv.person_id AND pn.voided = 0
WHERE ep.voided = 0;

UPDATE temp_dx_encounter t
SET t.provider =
	(SELECT p.provider_name FROM temp_dx_providers p WHERE p.encounter_id = t.encounter_id
	ORDER BY p.encounter_provider_id, p.person_name_id LIMIT 1);

-- entered by: the creators' names read once, then the preferred, then latest, as person_name() picks it
DROP TEMPORARY TABLE IF EXISTS temp_dx_creator_names;
CREATE TEMPORARY TABLE temp_dx_creator_names (index (person_id, preferred, date_created, person_name_id))
SELECT pn.person_id, pn.preferred, pn.date_created, pn.person_name_id, CONCAT(pn.given_name, ' ', pn.family_name) AS name
FROM (SELECT DISTINCT u.person_id
      FROM temp_dx_encounter t
      JOIN encounter e ON e.encounter_id = t.encounter_id
      JOIN users u ON u.user_id = e.creator) c
INNER JOIN person_name pn ON pn.person_id = c.person_id
WHERE pn.voided = 0;

-- encounter type: the name of a non-retired type, as encounterName() finds it
UPDATE temp_dx_encounter t
JOIN encounter e ON e.encounter_id = t.encounter_id
JOIN users u ON u.user_id = e.creator
LEFT JOIN encounter_type et ON et.encounter_type_id = e.encounter_type AND et.retired = 0
SET t.entered_by =
	(SELECT n.name FROM temp_dx_creator_names n WHERE n.person_id = u.person_id
	ORDER BY n.preferred DESC, n.date_created DESC, n.person_name_id DESC LIMIT 1),
    t.visit_id = e.visit_id,
    t.encounter_type = et.name,
    t.date_created = e.date_created;

UPDATE all_diagnosis d 
inner join temp_dx_encounter t on t.encounter_id = d.encounter_id and t.patient_id = d.patient_id
set d.encounter_location = t.encounter_location,
	d.age_at_encounter = t.age_at_encounter,
	d.entered_by = t.entered_by,
	d.provider = t.provider,
	d.date_created = t.date_created,
	d.retrospective = t.retrospective,
	d.visit_id = t.visit_id,
	d.encounter_type = t.encounter_type;

-- Diagnosis info
DROP TEMPORARY TABLE IF EXISTS temp_obs;
CREATE TEMPORARY TABLE temp_obs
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
JOIN all_diagnosis t ON t.obs_group_id = o.obs_group_id
WHERE o.voided = 0;

-- Indexes
CREATE INDEX temp_obs_concept_id ON temp_obs(concept_id);
CREATE INDEX temp_obs_ogi ON temp_obs(obs_group_id);
CREATE INDEX temp_obs_ci1 ON temp_obs(obs_group_id, concept_id);

set @dx_order = concept_from_mapping('PIH', '7537');
set @certainty = concept_from_mapping('PIH', '1379');

DROP TABLE IF EXISTS temp_obs_collated;
CREATE TEMPORARY TABLE temp_obs_collated AS
select obs_group_id,
max(case when concept_id = @dx_order then concept_name(value_coded,@locale) end) "dx_order",
max(case when concept_id = @certainty then concept_name(value_coded,@locale) end) "certainty"
from temp_obs o 
group by obs_group_id;

create index temp_obs_collated_ogi on temp_obs_collated(obs_group_id);

update all_diagnosis d
inner join temp_obs_collated t on t.obs_group_id = d.obs_group_id
set d.dx_order = t.dx_order,
	d.certainty = t.certainty;

-- Diagnosis concept-level info
DROP TEMPORARY TABLE IF EXISTS temp_dx_concept;
CREATE TEMPORARY TABLE temp_dx_concept (
    diagnosis_concept   INT(11),
    icd10_code          VARCHAR(255),
    notifiable          INT(1),
    urgent              INT(1),
    womens_health       INT(1),
    psychological       INT(1),
    pediatric           INT(1),
    outpatient          INT(1),
    ncd                 INT(1),
    non_diagnosis       INT(1),
    ed                  INT(1),
    age_restricted      INT(1),
    oncology            INT(1)
);

INSERT INTO temp_dx_concept(diagnosis_concept)
SELECT DISTINCT diagnosis_concept FROM all_diagnosis;

CREATE INDEX temp_dx_patient_dc ON temp_dx_concept(diagnosis_concept);

-- ICD-10 code: the diagnosis' ICD-10-WHO codes read once, SAME-AS mappings first, then by code, as retrieveICD10()
-- picks it (concept_map_id added to break ties, which can only be between equal codes)
DROP TEMPORARY TABLE IF EXISTS temp_dx_icd10;
CREATE TEMPORARY TABLE temp_dx_icd10 (index (concept_id, same_as_rank, code, concept_map_id))
SELECT crm.concept_id, IF(cmt.uuid = '35543629-7d8c-11e1-909d-c80aa9edcf4e', 0, 1) AS same_as_rank, crt.code, crm.concept_map_id
FROM temp_dx_concept t
INNER JOIN concept_reference_map crm ON crm.concept_id = t.diagnosis_concept
INNER JOIN concept_reference_term crt ON crt.concept_reference_term_id = crm.concept_reference_term_id
INNER JOIN concept_reference_source crs ON crs.concept_source_id = crt.concept_source_id AND crs.retired = 0
INNER JOIN concept_map_type cmt ON cmt.concept_map_type_id = crm.concept_map_type_id
WHERE crt.retired = 0
AND crs.name = 'ICD-10-WHO';

UPDATE temp_dx_concept t
SET t.icd10_code =
	(SELECT i.code FROM temp_dx_icd10 i WHERE i.concept_id = t.diagnosis_concept
	ORDER BY i.same_as_rank, i.code, i.concept_map_id LIMIT 1);

-- Flags
SET @non_diagnoses = (SELECT concept_id FROM concept WHERE uuid = 'a2d2124b-fc2e-4aa2-ac87-792d4205dd8d');

SET @set_notifiable = concept_from_mapping('PIH', '8612');
SET @set_womens_health = concept_from_mapping('PIH', '7957');
SET @set_urgent = concept_from_mapping('PIH', '7679');
SET @set_psychological = concept_from_mapping('PIH', '7942');
SET @set_pediatric = concept_from_mapping('PIH', '7933');
SET @set_outpatient = concept_from_mapping('PIH', '7936');
SET @set_ncd = concept_from_mapping('PIH', '7935');
SET @set_ed = concept_from_mapping('PIH', '7934');
SET @set_age_restricted = concept_from_mapping('PIH', '7677');
SET @set_oncology = concept_from_mapping('PIH', '8934');
-- each set's members, and the members of its member sets, found once (concept_in_set() looked them up per concept);
-- the flag is 1 for a member, NULL otherwise, as concept_in_set() returned
DROP TEMPORARY TABLE IF EXISTS temp_dx_set_members;
CREATE TEMPORARY TABLE temp_dx_set_members (concept_set INT, concept_id INT, PRIMARY KEY (concept_id, concept_set))
SELECT cs.concept_set, cs.concept_id
FROM concept_set cs
WHERE cs.concept_set IN (@set_notifiable, @set_womens_health, @set_urgent, @set_psychological, @set_pediatric, @set_outpatient,
                         @set_ncd, @non_diagnoses, @set_ed, @set_age_restricted, @set_oncology)
UNION
SELECT cs.concept_set, cs2.concept_id
FROM concept_set cs
INNER JOIN concept_set cs2 ON cs2.concept_set = cs.concept_id
WHERE cs.concept_set IN (@set_notifiable, @set_womens_health, @set_urgent, @set_psychological, @set_pediatric, @set_outpatient,
                         @set_ncd, @non_diagnoses, @set_ed, @set_age_restricted, @set_oncology);

UPDATE temp_dx_concept t JOIN temp_dx_set_members m ON m.concept_id = t.diagnosis_concept AND m.concept_set = @set_notifiable SET t.notifiable = 1;
UPDATE temp_dx_concept t JOIN temp_dx_set_members m ON m.concept_id = t.diagnosis_concept AND m.concept_set = @set_womens_health SET t.womens_health = 1;
UPDATE temp_dx_concept t JOIN temp_dx_set_members m ON m.concept_id = t.diagnosis_concept AND m.concept_set = @set_urgent SET t.urgent = 1;
UPDATE temp_dx_concept t JOIN temp_dx_set_members m ON m.concept_id = t.diagnosis_concept AND m.concept_set = @set_psychological SET t.psychological = 1;
UPDATE temp_dx_concept t JOIN temp_dx_set_members m ON m.concept_id = t.diagnosis_concept AND m.concept_set = @set_pediatric SET t.pediatric = 1;
UPDATE temp_dx_concept t JOIN temp_dx_set_members m ON m.concept_id = t.diagnosis_concept AND m.concept_set = @set_outpatient SET t.outpatient = 1;
UPDATE temp_dx_concept t JOIN temp_dx_set_members m ON m.concept_id = t.diagnosis_concept AND m.concept_set = @set_ncd SET t.ncd = 1;
UPDATE temp_dx_concept t JOIN temp_dx_set_members m ON m.concept_id = t.diagnosis_concept AND m.concept_set = @non_diagnoses SET t.non_diagnosis = 1;
UPDATE temp_dx_concept t JOIN temp_dx_set_members m ON m.concept_id = t.diagnosis_concept AND m.concept_set = @set_ed SET t.ed = 1;
UPDATE temp_dx_concept t JOIN temp_dx_set_members m ON m.concept_id = t.diagnosis_concept AND m.concept_set = @set_age_restricted SET t.age_restricted = 1;
UPDATE temp_dx_concept t JOIN temp_dx_set_members m ON m.concept_id = t.diagnosis_concept AND m.concept_set = @set_oncology SET t.oncology = 1;

update all_diagnosis d 
inner join temp_dx_concept t on t.diagnosis_concept = d.diagnosis_concept
set d.icd10_code = t.icd10_code,
d.notifiable = t.notifiable,
d.urgent = t.urgent,
d.womens_health = t.womens_health,
d.psychological = t.psychological,
d.pediatric = t.pediatric,
d.outpatient = t.outpatient,
d.ncd = t.ncd,
d.non_diagnosis = t.non_diagnosis,
d.ed = t.ed,
d.age_restricted = t.age_restricted,
d.oncology = t.oncology;

update all_diagnosis d
set diagnosis_entered = concept_name(diagnosis_concept, @locale),
	coded = 1
where d.diagnosis_concept is not null;

update all_diagnosis d
set diagnosis_coded_en = diagnosis_entered
where coded = 1;

update all_diagnosis d
set diagnosis_entered = value_text,
	coded = 0
where d.diagnosis_concept is null;

-- Final output
SELECT
    CONCAT(@partition, "-", d.patient_id) AS patient_id,
    d.patient_primary_id,
    d.loc_registered,
    d.unknown_patient,
    d.gender,
    d.age_at_encounter,
    d.district,
    d.chiefdom,
    CONCAT(@partition, "-", d.encounter_id) AS encounter_id,
    d.encounter_location,
    CONCAT(@partition, "-", d.obs_id) AS obs_id,    
    d.obs_datetime,
    d.entered_by,
    d.provider,
    d.diagnosis_entered,
    d.dx_order,
    d.certainty,
    d.coded,
    d.diagnosis_concept,
    d.diagnosis_coded_en,
    d.icd10_code,
    d.notifiable,
    d.urgent,
    d.womens_health,
    d.psychological,
    d.pediatric,
    d.outpatient,
    d.ncd,
    d.non_diagnosis,
    d.ed,
    d.age_restricted,
    d.oncology,
    d.date_created,
    -- entered more than 30 minutes after the obs datetime (full datetime, so later-day entries count)
    IF(TIMESTAMPDIFF(SECOND, d.obs_datetime, d.date_created) > 1800, 1, 0) AS retrospective,
    CONCAT(@partition, "-", d.visit_id) AS visit_id, 
    d.birthdate,
    d.birthdate_estimated,
    d.encounter_type,
    d.index_asc,
    d.index_desc
FROM all_diagnosis d;
