set @partition = '${partitionNum}';
SET @identifier_type = (SELECT patient_identifier_type_id FROM patient_identifier_type pit WHERE uuid ='1a2acce0-7426-11e5-a837-0800200c9a66');
SET @kgh_identifier_type = (SELECT patient_identifier_type_id FROM patient_identifier_type pit WHERE uuid ='c09a1d24-7162-11eb-8aa6-0242ac110002');
set @inbornAttributeType = (select visit_attribute_type_id from visit_attribute_type vat where uuid =  '86f716fc-5e26-4eb1-9484-46370cff28f0');


drop temporary table if exists temp_visits;
create temporary table temp_visits
(
patient_id			int,
emr_id				varchar(50),
visit_id			int,
visit_date_started	datetime,
visit_date_stopped	datetime,
datetime_entered	datetime,
visit_creator		int,
user_entered	    varchar(255),
visit_type_id		int,
visit_type			varchar(255),
checkin_encounter_id int,	
location_id			int,
visit_location		varchar(255),
inborn              bit,
index_asc			int,
index_desc			int
);

insert into temp_visits(patient_id, visit_id, visit_date_started, visit_date_stopped, datetime_entered, visit_type_id, visit_creator, location_id)
select patient_id, visit_id, date_started, date_stopped, date_created, visit_type_id, creator, location_id  
from visit v 
where v.voided = 0
and patient_id in (select patient_id from patient where voided=0);

create index temp_visits_vi on temp_visits(visit_id);

-- emr_id
DROP TEMPORARY TABLE IF EXISTS temp_identifiers;
CREATE TEMPORARY TABLE temp_identifiers
(
patient_id						INT,
emr_id							VARCHAR(25)
);

INSERT INTO temp_identifiers(patient_id)
select distinct patient_id from temp_visits;

CREATE INDEX temp_identifiers_p ON temp_identifiers (patient_id);

set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
-- the patients' identifiers read once (P6), then each patient's preferred, then latest, as patient_identifier() picks it
set @primary_emr_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = @primary_emr_uuid);
DROP TEMPORARY TABLE IF EXISTS temp_patient_identifiers;
CREATE TEMPORARY TABLE temp_patient_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
SELECT i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
FROM patient_identifier i
WHERE i.voided = 0
AND i.identifier_type = @primary_emr_id_type
AND i.patient_id IN (SELECT patient_id FROM temp_identifiers);

UPDATE temp_identifiers t
SET t.emr_id = (SELECT i.identifier FROM temp_patient_identifiers i WHERE i.patient_id = t.patient_id
              ORDER BY i.preferred DESC, i.date_created DESC, i.patient_identifier_id DESC LIMIT 1);

update temp_visits tv 
inner join temp_identifiers ti on ti.patient_id = tv.patient_id
set tv.emr_id = ti.emr_id;

-- visit type
update temp_visits t
inner join visit_type vt on vt.visit_type_id = t.visit_type_id
set t.visit_type = vt.name;

-- locations
update temp_visits tv
inner join location l on l.location_id = tv.location_id
set tv.visit_location = l.name;

-- user entered
DROP TEMPORARY TABLE IF EXISTS temp_users;
CREATE TEMPORARY TABLE temp_users
(
creator						INT,
creator_name				VARCHAR(255)
);

INSERT INTO temp_users(creator)
select distinct visit_creator from temp_visits;

CREATE INDEX temp_users_c ON temp_users(creator);

-- the users' names read once (P6), then each user's preferred, then latest, as person_name_of_user() picks it
DROP TEMPORARY TABLE IF EXISTS temp_user_names;
CREATE TEMPORARY TABLE temp_user_names (index (user_id, preferred, date_created, person_name_id))
SELECT u.user_id, pn.preferred, pn.date_created, pn.person_name_id, pn.given_name, pn.family_name
FROM users u
INNER JOIN person_name pn ON pn.person_id = u.person_id AND pn.voided = 0
WHERE u.user_id IN (SELECT creator FROM temp_users);

UPDATE temp_users t
SET t.creator_name = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_user_names n WHERE n.user_id = t.creator
                    ORDER BY n.preferred DESC, n.date_created DESC, n.person_name_id DESC LIMIT 1);

update temp_visits tv 
inner join temp_users tu on tu.creator = tv.visit_creator
set tv.user_entered = tu.creator_name;

-- inborn: the visit's non-voided "inborn" attribute is true
update temp_visits tv 
inner join visit_attribute va on va.visit_id = tv.visit_id and va.attribute_type_id = @inbornAttributeType and va.voided = 0 and va.value_reference = 'true'
set inborn = 1;  

select
concat(@partition,"-",patient_id) patient_id,
emr_id,
concat(@partition,"-",visit_id),
visit_date_started,
visit_date_stopped,
datetime_entered,
user_entered,
visit_type,
visit_location,
inborn,
index_asc,
index_desc
from temp_visits;
