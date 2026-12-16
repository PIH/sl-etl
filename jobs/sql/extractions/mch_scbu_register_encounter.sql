set @partition = '${partitionNum}';
set @scbu_enc = (select encounter_type_id
from encounter_type et where uuid='3790ecc6-bc63-48f8-9104-f81dc90ee21c');

drop temporary table if exists temp_scbu_encs;
create temporary table temp_scbu_encs
(
patient_id                   int,          
emr_id                       varchar(255), 
encounter_id                 int,          
visit_id                     int,          
encounter_datetime           datetime,     
datetime_entered             datetime,     
user_entered                 varchar(255), 
provider                     varchar(255), 
chart_patient_number         varchar(255), 
arrvial_date                 date,         
referred_from                varchar(255), 
referral_reason              varchar(255), 
referred_by                  varchar(255), 
management_commenced         datetime,     
admission_date               date,         
age_at_admission_days        int,          
age_at_admission_hours       int,          
sex                          varchar(10),  
weight_at_admission          decimal(3,2), 
delivery_place               varchar(255), 
delivery_facility            varchar(255), 
number_ancs                  int,          
delivery_method              varchar(255), 
diagnosis_prior_to_admission varchar(255), 
treatment_prior_to_admission varchar(255), 
apgar_1_min                  varchar(255), 
apgar_1_min_unknown          varchar(255), 
apgar_5_min                  varchar(255), 
apgar_5_min_unknown          varchar(255), 
assisted_ventilation_birth   varchar(255), 
weight_at_birth              decimal(3,2), 
gestational_age              decimal(5,2), 
diagnosis_at_admission       varchar(255), 
management_at_admission      varchar(255), 
outcome                      varchar(255), 
death_date                   date,         
cause_of_death               varchar(255), 
age_at_death                 int,          
weight_at_death              decimal(3,2), 
discharge_date               date,         
index_asc                    int,          
index_desc                   int           
);

insert into temp_scbu_encs(patient_id, encounter_id, visit_id, encounter_datetime, 
datetime_entered, user_entered)
select patient_id, encounter_id, visit_id, encounter_datetime, date_created, creator
from encounter e
where e.voided = 0
AND encounter_type IN (@scbu_enc)
ORDER BY encounter_datetime desc;

create index temp_scbu_encs_ei on temp_scbu_encs(encounter_id);


-- the users' names read once (P6), then each user's preferred, then latest, as person_name_of_user() picks it
DROP TEMPORARY TABLE IF EXISTS temp_user_names;
CREATE TEMPORARY TABLE temp_user_names (index (user_id, preferred, date_created, person_name_id))
SELECT u.user_id, pn.preferred, pn.date_created, pn.person_name_id, pn.given_name, pn.family_name
FROM users u
INNER JOIN person_name pn ON pn.person_id = u.person_id AND pn.voided = 0
WHERE u.user_id IN (SELECT user_entered FROM temp_scbu_encs);

UPDATE temp_scbu_encs t
SET t.user_entered = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_user_names n WHERE n.user_id = t.user_entered
                    ORDER BY n.preferred DESC, n.date_created DESC, n.person_name_id DESC LIMIT 1);

-- the encounters' provider names read once (P6), then the first provider's first name, as provider() picks it
DROP TEMPORARY TABLE IF EXISTS temp_provider_names;
CREATE TEMPORARY TABLE temp_provider_names (index (encounter_id, encounter_provider_id, person_name_id))
SELECT ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, pn.given_name, pn.family_name
FROM temp_scbu_encs t
INNER JOIN encounter_provider ep ON ep.encounter_id = t.encounter_id AND ep.voided = 0
INNER JOIN provider pv ON pv.provider_id = ep.provider_id
INNER JOIN person_name pn ON pn.person_id = pv.person_id AND pn.voided = 0;

UPDATE temp_scbu_encs t
SET t.provider = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_provider_names n WHERE n.encounter_id = t.encounter_id
                  ORDER BY n.encounter_provider_id, n.person_name_id LIMIT 1);

-- the patients' identifiers read once (P6), then each patient's preferred, then latest, as patient_identifier() picks it
set @kgh_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = 'c09a1d24-7162-11eb-8aa6-0242ac110002');
DROP TEMPORARY TABLE IF EXISTS temp_patient_identifiers;
CREATE TEMPORARY TABLE temp_patient_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
SELECT i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
FROM patient_identifier i
WHERE i.voided = 0
AND i.identifier_type = @kgh_id_type
AND i.patient_id IN (SELECT patient_id FROM temp_scbu_encs);

UPDATE temp_scbu_encs t
SET t.emr_id = (SELECT i.identifier FROM temp_patient_identifiers i WHERE i.patient_id = t.patient_id
              ORDER BY i.preferred DESC, i.date_created DESC, i.patient_identifier_id DESC LIMIT 1);


DROP TEMPORARY TABLE IF EXISTS temp_obs;
create temporary table temp_obs 
select o.obs_id, o.voided ,o.obs_group_id , o.encounter_id, o.person_id, o.concept_id, o.value_coded, o.value_numeric, 
o.value_text,o.value_datetime, o.comments, o.date_created
from obs o
inner join temp_scbu_encs t on t.encounter_id = o.encounter_id
where o.voided = 0;

create index temp_obs_ec on temp_obs(encounter_id, concept_id);

