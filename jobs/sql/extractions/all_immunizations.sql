set @immunization = concept_from_mapping('PIH','10156');
set @pregnancyProgramId = program('Pregnancy');
set @partition = '${partitionNum}';
set @anc = (select location_id from location where uuid = '11f5c9f9-40b8-46ad-9e7e-59473ce43246');
set @labour = (select location_id from location where uuid = '11377a5b-6850-11ee-ab8d-0242ac120002');
set @nicu = (select location_id from location where uuid = '0ce2f6fb-6850-11ee-ab8d-0242ac120002');
set @pacu = (select location_id from location where uuid = '17596678-6850-11ee-ab8d-0242ac120002');
set @pnc = (select location_id from location where uuid = 'ff0d5e73-3fe0-437f-90ba-7d605ac03dc0');
set @quiet = (select location_id from location where uuid = '28660b7f-3450-4b86-b840-9670ec68235f');
set @mccu = (select location_id from location where uuid = '4d7e927d-6850-11ee-ab8d-0242ac120002');
set @postop = (select location_id from location where uuid = 'a39ec469-d1f9-11f0-9d46-169316be6a48');
set @preop = (select location_id from location where uuid = '142de844-6850-11ee-ab8d-0242ac120002');
set @kgh_mch = (select location_id from location where uuid = '5981f962-6eec-453d-89ce-2f9ac48d096f');
set @mcoe_pharmacy = (select location_id from location where uuid = '550e8400-e29b-41d4-a716-446655440000');
set @mcoe_registration = (select location_id from location where uuid = '07aa9943-d1fa-11f0-9d46-169316be6a48');
set @mcoe_triage = (select location_id from location where uuid = 'f85feffc-fe54-4648-aa14-01ed6d30b943');
set @mothers_dorm = (select location_id from location where uuid = '989a9b23-d1f9-11f0-9d46-169316be6a48');
set @staff = (select location_id from location where uuid = 'adde966c-d1f9-11f0-9d46-169316be6a48');
set @kangaroo = (select location_id from location where uuid = '81080213-d1f9-11f0-9d46-169316be6a48');


drop temporary table if exists temp_immunizations;
create temporary table temp_immunizations
(patient_id                  int,          
emr_id                       varchar(255), 
encounter_id                 int,       
obs_group_id                 int,
visit_id                     int,
pregnancy_program_id         int, 
encounter_datetime           datetime, 
encounter_location           varchar(255), 
mcoe_location                bit,
datetime_entered             datetime,     
user_entered                 varchar(255), 
provider                     varchar(255),
encounter_type               varchar(255), 
age_at_encounter             int,
value_coded                  int,
immunization                 varchar(255),
immunization_date            date,
immunization_sequence_number int,
index_asc                    int,
index_desc                   int);

insert into temp_immunizations(patient_id, encounter_id, obs_group_id, value_coded)
select person_id, encounter_id, obs_group_id, value_coded 
from obs o 
where o.voided = 0
and concept_id = @immunization;

create index temp_immunizations_ei on temp_immunizations(encounter_id);

drop temporary table if exists temp_immunizations_encounter;
create temporary table temp_immunizations_encounter
(patient_id                int,          
emr_id                     varchar(255), 
encounter_id               int,       
visit_id                   int,
encounter_datetime         datetime,     
location_id                int,
mcoe_location              bit,
encounter_location         varchar(255), 
datetime_entered           datetime,
creator                    int,
user_entered               varchar(255), 
provider                   varchar(255),
encounter_type_id          int,
encounter_type             varchar(255), 
age_at_encounter           int,
pregnancy_program_id       int);

insert into temp_immunizations_encounter(encounter_id)
select distinct encounter_id from temp_immunizations;

create index temp_immunizations_encounter_ei on temp_immunizations_encounter(encounter_id);
create index temp_immunizations_encounter_pi on temp_immunizations_encounter(patient_id);

