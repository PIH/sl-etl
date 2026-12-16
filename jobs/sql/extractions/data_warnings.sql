set @partition = '${partitionNum}';
set @sitename = '${siteName}';

set @registrationEncType = (select encounter_type_id from encounter_type where uuid = '873f968a-73a8-4f9c-ac78-9f4778b751b6');
set @anc_intake = (select encounter_type_id from encounter_type where uuid = '00e5e810-90ec-11e8-9eb6-529269fb1459');
set @anc_followup = (select encounter_type_id from encounter_type where uuid = '00e5e946-90ec-11e8-9eb6-529269fb1459');
set @mch_delivery = (select encounter_type_id from encounter_type where uuid = '00e5ebb2-90ec-11e8-9eb6-529269fb1459');
set @obgyn = (select encounter_type_id from encounter_type where uuid = 'd83e98fd-dc7b-420f-aa3f-36f648b4483d');
set @prenatal_home_assessment = (select encounter_type_id from encounter_type where uuid = '91DDF969-A2D4-4603-B979-F2D6F777F4AF');
set @maternal_post_partum_home_assessment = (select encounter_type_id from encounter_type where uuid = '0E7160DF-2DD1-4728-B951-641BBE4136B8');
set @maternal_follow_up_home_assessment = (select encounter_type_id from encounter_type where uuid = '690670E2-A0CC-452B-854D-B95E2EAB75C9');
set @pmtct_intake = (select encounter_type_id from encounter_type where uuid = '584124b9-1f10-4757-ba09-91fc9075af92');
set @pmtct_followup = (select encounter_type_id from encounter_type where uuid = '95e03e7d-9aeb-4a99-bd7a-94e8591ec2c5');
set @maternity_and_delivery_register = (select encounter_type_id from encounter_type where uuid = '9cc89b83-e32f-410a-947d-aeb3bda37571');
set @labour_progress = (select encounter_type_id from encounter_type where uuid = 'ac5ec970-31b7-4659-9141-284bfbc13c69');
set @labor_and_delivery_summary = (select encounter_type_id from encounter_type where uuid = 'fec2cc56-e35f-42e1-8ae3-017142c1ca59');
set @sierra_leone_maternal_check_in = (select encounter_type_id from encounter_type where uuid = '251c03fa-a9dc-4157-855f-b016f4fae9ab');
set @maternal_discharge = (select encounter_type_id from encounter_type where uuid = '2110a810-db62-4914-ba95-604b96010164');
set @sierra_leone_maternal_triage = (select encounter_type_id from encounter_type where uuid = 'f1652c4a-6f24-432f-9441-e58641f9c01a');
set @sierra_leone_mch_triage = (select encounter_type_id from encounter_type where uuid = '41911448-71a1-43d7-bba8-dc86339850da');
set @postpartum_progress = (select encounter_type_id from encounter_type where uuid = '37f04ddf-9653-4a02-98b4-1c23734c2f15');
set @sierra_leone_maternal_admission = (select encounter_type_id from encounter_type where uuid = '0ef67d23-0cf4-4a3e-8617-ac9d55bdd005');

-- encounter types that are not expected to have obs (excluded from "encounters with no observations"). (SL-1481)
-- held in a table rather than a NOT IN list so a type missing on a server (null id) doesn't wipe out the check
drop temporary table if exists temp_no_obs_expected;
create temporary table temp_no_obs_expected (encounter_type_id int(11) primary key);
insert ignore into temp_no_obs_expected (encounter_type_id)
select encounter_type_id from encounter_type
where uuid in (
	'260566e1-c909-4d61-a96f-c1019291a09d', -- admission
	'caa222d6-d7d0-408f-a104-320e7556e9ff', -- bed assignment
	'0b242b71-5b60-11eb-8f5a-0242ac110002', -- drug order
	'b6631959-2105-49dd-b154-e1249e0fbcd7', -- exit from inpatient care / discharge
	'1b3d1e13-f0b1-4b83-86ea-b1b1e2fb4efa', -- radiology order
	'b3a0e3ad-b80c-4f3f-9626-ace1ced7e2dd', -- test order
	'436cfe33-6b81-40ef-a455-f134a9f7e580', -- transfer
	'55a0d3ea-a4d7-4e88-8f01-5aceb2d3c61b'  -- check-in
	);

drop temporary table if exists temp_warnings;
create temporary table temp_warnings
(
data_warning_id int(11) NOT NULL AUTO_INCREMENT,
warning_type       varchar(255),
event_type         varchar(255), 
event_datetime     datetime,
patient_id         int(11),      
emr_id             varchar(50), 
visit_id           int(11),
encounter_id       int(11),      
patient_program_id int(11),      
encounter_datetime datetime,     
datetime_entered   datetime,  
creator            int(11),
user_entered       text,
visit_date_started datetime,
visit_date_stopped datetime,
other_details      text,         
PRIMARY KEY (data_warning_id));

