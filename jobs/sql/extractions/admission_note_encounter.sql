set @partition = '${partitionNum}';

SET @admission_note = (SELECT encounter_type_id FROM encounter_type et WHERE uuid = '260566e1-c909-4d61-a96f-c1019291a09d');
SET @consulting_clinician = (SELECT encounter_role_id FROM encounter_role where uuid = '4f10ad1a-ec49-48df-98c7-1391c6ac7f05');

drop temporary table if exists temp_enc;
create temporary table temp_enc
(
    encounter_id             int,
    visit_id                 int,
    patient_id               int,
    emr_id                   varchar(255),
    encounter_datetime       datetime,
    encounter_location       varchar(255),
    datetime_entered         datetime,
    user_entered             varchar(255),
    admitting_clinician      varchar(255),
    admitted_to              varchar(255),
    admission_date           datetime,
    index_asc                INT,
    index_desc               INT
);

insert into temp_enc(patient_id, encounter_id, visit_id, encounter_datetime, datetime_entered, user_entered)
select patient_id, encounter_id, visit_id, encounter_datetime, date_created, creator
from encounter e
where e.voided = 0
AND encounter_type IN (@admission_note)
ORDER BY encounter_datetime desc;

create index temp_enc_ei on temp_enc (encounter_id);

-- the users' names read once (P6), then each user's preferred, then latest, as person_name_of_user() picks it
DROP TEMPORARY TABLE IF EXISTS temp_user_names;
CREATE TEMPORARY TABLE temp_user_names (index (user_id, preferred, date_created, person_name_id))
SELECT u.user_id, pn.preferred, pn.date_created, pn.person_name_id, pn.given_name, pn.family_name
FROM users u
INNER JOIN person_name pn ON pn.person_id = u.person_id AND pn.voided = 0
WHERE u.user_id IN (SELECT user_entered FROM temp_enc);

UPDATE temp_enc t
SET t.user_entered = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_user_names n WHERE n.user_id = t.user_entered
                    ORDER BY n.preferred DESC, n.date_created DESC, n.person_name_id DESC LIMIT 1);

-- the patients' identifiers read once (P6), then each patient's preferred, then latest, as patient_identifier() picks it
set @kgh_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = 'c09a1d24-7162-11eb-8aa6-0242ac110002');
DROP TEMPORARY TABLE IF EXISTS temp_patient_identifiers;
CREATE TEMPORARY TABLE temp_patient_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
SELECT i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
FROM patient_identifier i
WHERE i.voided = 0
AND i.identifier_type = @kgh_id_type
AND i.patient_id IN (SELECT patient_id FROM temp_enc);

UPDATE temp_enc t
SET t.emr_id = (SELECT i.identifier FROM temp_patient_identifiers i WHERE i.patient_id = t.patient_id
              ORDER BY i.preferred DESC, i.date_created DESC, i.patient_identifier_id DESC LIMIT 1);

UPDATE temp_enc t
INNER JOIN encounter e ON e.encounter_id = t.encounter_id
INNER JOIN location l ON l.location_id = e.location_id
SET t.encounter_location = l.name;

DROP TEMPORARY TABLE IF EXISTS temp_obs;
create temporary table temp_obs
select o.obs_id, o.voided, o.obs_group_id, o.encounter_id, o.person_id, o.concept_id, o.value_coded, o.value_numeric,
       o.value_text,o.value_datetime, o.comments, o.date_created, o.obs_datetime
from obs o
inner join temp_enc t on t.encounter_id = o.encounter_id
where o.voided = 0;

create index temp_obs_encs_ei on temp_obs(encounter_id);
create index temp_obs_encs_eobs on temp_obs(encounter_id, obs_group_id);

-- the consulting clinicians' names read once (P6), then the latest added one's first name, as provider_name_of_type() picks it
DROP TEMPORARY TABLE IF EXISTS temp_clinician_names;
CREATE TEMPORARY TABLE temp_clinician_names (index (encounter_id, date_created, encounter_provider_id, person_name_id))
SELECT ep.encounter_id, ep.date_created, ep.encounter_provider_id, pn.person_name_id, pn.given_name, pn.family_name
FROM temp_enc t
INNER JOIN encounter_provider ep ON ep.encounter_id = t.encounter_id AND ep.voided = 0 AND ep.encounter_role_id = @consulting_clinician
INNER JOIN provider pv ON pv.provider_id = ep.provider_id
INNER JOIN person_name pn ON pn.person_id = pv.person_id AND pn.voided = 0;

UPDATE temp_enc t SET admitting_clinician =
    (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_clinician_names n WHERE n.encounter_id = t.encounter_id
     ORDER BY n.date_created DESC, n.encounter_provider_id DESC, n.person_name_id LIMIT 1);
UPDATE temp_enc t SET admitted_to = encounter_location;
UPDATE temp_enc t SET admission_date = encounter_datetime;

SELECT
    concat(@partition, '-', encounter_id) as encounter_id,
    concat(@partition, '-', visit_id) as visit_id,
    concat(@partition, '-', patient_id) as patient_id,
    emr_id,
    encounter_datetime,
    encounter_location,
    datetime_entered,
    user_entered,
    admitting_clinician,
    admitted_to,
    admission_date,
    index_asc,
    index_desc
FROM temp_enc;
