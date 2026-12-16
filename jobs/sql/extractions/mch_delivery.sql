set @partition = '${partitionNum}';
SET @mch_delivery_enc_type = (SELECT encounter_type_id FROM encounter_type et WHERE uuid='00e5ebb2-90ec-11e8-9eb6-529269fb1459');
set @pregnancyProgramId = program('Pregnancy');

DROP TEMPORARY TABLE IF EXISTS mch_delivery_form;
CREATE TEMPORARY TABLE mch_delivery_form
(
encounter_id                    int,           
patient_id                      int,           
emr_id                          varchar(30),   
visit_id                        int,            
pregnancy_program_id            int,           
datetime_entered                datetime,       
creator                         int,           
user_entered                    text,          
provider                        varchar(255),  
encounter_location              varchar(255),  
encounter_datetime              datetime,      
estimated_delivery_date         date,           
birth_weight                    float,         
estimated_blood_loss            float,         
perineal_tear                   varchar(50),   
GBV_victim                      boolean,       
chorioamnionitis                boolean,       
severe_preeclampsia             boolean,       
eclampsia                       boolean,       
prolonged_labor                 boolean,       
acute_pulmonary_edema           boolean,       
puerperal_sepsis                boolean,       
herpes_simplex                  boolean,       
syphilis                        boolean,       
other_STI                       boolean,       
other                           boolean,       
other_free_response             varchar(100),  
postpartum_hemorrhage           boolean,       
blood_loss                      varchar(10),   
placental_abnormality           boolean,       
malpresentation_fetus           boolean,       
cephalopelvic_disproportion     boolean,       
lbw_1000_1249                   boolean,       
lbw_1250_1499                   boolean,       
lbw_1500_1749                   boolean,       
lbw_1750_1999                   boolean,       
lbw_2000_2499                   boolean,       
extreme_premature_less_28       boolean,       
very_premature_28_32            boolean,       
moderate_prematurity_33_36      boolean,       
respiratory_distress            boolean,       
birth_asphyxia                  boolean,       
fetal_distress                  boolean,       
intrauterine_fetal_demise       boolean,       
intrauterine_growth_retardation boolean,       
congenital_malformation         boolean,       
premature_rupture_membranes     boolean,       
meconium_aspiration             boolean,       
exit_date                       date,          
clinical_note                   varchar(500),  
primary_diagnosis               varchar(1000), 
confirmed_diagnoses             varchar(1000), 
counselled_HIV_testing          varchar(100),  
admission_date                  date,          
gravida                         int,           
parity                          int,           
labor_start_datetime            datetime,      
presentation_position           varchar(100),  
presentation_other              varchar(250),  
delivery_datetime               datetime,      
gestational_age                 float,         
delivery_type                   varchar(100),  
delivery_outcome                varchar(100),  
partograph                      varchar(3),    
uterotonic                      varchar(50),   
newborn_sex                     varchar(10),   
apgar_score_onemin              float,         
apgar_score_5min                float,         
apgar_score_10min               float,         
breastfeeding                   varchar(3),    
pac_type                        varchar(1000),  
fp_counselling                  varchar(10),   
family_planning                 varchar(10),   
maternal_outcome_date           date,          
maternal_disposition            varchar(100),  
hcw_delivery                    varchar(100),  
hcw_type                        varchar(100),  
index_asc                       int,           
index_desc                      int            
);

DROP TEMPORARY TABLE IF EXISTS temp_encounter;
CREATE TEMPORARY TABLE temp_encounter
SELECT patient_id,encounter_id, visit_id, encounter_type ,encounter_datetime, date_created, creator
FROM encounter e 
WHERE e.encounter_type = @mch_delivery_enc_type
AND e.voided = 0;

create index temp_encounter_ci1 on temp_encounter(encounter_id);

DROP TEMPORARY TABLE if exists temp_obs;
CREATE TEMPORARY TABLE temp_obs
select o.obs_id, o.voided, o.obs_group_id, o.encounter_id, o.person_id, o.concept_id, o.value_coded, o.value_numeric, o.value_text, o.value_datetime, o.value_drug, o.comments, o.date_created, o.obs_datetime
from obs o inner join temp_encounter t on o.encounter_id = t.encounter_id
where o.voided = 0;

