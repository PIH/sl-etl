set @partition = '${partitionNum}';
SELECT encounter_type_id  INTO @mch_reg_enc_type FROM encounter_type et WHERE uuid='9cc89b83-e32f-410a-947d-aeb3bda37571';

-- a temporary table (it was a permanent table in the source database: the DROP removes it)
DROP TABLE IF EXISTS mch_maternity_delivery_register;
CREATE TEMPORARY TABLE mch_maternity_delivery_register
(
wellbody_emr_id varchar(50),
kgh_emr_id varchar(50),
encounter_id int,
obs_group_id int,
obs_id int,
concept_id int,
patient_id int,
emrid varchar(30),
provider varchar(30),
location varchar(30),
admission_date date,
gravida int,
parity int,
gestational_age float,
pac_type varchar(100),
labor_start_datetime datetime,
presentation_position varchar(100),
presentation_other varchar(500),
delivery_datetime datetime,
delivery_type varchar(100),
delivery_outcome varchar(100),
partograph varchar(10),
uterotonic varchar(100),
newborn_alive varchar(10),
newborn_sex varchar(10),
newborn_weight float,
newborn_apgar int,
breastfeeding varchar(10),
initial_diagnosis_1 varchar(100),
initial_diagnosis_2 varchar(100),
initial_diagnosis_3 varchar(100),
initial_diagnosis_other varchar(100),
final_diagnosis_1 varchar(100),
final_diagnosis_2 varchar(100),
final_diagnosis_3 varchar(100),
final_diagnosis_other varchar(100),
fp_counselling varchar(10),
family_planning varchar(10),
maternal_outcome_date date,
maternal_disposition varchar(100),
hcw_delivery varchar(100),
hcw_type varchar(100)
);

DROP TABLE IF EXISTS temp_encounter;
CREATE TEMPORARY TABLE temp_encounter
SELECT patient_id,encounter_id, encounter_type ,encounter_datetime, date_created 
FROM encounter e 
WHERE e.encounter_type = @mch_reg_enc_type
AND e.voided = 0;

create index temp_encounter_ci1 on temp_encounter(encounter_id);

DROP TEMPORARY TABLE if exists temp_obs;
CREATE TEMPORARY TABLE temp_obs
select o.obs_id, o.voided, o.obs_group_id, o.encounter_id, o.person_id, o.concept_id, o.value_coded, o.value_numeric, o.value_text, o.value_datetime, o.value_drug, o.comments, o.date_created, o.obs_datetime
from obs o inner join temp_encounter t on o.encounter_id = t.encounter_id
where o.voided = 0;

create index temp_obs_ci1 on temp_obs(obs_id, concept_id);
create index temp_obs_ci2 on temp_obs(obs_id);
create index temp_obs_ci3 on temp_obs(obs_group_id,concept_id);
create index temp_obs_ci4 on temp_obs(encounter_id, concept_id);


INSERT INTO mch_maternity_delivery_register(patient_id, encounter_id)
SELECT e.patient_id, e.encounter_id
FROM temp_encounter e;
create index mch_maternity_delivery_register_ei on mch_maternity_delivery_register(encounter_id);
create index mch_maternity_delivery_register_pi on mch_maternity_delivery_register(patient_id);

UPDATE mch_maternity_delivery_register t
INNER JOIN encounter e ON e.encounter_id = t.encounter_id
INNER JOIN location l ON l.location_id = e.location_id
SET t.location = l.name;

-- the encounters' provider names read once (P6), then the first provider's first name, as provider() picks it
DROP TEMPORARY TABLE IF EXISTS temp_provider_names;
CREATE TEMPORARY TABLE temp_provider_names (index (encounter_id, encounter_provider_id, person_name_id))
SELECT ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, pn.given_name, pn.family_name
FROM temp_encounter t
INNER JOIN encounter_provider ep ON ep.encounter_id = t.encounter_id AND ep.voided = 0
INNER JOIN provider pv ON pv.provider_id = ep.provider_id
INNER JOIN person_name pn ON pn.person_id = pv.person_id AND pn.voided = 0;

