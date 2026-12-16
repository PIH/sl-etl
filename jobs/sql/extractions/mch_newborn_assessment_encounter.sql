set @partition = '${partitionNum}';

set @newborn_assessment = (select encounter_type_id from encounter_type where uuid = '6444b8d4-407d-444d-aa15-d6dff204ed83');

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
    provider                 varchar(255),
    pregnancy_complications  varchar(5000),
    delivery_datetime        datetime,
    gestational_age            decimal(8, 3),
    delivery_type            varchar(255),
    delivery_outcome         varchar(255),
    sex                      varchar(255),
    birth_weight             decimal(8, 3),
    birth_length             decimal(8, 3),
    birth_head_circumference decimal(8, 3),
    apgar_1_min              int,
    apgar_5_min              int,
    apgar_10_min             int,
    multiple_birth           bit,
    temperature              int,
    heart_rate               int,
    bp_systolic              int,
    bp_diastolic             int,
    respiratory_rate         int,
    o2_saturation            int,
    neonatal_resuscitation   bit,
    resuscitation_type       varchar(255),
    diagnosis_at_birth       varchar(255),
    birth_injury             bit,
    overall_condition        varchar(255),
    disposition              varchar(255),
    transfer_in_location     varchar(255),
    transfer_out_location    varchar(255),
    transfer_location        varchar(255),
    death_date               datetime,
    index_asc                INT,
    index_desc               INT
);

insert into temp_enc(patient_id, encounter_id, visit_id, encounter_datetime, datetime_entered, user_entered)
select patient_id, encounter_id, visit_id, encounter_datetime, date_created, creator
from encounter e
where e.voided = 0
AND encounter_type IN (@newborn_assessment)
ORDER BY encounter_datetime desc;

create index temp_enc_ei on temp_enc (encounter_id);

