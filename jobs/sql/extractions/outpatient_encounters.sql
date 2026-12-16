
-- --------- outpatient table 
set @partition = '${partitionNum}';
set @identifier_type = (SELECT patient_identifier_type_id FROM patient_identifier_type pit WHERE uuid ='1a2acce0-7426-11e5-a837-0800200c9a66');
set @kgh_identifier_type = (SELECT patient_identifier_type_id FROM patient_identifier_type pit WHERE uuid ='c09a1d24-7162-11eb-8aa6-0242ac110002');
set @hiv_identifier_type = (SELECT patient_identifier_type_id FROM patient_identifier_type pit WHERE uuid ='139766e8-15f5-102d-96e4-000c29c2a5d7');
set @OutpatientInit = (SELECT encounter_type_id FROM encounter_type where uuid = '7d5853d4-67b7-4742-8492-fcf860690ed5');
set @OutpatientFollowup = (SELECT encounter_type_id FROM encounter_type where uuid = 'd8a038b5-90d2-43dc-b94b-8338b76674f3');


drop temporary table if exists outpatient_encs;
create temporary table outpatient_encs (
patient_id                 int,           
emr_id                     varchar(255),  
encounter_id               int,           
visit_id                   int,          
encounter_datetime         datetime,      
encounter_location         varchar(255),  
datetime_entered           datetime,      
user_entered               varchar(255),  
provider                   varchar(255),  
encounter_type             varchar(255),  
weight_loss                boolean,      
obesity                    boolean,      
jaundice                   boolean,      
depression                 boolean,      
rash                       boolean,      
pallor                     boolean,      
cardiac_murmur             boolean,      
tachycardia                boolean,      
splenomegaly               boolean,      
hepatomegaly               boolean,      
ascites                    boolean,      
abdominal_mass             boolean,      
abdominal_pain             boolean,      
seizure                    boolean,      
hemiplegia                 boolean,      
effusion_of_joint          boolean,      
oedema                     boolean,      
muscle_pain                boolean,      
hiv_counseling             boolean,      
family_planning_counseling boolean,      
disposition                varchar(255), 
disposition_comment        text,         
next_visit_date            date,
creator                    int
);

insert into outpatient_encs(patient_id, encounter_id, visit_id, encounter_datetime,
datetime_entered, creator, encounter_type, encounter_location)
select e.patient_id, e.encounter_id, e.visit_id, e.encounter_datetime, e.date_created, e.creator, et.name, l.name
from encounter e
left join encounter_type et on et.encounter_type_id = e.encounter_type
left join location l on l.location_id = e.location_id
where e.voided = 0
AND e.encounter_type IN (@OutpatientInit, @OutpatientFollowup)
ORDER BY e.encounter_datetime desc;

create index outpatient_encs_ei on outpatient_encs(encounter_id);

-- user entered: the creators' non-voided names, then the preferred, then latest, as person_name_of_user() picks it (P6)
drop temporary table if exists temp_outpatient_user_names;
create temporary table temp_outpatient_user_names (index (user_id, preferred, date_created, person_name_id))
select u.user_id, n.preferred, n.date_created, n.person_name_id, concat(n.given_name, ' ', n.family_name) as name
from users u
inner join (select distinct creator from outpatient_encs) c on c.creator = u.user_id
inner join person_name n on n.person_id = u.person_id and n.voided = 0;

