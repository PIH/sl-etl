SET @partition = '${partitionNum}';
set @disch_enc = (select encounter_type_id
from encounter_type et where uuid='2110a810-db62-4914-ba95-604b96010164');


drop temporary table if exists temp_disch_encs;
create temporary table temp_disch_encs
(
patient_id          int,
emr_id              varchar(255),
encounter_id        int,
visit_id            int,
encounter_datetime datetime,
datetime_entered datetime,
location_id         int,
encounter_location  varchar(255),
user_entered     varchar(255),
provider             varchar(255),
next_appointment_date  date,
disposition          varchar(255),
transfer_location    varchar(255),
followup_clinic      varchar(255),
index_asc int,
index_desc  int
);

insert into temp_disch_encs(patient_id, encounter_id, visit_id, encounter_datetime, 
datetime_entered, user_entered, location_id)
select patient_id, encounter_id, visit_id, encounter_datetime, date_created, creator, location_id
from encounter e
where e.voided = 0
AND encounter_type IN (@disch_enc)
ORDER BY encounter_datetime desc;

create index temp_disch_encs_ei on temp_disch_encs(encounter_id);

-- the users' names read once (P6), then each user's preferred, then latest, as person_name_of_user() picks it
DROP TEMPORARY TABLE IF EXISTS temp_user_names;
CREATE TEMPORARY TABLE temp_user_names (index (user_id, preferred, date_created, person_name_id))
SELECT u.user_id, pn.preferred, pn.date_created, pn.person_name_id, pn.given_name, pn.family_name
FROM users u
INNER JOIN person_name pn ON pn.person_id = u.person_id AND pn.voided = 0
WHERE u.user_id IN (SELECT user_entered FROM temp_disch_encs);

UPDATE temp_disch_encs t
SET t.user_entered = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_user_names n WHERE n.user_id = t.user_entered
                    ORDER BY n.preferred DESC, n.date_created DESC, n.person_name_id DESC LIMIT 1);

-- the encounters' provider names read once (P6), then the first provider's first name, as provider() picks it
DROP TEMPORARY TABLE IF EXISTS temp_provider_names;
CREATE TEMPORARY TABLE temp_provider_names (index (encounter_id, encounter_provider_id, person_name_id))
SELECT ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, pn.given_name, pn.family_name
FROM temp_disch_encs t
INNER JOIN encounter_provider ep ON ep.encounter_id = t.encounter_id AND ep.voided = 0
INNER JOIN provider pv ON pv.provider_id = ep.provider_id
INNER JOIN person_name pn ON pn.person_id = pv.person_id AND pn.voided = 0;

UPDATE temp_disch_encs t
SET t.provider = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_provider_names n WHERE n.encounter_id = t.encounter_id
                  ORDER BY n.encounter_provider_id, n.person_name_id LIMIT 1);

UPDATE temp_disch_encs t
INNER JOIN location l ON l.location_id = t.location_id
SET t.encounter_location = l.name;

-- the patients' identifiers read once (P6), then each patient's preferred, then latest, as patient_identifier() picks it
set @kgh_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = 'c09a1d24-7162-11eb-8aa6-0242ac110002');
DROP TEMPORARY TABLE IF EXISTS temp_patient_identifiers;
CREATE TEMPORARY TABLE temp_patient_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
SELECT i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
FROM patient_identifier i
WHERE i.voided = 0
AND i.identifier_type = @kgh_id_type
AND i.patient_id IN (SELECT patient_id FROM temp_disch_encs);

UPDATE temp_disch_encs t
SET t.emr_id = (SELECT i.identifier FROM temp_patient_identifiers i WHERE i.patient_id = t.patient_id
              ORDER BY i.preferred DESC, i.date_created DESC, i.patient_identifier_id DESC LIMIT 1);


DROP TEMPORARY TABLE IF EXISTS temp_obs;
create temporary table temp_obs 
select o.obs_id, o.voided ,o.obs_group_id , o.encounter_id, o.person_id, o.concept_id, o.value_coded, o.value_numeric, 
o.value_text,o.value_datetime, o.comments, o.date_created
from obs o
inner join temp_disch_encs t on t.encounter_id = o.encounter_id
where o.voided = 0;

create index temp_obs_ec on temp_obs(encounter_id, concept_id);

set @pih_1272 = concept_from_mapping('PIH','1272');
set @pih_14973 = concept_from_mapping('PIH','14973');
set @pih_5096 = concept_from_mapping('PIH','5096');
set @pih_8620 = concept_from_mapping('PIH','8620');

UPDATE temp_disch_encs
SET next_appointment_date=obs_value_datetime_from_temp_using_concept_id(encounter_id, @pih_5096);

UPDATE temp_disch_encs
SET disposition= obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_8620,'en');

UPDATE temp_disch_encs
SET transfer_location= obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_14973,'en');

UPDATE temp_disch_encs
SET followup_clinic=obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_1272,'en');

SELECT 
emr_id,
CONCAT(@partition,'-',patient_id) "patient_id",
CONCAT(@partition,'-',encounter_id) "encounter_id",
CONCAT(@partition,'-',visit_id) "visit_id",
encounter_location,
encounter_datetime,
datetime_entered,
user_entered,
provider,
next_appointment_date,
disposition,
transfer_location,
followup_clinic,
index_asc,
index_desc
FROM temp_disch_encs
;