set @pih_10635 = concept_from_mapping('PIH','10635');
set @pih_11067 = concept_from_mapping('PIH','11067');
set @pih_11348 = concept_from_mapping('PIH','11348');
set @pih_11663 = concept_from_mapping('PIH','11663');
set @pih_11932 = concept_from_mapping('PIH','11932');
set @pih_12240 = concept_from_mapping('PIH','12240');
set @pih_12365 = concept_from_mapping('PIH','12365');
set @pih_12377 = concept_from_mapping('PIH','12377');
set @pih_12564 = concept_from_mapping('PIH','12564');
set @pih_12943 = concept_from_mapping('PIH','12943');
set @pih_13055 = concept_from_mapping('PIH','13055');
set @pih_13096 = concept_from_mapping('PIH','13096');
set @pih_13321 = concept_from_mapping('PIH','13321');
set @pih_14390 = concept_from_mapping('PIH','14390');
set @pih_14393 = concept_from_mapping('PIH','14393');
set @pih_14394 = concept_from_mapping('PIH','14394');
set @pih_14396 = concept_from_mapping('PIH','14396');
set @pih_14397 = concept_from_mapping('PIH','14397');
set @pih_14398 = concept_from_mapping('PIH','14398');
set @pih_14399 = concept_from_mapping('PIH','14399');
set @pih_14417 = concept_from_mapping('PIH','14417');
set @pih_14419 = concept_from_mapping('PIH','14419');
set @pih_3064 = concept_from_mapping('PIH','3064');
set @pih_3355 = concept_from_mapping('PIH','3355');
set @pih_3513 = concept_from_mapping('PIH','3513');
set @pih_3800 = concept_from_mapping('PIH','3800');
set @pih_5089 = concept_from_mapping('PIH','5089');
set @pih_7454 = concept_from_mapping('PIH','7454');
set @pih_8620 = concept_from_mapping('PIH','8620');

UPDATE temp_scbu_encs
SET chart_patient_number= obs_value_text_from_temp_using_concept_id(encounter_id, @pih_14396);


UPDATE temp_scbu_encs
SET referred_from=obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_7454,'en');

UPDATE temp_scbu_encs
SET referred_by= obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_10635,'en');

-- Management
UPDATE temp_scbu_encs
SET management_commenced=obs_value_datetime_from_temp_using_concept_id(encounter_id, @pih_14398);

-- Admission
UPDATE temp_scbu_encs
SET admission_date=obs_value_datetime_from_temp_using_concept_id(encounter_id, @pih_12240);

UPDATE temp_scbu_encs
SET age_at_admission_days=obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_14393);
UPDATE temp_scbu_encs
SET age_at_admission_hours=obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_14394);
UPDATE temp_scbu_encs
SET sex= obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_13055,'en');
UPDATE temp_scbu_encs
SET weight_at_admission=obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_14397);

-- History

UPDATE temp_scbu_encs
SET delivery_place=obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_11348,'en');
UPDATE temp_scbu_encs
SET delivery_facility=obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_12365,'en');
UPDATE temp_scbu_encs
SET number_ancs=obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_13321);
UPDATE temp_scbu_encs
SET delivery_method=obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_11663,'en');
UPDATE temp_scbu_encs
SET diagnosis_prior_to_admission=obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_3064,'en');
UPDATE temp_scbu_encs
SET treatment_prior_to_admission=obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_3513,'en');

UPDATE temp_scbu_encs
SET apgar_1_min=obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_14419);
UPDATE temp_scbu_encs
SET apgar_1_min_unknown=obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_12377,'en');
UPDATE temp_scbu_encs
SET apgar_5_min=obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_14417);
UPDATE temp_scbu_encs
SET apgar_5_min_unknown=obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_11932,'en');

UPDATE temp_scbu_encs
SET assisted_ventilation_birth=obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_13096,'en');
UPDATE temp_scbu_encs
SET weight_at_birth=obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_11067);
UPDATE temp_scbu_encs
SET gestational_age=obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_14390);
UPDATE temp_scbu_encs
SET diagnosis_at_admission=obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_12564,'en');
UPDATE temp_scbu_encs
SET management_at_admission=obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_12943,'en');


UPDATE temp_scbu_encs
SET outcome=obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_8620,'en');
UPDATE temp_scbu_encs
SET death_date=obs_value_datetime_from_temp_using_concept_id(encounter_id, @pih_14399);
UPDATE temp_scbu_encs
SET cause_of_death=obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_3355,'en');
UPDATE temp_scbu_encs
SET age_at_death=obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_14393);
UPDATE temp_scbu_encs
SET weight_at_death=obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_5089);
UPDATE temp_scbu_encs
SET discharge_date=obs_value_datetime_from_temp_using_concept_id(encounter_id, @pih_3800);

SELECT 
concat(@partition,"-",patient_id) as patient_id,
emr_id,
encounter_id,
visit_id,
encounter_datetime,
datetime_entered,
user_entered,
provider,
chart_patient_number,
arrvial_date,
referred_from,
referral_reason,
referred_by,
management_commenced,
admission_date,
age_at_admission_days,
age_at_admission_hours,
sex,
weight_at_admission,
delivery_place,
delivery_facility,
number_ancs,
delivery_method,
diagnosis_prior_to_admission,
treatment_prior_to_admission,
CASE WHEN apgar_1_min IS NOT NULL THEN apgar_1_min
	 WHEN apgar_1_min_unknown IS NOT NULL THEN 'U' END AS apgar_1_min,
CASE WHEN apgar_5_min IS NOT NULL THEN apgar_5_min
	 WHEN apgar_5_min_unknown IS NOT NULL THEN 'U' END AS apgar_5_min,
assisted_ventilation_birth,
weight_at_birth,
gestational_age,
diagnosis_at_admission,
management_at_admission,
outcome,
death_date,
cause_of_death,
age_at_death,
weight_at_death,
discharge_date,
index_asc,
index_desc
FROM temp_scbu_encs;
