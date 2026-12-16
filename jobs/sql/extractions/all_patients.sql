-- --------------- Variables ----------------------------
set @partition = '${partitionNum}';
set @locale = 'en';
set @regEncounterType = (select encounter_type_id from encounter_type et where uuid='873f968a-73a8-4f9c-ac78-9f4778b751b6');

DROP TABLE IF EXISTS temp_patients;
CREATE TEMPORARY TABLE  temp_patients
(wellbody_emr_id                    varchar(50),   
kgh_emr_id                          varchar(50),   
emr_id                              varchar(50),   
sl_national_id                      varchar(50),   
patient_id                          int,           
mothers_first_name                  VARCHAR(255),  
country                             VARCHAR(255),  
registration_encounter_id           int(11),       
district                            VARCHAR(255),  
chiefdom                            VARCHAR(255),  
section                             VARCHAR(255),  
village                             VARCHAR(255), 
street_address                      VARCHAR(255), 
full_address                        text,         
telephone_number                    VARCHAR(255),  
civil_status                        VARCHAR(255),  
occupation                          VARCHAR(255),  
reg_location                        varchar(50),   
reg_location_id                     int(11),       
registration_date                   date,          
registration_entry_date             datetime,      
creator                             int(11),       
user_entered                        varchar(50),   
first_encounter_date                date,          
last_encounter_date                 date,          
name                                varchar(50),   
family_name                         varchar(50),   
birthdate                           date,          
birthdate_estimated                 bit,           
gender                              varchar(2),    
primary_contact_name                text,
primary_contact_number              text,
local_contact_name                  text,
local_contact_number                text,
dead                                bit,           
death_date                          date,          
cause_of_death_concept_id           int(11),       
cause_of_death                      varchar(100),  
last_modified_patient               datetime,      
last_modified_datetime              datetime,      
last_modified_person_datetime       datetime,      
last_modified_name_datetime         datetime,      
last_modified_address_datetime      datetime,      
last_modified_attributes_datetime   datetime,      
last_modified_obs_datetime          datetime,     
last_modified_registration_datetime datetime,     
patient_uuid                        varchar(38),  
patient_url                         text          
);

-- load all patients
insert into temp_patients (patient_id,last_modified_patient) 
select patient_id,COALESCE(date_changed, date_created) from patient p where p.voided = 0;
create index temp_patients_pi on temp_patients(patient_id);


-- person info
update temp_patients t
inner join person p on p.person_id = t.patient_id
set t.gender = p.gender,
	t.birthdate = p.birthdate,
	t.birthdate_estimated = p.birthdate_estimated,
	t.dead = p.dead,
	t.death_date = p.death_date,
	t.cause_of_death_concept_id = p.cause_of_death,
	t.last_modified_person_datetime = COALESCE(date_changed,date_created),
    t.patient_uuid = p.uuid;

-- name info: the preferred, then latest, non-voided name; picked per patient first (P4)
drop temporary table if exists temp_patient_name;
create temporary table temp_patient_name (patient_id int primary key, person_name_id int)
select t.patient_id,
	(select n2.person_name_id from person_name n2
	where n2.person_id = t.patient_id and n2.voided = 0
	order by preferred desc, date_created desc, person_name_id desc limit 1) as person_name_id
from temp_patients t;

update temp_patients t
inner join temp_patient_name tn on tn.patient_id = t.patient_id
inner join person_name n on n.person_name_id = tn.person_name_id
set t.name = n.given_name,
	t.family_name = n.family_name,
	t.last_modified_name_datetime = COALESCE(date_changed,date_created);

update temp_patients t 
set t.cause_of_death = concept_name(cause_of_death_concept_id, @locale);

-- address info: the preferred, then latest, non-voided address; picked per patient first (P4)
drop temporary table if exists temp_patient_address;
create temporary table temp_patient_address (patient_id int primary key, person_address_id int)
select t.patient_id,
	(select a2.person_address_id from person_address a2
	where a2.person_id = t.patient_id and a2.voided = 0
	order by preferred desc, date_created desc, person_address_id desc limit 1) as person_address_id
