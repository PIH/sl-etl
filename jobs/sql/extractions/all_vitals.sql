SET sql_safe_updates = 0;
set @partition = '${partitionNum}';

SET @vitals_encounter = (SELECT encounter_type_id FROM encounter_type WHERE uuid = '4fb47712-34a6-40d2-8ed3-e153abbd25b7');
SET @vitals_ncd = (SELECT encounter_type_id FROM encounter_type WHERE uuid = '2fd151a2-fbef-43e3-b82d-c3f70f1d7333');

DROP TEMPORARY TABLE IF EXISTS temp_vitals;
CREATE TEMPORARY TABLE temp_vitals
(
    all_vitals_id		int(11) PRIMARY KEY AUTO_INCREMENT,
	patient_id			int(11),
	emr_id          	VARCHAR(25),
    encounter_id		int(11),
    visit_id			int(11),
    encounter_location_id	int(11),
    encounter_location	varchar(255),
    encounter_datetime	datetime,
    provider_id	int(11),
    provider 	VARCHAR(255),
    date_entered		datetime,
    creator				int(11),
    user_entered		varchar(255),
    height				double,
    weight				double,
    temperature			double,
    heart_rate			double,
    respiratory_rate	double,
    bp_systolic			double,
    bp_diastolic		double,
    o2_saturation		double,
    muac_mm				double,
    fasting_glucose     double,
    random_glucose      double,
    chief_complaint		text,
    index_asc			int,
    index_desc			int
    );
   
insert into temp_vitals(patient_id, encounter_id, visit_id, encounter_datetime, date_entered, creator, encounter_location_id)   
select e.patient_id,  e.encounter_id, e.visit_id, e.encounter_datetime, e.date_created, e.creator, e.location_id  from encounter e
where e.encounter_type in (@vitals_encounter, @vitals_ncd)
and e.voided = 0
order by e.encounter_id;

create index temp_vitals_ei on temp_vitals(encounter_id);

-- emr_id
DROP TEMPORARY TABLE IF EXISTS temp_identifiers;
CREATE TEMPORARY TABLE temp_identifiers
(
patient_id						INT(11),
emr_id							VARCHAR(25)
);

INSERT INTO temp_identifiers(patient_id)
select distinct patient_id from temp_vitals;

set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
update temp_identifiers t set emr_id  = patient_identifier(patient_id, @primary_emr_uuid);	

CREATE INDEX temp_identifiers_p ON temp_identifiers (patient_id);

update temp_vitals tv 
inner join temp_identifiers ti on ti.patient_id = tv.patient_id
set tv.emr_id = ti.emr_id;

-- provider name: the encounter's first provider (lowest encounter_provider_id), as the provider() function picks
DROP TEMPORARY TABLE IF EXISTS temp_first_provider;
CREATE TEMPORARY TABLE temp_first_provider (encounter_id int primary key, encounter_provider_id int)
select ep.encounter_id, min(ep.encounter_provider_id) as encounter_provider_id
from encounter_provider ep
inner join temp_vitals t on t.encounter_id = ep.encounter_id
where ep.voided = 0
group by ep.encounter_id;

update temp_vitals tv 
inner join temp_first_provider fp on fp.encounter_id = tv.encounter_id
inner join encounter_provider ep on ep.encounter_provider_id = fp.encounter_provider_id
set tv.provider_id = ep.provider_id ;

DROP TEMPORARY TABLE IF EXISTS temp_providers;
CREATE TEMPORARY TABLE temp_providers
(
provider_id						INT(11),
provider_name					VARCHAR(255)
);

INSERT INTO temp_providers(provider_id)
select distinct provider_id from temp_vitals tv;

update temp_providers t set provider_name = provider_name_from_provider_id(provider_id);

CREATE INDEX temp_providers_p ON temp_providers(provider_id);

update temp_vitals tv 
inner join temp_providers tp on tp.provider_id = tv.provider_id
set tv.provider = tp.provider_name;

