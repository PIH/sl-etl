set @partition = '${partitionNum}';
SET sql_safe_updates = 0;
SET @locale = GLOBAL_PROPERTY_VALUE('default_locale', 'en');

DROP TEMPORARY TABLE IF EXISTS temp_mentalhealth_program;

SET SESSION group_concat_max_len = 100000;

set @program_id = program('Mental Health');
set @latest_diagnosis = concept_from_mapping('PIH', 'Mental health diagnosis');
set @encounter_type = encounter_type('Mental Health Consult');
set @zlds_score = concept_from_mapping('CIEL', '163225');
set @whodas_score = concept_from_mapping('CIEL', '163226');
set @seizures = concept_from_mapping('PIH', 'Number of seizures in the past month');
set @medication = concept_from_mapping('PIH', 'Mental health medication');
set @return_visit_date = concept_from_mapping('PIH', 'RETURN VISIT DATE');


create temporary table temp_mentalhealth_program
(
patient_id int,
patient_program_id int,
prog_location_id int,
emr_id varchar(255),
gender varchar(50),
age double,
assigned_chw text,
date_enrolled date,
date_completed date,
number_of_days_in_care double,
program_status_outcome varchar(255),
encounter_id int,
encounter_datetime datetime,
latest_diagnosis_encounter_id int,
latest_diagnosis text,
latest_seizure_number double,
latest_seizure_date date,
previous_seizure_number double,
previous_seizure_date date,
baseline_seizure_number double,
baseline_seizure_date date,
latest_medication_given text,
latest_medication_date date,
last_visit_date date,
next_scheduled_visit_date date,
patient_came_within_14_days_appt boolean,
three_months_since_latest_return_date boolean,
six_months_since_latest_return_date boolean,
index_asc int,
index_desc int
);

set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
insert into temp_mentalhealth_program (patient_id, patient_program_id, prog_location_id, gender, date_enrolled, date_completed, number_of_days_in_care, program_status_outcome)
select pp.patient_id,
	   pp.patient_program_id,
       pp.location_id,
       p.gender,
	   date(pp.date_enrolled),
       date(pp.date_completed),
       If(pp.date_completed is null, datediff(now(), pp.date_enrolled), datediff(pp.date_completed, pp.date_enrolled)),
       concept_name(pp.outcome_concept_id, @locale)
       from patient_program pp
       left join person p on p.person_id = pp.patient_id and p.voided = 0
       where pp.program_id = @program_id and pp.voided = 0
     ;

create index temp_mentalhealth_program_pi on temp_mentalhealth_program(patient_id);

-- emr_id: the patients' identifiers of the type read once (P6), then the preferred, then latest, as patient_identifier() picks it
drop temporary table if exists temp_mh_program_identifiers;
create temporary table temp_mh_program_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
select i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
from patient_identifier i
inner join patient_identifier_type pit on pit.patient_identifier_type_id = i.identifier_type
inner join (select distinct patient_id from temp_mentalhealth_program) t on t.patient_id = i.patient_id
where (pit.name = @primary_emr_uuid or pit.uuid = @primary_emr_uuid)
and i.voided = 0;