UPDATE outpatient_encs t
set user_entered = (select n.name from temp_outpatient_user_names n where n.user_id = t.creator
	order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

-- provider: the encounters' providers' names, then the first encounter provider, as provider() picks it
drop temporary table if exists temp_outpatient_providers;
create temporary table temp_outpatient_providers (index (encounter_id, encounter_provider_id, person_name_id))
select ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as name
from encounter_provider ep
inner join outpatient_encs t on t.encounter_id = ep.encounter_id
inner join provider pv on pv.provider_id = ep.provider_id
inner join person_name pn on pn.person_id = pv.person_id and pn.voided = 0
where ep.voided = 0;

UPDATE outpatient_encs t
SET provider = (select p.name from temp_outpatient_providers p where p.encounter_id = t.encounter_id
	order by p.encounter_provider_id, p.person_name_id limit 1);

-- emr_id: the patients' identifiers of the type, then the preferred, then latest, as patient_identifier() picks it
set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
drop temporary table if exists temp_outpatient_ids;
create temporary table temp_outpatient_ids (index (patient_id, preferred, date_created, patient_identifier_id))
select i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
from patient_identifier i
inner join patient_identifier_type pit on pit.patient_identifier_type_id = i.identifier_type
inner join (select distinct patient_id from outpatient_encs) t on t.patient_id = i.patient_id
where (pit.name = @primary_emr_uuid or pit.uuid = @primary_emr_uuid)
and i.voided = 0;

UPDATE outpatient_encs t
SET emr_id = (select i.identifier from temp_outpatient_ids i where i.patient_id = t.patient_id
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

DROP TEMPORARY TABLE IF EXISTS temp_obs;
create temporary table temp_obs
select o.obs_id, o.voided ,o.obs_group_id , o.encounter_id, o.person_id, o.concept_id, o.value_coded, o.value_numeric,
o.value_text,o.value_datetime, o.comments, o.date_created, o.obs_datetime
from obs o
inner join outpatient_encs t on t.encounter_id = o.encounter_id
where o.voided = 0;

create index temp_obs_encs_ei on temp_obs(encounter_id);

set @weight_loss = concept_from_mapping('PIH','832');
set @obesity = concept_from_mapping('PIH','7507');
set @jaundice = concept_from_mapping('PIH','215');
set @depression = concept_from_mapping('PIH','DEPRESSION');
set @rash = concept_from_mapping('PIH','RASH');
set @pallor = concept_from_mapping('PIH','PALLOR');
set @cardiac_murmur = concept_from_mapping('PIH','562');
set @tachycardia = concept_from_mapping('PIH','TACHYCARDIA');
set @splenomegaly = concept_from_mapping('PIH','SPLENOMEGALY');
set @hepatomegaly = concept_from_mapping('PIH','HEPATOMEGALY');
set @ascites = concept_from_mapping('PIH','ASCITES');
set @abdominal_mass = concept_from_mapping('PIH','5103');
set @abdominal_pain = concept_from_mapping('PIH','151');
set @seizure = concept_from_mapping('PIH','SEIZURE');
set @hemiplegia = concept_from_mapping('PIH','11782');
set @effusion_of_joint = concept_from_mapping('PIH','8401');
set @oedema = concept_from_mapping('PIH','OEDEMA');
set @muscle_pain = concept_from_mapping('PIH','6034');
set @hiv_counseling = concept_from_mapping('PIH','11381');
set @disposition = concept_from_mapping('PIH','8620');
set @family_planning_counseling = concept_from_mapping('PIH','12241');
set @disposition_comment = concept_from_mapping('PIH','10578');
set @next_visit_date = concept_from_mapping('PIH','5096');
set @symptom = concept_from_mapping('PIH','11119');
set @neurologic_exam  = concept_from_mapping('PIH','1129');
set @general_exam  = concept_from_mapping('PIH','1119');
set @mh_exam  = concept_from_mapping('PIH','10470');
set @skin_exam  = concept_from_mapping('PIH','1120');
set @cardiac_exam  = concept_from_mapping('PIH','1124');
set @abdominal_exam  = concept_from_mapping('PIH','1125');
set @musculoskeletal_exam  = concept_from_mapping('PIH','1128');
set @yes = concept_from_mapping('PIH','1065');
set @no = concept_from_mapping('PIH','1066');

drop temporary table if exists temp_obs_collated;
create temporary table temp_obs_collated 
select encounter_id,
max(case when concept_id = @symptom and value_coded = @weight_loss then 1 end) "weight_loss",
max(case when concept_id = @general_exam and value_coded = @obesity then 1 end) "obesity",
max(case when concept_id = @general_exam and value_coded = @jaundice then 1 end) "jaundice",
max(case when concept_id = @mh_exam and value_coded = @depression then 1 end) "depression",
max(case when concept_id = @skin_exam and value_coded = @rash then 1 end) "rash",
max(case when concept_id = @skin_exam and value_coded = @pallor then 1 end) "pallor",
max(case when concept_id = @cardiac_exam and value_coded = @cardiac_murmur then 1 end) "cardiac_murmur",
max(case when concept_id = @cardiac_exam and value_coded = @tachycardia then 1 end) "tachycardia",
max(case when concept_id = @abdominal_exam and value_coded = @splenomegaly then 1 end) "splenomegaly",
max(case when concept_id = @abdominal_exam and value_coded = @hepatomegaly then 1 end) "hepatomegaly",
max(case when concept_id = @abdominal_exam and value_coded = @ascites then 1 end) "ascites",
max(case when concept_id = @abdominal_exam and value_coded = @abdominal_mass then 1 end) "abdominal_mass",
max(case when concept_id = @abdominal_exam and value_coded = @abdominal_pain then 1 end) "abdominal_pain",
max(case when concept_id = @neurologic_exam and value_coded = @seizure then 1 end) "seizure",
max(case when concept_id = @neurologic_exam and value_coded = @hemiplegia then 1 end) "hemiplegia",
max(case when concept_id = @musculoskeletal_exam and value_coded = @effusion_of_joint then 1 end) "effusion_of_joint",
max(case when concept_id = @musculoskeletal_exam and value_coded = @oedema then 1 end) "oedema",
max(case when concept_id = @musculoskeletal_exam and value_coded = @muscle_pain then 1 end) "muscle_pain",
max(case when concept_id = @hiv_counseling and value_coded = @yes then 1 
		 when concept_id = @hiv_counseling and value_coded = @no then 0 end) "hiv_counseling",
max(case when concept_id = @family_planning_counseling and value_coded = @yes then 1 
		 when concept_id = @family_planning_counseling and value_coded = @no then 0 end) "family_planning_counseling",
max(case when concept_id = @disposition_comment then value_text end) "disposition_comment",
max(case when concept_id = @disposition then concept_name(value_coded, @locale) end) "disposition",
max(case when concept_id = @next_visit_date then value_datetime end) "next_visit_date"
from temp_obs
group by encounter_id;

create index temp_obs_collated_ei on temp_obs_collated(encounter_id);

update outpatient_encs t
inner join temp_obs_collated o on o.encounter_id = t.encounter_id
set	t.weight_loss = o.weight_loss,
	t.obesity = o.obesity,
	t.jaundice = o.jaundice,
	t.depression = o.depression,
	t.rash = o.rash,
	t.pallor = o.pallor,
	t.cardiac_murmur = o.cardiac_murmur,
	t.tachycardia = o.tachycardia,
	t.splenomegaly = o.splenomegaly,
	t.hepatomegaly = o.hepatomegaly,
	t.ascites = o.ascites,
	t.abdominal_mass = o.abdominal_mass,
	t.abdominal_pain = o.abdominal_pain,
	t.seizure = o.seizure,
	t.hemiplegia = o.hemiplegia,
	t.effusion_of_joint = o.effusion_of_joint,
	t.oedema = o.oedema,
	t.muscle_pain = o.muscle_pain,
	t.hiv_counseling = o.hiv_counseling,
	t.family_planning_counseling = o.family_planning_counseling,
	t.disposition_comment = o.disposition_comment,
	t.disposition = o.disposition,
	t.next_visit_date = o.next_visit_date;

select 
concat(@partition,"-",patient_id) patient_id,       
emr_id, 
concat(@partition,"-",encounter_id) encounter_id,
concat(@partition,"-",visit_id) visit_id,
encounter_datetime,     
encounter_location, 
datetime_entered,    
user_entered,
provider, 
encounter_type,
weight_loss,
obesity,
jaundice,
depression,
rash,
pallor,
cardiac_murmur,
tachycardia,
splenomegaly,
hepatomegaly,
ascites,
abdominal_mass,
abdominal_pain,
seizure,
hemiplegia,
effusion_of_joint,
oedema,
muscle_pain,
hiv_counseling,
family_planning_counseling,
disposition, 
disposition_comment,
next_visit_date 
from outpatient_encs;
