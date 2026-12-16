SET @locale = GLOBAL_PROPERTY_VALUE('default_locale', 'en');
set @partition = '${partitionNum}';

set @checkInEncounterTypeId = (select encounter_type_id from encounter_type where uuid = '55a0d3ea-a4d7-4e88-8f01-5aceb2d3c61b');
set @maternalCheckInEncounterTypeId = (select encounter_type_id from encounter_type where uuid = '251c03fa-a9dc-4157-855f-b016f4fae9ab');

DROP temporary TABLE IF EXISTS temp_checkins;
create temporary table temp_checkins(
encounter_id       int,          
patient_id         int,           
visit_id           int,          
emr_id             varchar(50),  
encounter_type     varchar(50),  
encounter_type_id  int,          
provider           text,         
encounter_datetime datetime,     
location_id        int(11),      
encounter_location varchar(255), 
datetime_entered   datetime,     
creator            int(11),      
user_entered       text,         
type_of_visit      varchar(255), 
refer_to_mcoe      bit,          
index_asc          int,           
index_desc         int           
);

insert into temp_checkins(encounter_id, patient_id, visit_id, encounter_type_id, encounter_datetime, location_id,
		datetime_entered, creator)
select e.encounter_id,
	e.patient_id,
	e.visit_id,
	e.encounter_type,
	e.encounter_datetime,
	e.location_id,
	e.date_created,
	e.creator 
from encounter e
WHERE e.voided = 0
and e.encounter_type in (@checkInEncounterTypeId, @maternalCheckInEncounterTypeId);

create index temp_checkins_pi on temp_checkins(patient_id);
create index temp_checkins_ei on temp_checkins(encounter_id);

-- patient data
DROP TEMPORARY TABLE IF EXISTS temp_patient;
CREATE TEMPORARY TABLE temp_patient
(
patient_id      int(11),      
wellbody_emr_id varchar(50),  
kgh_emr_id      varchar(50),  
emr_id          varchar(50)
);
   
insert into temp_patient(patient_id)
select distinct patient_id from temp_checkins;

create index temp_patient_pi on temp_patient(patient_id);

set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
-- the patients' primary identifiers read once (P6), then the preferred, then latest, as patient_identifier() picks it
DROP TEMPORARY TABLE IF EXISTS temp_checkin_identifiers;
CREATE TEMPORARY TABLE temp_checkin_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
select i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
from patient_identifier i
inner join patient_identifier_type it on it.patient_identifier_type_id = i.identifier_type
inner join temp_patient p on p.patient_id = i.patient_id
where (it.name = @primary_emr_uuid or it.uuid = @primary_emr_uuid)
and i.voided = 0;

UPDATE temp_patient p SET emr_id =
	(select i.identifier from temp_checkin_identifiers i where i.patient_id = p.patient_id
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

update temp_checkins t
inner join temp_patient p on p.patient_id = t.patient_id
set t.emr_id = p.emr_id;

-- provider: the encounter's first provider with a name, then that person's first name, as provider() picks it
DROP TEMPORARY TABLE IF EXISTS temp_checkin_providers;
CREATE TEMPORARY TABLE temp_checkin_providers (index (encounter_id, encounter_provider_id, person_name_id))
select ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as provider_name
from encounter_provider ep
inner join temp_checkins t on t.encounter_id = ep.encounter_id
inner join provider pv on pv.provider_id = ep.provider_id
inner join person_name pn on pn.person_id = pv.person_id and pn.voided = 0
where ep.voided = 0;

UPDATE temp_checkins t
SET t.provider =
	(select p.provider_name from temp_checkin_providers p where p.encounter_id = t.encounter_id
	order by p.encounter_provider_id, p.person_name_id limit 1);

UPDATE temp_checkins t
inner join location l on l.location_id = t.location_id
SET t.encounter_location = l.name;

-- user entered: names of the creators read once, then the preferred, then latest, as person_name_of_user() picks it
DROP TEMPORARY TABLE IF EXISTS temp_checkin_user_names;
CREATE TEMPORARY TABLE temp_checkin_user_names (index (user_id, preferred, date_created, person_name_id))
select u.user_id, pn.preferred, pn.date_created, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as user_name
from (select distinct creator from temp_checkins) c
inner join users u on u.user_id = c.creator
inner join person_name pn on pn.person_id = u.person_id
where pn.voided = 0;

UPDATE temp_checkins t
SET t.user_entered =
	(select n.user_name from temp_checkin_user_names n where n.user_id = t.creator
	order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

UPDATE temp_checkins t
inner join encounter_type et on et.encounter_type_id = t.encounter_type_id
SET t.encounter_type = et.name;

-- obs data
DROP TEMPORARY TABLE IF EXISTS temp_obs;
create temporary table temp_obs
select o.obs_id, o.voided, o.obs_group_id, o.encounter_id, o.person_id, o.concept_id, o.value_coded, o.value_numeric,
       o.value_text,o.value_datetime, o.comments, o.date_created, o.obs_datetime
from obs o
inner join temp_checkins t on t.encounter_id = o.encounter_id
where o.voided = 0;

create index temp_obs_encs_ei on temp_obs(encounter_id);
create index temp_obs_encs_c1 on temp_obs(encounter_id, concept_id);

set @pih_6189 = concept_from_mapping('PIH','6189');

UPDATE temp_checkins t 
SET type_of_visit = obs_value_coded_list_from_temp_using_concept_id(t.encounter_id, @pih_6189,@locale);

UPDATE temp_checkins t 
SET refer_to_mcoe =  answer_exists_in_encounter_temp(t.encounter_id, 'PIH', '1272','PIH', '14976');

select 
concat(@partition,"-",encounter_id) as encounter_id,
concat(@partition,"-",patient_id)  as patient_id,
concat(@partition,"-",visit_id)  as visit_id,
emr_id,
encounter_type,
encounter_location,
provider,
encounter_datetime,
datetime_entered,
user_entered,
type_of_visit,
refer_to_mcoe,
index_asc,
index_desc
from temp_checkins;