-- location name
DROP TEMPORARY TABLE IF EXISTS temp_locations;
CREATE TEMPORARY TABLE temp_locations
(
location_id		INT(11),
location_name	VARCHAR(255)
);

INSERT INTO temp_locations(location_id)
select distinct encounter_location_id from temp_vitals tv;

update temp_locations t set location_name  = location_name(location_id);	

CREATE INDEX temp_locations_l ON temp_locations (location_id);

update temp_vitals tv 
inner join temp_locations tl on tl.location_id = tv.encounter_location_id
set tv.encounter_location = tl.location_name;

-- user entered
DROP TEMPORARY TABLE IF EXISTS temp_creators;
CREATE TEMPORARY TABLE temp_creators
(
creator						INT(11),
user_entered				VARCHAR(255)
);

INSERT INTO temp_creators(creator)
select distinct creator from temp_vitals tv;

update temp_creators t set user_entered  = username(creator);	

CREATE INDEX temp_creators_c ON temp_creators (creator);

update temp_vitals tv 
inner join temp_creators tc on tc.creator = tv.creator
set tv.user_entered = tc.user_entered;

-- ---------------------------
set @weight =  CONCEPT_FROM_MAPPING('PIH', '5089');
set @height =  CONCEPT_FROM_MAPPING('PIH', '5090');
set @temp =  CONCEPT_FROM_MAPPING('PIH', '5088');
set @hr =  CONCEPT_FROM_MAPPING('PIH', '5087');
set @rr =  CONCEPT_FROM_MAPPING('PIH', '5242');
set @bps =  CONCEPT_FROM_MAPPING('PIH', '5085');
set @bpd =  CONCEPT_FROM_MAPPING('PIH', '5086');
set @o2 =  CONCEPT_FROM_MAPPING('PIH', '5092');
set @muac =  CONCEPT_FROM_MAPPING('PIH', '7956');
set @cc =  CONCEPT_FROM_MAPPING('PIH', '10137');
set @random_glucose = CONCEPT_FROM_MAPPING('PIH','20660');
set @fasting_glucose = CONCEPT_FROM_MAPPING('PIH','20839');

DROP TEMPORARY TABLE IF EXISTS temp_obs;
create temporary table temp_obs 
select o.obs_id, o.voided ,o.obs_group_id , o.encounter_id, o.person_id, o.concept_id, o.value_coded, o.value_numeric, o.value_text,o.value_datetime, o.comments 
from obs o
inner join temp_vitals t on t.encounter_id = o.encounter_id
where o.voided = 0
and o.concept_id in (
@height,
@weight,
@temp,
@hr,
@rr,
@bps,
@bpd,
@o2,
@muac,
@cc,
@random_glucose,
@fasting_glucose
);

create index temp_obs_concept_id on temp_obs(encounter_id,concept_id);

-- keep only the latest obs (highest obs_id) of each concept in an encounter, so each update below matches one row
DROP TEMPORARY TABLE IF EXISTS temp_obs_latest;
create temporary table temp_obs_latest (obs_id int primary key)
select max(obs_id) as obs_id from temp_obs group by encounter_id, concept_id;

delete o from temp_obs o
left outer join temp_obs_latest l on l.obs_id = o.obs_id
where l.obs_id is null;
   
-- weight   
UPDATE temp_vitals t
inner join temp_obs o ON t.encounter_id = o.encounter_id
        AND o.concept_id =@weight
SET weight = o.value_numeric;

-- height   
UPDATE temp_vitals t
inner join temp_obs o ON t.encounter_id = o.encounter_id
        AND o.concept_id = @height
SET height = o.value_numeric;

-- temp   
UPDATE temp_vitals t
inner join temp_obs o ON t.encounter_id = o.encounter_id
        AND o.concept_id = @temp
SET temperature = o.value_numeric;

