set @partition = '${partitionNum}';
SET @locale='en';

set @mch_triage = (select encounter_type_id from encounter_type where uuid = '41911448-71a1-43d7-bba8-dc86339850da');

drop temporary table if exists temp_mch_triage;
create temporary table temp_mch_triage
(
patient_id                 int,          
emr_id                     varchar(255), 
encounter_id               int,          
visit_id                   int,
encounter_datetime         datetime,    
location_id                int(11),
encounter_location         varchar(255), 
datetime_entered           datetime,     
user_entered               varchar(255), 
provider                   varchar(255), 
age_at_encounter           int,
referral_form_received     boolean,
referral_from              varchar(255),
referral_datetime          datetime,
method_of_transport        varchar(255),
disposition                varchar(255),
admission_location_id      int,
admission_location         varchar(255),
triage_color               varchar(255)  -- SL-1533
);

insert into temp_mch_triage(patient_id, encounter_id, visit_id, encounter_datetime,
location_id, datetime_entered, user_entered)
select patient_id, encounter_id, visit_id, encounter_datetime, location_id, date_created, creator
from encounter e
where e.voided = 0
AND encounter_type IN (@mch_triage)
ORDER BY encounter_datetime desc;

create index temp_mch_triage_ei on temp_mch_triage(encounter_id);

-- user_entered: the creators' names read once, then each picked as person_name_of_user() does (P6)
drop temporary table if exists temp_user_names;
create temporary table temp_user_names (index (user_id, preferred, date_created, person_name_id))
select u.user_id, pn.preferred, pn.date_created, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as name
from (select distinct user_entered from temp_mch_triage) c
inner join users u on u.user_id = c.user_entered
inner join person_name pn on pn.person_id = u.person_id and pn.voided = 0;
UPDATE temp_mch_triage t SET t.user_entered =
    (select n.name from temp_user_names n where n.user_id = t.user_entered
    order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

-- provider: the encounters' providers read once, then each encounter's first picked as provider() does (P6)
drop temporary table if exists temp_enc_providers;
create temporary table temp_enc_providers (index (encounter_id, encounter_provider_id, person_name_id))
select ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as name
from temp_mch_triage t
inner join encounter_provider ep on ep.encounter_id = t.encounter_id and ep.voided = 0
inner join provider pv on pv.provider_id = ep.provider_id
inner join person_name pn on pn.person_id = pv.person_id and pn.voided = 0;
UPDATE temp_mch_triage t SET t.provider =
    (select p.name from temp_enc_providers p where p.encounter_id = t.encounter_id
    order by p.encounter_provider_id, p.person_name_id limit 1);

set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
-- emr_id: the patients' identifiers of that type read once, then each picked as patient_identifier() does (P6)
drop temporary table if exists temp_emr_ids;
create temporary table temp_emr_ids (index (patient_id, preferred, date_created, patient_identifier_id))
select i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
from (select distinct patient_id from temp_mch_triage) p
inner join patient_identifier i on i.patient_id = p.patient_id and i.voided = 0
inner join patient_identifier_type pit on pit.patient_identifier_type_id = i.identifier_type
    and (pit.name = @primary_emr_uuid or pit.uuid = @primary_emr_uuid);
UPDATE temp_mch_triage t SET t.emr_id =
    (select i.identifier from temp_emr_ids i where i.patient_id = t.patient_id
    order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

UPDATE temp_mch_triage t
inner join location l on l.location_id = t.location_id
SET t.encounter_location = l.name;

-- as age_at_enc() computes it
UPDATE temp_mch_triage t
inner join encounter e on e.encounter_id = t.encounter_id
inner join person p on p.person_id = e.patient_id and p.person_id = t.patient_id
SET t.age_at_encounter = TIMESTAMPDIFF(YEAR, p.birthdate, e.encounter_datetime);

DROP TEMPORARY TABLE IF EXISTS temp_obs;
create temporary table temp_obs
select o.obs_id, o.voided ,o.obs_group_id , o.encounter_id, o.person_id, o.concept_id, o.value_coded, o.value_numeric,
o.value_text,o.value_datetime, o.comments, o.date_created, o.obs_datetime
from obs o
inner join temp_mch_triage t on t.encounter_id = o.encounter_id
where o.voided = 0;

create index temp_obs_encs_ei on temp_obs(encounter_id);
-- obs_value_coded_as_boolean_from_temp_using_concept_id() read obs: the same pick (latest entered) from temp_obs, which holds
-- the encounters' non-voided obs (P6)
set @pih_1065 = concept_from_mapping('PIH','1065');
set @pih_1066 = concept_from_mapping('PIH','1066');

SET @referral_form_received = concept_from_mapping('PIH','20858');
SET @referral_from = concept_from_mapping('PIH','10647');
SET @referral_datetime = concept_from_mapping('PIH','11954');
SET @method_of_transport = concept_from_mapping('PIH','975');
SET @disposition = concept_from_mapping('PIH','8620');
SET @admission_location_id = concept_from_mapping('PIH','8622');
SET @triage_color = concept_from_mapping('PIH','Triage color classification'); -- SL-1533

UPDATE temp_mch_triage t SET referral_form_received = (select case o.value_coded when @pih_1065 then 1 when @pih_1066 then 0 end from temp_obs o where o.encounter_id = t.encounter_id and o.concept_id = @referral_form_received order by o.date_created desc, o.obs_id desc limit 1);
UPDATE temp_mch_triage t SET referral_from = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @referral_from, @locale);
UPDATE temp_mch_triage t SET referral_datetime = obs_value_datetime_from_temp_using_concept_id(encounter_id, @referral_datetime);
UPDATE temp_mch_triage t SET method_of_transport = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @method_of_transport, @locale);
UPDATE temp_mch_triage t SET disposition = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @disposition, @locale);
UPDATE temp_mch_triage t SET admission_location_id = obs_value_text_from_temp_using_concept_id(encounter_id, @admission_location_id);
UPDATE temp_mch_triage t inner join location l on l.location_id = t.admission_location_id SET t.admission_location = l.name;
UPDATE temp_mch_triage t SET triage_color = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @triage_color, @locale); -- SL-1533

select
concat(@partition,"-",encounter_id) as encounter_id,
concat(@partition,"-",patient_id)  as patient_id,
concat(@partition,"-",visit_id)  as visit_id,
emr_id,
encounter_datetime,
encounter_location,
datetime_entered,
user_entered,
provider,
age_at_encounter,
referral_form_received,
referral_from,
referral_datetime,
method_of_transport,
disposition,
admission_location,
triage_color
from temp_mch_triage;