create index temp_obs_ci3 on temp_obs(encounter_id, concept_id,value_coded);

set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
INSERT INTO mch_delivery_form(patient_id, encounter_id, encounter_datetime, visit_id, datetime_entered, creator)
SELECT e.patient_id, e.encounter_id, encounter_datetime, visit_id, date_created, creator
FROM temp_encounter e;
create index mch_delivery_form_ei on mch_delivery_form(encounter_id);

-- the patients' identifiers read once (P6), then each patient's preferred, then latest, as patient_identifier() picks it
set @primary_emr_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = @primary_emr_uuid);
DROP TEMPORARY TABLE IF EXISTS temp_patient_identifiers;
CREATE TEMPORARY TABLE temp_patient_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
SELECT i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
FROM patient_identifier i
WHERE i.voided = 0
AND i.identifier_type = @primary_emr_id_type
AND i.patient_id IN (SELECT patient_id FROM temp_encounter);

UPDATE mch_delivery_form t
SET t.emr_id = (SELECT i.identifier FROM temp_patient_identifiers i WHERE i.patient_id = t.patient_id
              ORDER BY i.preferred DESC, i.date_created DESC, i.patient_identifier_id DESC LIMIT 1);

UPDATE mch_delivery_form t
INNER JOIN encounter e ON e.encounter_id = t.encounter_id
INNER JOIN location l ON l.location_id = e.location_id
SET t.encounter_location = l.name;

-- the encounters' provider names read once (P6), then the first provider's first name, as provider() picks it
DROP TEMPORARY TABLE IF EXISTS temp_provider_names;
CREATE TEMPORARY TABLE temp_provider_names (index (encounter_id, encounter_provider_id, person_name_id))
SELECT ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, pn.given_name, pn.family_name
FROM temp_encounter t
INNER JOIN encounter_provider ep ON ep.encounter_id = t.encounter_id AND ep.voided = 0
INNER JOIN provider pv ON pv.provider_id = ep.provider_id
INNER JOIN person_name pn ON pn.person_id = pv.person_id AND pn.voided = 0;

UPDATE mch_delivery_form t
SET t.provider = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_provider_names n WHERE n.encounter_id = t.encounter_id
                  ORDER BY n.encounter_provider_id, n.person_name_id LIMIT 1);

-- the patients' enrollments read once (P6), then the latest enrolled on or before the encounter date and not completed
-- before it, as patient_program_id_from_encounter() picks it
DROP TEMPORARY TABLE IF EXISTS temp_patient_programs;
CREATE TEMPORARY TABLE temp_patient_programs (index (patient_id, date_enrolled, patient_program_id))
SELECT pp.patient_id, pp.patient_program_id, pp.date_enrolled, pp.date_completed
FROM patient_program pp
WHERE pp.program_id = @pregnancyProgramId
AND pp.patient_id IN (SELECT patient_id FROM temp_encounter);

UPDATE mch_delivery_form t
SET t.pregnancy_program_id = (SELECT pp.patient_program_id FROM temp_patient_programs pp WHERE pp.patient_id = t.patient_id
                        AND date(pp.date_enrolled) <= date(t.encounter_datetime)
                        AND (date(pp.date_completed) >= date(t.encounter_datetime) OR pp.date_completed IS NULL)
                        ORDER BY pp.date_enrolled DESC, pp.patient_program_id DESC LIMIT 1);

-- the users' names read once (P6), then each user's preferred, then latest, as person_name_of_user() picks it
DROP TEMPORARY TABLE IF EXISTS temp_user_names;
CREATE TEMPORARY TABLE temp_user_names (index (user_id, preferred, date_created, person_name_id))
SELECT u.user_id, pn.preferred, pn.date_created, pn.person_name_id, pn.given_name, pn.family_name
FROM users u
INNER JOIN person_name pn ON pn.person_id = u.person_id AND pn.voided = 0
WHERE u.user_id IN (SELECT creator FROM temp_encounter);

UPDATE mch_delivery_form t
SET t.user_entered = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_user_names n WHERE n.user_id = t.creator
                    ORDER BY n.preferred DESC, n.date_created DESC, n.person_name_id DESC LIMIT 1);