update temp_immunizations_encounter t 
inner join encounter e on t.encounter_id = e.encounter_id
set t.patient_id = e.patient_id,
	t.visit_id = e.visit_id, 
	t.encounter_datetime = e.encounter_datetime, 
	t.location_id = e.location_id, 
	t.datetime_entered = e.date_created, 
	t.creator = e.creator, 
	t.encounter_type_id = e.encounter_type;

set @primary_identifier = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
-- the patients' identifiers read once (P6), then each patient's preferred, then latest, as patient_identifier() picks it
set @primary_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = @primary_identifier);
DROP TEMPORARY TABLE IF EXISTS temp_patient_identifiers;
CREATE TEMPORARY TABLE temp_patient_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
SELECT i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
FROM patient_identifier i
WHERE i.voided = 0
AND i.identifier_type = @primary_id_type
AND i.patient_id IN (SELECT patient_id FROM temp_immunizations_encounter);

UPDATE temp_immunizations_encounter t
SET t.emr_id = (SELECT i.identifier FROM temp_patient_identifiers i WHERE i.patient_id = t.patient_id
              ORDER BY i.preferred DESC, i.date_created DESC, i.patient_identifier_id DESC LIMIT 1);

UPDATE temp_immunizations_encounter t
INNER JOIN location l ON l.location_id = t.location_id
SET t.encounter_location = l.name;

-- the users' names read once (P6), then each user's preferred, then latest, as person_name_of_user() picks it
DROP TEMPORARY TABLE IF EXISTS temp_user_names;
CREATE TEMPORARY TABLE temp_user_names (index (user_id, preferred, date_created, person_name_id))
SELECT u.user_id, pn.preferred, pn.date_created, pn.person_name_id, pn.given_name, pn.family_name
FROM users u
INNER JOIN person_name pn ON pn.person_id = u.person_id AND pn.voided = 0
WHERE u.user_id IN (SELECT creator FROM temp_immunizations_encounter);

UPDATE temp_immunizations_encounter t
SET t.user_entered = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_user_names n WHERE n.user_id = t.creator
                    ORDER BY n.preferred DESC, n.date_created DESC, n.person_name_id DESC LIMIT 1);

UPDATE temp_immunizations_encounter t
INNER JOIN encounter_type et ON et.encounter_type_id = t.encounter_type_id
SET t.encounter_type = et.name;

-- the encounters' provider names read once (P6), then the first provider's first name, as provider() picks it
DROP TEMPORARY TABLE IF EXISTS temp_provider_names;
CREATE TEMPORARY TABLE temp_provider_names (index (encounter_id, encounter_provider_id, person_name_id))
SELECT ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, pn.given_name, pn.family_name
FROM temp_immunizations_encounter t
INNER JOIN encounter_provider ep ON ep.encounter_id = t.encounter_id AND ep.voided = 0
INNER JOIN provider pv ON pv.provider_id = ep.provider_id
INNER JOIN person_name pn ON pn.person_id = pv.person_id AND pn.voided = 0;

UPDATE temp_immunizations_encounter t
SET t.provider = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_provider_names n WHERE n.encounter_id = t.encounter_id
                  ORDER BY n.encounter_provider_id, n.person_name_id LIMIT 1);

-- age_at_enc(): whole years from the patient's birthdate to the encounter
UPDATE temp_immunizations_encounter t
INNER JOIN person p ON p.person_id = t.patient_id
SET t.age_at_encounter = TIMESTAMPDIFF(YEAR, p.birthdate, t.encounter_datetime);

-- the patients' enrollments read once (P6), then the latest enrolled on or before the encounter date and not completed
-- before it, as patient_program_id_from_encounter() picks it
DROP TEMPORARY TABLE IF EXISTS temp_patient_programs;
CREATE TEMPORARY TABLE temp_patient_programs (index (patient_id, date_enrolled, patient_program_id))
SELECT pp.patient_id, pp.patient_program_id, pp.date_enrolled, pp.date_completed
FROM patient_program pp
WHERE pp.program_id = @pregnancyProgramId
AND pp.patient_id IN (SELECT patient_id FROM temp_immunizations_encounter);

