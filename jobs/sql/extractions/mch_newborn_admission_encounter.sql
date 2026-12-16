set @partition = '${partitionNum}';

SELECT encounter_type_id INTO @newborn_admission FROM encounter_type et WHERE uuid = '093b6ffc-e55a-461a-85cc-c6acf7714a23';
SELECT encounter_role_id INTO @consulting_clinician FROM encounter_role where uuid = '4f10ad1a-ec49-48df-98c7-1391c6ac7f05';

drop temporary table if exists temp_na;
create temporary table temp_na
(
patient_id                  int,          
emr_id                      varchar(255), 
encounter_id                int,           
visit_id                    int,           
encounter_datetime          datetime,     
encounter_location          varchar(255), 
datetime_entered            datetime,     
user_entered                varchar(255), 
admitting_clinician         varchar(255), 
admitted_to                 varchar(255),  
admission_date              date,      
condition_at_admission      varchar(255), 
clinical_adverse_effects    boolean, 
outborn_mothers_name        varchar(255), 
outborn_mothers_age         int,          
outborn_mother_is_alive     varchar(255), 
outborn_number_of_newborns  varchar(255),  
outborn_delivery_type       varchar(255), 
outborn_delivery_location   varchar(255), 
outborn_method_of_transport varchar(255), 
maternal_complications      text,
weight                      double,        
muac                        double,        
length                      double,        
head_circumference          double,        
heart_rate                  double,        
bp_systolic                 double,        
bp_diastolic                double,        
respiratory_rate            double,        
o2_saturation               double,        
temperature                 double,        
hemoglobin                  double,       
rbg                         double,       
mrdt                        varchar(255), 
bilirubin                   double,       
umbilical_cord              varchar(255), 
eyes                        varchar(255), 
skin_color                  varchar(255), 
urination                   varchar(255), 
stool                       varchar(255), 
neurological                varchar(255), 
seizures                    varchar(255), 
feeding_method              varchar(255), 
treatment_air               varchar(255), 
disposition                 varchar(255), 
death_date                  datetime,     
index_asc                   int,
index_desc                  int    
);

insert into temp_na(patient_id, encounter_id, visit_id, encounter_datetime, datetime_entered, user_entered)
select patient_id, encounter_id, visit_id, encounter_datetime, date_created, creator
from encounter e
where e.voided = 0
AND encounter_type IN (@newborn_admission)
ORDER BY encounter_datetime desc;

create index temp_na_ei on temp_na (encounter_id);

UPDATE temp_na set user_entered = person_name_of_user(user_entered);
UPDATE temp_na SET admitting_clinician = provider(encounter_id);
set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
UPDATE temp_na  SET emr_id = patient_identifier(patient_id, @primary_emr_uuid);
UPDATE temp_na SET encounter_location=encounter_location_name(encounter_id);
UPDATE temp_na t SET admitting_clinician = provider_name_of_type(encounter_id, @consulting_clinician, 0);
UPDATE temp_na t SET admitted_to = encounter_location;
UPDATE temp_na t SET admission_date = encounter_datetime;

DROP TEMPORARY TABLE IF EXISTS temp_obs;
create temporary table temp_obs
select o.obs_id, o.voided, o.obs_group_id, o.encounter_id, o.person_id, o.concept_id, o.value_coded, o.value_numeric,
       o.value_text,o.value_datetime, o.comments, o.date_created, o.obs_datetime
from obs o
inner join temp_na t on t.encounter_id = o.encounter_id
where o.voided = 0;

create index temp_obs_encs_ei on temp_obs(encounter_id);
create index temp_obs_encs_eobs on temp_obs(encounter_id, obs_group_id);