from temp_patients t;

update temp_patients t
inner join temp_patient_address ta on ta.patient_id = t.patient_id
inner join person_address a on a.person_address_id = ta.person_address_id
set t.country = a.country,
	t.chiefdom = a.state_province,
	t.village = a.city_village,
	t.district = a.county_district ,
	t.section = a.address1,
	t.street_address = a.address2,
	t.last_modified_address_datetime = COALESCE(date_changed,date_created);

update temp_patients t
set full_address = 
	CONCAT_WS(', ',
    NULLIF(TRIM(street_address), ''), 
    NULLIF(TRIM(village), ''),
    NULLIF(TRIM(section), ''),
    NULLIF(TRIM(chiefdom), ''),
    NULLIF(TRIM(district), ''),
    NULLIF(TRIM(country), ''));

-- identifiers: the four types' non-voided identifiers read once into an indexed table (P6), then for each
-- patient the preferred, then latest, as patient_identifier() picks it
set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
set @wellbody_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = '1a2acce0-7426-11e5-a837-0800200c9a66');
set @kgh_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = 'c09a1d24-7162-11eb-8aa6-0242ac110002');
set @national_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = 'eb201574-8abe-4393-9a8a-8d30a48a08ad');
set @primary_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = @primary_emr_uuid);

drop temporary table if exists temp_patient_identifiers;
create temporary table temp_patient_identifiers (index (patient_id, identifier_type, preferred, date_created, patient_identifier_id))
select patient_id, identifier_type, preferred, date_created, patient_identifier_id, identifier
from patient_identifier
where voided = 0
and identifier_type in (@wellbody_id_type, @kgh_id_type, @national_id_type, @primary_id_type);