-- --------------------------------------------------------- registration field warnings
-- unknown patients: those with a non-voided "Unknown patient" attribute, read once, as unknown_patient() finds them (P6)
set @unknown_patient_type = (select person_attribute_type_id from person_attribute_type where name = 'Unknown patient');
drop temporary table if exists temp_unknown_patient;
create temporary table temp_unknown_patient (patient_id int primary key)
select distinct person_id as patient_id
from person_attribute
where person_attribute_type_id = @unknown_patient_type
and voided = 0;

drop temporary table if exists temp_reg;
create temporary table temp_reg
(patient_id      int(11),
warning_type     varchar(255),
datetime_entered datetime, 
creator          int(11),
encounter_id     int(11),
encounter_datetime datetime,
other_details    text);

-- patients with a non-voided identifier of the primary type (by name or uuid, as patient_identifier() matches it),
-- read once (P6)
set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
drop temporary table if exists temp_has_emr_id;
create temporary table temp_has_emr_id (patient_id int primary key)
select distinct i.patient_id
from patient_identifier i
inner join patient_identifier_type it on it.patient_identifier_type_id = i.identifier_type
where (it.name = @primary_emr_uuid or it.uuid = @primary_emr_uuid)
and i.voided = 0;

insert into temp_reg (patient_id,datetime_entered, creator, warning_type, other_details)
select p.patient_id, p.date_created, p.creator, 'blank emr_id', concat('site: ', @sitename)
from patient p
left join temp_has_emr_id h on h.patient_id = p.patient_id
where p.voided = 0 and h.patient_id is null;

insert into temp_reg (patient_id, datetime_entered, creator, warning_type)
select patient_id, p.date_created, p.creator, 'blank birthdate'
from patient p
inner join person ps on ps.person_id = p.patient_id
where p.voided = 0 
and birthdate is null
and not exists (select 1 from temp_unknown_patient u where u.patient_id = p.patient_id);

insert into temp_reg (patient_id, datetime_entered, creator, warning_type)
select patient_id, p.date_created, p.creator, 'blank gender'
from patient p
inner join person ps on ps.person_id = p.patient_id
where p.voided = 0 and gender is null
and not exists (select 1 from temp_unknown_patient u where u.patient_id = p.patient_id); -- (SL-1481)

insert into temp_reg (patient_id, datetime_entered, creator, warning_type, other_details)
select patient_id, p.date_created, p.creator, 'death date before birthdate',
concat('death date: ', ps.death_date, ' | birth date: ', ps.birthdate) -- (SL-1481)
from patient p
inner join person ps on ps.person_id = p.patient_id
where p.voided = 0 
and ps.death_date < birthdate;

insert into temp_reg (patient_id, datetime_entered, creator, warning_type)
select patient_id, p.date_created, p.creator, 'blank address'
from patient p
where p.voided = 0 
and not exists 
	(select 1 from person_address pa 
	where pa.person_id = p.patient_id
	and pa.voided = 0)
and not exists (select 1 from temp_unknown_patient u where u.patient_id = p.patient_id);

insert into temp_reg (patient_id, datetime_entered, creator, warning_type)
select patient_id, p.date_created, p.creator, 'blank name'
from patient p
where p.voided = 0 
and not exists 
	(select 1 from person_name pn 
	where pn.person_id = p.patient_id
	and pn.voided = 0)
and not exists (select 1 from temp_unknown_patient u where u.patient_id = p.patient_id);

-- blank given or family name (SL-1481)
-- catches a name record that exists but is missing the given or family name
insert into temp_reg (patient_id, datetime_entered, creator, warning_type, other_details)
select p.patient_id, p.date_created, p.creator, 'blank given or family name',
concat('given name: ', ifnull(pn.given_name, ''), ' | family name: ', ifnull(pn.family_name, ''))
from patient p
inner join person_name pn on pn.person_id = p.patient_id
	and pn.voided = 0
	and (nullif(trim(pn.given_name), '') is null or nullif(trim(pn.family_name), '') is null)
where p.voided = 0
and not exists (select 1 from temp_unknown_patient u where u.patient_id = p.patient_id);

-- uses the "Unknown patient" attribute type by name, not a hardcoded person_attribute_type_id (SL-1481)
insert into temp_reg (patient_id, datetime_entered, creator, warning_type)
select patient_id, p.date_created, p.creator, 'unknown patient > 10 days'
from patient p
where p.voided = 0
and exists (select 1 from temp_unknown_patient u where u.patient_id = p.patient_id)
and datediff(now(), p.date_created) > 10;

create index temp_reg_pi on temp_reg(patient_id);