UPDATE temp_immunizations_encounter t
SET t.pregnancy_program_id = (SELECT pp.patient_program_id FROM temp_patient_programs pp WHERE pp.patient_id = t.patient_id
                        AND date(pp.date_enrolled) <= date(t.encounter_datetime)
                        AND (date(pp.date_completed) >= date(t.encounter_datetime) OR pp.date_completed IS NULL)
                        ORDER BY pp.date_enrolled DESC, pp.patient_program_id DESC LIMIT 1);

UPDATE temp_immunizations_encounter t 
SET mcoe_location = 1
where t.location_id in (@anc, @labour, @nicu, @pacu, @pnc, @quiet, @mccu, @postop, @preop, @kgh_mch,
  @mcoe_pharmacy, @mcoe_registration, @mcoe_triage, @mothers_dorm, @staff, @kangaroo);

UPDATE temp_immunizations_encounter t 
SET mcoe_location = 0 where mcoe_location is NULL;

update temp_immunizations i 
inner join temp_immunizations_encounter e on e.encounter_id = i.encounter_id 
set i.emr_id = e.emr_id,
	i.encounter_id = e.encounter_id,
	i.visit_id = e.visit_id,
	i.encounter_datetime = e.encounter_datetime,
	i.encounter_location = e.encounter_location,
	i.mcoe_location = e.mcoe_location,
	i.datetime_entered = e.datetime_entered,
	i.user_entered = e.user_entered,
	i.provider = e.provider,
	i.encounter_type = e.encounter_type,
	i.age_at_encounter = e.age_at_encounter,
	i.pregnancy_program_id = e.pregnancy_program_id;

update temp_immunizations t set immunization = concept_name(value_coded, @locale);

-- the immunization groups' date and sequence number obs, read once into an indexed table (P6)
set @immunization_date = concept_from_mapping('PIH','10170');
set @pih_10157 = concept_from_mapping('PIH','10157');
drop temporary table if exists temp_immunization_members;
create temporary table temp_immunization_members (index (obs_group_id, concept_id, obs_datetime, obs_id))
select o.obs_id, o.obs_group_id, o.concept_id, o.obs_datetime, o.value_datetime, o.value_numeric
from obs o
inner join (select distinct obs_group_id from temp_immunizations where obs_group_id is not null) g on g.obs_group_id = o.obs_group_id
where o.voided = 0
and o.concept_id in (@immunization_date, @pih_10157);

-- the latest entered (highest obs_id) if a group has more than one date
update temp_immunizations t set immunization_date =
	(select m.value_datetime from temp_immunization_members m
	where m.obs_group_id = t.obs_group_id and m.concept_id = @immunization_date
	order by m.obs_id desc limit 1);

-- the latest by obs_datetime, then obs_id, as obs_from_group_id_value_numeric_using_concept_id() picks it
update temp_immunizations t set immunization_sequence_number =
	(select m.value_numeric from temp_immunization_members m
	where m.obs_group_id = t.obs_group_id and m.concept_id = @pih_10157
	order by m.obs_datetime desc, m.obs_id desc limit 1);

select 
concat(@partition, '-', obs_group_id) as obs_id,
concat(@partition, '-', patient_id) as patient_id,
concat(@partition, '-', encounter_id) as encounter_id,
concat(@partition, '-', visit_id) as visit_id,
emr_id,
concat(@partition, '-', pregnancy_program_id) as pregnancy_program_id,
encounter_datetime,
encounter_location,
mcoe_location,
datetime_entered,
user_entered,
provider,
encounter_type,
age_at_encounter,
immunization,
immunization_date,
immunization_sequence_number,
index_asc,
index_desc
from temp_immunizations;