update temp_patients t set wellbody_emr_id =
	(select i.identifier from temp_patient_identifiers i where i.patient_id = t.patient_id and i.identifier_type = @wellbody_id_type
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);
update temp_patients t set kgh_emr_id =
	(select i.identifier from temp_patient_identifiers i where i.patient_id = t.patient_id and i.identifier_type = @kgh_id_type
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);
update temp_patients t set sl_national_id =
	(select i.identifier from temp_patient_identifiers i where i.patient_id = t.patient_id and i.identifier_type = @national_id_type
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);
update temp_patients t set emr_id =
	(select i.identifier from temp_patient_identifiers i where i.patient_id = t.patient_id and i.identifier_type = @primary_id_type
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

set @telephone = (select person_attribute_type_id from person_attribute_type where name = 'Telephone Number');
set @motherName = (select person_attribute_type_id from person_attribute_type where name = 'First Name of Mother');
-- person attributes: read once into an indexed table (P6), then each patient's latest, as person_attribute_value() picks it
drop temporary table if exists temp_patient_attributes;
create temporary table temp_patient_attributes (index (person_id, person_attribute_type_id, date_created, person_attribute_id))
select person_id, person_attribute_type_id, date_created, person_attribute_id, value
from person_attribute
where voided = 0
and person_attribute_type_id in (@telephone, @motherName);

update temp_patients t set telephone_number =
	(select a.value from temp_patient_attributes a where a.person_id = t.patient_id and a.person_attribute_type_id = @telephone
	order by a.date_created desc, a.person_attribute_id desc limit 1);
update temp_patients t set mothers_first_name =
	(select a.value from temp_patient_attributes a where a.person_id = t.patient_id and a.person_attribute_type_id = @motherName
	order by a.date_created desc, a.person_attribute_id desc limit 1);
update temp_patients t
inner join
	(select a.person_id, max(COALESCE(a.date_changed,a.date_created)) as last_modified from person_attribute a
	where a.voided = 0
	and a.person_attribute_type_id in (@telephone, @motherName)
	group by a.person_id) la on la.person_id = t.patient_id
set t.last_modified_attributes_datetime = la.last_modified;

-- registration encounter: each patient's latest (by encounter_datetime, then encounter_id), as latestEnc() picks it,
-- found in one grouped pass (P6)
drop temporary table if exists temp_reg_latest_datetime;
create temporary table temp_reg_latest_datetime (patient_id int primary key, encounter_datetime datetime)
select e.patient_id, max(e.encounter_datetime) as encounter_datetime
from encounter e
where e.voided = 0
and e.encounter_type in (select encounter_type_id from encounter_type where name = 'Patient Registration')
group by e.patient_id;

update temp_patients t
inner join
	(select e.patient_id, max(e.encounter_id) as encounter_id
	from encounter e
	inner join temp_reg_latest_datetime l on l.patient_id = e.patient_id and l.encounter_datetime = e.encounter_datetime
	where e.voided = 0
	and e.encounter_type in (select encounter_type_id from encounter_type where name = 'Patient Registration')
	group by e.patient_id) r on r.patient_id = t.patient_id
set t.registration_encounter_id = r.encounter_id;
create index temp_patients_pri on temp_patients(registration_encounter_id); 

-- registration encounter fields
update temp_patients t 
inner join encounter e on e.encounter_id = t.registration_encounter_id
set t.reg_location_id = e.location_id,
	t.registration_entry_date = e.date_created,
	t.registration_date = e.encounter_datetime,
	t.creator = e.creator,
    t.last_modified_registration_datetime = e.date_changed;

update temp_patients t
inner join location l on l.location_id = t.reg_location_id
set t.reg_location = l.name;
-- update temp_patients t set user_entered = person_name_of_user(creator);
-- update user entered
drop temporary table if exists user_names;
create temporary table user_names
(user_id  int(11),
 user_name varchar(511));

insert into user_names(user_id)
select distinct creator from temp_patients;

-- the creators' names read once (P6), then each user's preferred, then latest, as person_name_of_user() picks it
drop temporary table if exists temp_user_names;
create temporary table temp_user_names (index (user_id, preferred, date_created, person_name_id))
select u.user_id, pn.preferred, pn.date_created, pn.person_name_id, pn.given_name, pn.family_name
from users u
inner join person_name pn on pn.person_id = u.person_id and pn.voided = 0
where u.user_id in (select user_id from user_names);

update user_names u
set u.user_name = (select concat(n.given_name, ' ', n.family_name) from temp_user_names n where n.user_id = u.user_id
                   order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

create index user_names_ui on user_names(user_id);
create index temp_patients_c on temp_patients(creator);

update temp_patients t 
inner join user_names u on t.creator = u.user_id
set t.user_entered = u.user_name;

-- create temp table for obs
DROP TEMPORARY TABLE IF EXISTS temp_obs;
create temporary table temp_obs
select o.obs_id, o.obs_group_id, o.voided, o.encounter_id, o.person_id, o.concept_id, o.value_coded, 
       o.value_text, o.date_created
from obs o
inner join temp_patients t on t.registration_encounter_id = o.encounter_id
where o.voided = 0;

create index temp_obs_ei on temp_obs(encounter_id);
create index temp_obs_c1 on temp_obs(encounter_id, concept_id);

-- registration obs
set @civilStatus = concept_from_mapping('PIH','1054');
set @occupation = concept_from_mapping('PIH','1304');
set @primary_contact = concept_from_mapping('PIH','1325');
set @local_contact = concept_from_mapping('PIH','14704');


DROP TABLE IF EXISTS temp_obs_collated;
CREATE TEMPORARY TABLE temp_obs_collated AS
select encounter_id,
max(case when concept_id = @civilStatus then concept_name(value_coded,@locale) end) "civil_status",
max(case when concept_id = @occupation then concept_name(value_coded,@locale) end) "occupation",
max(case when concept_id = @primary_contact then obs_id end) "primary_contact_obs_group_id",
max(case when concept_id = @local_contact then obs_id end) "local_contact_obs_group_id",
max(o.date_created) "last_modified_obs_datetime"
from temp_obs o 
inner join temp_patients t on t.registration_encounter_id = o.encounter_id
where o.voided = 0 
group by encounter_id;

create index temp_obs_collated_ei on temp_obs_collated(encounter_id);

update temp_patients t 
inner join temp_obs_collated o on o.encounter_id = t.registration_encounter_id
set t.civil_status = o.civil_status,
	t.occupation = o.occupation,
	t.last_modified_obs_datetime = o.last_modified_obs_datetime;

-- registration obs group fields
set @contact_name = concept_from_mapping('PIH','1327');
set @contact_number = concept_from_mapping('PIH','6194');

-- primary contact
DROP TABLE IF EXISTS temp_obs_collated_primary_contact;
CREATE TEMPORARY TABLE temp_obs_collated_primary_contact AS
select 
o.encounter_id,
max(case when concept_id = @contact_name then value_text end) "primary_contact_name",
max(case when concept_id = @contact_number then value_text end) "primary_contact_number"
from temp_obs o
inner join temp_obs_collated oc on oc.encounter_id = o.encounter_id 
	and oc.primary_contact_obs_group_id = o.obs_group_id
group by encounter_id ;	

create index temp_obs_collated_primary_contact_ei on temp_obs_collated_primary_contact(encounter_id);

update temp_patients t 
inner join temp_obs_collated_primary_contact o on o.encounter_id = t.registration_encounter_id
set t.primary_contact_name = o.primary_contact_name,
	t.primary_contact_number = o.primary_contact_number;

-- local contact
DROP TABLE IF EXISTS temp_obs_collated_local_contact;
CREATE TEMPORARY TABLE temp_obs_collated_local_contact AS
select 
o.encounter_id,
max(case when concept_id = @contact_name then value_text end) "local_contact_name",
max(case when concept_id = @contact_number then value_text end) "local_contact_number"
from temp_obs o
inner join temp_obs_collated oc on oc.encounter_id = o.encounter_id 
	and oc.local_contact_obs_group_id = o.obs_group_id
group by encounter_id ;	

create index temp_obs_collated_local_contact_ei on temp_obs_collated_local_contact(encounter_id);

update temp_patients t 
inner join temp_obs_collated_local_contact o on o.encounter_id = t.registration_encounter_id
set t.local_contact_name = o.local_contact_name,
	t.local_contact_number = o.local_contact_number;

-- first/latest encounter
-- one grouped pass over non-voided encounters (P6)
update temp_patients t
inner join
	(select e.patient_id, min(e.encounter_datetime) as first_datetime, max(e.encounter_datetime) as last_datetime
	from encounter e
	where e.voided = 0
	group by e.patient_id) fe on fe.patient_id = t.patient_id
set t.first_encounter_date = fe.first_datetime,
	t.last_encounter_date = fe.last_datetime;

-- set last modified datetime to most recent of all the changes
update temp_patients t set last_modified_datetime =
	greatest(ifnull(last_modified_person_datetime,last_modified_patient),
			ifnull(last_modified_name_datetime,last_modified_patient),
			ifnull(last_modified_address_datetime,last_modified_patient),
			ifnull(last_modified_attributes_datetime,last_modified_patient),
			ifnull(last_modified_obs_datetime,last_modified_patient),
            ifnull(last_modified_registration_datetime,last_modified_patient),			
			last_modified_patient);

-- patient url
set @host_url = SUBSTRING_INDEX(global_property_value('host.url',null), "/", 3);
update temp_patients t 
set patient_url = @host_url;

-- final select
SELECT 
wellbody_emr_id,
kgh_emr_id,
sl_national_id,
emr_id,
concat(@partition,"-",patient_id)  patient_id,
mothers_first_name,
country,
district,
chiefdom,
section,
village,
street_address,
full_address,
telephone_number,
civil_status,
occupation,
reg_location,
registration_date,
registration_entry_date,
user_entered,
first_encounter_date,
last_encounter_date,
name,
family_name,
birthdate,
birthdate_estimated,
gender,
primary_contact_name,
primary_contact_number,
local_contact_name,
local_contact_number,
dead,
death_date,
cause_of_death,
last_modified_datetime,
patient_uuid,
patient_url
FROM temp_patients;