-- Diagnosis Attributes
set @pih_1053 = concept_from_mapping('PIH','1053');
set @pih_11067 = concept_from_mapping('PIH','11067');
set @pih_11381 = concept_from_mapping('PIH','11381');
set @pih_11663 = concept_from_mapping('PIH','11663');
set @pih_12240 = concept_from_mapping('PIH','12240');
set @pih_12241 = concept_from_mapping('PIH','12241');
set @pih_12369 = concept_from_mapping('PIH','12369');
set @pih_12555 = concept_from_mapping('PIH','12555');
set @pih_13047 = concept_from_mapping('PIH','13047');
set @pih_13055 = concept_from_mapping('PIH','13055');
set @pih_13561 = concept_from_mapping('PIH','13561');
set @pih_13564 = concept_from_mapping('PIH','13564');
set @pih_1364 = concept_from_mapping('PIH','1364');
set @pih_13964 = concept_from_mapping('PIH','13964');
set @pih_14372 = concept_from_mapping('PIH','14372');
set @pih_14373 = concept_from_mapping('PIH','14373');
set @pih_14377 = concept_from_mapping('PIH','14377');
set @pih_14390 = concept_from_mapping('PIH','14390');
set @pih_14411 = concept_from_mapping('PIH','14411');
set @pih_14414 = concept_from_mapping('PIH','14414');
set @pih_14417 = concept_from_mapping('PIH','14417');
set @pih_14419 = concept_from_mapping('PIH','14419');
set @pih_14785 = concept_from_mapping('PIH','14785');
set @pih_3800 = concept_from_mapping('PIH','3800');
set @pih_5599 = concept_from_mapping('PIH','5599');
set @pih_5622 = concept_from_mapping('PIH','5622');
set @pih_5624 = concept_from_mapping('PIH','5624');
set @pih_6592 = concept_from_mapping('PIH','6592');
set @pih_6644 = concept_from_mapping('PIH','6644');
set @pih_8620 = concept_from_mapping('PIH','8620');
set @pih_diagnosis = concept_from_mapping('PIH','DIAGNOSIS');

UPDATE mch_delivery_form SET birth_weight=obs_value_numeric_from_temp_using_concept_id(encounter_id,@pih_11067);
UPDATE mch_delivery_form SET perineal_tear=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_12369,'en');
UPDATE mch_delivery_form SET apgar_score_onemin=obs_value_numeric_from_temp_using_concept_id(encounter_id,@pih_14419);
UPDATE mch_delivery_form SET apgar_score_10min=obs_value_numeric_from_temp_using_concept_id(encounter_id,@pih_14785);
UPDATE mch_delivery_form SET apgar_score_5min=obs_value_numeric_from_temp_using_concept_id(encounter_id,@pih_14417);


-- Findings Mother
UPDATE mch_delivery_form SET GBV_victim=answer_exists_in_encounter_temp(encounter_id,'PIH','3064','PIH','11550');
UPDATE mch_delivery_form SET chorioamnionitis=answer_exists_in_encounter_temp(encounter_id,'PIH','3064','PIH','11818');
UPDATE mch_delivery_form SET severe_preeclampsia=answer_exists_in_encounter_temp(encounter_id,'PIH','3064','PIH','9344');
UPDATE mch_delivery_form SET eclampsia=answer_exists_in_encounter_temp(encounter_id,'PIH','3064','PIH','7696');
UPDATE mch_delivery_form SET prolonged_labor=answer_exists_in_encounter_temp(encounter_id,'PIH','3064','PIH','8417');
UPDATE mch_delivery_form SET acute_pulmonary_edema=answer_exists_in_encounter_temp(encounter_id,'PIH','3064','PIH','11819');
UPDATE mch_delivery_form SET puerperal_sepsis=answer_exists_in_encounter_temp(encounter_id,'PIH','3064','PIH','130');
UPDATE mch_delivery_form SET herpes_simplex=answer_exists_in_encounter_temp(encounter_id,'PIH','3064','PIH','3728');
UPDATE mch_delivery_form SET syphilis=answer_exists_in_encounter_temp(encounter_id,'PIH','3064','PIH','223');
UPDATE mch_delivery_form SET other_STI=answer_exists_in_encounter_temp(encounter_id,'PIH','3064','PIH','174');
UPDATE mch_delivery_form SET other=answer_exists_in_encounter_temp(encounter_id,'PIH','6644','PIH','5622');
UPDATE mch_delivery_form SET other_free_response=obs_comments_from_temp_using_concept_id(encounter_id,@pih_6644,@pih_5622);
UPDATE mch_delivery_form SET postpartum_hemorrhage=answer_exists_in_encounter_temp(encounter_id,'PIH','3064','PIH','49');
UPDATE mch_delivery_form SET blood_loss=obs_value_numeric_from_temp_using_concept_id(encounter_id,@pih_12555);