UPDATE mch_maternity_delivery_register t
SET t.provider = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_provider_names n WHERE n.encounter_id = t.encounter_id
                  ORDER BY n.encounter_provider_id, n.person_name_id LIMIT 1);

set @pih_1053 = concept_from_mapping('PIH','1053');
set @pih_11067 = concept_from_mapping('PIH','11067');
set @pih_11663 = concept_from_mapping('PIH','11663');
set @pih_12240 = concept_from_mapping('PIH','12240');
set @pih_12241 = concept_from_mapping('PIH','12241');
set @pih_13047 = concept_from_mapping('PIH','13047');
set @pih_13055 = concept_from_mapping('PIH','13055');
set @pih_13558 = concept_from_mapping('PIH','13558');
set @pih_13561 = concept_from_mapping('PIH','13561');
set @pih_13564 = concept_from_mapping('PIH','13564');
set @pih_13964 = concept_from_mapping('PIH','13964');
set @pih_14372 = concept_from_mapping('PIH','14372');
set @pih_14373 = concept_from_mapping('PIH','14373');
set @pih_14377 = concept_from_mapping('PIH','14377');
set @pih_14390 = concept_from_mapping('PIH','14390');
set @pih_14411 = concept_from_mapping('PIH','14411');
set @pih_14414 = concept_from_mapping('PIH','14414');
set @pih_1571 = concept_from_mapping('PIH','1571');
set @pih_5599 = concept_from_mapping('PIH','5599');
set @pih_5624 = concept_from_mapping('PIH','5624');
set @pih_6592 = concept_from_mapping('PIH','6592');
set @pih_8620 = concept_from_mapping('PIH','8620');

UPDATE mch_maternity_delivery_register SET admission_date=obs_value_datetime_from_temp_using_concept_id(encounter_id,@pih_12240);
UPDATE mch_maternity_delivery_register SET gravida=obs_value_numeric_from_temp_using_concept_id(encounter_id,@pih_5624);
UPDATE mch_maternity_delivery_register SET parity=obs_value_numeric_from_temp_using_concept_id(encounter_id,@pih_1053);
UPDATE mch_maternity_delivery_register SET gestational_age=obs_value_numeric_from_temp_using_concept_id(encounter_id,@pih_14390);
-- one row per encounter, with or without a PAC type; several PAC types are listed together
set @pac_type = concept_from_mapping('PIH','14376');
UPDATE mch_maternity_delivery_register SET pac_type=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pac_type,'en');

-- the patients' Wellbody and KGH identifiers read once (P6), then each patient's preferred, then latest, as patient_identifier() picks it
set @wellbody_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = '1a2acce0-7426-11e5-a837-0800200c9a66');
set @kgh_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = 'c09a1d24-7162-11eb-8aa6-0242ac110002');
DROP TEMPORARY TABLE IF EXISTS temp_patient_identifiers;
CREATE TEMPORARY TABLE temp_patient_identifiers (index (patient_id, identifier_type, preferred, date_created, patient_identifier_id))
SELECT i.patient_id, i.identifier_type, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
FROM patient_identifier i
WHERE i.voided = 0
AND i.identifier_type IN (@wellbody_id_type, @kgh_id_type)
AND i.patient_id IN (SELECT patient_id FROM temp_encounter);

UPDATE mch_maternity_delivery_register t
SET t.wellbody_emr_id = (SELECT i.identifier FROM temp_patient_identifiers i WHERE i.patient_id = t.patient_id AND i.identifier_type = @wellbody_id_type
                         ORDER BY i.preferred DESC, i.date_created DESC, i.patient_identifier_id DESC LIMIT 1);
UPDATE mch_maternity_delivery_register t
SET t.kgh_emr_id = (SELECT i.identifier FROM temp_patient_identifiers i WHERE i.patient_id = t.patient_id AND i.identifier_type = @kgh_id_type
                    ORDER BY i.preferred DESC, i.date_created DESC, i.patient_identifier_id DESC LIMIT 1);