update temp_mentalhealth_program t
set emr_id = (select i.identifier from temp_mh_program_identifiers i where i.patient_id = t.patient_id
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

-- exclude test patients
set @test_patient_attr = (select person_attribute_type_id from person_attribute_type where name = "Test Patient");
delete from temp_mentalhealth_program where
patient_id IN (SELECT person_id FROM person_attribute WHERE value = 'true' AND person_attribute_type_id = @test_patient_attr
                         AND voided = 0)
;

-- age
update temp_mentalhealth_program tmhp
left join person p on person_id = patient_id and p.voided = 0
set tmhp.age = CAST(CONCAT(timestampdiff(YEAR, p.birthdate, NOW()), '.', MOD(timestampdiff(MONTH, p.birthdate, NOW()), 12) ) as CHAR);

-- relationship
set @chw_relationship = relation_type('Community Health Worker');
update temp_mentalhealth_program tmhp
inner join (select patient_program_id, patient_id, GROUP_CONCAT(' ',CONCAT(pn.given_name,' ',pn.family_name) order by r.relationship_id, pn.person_name_id) chw  from patient_program join relationship r on person_b = patient_id and program_id = @program_id
and r.voided = 0 and relationship = @chw_relationship join person_name pn on person_a = pn.person_id and pn.voided = 0 group by patient_program_id, patient_id) relationship
on relationship.patient_id = tmhp.patient_id and tmhp.patient_program_id = relationship.patient_program_id
set tmhp.assigned_chw = relationship.chw;

-- latest diagnosis
-- The approach below in finding the latest diagnosis is to:
-- create a temp table with all of the encounters in the correct date range for each patient-program 
-- duplicate that table (because MYSQL doesn't allow for a temp table to be opened twice in a query)
-- index that table and use that to join back into the main temp table in this query

drop temporary table if exists temp_obs;
CREATE TEMPORARY TABLE temp_obs
(	temp_id int(11) AUTO_INCREMENT,
	patient_program_id int(11),
	patient_id int(11),
	encounter_id int(11),
	encounter_datetime datetime,
	value_coded int(11),
	PRIMARY KEY (temp_id) );

insert into  temp_obs (patient_program_id, patient_id,encounter_id,encounter_datetime,value_coded)
SELECT 	t.patient_program_id,
		t.patient_id,
		e.encounter_id,
		e.encounter_datetime,
		o.value_coded 
from temp_mentalhealth_program t
inner join encounter e on e.patient_id = t.patient_id and e.encounter_type = @encounter_type and e.voided = 0
	and date(e.encounter_datetime) >= date(t.date_enrolled) and (date(e.encounter_datetime) <= date(t.date_completed) or t.date_completed is null)
inner join obs o on o.encounter_id  = e.encounter_id and o.voided = 0 
	and o.concept_id in (@latest_diagnosis) -- , @zlds_score,@whodas_score,@seizures,@medication)
order by t.patient_program_id, e.encounter_datetime, e.encounter_id, o.obs_id
;

drop temporary table if exists temp_obs_dup;
CREATE TEMPORARY TABLE temp_obs_dup
select * from temp_obs;

create index temp_obs_dup_ppi on temp_obs_dup (patient_program_id, encounter_datetime, temp_id);

drop temporary table if exists temp_obs_pick;
create temporary table temp_obs_pick (patient_program_id int, temp_id int, index (patient_program_id));
insert into temp_obs_pick (patient_program_id, temp_id)
select tmh.patient_program_id,
	(select temp_id from temp_obs_dup t2
	where t2.patient_program_id = tmh.patient_program_id
	order by t2.encounter_datetime desc, t2.temp_id desc limit 1)
from temp_mentalhealth_program tmh;

update temp_mentalhealth_program tmh
inner join temp_obs_pick p on p.patient_program_id = tmh.patient_program_id
inner join temp_obs t on t.temp_id = p.temp_id
set tmh.latest_diagnosis = concept_name(t.value_coded,@locale);

-- latest number of seizures (uses the same approach as latest diagnosis above)
drop temporary table if exists temp_obs;
CREATE TEMPORARY TABLE temp_obs
(	temp_id int(11) AUTO_INCREMENT,
	patient_program_id int(11),
	patient_id int(11),
	encounter_id int(11),
	encounter_datetime datetime,
	value_numeric double,
	PRIMARY KEY (temp_id) );

insert into  temp_obs (patient_program_id, patient_id,encounter_id,encounter_datetime,value_numeric)
SELECT 	t.patient_program_id,
		t.patient_id,
		e.encounter_id,
		e.encounter_datetime,
		o.value_numeric
from temp_mentalhealth_program t
inner join encounter e on e.patient_id = t.patient_id and e.encounter_type = @encounter_type and e.voided = 0
	and date(e.encounter_datetime) >= date(t.date_enrolled) and (date(e.encounter_datetime) <= date(t.date_completed) or t.date_completed is null)
inner join obs o on o.encounter_id  = e.encounter_id and o.voided = 0 
	and o.concept_id in (@seizures) 
order by t.patient_program_id, e.encounter_datetime, e.encounter_id, o.obs_id
;

drop temporary table if exists temp_obs_dup;
CREATE TEMPORARY TABLE temp_obs_dup
select * from temp_obs;

create index temp_obs_dup_ppi on temp_obs_dup (patient_program_id, encounter_datetime, temp_id);

drop temporary table if exists temp_obs_pick;
create temporary table temp_obs_pick (patient_program_id int, temp_id int, index (patient_program_id));
insert into temp_obs_pick (patient_program_id, temp_id)
select tmh.patient_program_id,
	(select temp_id from temp_obs_dup t2
	where t2.patient_program_id = tmh.patient_program_id
	order by t2.encounter_datetime desc, t2.temp_id desc limit 1)
from temp_mentalhealth_program tmh;

update temp_mentalhealth_program tmh
inner join temp_obs_pick p on p.patient_program_id = tmh.patient_program_id
inner join temp_obs t on t.temp_id = p.temp_id
set tmh.latest_seizure_number = t.value_numeric,
	tmh.latest_seizure_date = date(t.encounter_datetime);

-- previous number of seizures and date (uses the same temp table as the latest score)

drop temporary table if exists temp_obs_pick;
create temporary table temp_obs_pick (patient_program_id int, temp_id int, index (patient_program_id));
insert into temp_obs_pick (patient_program_id, temp_id)
select tmh.patient_program_id,
	(select temp_id from temp_obs_dup t2
	where t2.patient_program_id = tmh.patient_program_id
	order by t2.encounter_datetime desc, t2.temp_id desc limit 1,1)
from temp_mentalhealth_program tmh;

update temp_mentalhealth_program tmh
inner join temp_obs_pick p on p.patient_program_id = tmh.patient_program_id
inner join temp_obs t on t.temp_id = p.temp_id
set tmh.previous_seizure_number = t.value_numeric,
	tmh.previous_seizure_date =date(t.encounter_datetime);

-- baseline number of seizures and date (uses the same temp table as the latest score)

drop temporary table if exists temp_obs_pick;
create temporary table temp_obs_pick (patient_program_id int, temp_id int, index (patient_program_id));
insert into temp_obs_pick (patient_program_id, temp_id)
select tmh.patient_program_id,
	(select temp_id from temp_obs_dup t2
	where t2.patient_program_id = tmh.patient_program_id
	order by t2.encounter_datetime asc, t2.temp_id asc limit 1)
from temp_mentalhealth_program tmh;

update temp_mentalhealth_program tmh
inner join temp_obs_pick p on p.patient_program_id = tmh.patient_program_id
inner join temp_obs t on t.temp_id = p.temp_id
set tmh.baseline_seizure_number = t.value_numeric,
	tmh.baseline_seizure_date = date(t.encounter_datetime);

-- last Medication recorded (uses the same approach as latest diagnosis above)

drop temporary table if exists temp_obs;
CREATE TEMPORARY TABLE temp_obs
(	temp_id int(11) AUTO_INCREMENT,
	patient_program_id int(11),
	encounter_id int(11),
	encounter_datetime datetime,
	medications varchar(500),
	PRIMARY KEY (temp_id) );

insert into temp_obs (patient_program_id, encounter_id,encounter_datetime,medications)
SELECT 	t.patient_program_id,
		e.encounter_id,
		e.encounter_datetime,
		group_concat(concept_name(o.value_coded,@locale) order by o.obs_id)
from temp_mentalhealth_program t
inner join encounter e on e.patient_id = t.patient_id and e.encounter_type = @encounter_type and e.voided = 0
	and date(e.encounter_datetime) >= date(t.date_enrolled) and (date(e.encounter_datetime) <= date(t.date_completed) or t.date_completed is null)
inner join obs o on o.encounter_id  = e.encounter_id and o.voided = 0 
	and o.concept_id in (@medication) 
group by patient_program_id, encounter_id ,encounter_datetime 	
order by patient_program_id, encounter_datetime, encounter_id
;

drop temporary table if exists temp_obs_dup;
CREATE TEMPORARY TABLE temp_obs_dup
select * from temp_obs;

create index temp_obs_dup_ppi on temp_obs_dup (patient_program_id, encounter_datetime, temp_id);

drop temporary table if exists temp_obs_pick;
create temporary table temp_obs_pick (patient_program_id int, temp_id int, index (patient_program_id));
insert into temp_obs_pick (patient_program_id, temp_id)
select tmh.patient_program_id,
	(select temp_id from temp_obs_dup t2
	where t2.patient_program_id = tmh.patient_program_id
	order by t2.encounter_datetime desc, t2.temp_id desc limit 1)
from temp_mentalhealth_program tmh;

update temp_mentalhealth_program tmh
inner join temp_obs_pick p on p.patient_program_id = tmh.patient_program_id
inner join temp_obs t on t.temp_id = p.temp_id
set tmh.latest_medication_given = t.medications,
	tmh.latest_medication_date = date(t.encounter_datetime);

-- Last Visit Date  (uses the same temp table as the latest score)
drop temporary table if exists temp_obs;
CREATE TEMPORARY TABLE temp_obs
(	temp_id int(11) AUTO_INCREMENT,
	patient_program_id int(11),
	encounter_id int(11),
	encounter_datetime datetime,
	PRIMARY KEY (temp_id) );

insert into  temp_obs (patient_program_id, encounter_id,encounter_datetime)
SELECT 	t.patient_program_id,
		e.encounter_id,
		e.encounter_datetime
from temp_mentalhealth_program t
inner join encounter e on e.patient_id = t.patient_id and e.encounter_type = @encounter_type and e.voided = 0
	and date(e.encounter_datetime) >= date(t.date_enrolled) and (date(e.encounter_datetime) <= date(t.date_completed) or t.date_completed is null)
group by patient_program_id, encounter_id, encounter_datetime
order by patient_program_id, encounter_datetime, encounter_id
;

drop temporary table if exists temp_obs_dup;
CREATE TEMPORARY TABLE temp_obs_dup
select * from temp_obs;

create index temp_obs_dup_ppi on temp_obs_dup (patient_program_id, encounter_datetime, temp_id);

drop temporary table if exists temp_obs_pick;
create temporary table temp_obs_pick (patient_program_id int, temp_id int, index (patient_program_id));
insert into temp_obs_pick (patient_program_id, temp_id)
select tmh.patient_program_id,
	(select temp_id from temp_obs_dup t2
	where t2.patient_program_id = tmh.patient_program_id
	order by t2.encounter_datetime desc, t2.temp_id desc limit 1)
from temp_mentalhealth_program tmh;

update temp_mentalhealth_program tmh
inner join temp_obs_pick p on p.patient_program_id = tmh.patient_program_id
inner join temp_obs t on t.temp_id = p.temp_id
set tmh.last_visit_date = date(t.encounter_datetime);

-- Next Scheduled Visit Date  (uses the same temp table as the latest score)
drop temporary table if exists temp_obs;
CREATE TEMPORARY TABLE temp_obs
(	temp_id int(11) AUTO_INCREMENT,
	patient_program_id int(11),
	patient_id int(11),
	encounter_id int(11),
	encounter_datetime datetime,
	value_datetime datetime,
	PRIMARY KEY (temp_id) );

insert into  temp_obs (patient_program_id, patient_id,encounter_id,encounter_datetime,value_datetime)
SELECT 	t.patient_program_id,
		t.patient_id,
		e.encounter_id,
		e.encounter_datetime,
		o.value_datetime
from temp_mentalhealth_program t
inner join encounter e on e.patient_id = t.patient_id and e.encounter_type = @encounter_type and e.voided = 0
	and date(e.encounter_datetime) >= date(t.date_enrolled) and (date(e.encounter_datetime) <= date(t.date_completed) or t.date_completed is null)
inner join obs o on o.encounter_id  = e.encounter_id and o.voided = 0 
	and o.concept_id in (@return_visit_date) 
order by t.patient_program_id, e.encounter_datetime, e.encounter_id, o.obs_id
;

drop temporary table if exists temp_obs_dup;
CREATE TEMPORARY TABLE temp_obs_dup
select * from temp_obs;

create index temp_obs_dup_ppi on temp_obs_dup (patient_program_id, encounter_datetime, temp_id);

drop temporary table if exists temp_obs_pick;
create temporary table temp_obs_pick (patient_program_id int, temp_id int, index (patient_program_id));
insert into temp_obs_pick (patient_program_id, temp_id)
select tmh.patient_program_id,
	(select temp_id from temp_obs_dup t2
	where t2.patient_program_id = tmh.patient_program_id
	order by t2.encounter_datetime desc, t2.temp_id desc limit 1)
from temp_mentalhealth_program tmh;

update temp_mentalhealth_program tmh
inner join temp_obs_pick p on p.patient_program_id = tmh.patient_program_id
inner join temp_obs t on t.temp_id = p.temp_id
set tmh.next_scheduled_visit_date = date(t.value_datetime),
    tmh.patient_came_within_14_days_appt = IF(datediff(now(), tmh.last_visit_date) <= 14, 1, null),
    tmh.three_months_since_latest_return_date = IF(datediff(now(), tmh.last_visit_date) <= 91.2501, null, 1),
	tmh.six_months_since_latest_return_date = IF(datediff(now(), tmh.last_visit_date) <= 182.5, null, 1);
        
select 
concat(@partition,"-",patient_program_id)  as mh_program_id,
concat(@partition,"-",patient_id)  as patient_id,
emr_id,
gender,
age,
assigned_chw,
date_enrolled,
date_completed,
number_of_days_in_care,
program_status_outcome,
latest_diagnosis,
latest_seizure_number,
latest_seizure_date,
previous_seizure_number,
previous_seizure_date,
baseline_seizure_number,
baseline_seizure_date,
latest_medication_given,
latest_medication_date,
last_visit_date,
next_scheduled_visit_date,
patient_came_within_14_days_appt,
three_months_since_latest_return_date,
six_months_since_latest_return_date,
index_asc,
index_desc
from temp_mentalhealth_program;