-- hr   
UPDATE temp_vitals t
inner join temp_obs o ON t.encounter_id = o.encounter_id
        AND o.concept_id = @hr
SET heart_rate = o.value_numeric;

-- respiratory_rate   
UPDATE temp_vitals t
inner join temp_obs o ON t.encounter_id = o.encounter_id
        AND o.concept_id = @rr
SET respiratory_rate = o.value_numeric;

-- bp_systolic   
UPDATE temp_vitals t
inner join temp_obs o ON t.encounter_id = o.encounter_id
        AND o.concept_id = @bps 
SET bp_systolic = o.value_numeric;

-- bp_diastolic   
UPDATE temp_vitals t
inner join temp_obs o ON t.encounter_id = o.encounter_id
        AND o.concept_id = @bpd
SET bp_diastolic = o.value_numeric;

-- o2_saturation   
UPDATE temp_vitals t
inner join temp_obs o ON t.encounter_id = o.encounter_id
        AND o.concept_id = @o2
SET o2_saturation = o.value_numeric;

-- muac   
UPDATE temp_vitals t
inner join temp_obs o ON t.encounter_id = o.encounter_id
        AND o.concept_id = @muac
SET muac_mm = o.value_numeric;

-- fasting glucose
UPDATE temp_vitals t
inner join temp_obs o ON t.encounter_id = o.encounter_id
        AND o.concept_id = @random_glucose
SET random_glucose = o.value_numeric;

-- random glucose
UPDATE temp_vitals t
inner join temp_obs o ON t.encounter_id = o.encounter_id
        AND o.concept_id = @fasting_glucose
SET fasting_glucose = o.value_numeric;


-- chief_complaint   
UPDATE temp_vitals t
inner join temp_obs o ON t.encounter_id = o.encounter_id
        AND o.concept_id = @cc 
SET chief_complaint = o.value_text;

-- The indexes are calculated using the ecnounter_date, per patient (they were per emr_id: rows without one were each numbered 1)
-- index = 1 + the number of the patient's rows that come before it in that order (all_vitals_id breaks ties),
-- counted against a copy (a temporary table can't be opened twice in one statement)
DROP TEMPORARY TABLE IF EXISTS temp_vitals_index_order;
CREATE TEMPORARY TABLE temp_vitals_index_order (index (patient_id, encounter_datetime, date_entered, all_vitals_id))
SELECT patient_id, encounter_datetime, date_entered, all_vitals_id FROM temp_vitals;

### index ascending
update temp_vitals t
set t.index_asc =
    (select count(*) from temp_vitals_index_order c
     where c.patient_id = t.patient_id
       and (c.encounter_datetime < t.encounter_datetime
            or (c.encounter_datetime = t.encounter_datetime
                and (c.date_entered < t.date_entered
                     or (c.date_entered = t.date_entered and c.all_vitals_id < t.all_vitals_id))))) + 1;

### index descending
update temp_vitals t
set t.index_desc =
    (select count(*) from temp_vitals_index_order c
     where c.patient_id = t.patient_id
       and (c.encounter_datetime > t.encounter_datetime
            or (c.encounter_datetime = t.encounter_datetime
                and (c.date_entered > t.date_entered
                     or (c.date_entered = t.date_entered and c.all_vitals_id > t.all_vitals_id))))) + 1;
 
select 
	all_vitals_id,
	concat(@partition,'-',patient_id) patient_id,
	emr_id ,
	concat(@partition,'-',encounter_id) encounter_id,
	concat(@partition,'-',visit_id) visit_id,
	encounter_location,
	encounter_datetime,
	provider,
	date_entered,
	user_entered,
	height,
	weight,
	temperature,
	heart_rate,
	respiratory_rate,
	bp_systolic,
	bp_diastolic,
	o2_saturation,
	muac_mm,
	random_glucose,
	fasting_glucose,
	chief_complaint,
	index_asc,
	index_desc
from temp_vitals;