set @pih_10564 = concept_from_mapping('PIH','10564');
set @pih_1120 = concept_from_mapping('PIH','1120');
set @pih_1129 = concept_from_mapping('PIH','1129');
set @pih_11318 = concept_from_mapping('PIH','11318');
set @pih_11464 = concept_from_mapping('PIH','11464');
set @pih_11663 = concept_from_mapping('PIH','11663');
set @pih_12329 = concept_from_mapping('PIH','12329');
set @pih_12891 = concept_from_mapping('PIH','12891');
set @pih_1290 = concept_from_mapping('PIH','1290');
set @pih_13228 = concept_from_mapping('PIH','13228');
set @pih_14399 = concept_from_mapping('PIH','14399');
set @pih_1463 = concept_from_mapping('PIH','1463');
set @pih_14691 = concept_from_mapping('PIH','14691');
set @pih_14891 = concept_from_mapping('PIH','14891');
set @pih_15138 = concept_from_mapping('PIH','15138');
set @pih_20260 = concept_from_mapping('PIH','20260');
set @pih_20362 = concept_from_mapping('PIH','20362');
set @pih_20363 = concept_from_mapping('PIH','20363');
set @pih_20542 = concept_from_mapping('PIH','20542');
set @pih_206 = concept_from_mapping('PIH','206');
set @pih_21 = concept_from_mapping('PIH','21');
set @pih_3467 = concept_from_mapping('PIH','3467');
set @pih_5085 = concept_from_mapping('PIH','5085');
set @pih_5086 = concept_from_mapping('PIH','5086');
set @pih_5087 = concept_from_mapping('PIH','5087');
set @pih_5088 = concept_from_mapping('PIH','5088');
set @pih_5089 = concept_from_mapping('PIH','5089');
set @pih_5090 = concept_from_mapping('PIH','5090');
set @pih_5092 = concept_from_mapping('PIH','5092');
set @pih_5242 = concept_from_mapping('PIH','5242');
set @pih_5314 = concept_from_mapping('PIH','5314');
set @pih_655 = concept_from_mapping('PIH','655');
set @pih_8620 = concept_from_mapping('PIH','8620');
set @pih_887 = concept_from_mapping('PIH','887');
set @pih_975 = concept_from_mapping('PIH','975');

UPDATE temp_na set condition_at_admission = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_1463,'en');
UPDATE temp_na set clinical_adverse_effects = value_coded_as_boolean(obs_id_from_temp_using_concept_id(encounter_id, @pih_14891,0));

UPDATE temp_na set outborn_mothers_name = obs_value_text_from_temp_using_concept_id(encounter_id, @pih_14691);
UPDATE temp_na set outborn_mothers_age = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_3467);
UPDATE temp_na set outborn_mother_is_alive = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_20363,'en');
UPDATE temp_na set outborn_number_of_newborns = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_20362,'en');
UPDATE temp_na set outborn_delivery_type = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_11663,'en');
UPDATE temp_na set outborn_delivery_location = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_20260,'en');
UPDATE temp_na set outborn_method_of_transport = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_975,'en');

UPDATE temp_na set maternal_complications = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_20542, @locale);

UPDATE temp_na set weight = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_5089);
UPDATE temp_na set muac = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_1290);
UPDATE temp_na set length = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_5090);
UPDATE temp_na set heart_rate = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_5087);
UPDATE temp_na set bp_systolic = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_5085);
UPDATE temp_na set bp_diastolic = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_5086);
UPDATE temp_na set respiratory_rate = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_5242);
UPDATE temp_na set o2_saturation = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_5092);
UPDATE temp_na set temperature = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_5088);
UPDATE temp_na set head_circumference = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_5314);

UPDATE temp_na set hemoglobin = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_21);
UPDATE temp_na set rbg = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_887);
UPDATE temp_na set mrdt = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_11464,'en');
UPDATE temp_na set bilirubin = obs_value_numeric_from_temp_using_concept_id(encounter_id, @pih_655);

UPDATE temp_na set umbilical_cord = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_15138,'en');
UPDATE temp_na set eyes = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_11318,'en');
UPDATE temp_na set skin_color = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_1120,'en');
UPDATE temp_na set urination = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_13228,'en');
UPDATE temp_na set stool = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_12329,'en');
UPDATE temp_na set neurological = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_1129,'en');
UPDATE temp_na set seizures = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_206,'en');

UPDATE temp_na set feeding_method = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_10564,'en');
UPDATE temp_na set treatment_air = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_12891,'en');
UPDATE temp_na set disposition = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pih_8620,'en');
UPDATE temp_na set death_date = obs_value_datetime_from_temp_using_concept_id(encounter_id, @pih_14399);

select 
  concat(@partition, '-', patient_id) as patient_id,
  emr_id,
  concat(@partition, '-', encounter_id) as encounter_id,
  concat(@partition, '-', visit_id) as visit_id,encounter_datetime,
  encounter_location,
  datetime_entered,
  user_entered,
  admitting_clinician as provider,
  admitted_to,
  admission_date,
  condition_at_admission,
  clinical_adverse_effects,
  outborn_mothers_name,
  outborn_mothers_age,
  outborn_mother_is_alive,
  outborn_number_of_newborns,
  outborn_delivery_type,
  outborn_delivery_location,
  outborn_method_of_transport,
  maternal_complications,
  weight,
  muac,
  length,
  head_circumference,
  heart_rate,
  bp_systolic,
  bp_diastolic,
  respiratory_rate,
  o2_saturation,
  temperature,
  hemoglobin,
  rbg,
  mrdt,
  bilirubin,
  umbilical_cord,
  eyes,
  skin_color,
  urination,
  stool,
  neurological,
  seizures,
  feeding_method,
  treatment_air,
  disposition,
  death_date,
  index_asc,
  index_desc
from temp_na;
