SET @disp_enc_type = (SELECT encounter_type_id FROM encounter_type et WHERE uuid='8ff50dea-18a1-4609-b4c9-3f8f2d611b84');
SET @partition = '${partitionNum}';

DROP TEMPORARY TABLE IF EXISTS all_medication_dispensing;
CREATE TEMPORARY TABLE all_medication_dispensing
(dispensing_id      int(11) NOT NULL AUTO_INCREMENT,
patient_id          int,          
obs_group_id        int,          
form                varchar(10),  
emr_id              varchar(50),  
encounter_id        int,          
encounter_datetime  datetime,     
location_id         int(11),      
encounter_location  varchar(100), 
datetime_entered    datetime,         
user_entered        varchar(255),
creator             int(11),      
encounter_provider  text,         
dispenser           int(11),      
drug_id             int(11),      
drug_name           varchar(500), 
drug_openboxes_code int,          
duration            int,          
duration_unit       varchar(20),  
quantity_per_dose   double,       
dose_unit           text,         
frequency           varchar(50),  
quantity_dispensed  int,          
quantity_unit       varchar(30),  
order_id            int,           
dispensing_status   varchar(50),  
status_reason       varchar(50),  
instructions        text,
index_asc           int,
index_desc          int,
PRIMARY KEY (dispensing_id)
);

set @dispensing_construct =  concept_from_mapping('PIH','9070');
-- add a row for every dispensing obs group construct
insert into all_medication_dispensing
(patient_id,
encounter_id,
obs_group_id,
form
)
select 
o.person_id,
o.encounter_id,
o.obs_id,
'Old'
from obs o 
where concept_id =  @dispensing_construct
AND o.voided = 0
order by o.obs_id;

create index med_encounter_id on all_medication_dispensing(encounter_id);
create index med_obs_group on all_medication_dispensing(obs_group_id);
create index med_patient_id on all_medication_dispensing(patient_id);

-- copy all distinct encounters to a row-per-encounter table to update the encounter-level columns
DROP TABLE IF EXISTS temp_encounter;
CREATE TEMPORARY TABLE temp_encounter
(
encounter_id 			int(11),
encounter_datetime		datetime,
location_id             int(11),
datetime_entered 		datetime,
creator					int(11),
encounter_provider      text,
user_entered            varchar(255)
);

insert into temp_encounter (encounter_id)
select distinct encounter_id from all_medication_dispensing;

create index temp_encounter_encounter_id on temp_encounter(encounter_id);

update temp_encounter t
inner join encounter e on t.encounter_id = e.encounter_id 
set t.encounter_datetime = e.encounter_datetime,
	t.datetime_entered = e.date_created ,
	t.creator = e.creator,
	t.location_id = e.location_id;

-- the encounter's first provider with a name, then that person's first name, as provider() picks it
drop temporary table if exists temp_encounter_providers;
create temporary table temp_encounter_providers (index (encounter_id, encounter_provider_id, person_name_id))
select ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as provider_name
from encounter_provider ep
inner join temp_encounter t on t.encounter_id = ep.encounter_id
inner join provider pv on pv.provider_id = ep.provider_id
inner join person_name pn on pn.person_id = pv.person_id and pn.voided = 0
where ep.voided = 0;

update temp_encounter t
set encounter_provider =
	(select p.provider_name from temp_encounter_providers p where p.encounter_id = t.encounter_id
	order by p.encounter_provider_id, p.person_name_id limit 1);

update all_medication_dispensing md
inner join temp_encounter t on md.encounter_id = t.encounter_id
set md.encounter_datetime = t.encounter_datetime,
	md.datetime_entered = t.datetime_entered,
	md.user_entered = t.user_entered,
	md.creator = t.creator,
	md.location_id = t.location_id,
	md.encounter_provider = t.encounter_provider;


-- create a reduced obs table with only rows for the dispensing obs groups for all of the obs-level columns
drop temporary table if exists temp_obs;
create temporary table temp_obs 
select o.obs_group_id ,o.concept_id, o.value_coded, o.value_numeric, o.value_text,  o.value_drug  
from obs o
inner join all_medication_dispensing t on t.obs_group_id = o.obs_group_id 
where o.voided = 0;

create index temp_obs_obs_ci on temp_obs(obs_group_id, concept_id);
create index temp_obs_obs_grp on temp_obs(obs_group_id);