UPDATE mch_maternity_delivery_register SET emrid = wellbody_emr_id;


-- Labor Attributes
UPDATE mch_maternity_delivery_register SET labor_start_datetime=obs_value_datetime_from_temp_using_concept_id(encounter_id,@pih_14377);
UPDATE mch_maternity_delivery_register SET presentation_position=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_13047,'en');
UPDATE mch_maternity_delivery_register SET presentation_other=obs_value_text_from_temp_using_concept_id(encounter_id,@pih_14414);

-- Delivery Attributes
UPDATE mch_maternity_delivery_register SET delivery_datetime=obs_value_datetime_from_temp_using_concept_id(encounter_id,@pih_5599);
UPDATE mch_maternity_delivery_register SET delivery_type=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_11663,'en');
UPDATE mch_maternity_delivery_register SET delivery_outcome=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_13561,'en');
UPDATE mch_maternity_delivery_register SET partograph=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_13964,'en');
UPDATE mch_maternity_delivery_register SET uterotonic=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_14373,'en');

-- New Born Condition Attributes
UPDATE mch_maternity_delivery_register SET newborn_alive=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_1571,'en');
UPDATE mch_maternity_delivery_register SET newborn_sex=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_13055,'en');
UPDATE mch_maternity_delivery_register SET newborn_weight=obs_value_numeric_from_temp_using_concept_id(encounter_id,@pih_11067);
UPDATE mch_maternity_delivery_register SET newborn_apgar=obs_value_numeric_from_temp_using_concept_id(encounter_id,@pih_13558);
UPDATE mch_maternity_delivery_register SET breastfeeding=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_14372,'en');

-- Diagnosis
SELECT concept_from_mapping('PIH','14391') INTO @prior_visit_diagnosis;

set @diagnosis = concept_from_mapping('PIH','3064');
drop table if exists temp_mh_initial_diagnosis;
create temporary table temp_mh_initial_diagnosis
(row_num int)
select
       concept_name(value_coded,'en') diagnosis,
       person_id,
       encounter_id,
       obs_group_id,
       date_created,
       obs_id
from   temp_obs
where  concept_id = @diagnosis; -- @prior_visit_diagnosis