-- Baby Findings
UPDATE mch_delivery_form SET placental_abnormality=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','8395');
UPDATE mch_delivery_form SET malpresentation_fetus=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','11688');
UPDATE mch_delivery_form SET cephalopelvic_disproportion=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','8030');
UPDATE mch_delivery_form SET lbw_1000_1249=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','9436');
UPDATE mch_delivery_form SET lbw_1250_1499=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','9477');
UPDATE mch_delivery_form SET lbw_1500_1749=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','9478');
UPDATE mch_delivery_form SET lbw_1750_1999=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','9443');
UPDATE mch_delivery_form SET lbw_2000_2499=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','9415');
UPDATE mch_delivery_form SET extreme_premature_less_28=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','9414');
UPDATE mch_delivery_form SET very_premature_28_32=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','11789');
UPDATE mch_delivery_form SET moderate_prematurity_33_36=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','11790');
UPDATE mch_delivery_form SET respiratory_distress=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','11726');
UPDATE mch_delivery_form SET birth_asphyxia=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','7557');
UPDATE mch_delivery_form SET fetal_distress=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','7567');
UPDATE mch_delivery_form SET intrauterine_fetal_demise=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','7991');
UPDATE mch_delivery_form SET intrauterine_growth_retardation=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','9465');
UPDATE mch_delivery_form SET congenital_malformation=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','10135');
UPDATE mch_delivery_form SET premature_rupture_membranes=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','7227');
UPDATE mch_delivery_form SET meconium_aspiration=answer_exists_in_encounter_temp(encounter_id,'PIH','12564','PIH','9411');
UPDATE mch_delivery_form SET exit_date=obs_value_datetime_from_temp_using_concept_id(encounter_id,@pih_3800);



-- each diagnosis obs group's coded diagnosis, grouped once (P6); group members share their encounter, so temp_obs holds them
set @dx_order = concept_from_mapping('PIH','7537');
set @dx_order_primary = concept_from_mapping('PIH','7534');
set @dx_certainty = concept_from_mapping('PIH','1379');
set @dx_certainty_confirmed = concept_from_mapping('PIH','1345');
drop temporary table if exists temp_dx_group;
create temporary table temp_dx_group (obs_group_id int primary key, diagnosis text)
select obs_group_id,
       group_concat(distinct concept_name(value_coded,'en') order by concept_name(value_coded,'en') separator ' | ') as diagnosis
from temp_obs
where concept_id = @pih_diagnosis
and obs_group_id is not null
group by obs_group_id;

update mch_delivery_form e
inner join
	(select o.encounter_id, group_concat(distinct g.diagnosis order by g.diagnosis separator ' | ') as diagnoses
	from temp_obs o
	inner join temp_dx_group g on g.obs_group_id = o.obs_group_id
	where o.concept_id = @dx_order
	and o.value_coded = @dx_order_primary
	group by o.encounter_id) d on d.encounter_id = e.encounter_id
set e.primary_diagnosis = d.diagnoses;

update mch_delivery_form e
inner join
	(select o.encounter_id, group_concat(distinct g.diagnosis order by g.diagnosis separator ' | ') as diagnoses
	from temp_obs o
	inner join temp_dx_group g on g.obs_group_id = o.obs_group_id
	where o.concept_id = @dx_certainty
	and o.value_coded = @dx_certainty_confirmed
	group by o.encounter_id) d on d.encounter_id = e.encounter_id
set e.confirmed_diagnoses = d.diagnoses;


UPDATE mch_delivery_form SET clinical_note=obs_value_text_from_temp_using_concept_id(encounter_id,@pih_1364);
UPDATE mch_delivery_form SET counselled_HIV_testing=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_11381,'en');