-- user_entered: the creators' names read once, then each picked as person_name_of_user() does (P6)
drop temporary table if exists temp_user_names;
create temporary table temp_user_names (index (user_id, preferred, date_created, person_name_id))
select u.user_id, pn.preferred, pn.date_created, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as name
from (select distinct user_entered from temp_enc) c
inner join users u on u.user_id = c.user_entered
inner join person_name pn on pn.person_id = u.person_id and pn.voided = 0;
UPDATE temp_enc t SET t.user_entered =
    (select n.name from temp_user_names n where n.user_id = t.user_entered
    order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

-- provider: the encounters' providers read once, then each encounter's first picked as provider() does (P6)
drop temporary table if exists temp_enc_providers;
create temporary table temp_enc_providers (index (encounter_id, encounter_provider_id, person_name_id))
select ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as name
from temp_enc t
inner join encounter_provider ep on ep.encounter_id = t.encounter_id and ep.voided = 0
inner join provider pv on pv.provider_id = ep.provider_id
inner join person_name pn on pn.person_id = pv.person_id and pn.voided = 0;
UPDATE temp_enc t SET t.provider =
    (select p.name from temp_enc_providers p where p.encounter_id = t.encounter_id
    order by p.encounter_provider_id, p.person_name_id limit 1);

set @emr_id_type_uuid = 'c09a1d24-7162-11eb-8aa6-0242ac110002';
-- emr_id: the patients' identifiers of that type read once, then each picked as patient_identifier() does (P6)
drop temporary table if exists temp_emr_ids;
create temporary table temp_emr_ids (index (patient_id, preferred, date_created, patient_identifier_id))
select i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
from (select distinct patient_id from temp_enc) p
inner join patient_identifier i on i.patient_id = p.patient_id and i.voided = 0
inner join patient_identifier_type pit on pit.patient_identifier_type_id = i.identifier_type
    and (pit.name = @emr_id_type_uuid or pit.uuid = @emr_id_type_uuid);
UPDATE temp_enc t SET t.emr_id =
    (select i.identifier from temp_emr_ids i where i.patient_id = t.patient_id
    order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

UPDATE temp_enc t
inner join encounter e on e.encounter_id = t.encounter_id
inner join location l on l.location_id = e.location_id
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

-- obs_value_coded_as_boolean_from_temp_using_concept_id() read obs: the same pick (latest entered) from temp_obs, which holds
-- the encounters' non-voided obs (P6)
set @pih_1065 = concept_from_mapping('PIH','1065');
set @pih_1066 = concept_from_mapping('PIH','1066');

set @ciel_147277 = concept_from_mapping('CIEL','147277');
set @ciel_1587 = concept_from_mapping('CIEL','1587');
set @ciel_159604 = concept_from_mapping('CIEL','159604');
set @ciel_159917 = concept_from_mapping('CIEL','159917');
set @ciel_160116 = concept_from_mapping('CIEL','160116');
set @ciel_162131 = concept_from_mapping('CIEL','162131');
set @ciel_163554 = concept_from_mapping('CIEL','163554');
set @ciel_163555 = concept_from_mapping('CIEL','163555');
set @ciel_165425 = concept_from_mapping('CIEL','165425');
set @ciel_165995 = concept_from_mapping('CIEL','165995');
set @ciel_5085 = concept_from_mapping('CIEL','5085');
set @ciel_5086 = concept_from_mapping('CIEL','5086');
set @ciel_5087 = concept_from_mapping('CIEL','5087');
set @ciel_5088 = concept_from_mapping('CIEL','5088');
set @ciel_5092 = concept_from_mapping('CIEL','5092');
set @ciel_5242 = concept_from_mapping('CIEL','5242');
set @ciel_5599 = concept_from_mapping('CIEL','5599');
set @ciel_5916 = concept_from_mapping('CIEL','5916');
set @pih_11663 = concept_from_mapping('PIH','11663');
set @pih_14399 = concept_from_mapping('PIH','14399');
set @pih_14419 = concept_from_mapping('PIH','14419');
set @pih_14785 = concept_from_mapping('PIH','14785');
set @pih_15175 = concept_from_mapping('PIH','15175');
set @pih_15177 = concept_from_mapping('PIH','15177');
set @pih_3334 = concept_from_mapping('PIH','3334');
set @pih_8620 = concept_from_mapping('PIH','8620');
set @pih_diagnosis = concept_from_mapping('PIH','DIAGNOSIS');

UPDATE temp_enc t SET pregnancy_complications = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_3334,'en');
UPDATE temp_enc t SET delivery_datetime = obs_value_datetime_from_temp_using_concept_id(encounter_id, @ciel_5599);
UPDATE temp_enc t SET gestational_age = obs_value_numeric_from_temp_using_concept_id(encounter_id, @ciel_165425);
UPDATE temp_enc t SET delivery_type = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_11663,'en');
UPDATE temp_enc t SET delivery_outcome = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @ciel_159917,'en');
UPDATE temp_enc t SET sex = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @ciel_1587,'en');
UPDATE temp_enc t SET birth_weight = obs_value_numeric_from_temp_using_concept_id(encounter_id, @ciel_5916);
UPDATE temp_enc t SET birth_length = obs_value_numeric_from_temp_using_concept_id(encounter_id, @ciel_163554);
UPDATE temp_enc t SET birth_head_circumference = obs_value_numeric_from_temp_using_concept_id(encounter_id, @ciel_163555);
UPDATE temp_enc t SET apgar_1_min = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_14419);
UPDATE temp_enc t SET apgar_5_min = obs_value_numeric_from_temp_using_concept_id(encounter_id, @ciel_159604);
UPDATE temp_enc t SET apgar_10_min = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_14785);
UPDATE temp_enc t SET multiple_birth = answer_exists_in_encounter_temp(encounter_id, 'PIH','DIAGNOSIS','CIEL','115491');
UPDATE temp_enc t SET temperature = obs_value_numeric_from_temp_using_concept_id(encounter_id, @ciel_5088);
UPDATE temp_enc t SET heart_rate = obs_value_numeric_from_temp_using_concept_id(encounter_id, @ciel_5087);
UPDATE temp_enc t SET bp_systolic = obs_value_numeric_from_temp_using_concept_id(encounter_id, @ciel_5085);
UPDATE temp_enc t SET bp_diastolic = obs_value_numeric_from_temp_using_concept_id(encounter_id, @ciel_5086);
UPDATE temp_enc t SET respiratory_rate = obs_value_numeric_from_temp_using_concept_id(encounter_id, @ciel_5242);
UPDATE temp_enc t SET o2_saturation = obs_value_numeric_from_temp_using_concept_id(encounter_id, @ciel_5092);
UPDATE temp_enc t SET neonatal_resuscitation = (select case o.value_coded when @pih_1065 then 1 when @pih_1066 then 0 end from temp_obs o where o.encounter_id = t.encounter_id and o.concept_id = @ciel_162131 order by o.date_created desc, o.obs_id desc limit 1);
UPDATE temp_enc t SET resuscitation_type = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @ciel_165995,'en');
UPDATE temp_enc t SET diagnosis_at_birth = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_diagnosis,'en');
UPDATE temp_enc t SET birth_injury = (select case o.value_coded when @pih_1065 then 1 when @pih_1066 then 0 end from temp_obs o where o.encounter_id = t.encounter_id and o.concept_id = @ciel_147277 order by o.date_created desc, o.obs_id desc limit 1);
UPDATE temp_enc t SET overall_condition = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @ciel_160116,'en');
UPDATE temp_enc t SET disposition = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_8620,'en');
UPDATE temp_enc t SET transfer_in_location = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_15175,'en'); -- Newborn internal transfer or referral location
UPDATE temp_enc t SET transfer_out_location = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_15177,'en'); -- Newborn transfer out locations
UPDATE temp_enc t SET transfer_location = COALESCE(transfer_in_location, transfer_out_location);
UPDATE temp_enc t SET death_date = obs_value_datetime_from_temp_using_concept_id(encounter_id, @pih_14399);

SELECT
    concat(@partition, '-', encounter_id) as encounter_id,
    concat(@partition, '-', visit_id) as visit_id,
    concat(@partition, '-', patient_id) as patient_id,
    emr_id,
    encounter_datetime,
    encounter_location,
    datetime_entered,
    user_entered,
    provider,
    pregnancy_complications,
    delivery_datetime,
    gestational_age,
    delivery_type,
    delivery_outcome,
    sex,
    birth_weight,
    birth_length,
    birth_head_circumference,
    apgar_1_min,
    apgar_5_min,
    apgar_10_min,
    multiple_birth,
    temperature,
    heart_rate,
    bp_systolic,
    bp_diastolic,
    respiratory_rate,
    o2_saturation,
    neonatal_resuscitation,
    resuscitation_type,
    diagnosis_at_birth,
    birth_injury,
    overall_condition,
    disposition,
    transfer_location,
    death_date,
    index_asc,
    index_desc
FROM temp_enc;