-- row_num = 1 + the number of the encounter's rows before it by obs_group_id (a missing group first),
-- date_created, obs_id; counted against a copy (a temporary table can't be opened twice in one statement)
drop temporary table if exists temp_mh_initial_diagnosis_order;
create temporary table temp_mh_initial_diagnosis_order (index (person_id, encounter_id, obs_group_id, date_created, obs_id))
select person_id, encounter_id, obs_group_id, date_created, obs_id from temp_mh_initial_diagnosis;
update temp_mh_initial_diagnosis t
set t.row_num =
    (select count(*) from temp_mh_initial_diagnosis_order c
     where c.person_id = t.person_id
       and c.encounter_id = t.encounter_id
       and (ifnull(c.obs_group_id, -1) < ifnull(t.obs_group_id, -1)
            or (ifnull(c.obs_group_id, -1) = ifnull(t.obs_group_id, -1)
                and (c.date_created < t.date_created
                     or (c.date_created = t.date_created and c.obs_id < t.obs_id))))) + 1;
create index temp_mh_initial_diagnosis_idx1 on temp_mh_initial_diagnosis(encounter_id,row_num);

update mch_maternity_delivery_register e
    inner join temp_mh_initial_diagnosis o on e.encounter_id = o.encounter_id
set e.initial_diagnosis_1 = o.diagnosis
where o.row_num =1;

update mch_maternity_delivery_register e
    inner join temp_mh_initial_diagnosis o on e.encounter_id = o.encounter_id
set e.initial_diagnosis_2 = o.diagnosis
where o.row_num =2;

update mch_maternity_delivery_register e
    inner join temp_mh_initial_diagnosis o on e.encounter_id = o.encounter_id
set e.initial_diagnosis_3 = o.diagnosis
where o.row_num =3;

update mch_maternity_delivery_register e
    inner join temp_mh_initial_diagnosis o on e.encounter_id = o.encounter_id
set e.final_diagnosis_1 = o.diagnosis
where o.row_num =4;

update mch_maternity_delivery_register e
    inner join temp_mh_initial_diagnosis o on e.encounter_id = o.encounter_id
set e.final_diagnosis_2 = o.diagnosis
where o.row_num =5;

update mch_maternity_delivery_register e
    inner join temp_mh_initial_diagnosis o on e.encounter_id = o.encounter_id
set e.final_diagnosis_3 = o.diagnosis
where o.row_num =6;

set @diagnosis_non_coded = concept_from_mapping('PIH','7416');
drop table if exists temp_mh_other_diagnosis;
create temporary table temp_mh_other_diagnosis
(row_num int)
select
       value_text diagnosis,
       person_id,
       encounter_id,
       obs_group_id,
       date_created,
       obs_id
from   temp_obs
where  concept_id = @diagnosis_non_coded;

-- row_num = 1 + the number of the encounter's rows before it by obs_group_id (a missing group first),
-- date_created, obs_id; counted against a copy (a temporary table can't be opened twice in one statement)
drop temporary table if exists temp_mh_other_diagnosis_order;
create temporary table temp_mh_other_diagnosis_order (index (person_id, encounter_id, obs_group_id, date_created, obs_id))
select person_id, encounter_id, obs_group_id, date_created, obs_id from temp_mh_other_diagnosis;
update temp_mh_other_diagnosis t
set t.row_num =
    (select count(*) from temp_mh_other_diagnosis_order c
     where c.person_id = t.person_id
       and c.encounter_id = t.encounter_id
       and (ifnull(c.obs_group_id, -1) < ifnull(t.obs_group_id, -1)
            or (ifnull(c.obs_group_id, -1) = ifnull(t.obs_group_id, -1)
                and (c.date_created < t.date_created
                     or (c.date_created = t.date_created and c.obs_id < t.obs_id))))) + 1;
create index temp_mh_other_diagnosis_idx1 on temp_mh_other_diagnosis(encounter_id,row_num);

update mch_maternity_delivery_register e
    inner join temp_mh_other_diagnosis o on e.encounter_id = o.encounter_id
set e.initial_diagnosis_other = o.diagnosis
where o.row_num =1;

update mch_maternity_delivery_register e
    inner join temp_mh_other_diagnosis o on e.encounter_id = o.encounter_id
set e.final_diagnosis_other = o.diagnosis
where o.row_num =2;

-- New Born Condition Attributes
UPDATE mch_maternity_delivery_register SET fp_counselling=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_12241,'en');
UPDATE mch_maternity_delivery_register SET family_planning=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_13564,'en');


UPDATE mch_maternity_delivery_register SET maternal_outcome_date=CURRENT_DATE() ;
UPDATE mch_maternity_delivery_register SET maternal_disposition=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_8620,'en');

UPDATE mch_maternity_delivery_register SET hcw_delivery=obs_value_text_from_temp_using_concept_id(encounter_id,@pih_6592);
UPDATE mch_maternity_delivery_register SET hcw_type=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_14411,'en');

SELECT
concat(@partition,"-",patient_id)  as patient_id,
wellbody_emr_id,
kgh_emr_id,
provider,
location,
admission_date,
gravida,
parity,
gestational_age,
pac_type,
labor_start_datetime,
presentation_position,
presentation_other,
delivery_datetime,
delivery_type,
delivery_outcome,
partograph,
uterotonic,
newborn_alive,
newborn_sex,
newborn_weight,
newborn_apgar,
breastfeeding,
initial_diagnosis_1,
initial_diagnosis_2,
initial_diagnosis_3,
initial_diagnosis_other,
final_diagnosis_1,
final_diagnosis_2,
final_diagnosis_3,
final_diagnosis_other,
fp_counselling,
family_planning,
maternal_outcome_date,
maternal_disposition,
hcw_delivery,
hcw_type
FROM mch_maternity_delivery_register t;