-- encounter fields
-- link each registration warning to the patient's registration encounter (SL-1481)
-- (a patient should have only one, but if there are several, use the most recent non-voided one)
drop temporary table if exists temp_reg_encounters;
create temporary table temp_reg_encounters
select e.patient_id, e.encounter_id, e.encounter_datetime from encounter e
where e.voided = 0
and e.encounter_type = @registrationEncType
and e.patient_id in (select patient_id from temp_reg);

create index temp_reg_encounters_pi on temp_reg_encounters(patient_id);

-- resolve the encounter_id first, then join on it by primary key
-- (joining encounter ON a correlated subquery forces a full encounter scan per row)
update temp_reg t
set t.encounter_id =
	(select e2.encounter_id from temp_reg_encounters e2
	where e2.patient_id = t.patient_id
	order by e2.encounter_datetime desc, e2.encounter_id desc
	limit 1);

update temp_reg t
inner join encounter e on e.encounter_id = t.encounter_id
set t.encounter_datetime = e.encounter_datetime;

insert into temp_warnings (patient_id,datetime_entered, encounter_id, encounter_datetime, creator, warning_type, event_type, other_details)
select patient_id,datetime_entered, encounter_id, encounter_datetime, creator, warning_type, 'patient registration', other_details
from temp_reg
order by warning_type, patient_id, other_details;

-- --------------------------------------------------------- visits no encounters
insert into temp_warnings (warning_type, event_type, patient_id, visit_id, creator, datetime_entered, visit_date_started, visit_date_stopped)
select 'visit with no encounters', 'patient_visit', patient_id, visit_id, creator, date_created, date_started, date_stopped  from visit v
where v.voided = 0 
and not exists
	(select 1 from encounter e
	where e.visit_id = v.visit_id
	and e.voided = 0)
order by v.visit_id;

-- --------------------------------------------------------- encounters with no obs
insert into temp_warnings (warning_type, event_type, encounter_id, encounter_datetime, datetime_entered, patient_id, visit_id, creator, visit_date_started, visit_date_stopped)
select 'encounters with no observations', et.name, e.encounter_id, e.encounter_datetime, e.date_created, e.patient_id, e.visit_id, e.creator, v.date_started, v.date_stopped  
from visit v
inner join encounter e on e.visit_id = v.visit_id and e.voided = 0
inner join encounter_type et on et.encounter_type_id = e.encounter_type
where v.voided = 0
and not exists
	(select 1 from temp_no_obs_expected x
	where x.encounter_type_id = e.encounter_type) -- (SL-1481)
and not exists
	(select 1 from obs o
	where e.encounter_id = o.encounter_id 
	and o.voided = 0)
and not exists
	(select 1 from orders od 
	where e.encounter_id = od.encounter_id
	and od.voided = 0)
order by e.encounter_id;

-- --------------------------------------------------------- visits > 10 days
insert into temp_warnings (warning_type, event_type, patient_id, visit_id, creator, datetime_entered, visit_date_started, visit_date_stopped)
select 'visit > 10 days', 'patient_visit', patient_id, visit_id, creator, date_created, date_started, date_stopped  from visit v
where v.voided = 0 
and datediff(coalesce(date_stopped, now()), date_started) > 10
order by v.visit_id;

-- --------------------------------------------------------- age at encounter > 105
drop temporary table if exists temp_latest_encounter;
create temporary table temp_latest_encounter
(select patient_id, max(encounter_datetime) "latest_datetime"
	from encounter e 
	where e.voided = 0
	group by patient_id);

create index temp_latest_encounter_p on temp_latest_encounter(patient_id);
create index temp_latest_encounter_c1 on temp_latest_encounter(patient_id, latest_datetime);

-- one row per patient, even if several encounters share the latest datetime (SL-1481)
insert into temp_warnings (event_type, warning_type, patient_id, datetime_entered, creator, encounter_id, encounter_datetime,  other_details)
select 'patient_registration', 'age at encounter > 105', p.person_id, p.date_created, p.creator, max(e.encounter_id), le.latest_datetime,
concat('patient birthdate =',p.birthdate)
from person p
inner join temp_latest_encounter le on le.patient_id = p.person_id
inner join encounter e on e.patient_id = le.patient_id and le.latest_datetime = e.encounter_datetime and e.voided = 0
where timestampdiff(YEAR, p.birthdate , le.latest_datetime) >105
group by p.person_id, p.date_created, p.creator, le.latest_datetime, p.birthdate
order by p.person_id
;