UPDATE mch_delivery_form SET admission_date=obs_value_datetime_from_temp_using_concept_id(encounter_id,@pih_12240);
UPDATE mch_delivery_form SET gravida=obs_value_numeric_from_temp_using_concept_id(encounter_id,@pih_5624);
UPDATE mch_delivery_form SET parity=obs_value_numeric_from_temp_using_concept_id(encounter_id,@pih_1053);

UPDATE mch_delivery_form SET gestational_age=obs_value_numeric_from_temp_using_concept_id(encounter_id,@pih_14390);
UPDATE mch_delivery_form SET labor_start_datetime=obs_value_datetime_from_temp_using_concept_id(encounter_id,@pih_14377);
UPDATE mch_delivery_form SET presentation_position=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_13047,'en');
UPDATE mch_delivery_form SET presentation_other=obs_value_text_from_temp_using_concept_id(encounter_id,@pih_14414);

-- Delivery Attributes
UPDATE mch_delivery_form SET delivery_datetime=obs_value_datetime_from_temp_using_concept_id(encounter_id,@pih_5599);
UPDATE mch_delivery_form SET delivery_type=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_11663,'en');
UPDATE mch_delivery_form SET delivery_outcome=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_13561,'en');
UPDATE mch_delivery_form SET partograph=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_13964,'en');
UPDATE mch_delivery_form SET uterotonic=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_14373,'en');

-- New Born Condition Attributes
UPDATE mch_delivery_form SET newborn_sex=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_13055,'en');
UPDATE mch_delivery_form SET breastfeeding=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_14372,'en');

UPDATE mch_delivery_form SET fp_counselling=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_12241,'en');
UPDATE mch_delivery_form SET family_planning=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_13564,'en');

UPDATE mch_delivery_form SET maternal_outcome_date=obs_value_datetime_from_temp_using_concept_id(encounter_id,@pih_3800) ;
UPDATE mch_delivery_form SET maternal_disposition=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_8620,'en');

UPDATE mch_delivery_form SET hcw_delivery=obs_value_text_from_temp_using_concept_id(encounter_id,@pih_6592);
UPDATE mch_delivery_form SET hcw_type=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pih_14411,'en');

-- one row per encounter: an encounter with several PAC types lists them all, as the other coded answers do
set @pac_type = concept_from_mapping('PIH','14376');
UPDATE mch_delivery_form SET pac_type=obs_value_coded_list_from_temp_using_concept_id(encounter_id,@pac_type,'en');

SELECT 
concat(@partition,"-",patient_id)  as patient_id,
emr_id,
concat(@partition,"-",t.encounter_id)  as encounter_id,
concat(@partition,"-",t.visit_id)  as visit_id,
concat(@partition,"-",pregnancy_program_id)  as pregnancy_program_id,
datetime_entered,
user_entered,
provider,
encounter_location,
encounter_datetime,
estimated_delivery_date, -- NULL 
birth_weight,
estimated_blood_loss,
perineal_tear,
GBV_victim,
chorioamnionitis,
severe_preeclampsia,
eclampsia,
prolonged_labor,
acute_pulmonary_edema,
puerperal_sepsis,
herpes_simplex,
syphilis,
other_STI,
other,
other_free_response,
postpartum_hemorrhage,
blood_loss,
placental_abnormality,
malpresentation_fetus,
cephalopelvic_disproportion,
lbw_1000_1249,
lbw_1250_1499,
lbw_1500_1749,
lbw_1750_1999,
lbw_2000_2499,
extreme_premature_less_28,
very_premature_28_32,
moderate_prematurity_33_36,
respiratory_distress,
birth_asphyxia,
fetal_distress,
intrauterine_fetal_demise,
intrauterine_growth_retardation,
congenital_malformation,
premature_rupture_membranes,
meconium_aspiration,
exit_date,
clinical_note,
primary_diagnosis,
confirmed_diagnoses,
counselled_HIV_testing,
admission_date,
gravida,
parity,
labor_start_datetime,
presentation_position,
presentation_other,
delivery_datetime,
gestational_age,
delivery_type,
delivery_outcome,
partograph,
uterotonic,
newborn_sex,
apgar_score_onemin,
apgar_score_5min,
apgar_score_10min,
breastfeeding,
pac_type,
fp_counselling,
family_planning,
maternal_outcome_date,
maternal_disposition,
hcw_delivery,
hcw_type,
index_asc,
index_desc
FROM mch_delivery_form t;