-- collate and decode observations to each obs_group
set @dose = concept_from_mapping('PIH','9073');
set @doseUnit = concept_from_mapping('PIH','9074');
set @drug = concept_from_mapping('PIH','1282');
set @duration = concept_from_mapping('PIH','9075');
set @duration_unit = concept_from_mapping('PIH','6412');
set @frequency = concept_from_mapping('PIH','9363');
set @inxs = concept_from_mapping('PIH','9072');
set @quantity = concept_from_mapping('PIH','9071');
set @qunits = concept_from_mapping('PIH','9074');
drop temporary table if exists temp_obs_collated;
create temporary table temp_obs_collated 
select 
obs_group_id,
max(case when concept_id = @dose then value_numeric end) "dose",
max(case when concept_id = @doseUnit then value_text end) "doseUnit",
max(case when concept_id = @drug then value_drug end) "drugId",
max(case when concept_id = @duration then value_numeric end) "duration",
max(case when concept_id = @duration_unit then concept_name(value_coded,@locale) end) "duration_unit",
max(case when concept_id = @frequency then concept_name(value_coded,@locale) end) "frequency",
max(case when concept_id = @quantity then value_numeric end) "quantity",
max(case when concept_id = @qunits then value_text end) "qunits",
max(case when concept_id = @inxs then value_text end) "inxs"
from temp_obs 
group by obs_group_id;

create index temp_obs_collated_ogi on temp_obs_collated(obs_group_id);

update all_medication_dispensing t
inner join  temp_obs_collated o on o.obs_group_id = t.obs_group_id
set t.duration = o.duration,
	t.quantity_unit = o.qunits,
	t.duration_unit = o.duration_unit,
	t.quantity_per_dose = o.dose,
	t.dose_unit = o.doseUnit,
	t.frequency= o.frequency,
	t.quantity_dispensed = o.quantity,
	t.drug_id = o.drugId,
	t.instructions = o.inxs;

-- New Form --------
set @complete_status = concept_from_mapping('PIH','1267');
INSERT INTO all_medication_dispensing(form, patient_id, encounter_datetime, datetime_entered,  creator, dispenser, location_id, drug_id,
quantity_per_dose,dose_unit, frequency,quantity_dispensed, quantity_unit, order_id, instructions)
SELECT 
'New' AS form,
patient_id,
date_handed_over,
md.date_created,
md.creator,
dispenser,
location_id,
drug_id ,
dose quantity_per_dose,
concept_name(dose_units,'en') dose_units,
concept_name(of2.concept_id ,'en') frequency,
quantity quantity_dispensed,
concept_name(quantity_units,'en') AS quantity_unit, 
drug_order_id AS order_id, 
dosing_instructions prescription
FROM medication_dispense md 
LEFT OUTER JOIN order_frequency of2 ON of2.order_frequency_id = md.frequency
where md.status = @complete_status
and md.voided = 0
order by md.medication_dispense_id;

-- update location
update all_medication_dispensing m
inner join location l on l.location_id = m.location_id
set m.encounter_location = l.name;

-- user names of creator
-- copy all distinct creators to a table, find the name and join back to main table
drop temporary table if exists temp_user_names;
CREATE TEMPORARY TABLE temp_user_names
(user_id  int(11),
user_name text);

insert into temp_user_names (user_id)
select distinct creator from all_medication_dispensing;

create index temp_user_names_ui on temp_user_names(user_id);

-- names read once, then the preferred, then latest, as person_name_of_user() picks it
drop temporary table if exists temp_user_person_names;
create temporary table temp_user_person_names (index (user_id, preferred, date_created, person_name_id))
select u.user_id, pn.preferred, pn.date_created, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as user_name
from temp_user_names t
inner join users u on u.user_id = t.user_id
inner join person_name pn on pn.person_id = u.person_id
where pn.voided = 0;