-- --------------------------------------------------------- invalid encounters for male
insert into temp_warnings (event_type, warning_type, patient_id, datetime_entered, creator, encounter_id, encounter_datetime)
select  et.name, 'invalid encounter for male',p.person_id, e.date_created, e.creator, e.encounter_id, e.encounter_datetime 
from person p 
inner join encounter e on p.person_id = e.patient_id 
	and e.encounter_type in (
		@anc_intake,
		@anc_followup,
		@mch_delivery,
		@obgyn,
		@prenatal_home_assessment,
		@maternal_post_partum_home_assessment,
		@maternal_follow_up_home_assessment,
		@pmtct_intake,
		@pmtct_followup,
		@maternity_and_delivery_register,
		@labour_progress,
		@labor_and_delivery_summary,
		@sierra_leone_maternal_check_in,
		@maternal_discharge,
		@sierra_leone_maternal_triage,
		@sierra_leone_mch_triage,
		@postpartum_progress,
		@sierra_leone_maternal_admission)
	and e.voided = 0
inner join encounter_type et on et.encounter_type_id = e.encounter_type 	
where p.voided = 0
and p.gender = 'M'
order by e.encounter_id;

-- --------------------------------------------------------- overlapping program enrollments (SL-1481)
insert into temp_warnings (warning_type, event_type, event_datetime, patient_id, patient_program_id, datetime_entered, creator, other_details)
select 'overlapping program enrollments', p.name, pp.date_enrolled, pp.patient_id, pp.patient_program_id, pp.date_created, pp.creator,
concat('overlaps patient_program_id: ', pp2.patient_program_id,
	' | enrolled: ', date(pp.date_enrolled), ' to ', ifnull(date(pp.date_completed), 'active'),
	' | other enrolled: ', date(pp2.date_enrolled), ' to ', ifnull(date(pp2.date_completed), 'active'))
from patient_program pp
inner join program p on p.program_id = pp.program_id
inner join patient_program pp2 on pp2.voided = 0
	and pp2.patient_id = pp.patient_id
	and pp2.program_id = pp.program_id
	and pp2.patient_program_id <> pp.patient_program_id
	and pp.date_enrolled < pp2.date_enrolled
	and ifnull(pp.date_completed, '9999-12-31') > pp2.date_enrolled
where pp.voided = 0
order by pp.patient_program_id, pp2.patient_program_id;

-- --------------------------------------------------------- exclude voided patients (LIB-427)
-- all_patients only includes non-voided patients (patient.voided = 0), so remove any
-- warning whose patient is voided or missing. Covers every warning type above.
delete t from temp_warnings t
where not exists
	(select 1 from patient p
	where p.patient_id = t.patient_id
	and p.voided = 0);

-- ------------------------ common fields
-- emr_id
-- the patients' identifiers read once (P6), then each patient's preferred, then latest, as patient_identifier()
-- picks it (type by name or uuid)
set @primary_emr_id_type_uuid =  metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
drop temporary table if exists temp_patient_identifiers;
create temporary table temp_patient_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
select i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
from patient_identifier i
inner join patient_identifier_type it on it.patient_identifier_type_id = i.identifier_type
where (it.name = @primary_emr_id_type_uuid or it.uuid = @primary_emr_id_type_uuid)
and i.voided = 0
and i.patient_id in (select patient_id from temp_warnings);

update temp_warnings t 
set emr_id = (select i.identifier from temp_patient_identifiers i where i.patient_id = t.patient_id
              order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1)
where t.warning_type <> 'blank emr_id';

-- visit details
update temp_warnings t 
inner join encounter e on e.encounter_id = t.encounter_id
inner join visit v on v.visit_id = e.visit_id
set t.visit_id = v.visit_id,
	t.visit_date_started = v.date_started,
	t.visit_date_stopped = v.date_stopped
where t.encounter_id is not null;

-- user entered from creator
-- the users' names read once (P6), then each user's preferred, then latest, as person_name_of_user() picks it
drop temporary table if exists temp_user_names;
create temporary table temp_user_names (index (user_id, preferred, date_created, person_name_id))
select u.user_id, pn.preferred, pn.date_created, pn.person_name_id, pn.given_name, pn.family_name
from users u
inner join person_name pn on pn.person_id = u.person_id and pn.voided = 0
where u.user_id in (select creator from temp_warnings);

update temp_warnings t
set t.user_entered = (select concat(n.given_name, ' ', n.family_name) from temp_user_names n where n.user_id = t.creator
                    order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

-- event datetime (program warnings set their own above)
update temp_warnings t
set event_datetime = coalesce(event_datetime, encounter_datetime, visit_date_started, datetime_entered);

-- final select
select
	data_warning_id,
	warning_type,
	event_type,
	event_datetime,
	concat(@partition, '-', patient_id) as patient_id,
	emr_id,
	concat(@partition, '-', visit_id) as visit_id,
	concat(@partition, '-', encounter_id) as encounter_id,
	concat(@partition, '-', patient_program_id) as patient_program_id,
	encounter_datetime,
	datetime_entered,
	visit_date_started,
	visit_date_stopped,
	user_entered,
	other_details 
from temp_warnings;
