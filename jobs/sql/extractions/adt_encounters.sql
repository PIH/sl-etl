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

SET @partition = '${partitionNum}';
SET sql_safe_updates = 0;

set @trf_type_id = (select encounter_type_id from encounter_type et where uuid='436cfe33-6b81-40ef-a455-f134a9f7e580');

set @adm_type_id = (select encounter_type_id from encounter_type et where uuid='260566e1-c909-4d61-a96f-c1019291a09d');

set @sort_type_id = (select encounter_type_id from encounter_type et where uuid='b6631959-2105-49dd-b154-e1249e0fbcd7');

set @cons_type_id = (select encounter_type_id from encounter_type et where uuid='92fd09b4-5335-4f7e-9f63-b2a663fd09a6');
set @emr_identifier_type = 'a541af1e-105c-40bf-b345-ba1fd6a59b85';

drop temporary table if exists adt_encounters;
create temporary table adt_encounters
(
    patient_id           int,
	emr_id               varchar(15),
    encounter_id         int,
    visit_id			 int,
    encounter_datetime   datetime,
    creator_id           int,
    creator              varchar(255),
    datetime_created	 datetime,
    location_id          int(11),
    encounter_location   varchar(255),
    mcoe_location        boolean,
    provider 			 varchar(255),
    encounter_type 		 int,
    encounter_type_name  varchar(50),
    index_asc			 int,
    index_desc			 int
);


insert into adt_encounters (patient_id, encounter_id, visit_id, encounter_datetime, datetime_created, encounter_type, location_id, creator_id)
select patient_id, encounter_id, visit_id, encounter_datetime, date_created, encounter_type, location_id, creator
from encounter e
where e.voided = 0
AND encounter_type IN (@adm_type_id , @trf_type_id , @sort_type_id)
ORDER BY encounter_datetime desc;

create index adt_encounters_ei on adt_encounters(encounter_id);

UPDATE adt_encounters t
INNER JOIN encounter_type et ON et.encounter_type_id = t.encounter_type
SET t.encounter_type_name = et.name;

-- encounter_creator_name(): the creator's name, as person_name_of_user() picks it
DROP TEMPORARY TABLE IF EXISTS temp_user_names;
CREATE TEMPORARY TABLE temp_user_names (index (user_id, preferred, date_created, person_name_id))
SELECT u.user_id, pn.preferred, pn.date_created, pn.person_name_id, pn.given_name, pn.family_name
FROM users u
INNER JOIN person_name pn ON pn.person_id = u.person_id AND pn.voided = 0
WHERE u.user_id IN (SELECT creator_id FROM adt_encounters);

UPDATE adt_encounters t
SET t.creator = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_user_names n WHERE n.user_id = t.creator_id
                    ORDER BY n.preferred DESC, n.date_created DESC, n.person_name_id DESC LIMIT 1);

UPDATE adt_encounters t
INNER JOIN location l ON l.location_id = t.location_id
SET t.encounter_location = l.name;

-- the encounters' provider names read once (P6), then the first provider's first name, as provider() picks it
DROP TEMPORARY TABLE IF EXISTS temp_provider_names;
CREATE TEMPORARY TABLE temp_provider_names (index (encounter_id, encounter_provider_id, person_name_id))
SELECT ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, pn.given_name, pn.family_name
FROM adt_encounters t
INNER JOIN encounter_provider ep ON ep.encounter_id = t.encounter_id AND ep.voided = 0
INNER JOIN provider pv ON pv.provider_id = ep.provider_id
INNER JOIN person_name pn ON pn.person_id = pv.person_id AND pn.voided = 0;

UPDATE adt_encounters t
SET t.provider = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_provider_names n WHERE n.encounter_id = t.encounter_id
                  ORDER BY n.encounter_provider_id, n.person_name_id LIMIT 1);

set @primary_identifier = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
-- the patients' identifiers read once (P6), then each patient's preferred, then latest, as patient_identifier() picks it
set @primary_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = @primary_identifier);
DROP TEMPORARY TABLE IF EXISTS temp_patient_identifiers;
CREATE TEMPORARY TABLE temp_patient_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
SELECT i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
FROM patient_identifier i
WHERE i.voided = 0
AND i.identifier_type = @primary_id_type
AND i.patient_id IN (SELECT patient_id FROM adt_encounters);

UPDATE adt_encounters t
SET t.emr_id = (SELECT i.identifier FROM temp_patient_identifiers i WHERE i.patient_id = t.patient_id
              ORDER BY i.preferred DESC, i.date_created DESC, i.patient_identifier_id DESC LIMIT 1);

UPDATE adt_encounters ae
SET ae.mcoe_location = 1
where ae.location_id in (@anc, @labour, @nicu, @pacu, @pnc, @quiet, @mccu, @postop, @preop, @kgh_mch,
  @mcoe_pharmacy, @mcoe_registration, @mcoe_triage, @mothers_dorm, @staff, @kangaroo);

SELECT 
CONCAT(@partition,'-', patient_id) "patient_id",
emr_id,
CONCAT(@partition,'-',encounter_id) "encounter_id",
CONCAT(@partition,'-',visit_id) "visit_id",
encounter_datetime,
creator AS user_entered,
datetime_created,
encounter_type_name AS encounter_type,
encounter_location,
mcoe_location,
provider,
index_asc,
index_desc
FROM adt_encounters;