update temp_user_names t
set user_name =
	(select n.user_name from temp_user_person_names n where n.user_id = t.user_id
	order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

update all_medication_dispensing md
inner join temp_user_names u on md.creator = u.user_id
set md.user_entered = u.user_name;

-- user names of dispenser
-- copy all distinct dispensers to a table, find the name and join back to main table
drop temporary table if exists temp_providers;
CREATE TEMPORARY TABLE temp_providers
(provider_id  int(11),
provider_name text);

insert into temp_providers (provider_id)
select distinct dispenser from all_medication_dispensing;

create index temp_providers_pi on temp_providers(provider_id);

-- names read once, then the preferred, then latest, as provider_name_from_provider_id() picks it
drop temporary table if exists temp_provider_person_names;
create temporary table temp_provider_person_names (index (provider_id, preferred, date_created, person_name_id))
select pv.provider_id, pn.preferred, pn.date_created, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as provider_name
from temp_providers t
inner join provider pv on pv.provider_id = t.provider_id
inner join person_name pn on pn.person_id = pv.person_id
where pn.voided = 0;

update temp_providers t
set provider_name =
	(select n.provider_name from temp_provider_person_names n where n.provider_id = t.provider_id
	order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

update all_medication_dispensing md
inner join temp_providers u on md.dispenser = u.provider_id
set md.encounter_provider  = u.provider_name;

-- update emr ids 
-- copy all distinct patients to a row-per-encounter table
DROP TEMPORARY TABLE IF EXISTS temp_emr_ids;
CREATE TEMPORARY TABLE temp_emr_ids
(patient_id int(11),
emr_id		varchar(50)
);

insert into temp_emr_ids (patient_id)
select distinct patient_id from all_medication_dispensing;

create index temp_emr_ids_patient_id on temp_emr_ids(patient_id);

set @primary_emr_id = METADATA_UUID('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
-- identifiers read once (P6), then the preferred, then latest, as patient_identifier() picks it
DROP TEMPORARY TABLE IF EXISTS temp_emr_id_candidates;
CREATE TEMPORARY TABLE temp_emr_id_candidates (index (patient_id, preferred, date_created, patient_identifier_id))
select i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
from patient_identifier i
inner join patient_identifier_type it on it.patient_identifier_type_id = i.identifier_type
inner join temp_emr_ids t on t.patient_id = i.patient_id
where (it.name = @primary_emr_id or it.uuid = @primary_emr_id)
and i.voided = 0;

UPDATE temp_emr_ids t
SET emr_id =
	(select i.identifier from temp_emr_id_candidates i where i.patient_id = t.patient_id
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

update all_medication_dispensing md
inner join temp_emr_ids ei on ei.patient_id = md.patient_id
set md.emr_id = ei.emr_id;

-- -- copy all distinct drugs to a row-per-drug table to update the drug level columns
DROP TABLE IF EXISTS temp_drug_ids;
CREATE TEMPORARY TABLE temp_drug_ids
(drug_id            int(11),
drug_name           varchar(255),
drug_openboxes_code int
);

insert into temp_drug_ids (drug_id)
select distinct drug_id from all_medication_dispensing;

create index temp_drug_id_dr on temp_drug_ids(drug_id);

UPDATE temp_drug_ids tgt
inner join drug d on d.drug_id = tgt.drug_id
SET tgt.drug_name = d.name;

-- OpenBoxes code: the drug's first SAME-AS mapping to an OpenBoxes term, as openboxesCode() picks it
DROP TEMPORARY TABLE IF EXISTS temp_drug_openboxes_codes;
CREATE TEMPORARY TABLE temp_drug_openboxes_codes (index (drug_id, drug_reference_map_id))
select drm.drug_id, drm.drug_reference_map_id, crt.code
from temp_drug_ids t
inner join drug_reference_map drm on drm.drug_id = t.drug_id
inner join concept_reference_term crt on crt.concept_reference_term_id = drm.term_id
inner join concept_reference_source crs on crs.concept_source_id = crt.concept_source_id and crs.name = 'OpenBoxes'
inner join concept_map_type cmt on cmt.concept_map_type_id = drm.concept_map_type and cmt.name = 'SAME-AS'
where crt.retired = 0;

UPDATE temp_drug_ids tgt
SET drug_openboxes_code =
	(select c.code from temp_drug_openboxes_codes c where c.drug_id = tgt.drug_id
	order by c.drug_reference_map_id limit 1);

update all_medication_dispensing tgt
inner join temp_drug_ids t on t.drug_id = tgt.drug_id
set tgt.drug_name = t.drug_name,
	tgt.drug_openboxes_code = t.drug_openboxes_code;

-- final select of the data
SELECT 
CONCAT(@partition,'-',dispensing_id) "dispensing_id",
form,
CONCAT(@partition,'-',patient_id) "patient_id",
emr_id,
CONCAT(@partition,'-',encounter_id) "encounter_id",
encounter_datetime,
encounter_location,
datetime_entered,
user_entered,
encounter_provider,
drug_name,
drug_openboxes_code,
duration,
duration_unit,
quantity_per_dose,
dose_unit,
frequency,
quantity_dispensed,
quantity_unit,
CONCAT(@partition,'-',order_id) "order_id",	
instructions,
index_asc,
index_desc
FROM all_medication_dispensing;
