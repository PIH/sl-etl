-- Note!  this script, which is for an etl, has a cloned script for an EMR export in config-pihsl

set @ncd_init = (SELECT encounter_type_id FROM encounter_type et WHERE uuid='ae06d311-1866-455b-8a64-126a9bd74171');
set @ncd_followup = (SELECT encounter_type_id FROM encounter_type et WHERE uuid='5cbfd6a2-92d9-4ad0-b526-9d29bfe1d10c');
set @NCDFollowupPart1 = (SELECT encounter_type_id FROM encounter_type where uuid = 'e02a8c32-4f14-4ff7-a4e9-2f087d9a1cf7'); 
set @NCDFollowupPart2 = (SELECT encounter_type_id FROM encounter_type where uuid = '6a3afa6f-8f78-44a9-80c9-3f4f3b6ad8f2'); 
set @NCDInitialPart1 = (SELECT encounter_type_id FROM encounter_type where uuid = '48c413c4-e7f6-491a-8431-900451fe8a32'); 
set @NCDInitialPart2 = (SELECT encounter_type_id FROM encounter_type where uuid = '43423212-6f70-4df8-a9f7-2aef88df1ee2'); 

set @ncd_program = (SELECT program_id FROM program p WHERE uuid='515796ec-bf3a-11e7-abc4-cec278b6b50a');
set @labResultEnc = (SELECT encounter_type_id FROM encounter_type WHERE uuid= '4d77916a-0620-11e5-a6c0-1697f925ec7b');
set @order_number = (SELECT concept_id FROM concept WHERE UUID = '393dec41-2fb5-428f-acfa-36ea85da6666'); 
set @result_date = (SELECT concept_id FROM concept WHERE UUID = '68d6bd27-37ff-4d7a-87a0-f5e0f9c8dcc0'); 
set @test_location_uuid = GLOBAL_PROPERTY_VALUE('labworkflowowa.locationOfLaboratory', 'Unknown Location'); -- test location may differ by implementation
set @test_location = (SELECT concept_id FROM concept WHERE UUID = @test_location_uuid);
set @test_status = (SELECT concept_id FROM concept WHERE UUID = '7e0cf626-dbe8-42aa-9b25-483b51350bf8'); 
set @collection_date_estimated = (SELECT concept_id FROM concept WHERE UUID = '87f506e3-4433-40ec-b16c-b3c65e402989'); 

SET @partition = '${partitionNum}';

DROP TEMPORARY TABLE IF EXISTS ncd_patient;
CREATE TEMPORARY TABLE ncd_patient (
patient_id                      int,           
emr_id                          varchar(50),  
hiv                             varchar(255), 
education_level                 varchar(255), 
read_and_write                  bit,          
referred_from                   text,         
sickle_cell_confirmatory_test   varchar(255), 
comorbidities                   varchar(255), 
diabetes                        boolean,      
all_conditions                  text,
hypertension                    boolean,      
heart_failure                   boolean,      
chronic_lung_disease            boolean,      
chronic_kidney_disease          boolean,      
liver_cirrhosis_hepb            boolean,      
palliative_care                 boolean,      
sickle_cell                     boolean,      
other_ncd                       boolean,      
diabetes_type                   varchar(100), 
hypertension_type               varchar(255),  
rheumatic_heart_disease         boolean,       
congenital_heart_disease        boolean,      
nyha_classification             varchar(255), 
lung_disease_type               varchar(255),  
ckd_stage                       varchar(255), 
sickle_cell_type                varchar(100), 
recent_program_id               int,          
next_appointment_date           date,         
dead                            boolean,       
date_of_death                   date,         
birthdate                       date,         
birthdate_estimated             boolean,      
current_age                     int,           
gender                          varchar(10),  
other_ncd_type                  text,         
most_recent_visit_date          date,         
first_ncd_visit_date            date,         
disposition                     varchar(255), 
ever_missed_school              boolean,      
cardiomyopathy                  boolean,      
most_recent_hba1c_value         int,          
most_recent_hba1c_date          date,         
most_recent_echocardiogram_date date,
date_enrolled                   date,
outcome_date                    date,
outcome                         varchar(255),
calculated_reporting_outcome    varchar(255)
);


DROP TEMPORARY TABLE IF EXISTS temp_encounter;
CREATE TEMPORARY TABLE temp_encounter (
patient_id int,
encounter_id int, 
encounter_type varchar(100) ,
encounter_datetime datetime, 
date_created date,
echocardiogram_obs_group_id int, 
echocardiogram_date	date
);

INSERT INTO temp_encounter
SELECT patient_id,encounter_id, encounter_type ,encounter_datetime, date_created, NULL AS echocardiogram_obs_group_id,
NULL AS echocardiogram_date
FROM encounter e 
WHERE e.encounter_type IN (@ncd_init, @ncd_followup,@NCDInitialPart1, @NCDInitialPart2, @NCDFollowupPart1, @NCDFollowupPart2)
AND e.voided = 0;


DROP TEMPORARY TABLE IF EXISTS recent_encounter;
CREATE TEMPORARY TABLE recent_encounter
SELECT max(encounter_datetime) encounter_datetime, patient_id
FROM temp_encounter
GROUP BY patient_id;

create index recent_encounter_pi on recent_encounter(patient_id);

DROP TEMPORARY TABLE IF EXISTS first_encounter;
CREATE TEMPORARY TABLE first_encounter
SELECT min(encounter_datetime) encounter_datetime, patient_id
FROM temp_encounter
GROUP BY patient_id;

create index first_encounter_pi on first_encounter(patient_id);

create index temp_encounter_ci1 on temp_encounter(encounter_id);
create index temp_encounter_eoi on temp_encounter(echocardiogram_obs_group_id);

set @missed_school = concept_from_mapping('PIH','5629');
set @dx = concept_from_mapping('PIH','3064');
set @cardiomyopathy = concept_from_mapping('PIH','5016');
DROP TEMPORARY TABLE if exists temp_obs;
CREATE TEMPORARY TABLE temp_obs
select o.obs_id, o.voided, o.obs_group_id, o.encounter_id, o.person_id, o.concept_id, o.value_coded, o.value_numeric, o.value_text, o.value_datetime, o.value_drug, o.comments, o.date_created, o.obs_datetime,
CASE WHEN concept_id=@missed_school THEN TRUE ELSE NULL END AS ever_missed_school,
CASE WHEN concept_id=@dx AND value_coded=@cardiomyopathy THEN TRUE ELSE NULL END AS cardiomyopathy
from obs o inner join temp_encounter t on o.encounter_id = t.encounter_id
where o.voided = 0;

create index temp_obs_ei on temp_obs(encounter_id);
create index temp_obs_c1 on temp_obs(obs_group_id, concept_id);
create index temp_obs_c2 on temp_obs(encounter_id, concept_id);
create index temp_obs_c3 on temp_obs(person_id, concept_id);
create index temp_obs_c4 on temp_obs(person_id, concept_id, value_coded);

UPDATE temp_encounter t
set echocardiogram_obs_group_id = obs_group_id_of_value_coded_from_temp(encounter_id,'PIH','8614','PIH','3763');

UPDATE temp_encounter t
SET echocardiogram_date= obs_from_group_id_value_datetime_from_temp(t.echocardiogram_obs_group_id,'PIH','12847');

DROP TEMPORARY TABLE IF EXISTS last_echocardiogram;
CREATE TEMPORARY TABLE last_echocardiogram
SELECT patient_id, max(echocardiogram_date) AS echocardiogram_date
FROM temp_encounter te
GROUP BY patient_id;

create index last_echocardiogram_pi on last_echocardiogram(patient_id);

DROP TEMPORARY TABLE if exists temp_mschool_card;
CREATE TEMPORARY TABLE temp_mschool_card
SELECT person_id, max(ever_missed_school) AS ever_missed_school, max(cardiomyopathy) AS cardiomyopathy
FROM temp_obs
GROUP BY person_id;

create index temp_mschool_card_pi on temp_mschool_card(person_id);

INSERT INTO ncd_patient(patient_id)
SELECT DISTINCT patient_id
FROM temp_encounter;

create index ncd_patient_i1 on ncd_patient(patient_id); 

-- person columns by a join, as current_age_in_years(), gender() (non-voided person only), dead(), death_date() and birthdate() read them
UPDATE ncd_patient t
INNER JOIN person p ON p.person_id = t.patient_id
SET t.current_age = TIMESTAMPDIFF(YEAR, p.birthdate, now()),
    t.gender = if(p.voided = 0, p.gender, null),
    t.dead = CASE WHEN p.dead = 1 THEN TRUE ELSE FALSE END,
    t.date_of_death = p.death_date,
    t.birthdate = p.birthdate;

-- emr_id: the patients' primary identifiers read once (P6), then each patient's preferred, then latest, as patient_identifier() picks it
set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
set @primary_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = @primary_emr_uuid);
drop temporary table if exists temp_patient_identifiers;
create temporary table temp_patient_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
select i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
from patient_identifier i
inner join ncd_patient t on t.patient_id = i.patient_id
where i.voided = 0
and i.identifier_type = @primary_id_type;
UPDATE ncd_patient t SET t.emr_id =
	(select i.identifier from temp_patient_identifiers i where i.patient_id = t.patient_id
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

-- Patient details columns
-- each concept's latest obs per patient (by obs_datetime, then obs_id), grouped once (P6), as the last_value_*_from_temp
-- functions pick it; for coded answers, all the concept's answers in that obs' encounter, named in 'en' as they were
set @educationlevel = concept_from_mapping('PIH', '1688');
set @referredfrom = concept_from_mapping('PIH', '7454');
set @sicklecell = concept_from_mapping('PIH','15143');
set @hypertensiontype = concept_from_mapping('PIH','11940');
set @nyha_classification = concept_from_mapping('PIH', '3139');
set @lung_disease_type = concept_from_mapping('PIH', '14599');
set @ckd_stage = concept_from_mapping('PIH', '12501');
set @disposition = concept_from_mapping('PIH','8620');
SET @hiv_concept = concept_from_mapping('PIH','1169');
SET @comorbidities_concept = concept_from_mapping('PIH','12976');
set @readandwrite = concept_from_mapping('PIH','13736');
set @return_visit_date = concept_from_mapping('PIH','5096');
set @other_ncd_type = concept_from_mapping('PIH','7416');

drop temporary table if exists temp_latest_obs_datetime;
create temporary table temp_latest_obs_datetime (person_id int, concept_id int, obs_datetime datetime, primary key (person_id, concept_id))
select person_id, concept_id, max(obs_datetime) as obs_datetime
from temp_obs
where concept_id in (@educationlevel, @referredfrom, @sicklecell, @hypertensiontype, @nyha_classification, @lung_disease_type,
                     @ckd_stage, @disposition, @hiv_concept, @comorbidities_concept, @readandwrite, @return_visit_date, @other_ncd_type)
group by person_id, concept_id;

drop temporary table if exists temp_latest_obs;
create temporary table temp_latest_obs (person_id int, concept_id int, obs_id int, encounter_id int, primary key (person_id, concept_id))
select o.person_id, o.concept_id, max(o.obs_id) as obs_id
from temp_obs o
inner join temp_latest_obs_datetime d on d.person_id = o.person_id and d.concept_id = o.concept_id and d.obs_datetime = o.obs_datetime
group by o.person_id, o.concept_id;

create index temp_obs_oi on temp_obs(obs_id);
update temp_latest_obs l
inner join temp_obs o on o.obs_id = l.obs_id
set l.encounter_id = o.encounter_id;

drop temporary table if exists temp_latest_coded_list;
create temporary table temp_latest_coded_list (person_id int, concept_id int, coded_list text, primary key (person_id, concept_id))
select l.person_id, l.concept_id,
       group_concat(distinct concept_name(o.value_coded, 'en') order by concept_name(o.value_coded, 'en') separator ' | ') as coded_list
from temp_latest_obs l
inner join temp_obs o on o.encounter_id = l.encounter_id and o.concept_id = l.concept_id
group by l.person_id, l.concept_id;

UPDATE ncd_patient t
INNER JOIN temp_latest_coded_list l ON l.person_id = t.patient_id AND l.concept_id = @educationlevel
SET t.education_level = l.coded_list;

-- value_coded_as_boolean(): 1 for PIH:YES, 0 for PIH:NO
set @yes = concept_from_mapping('PIH','YES');
set @no = concept_from_mapping('PIH','NO');
UPDATE ncd_patient t
INNER JOIN temp_latest_obs l ON l.person_id = t.patient_id AND l.concept_id = @readandwrite
INNER JOIN temp_obs o ON o.obs_id = l.obs_id
SET t.read_and_write = CASE o.value_coded WHEN @yes THEN 1 WHEN @no THEN 0 END;

UPDATE ncd_patient t
INNER JOIN temp_latest_coded_list l ON l.person_id = t.patient_id AND l.concept_id = @referredfrom
SET t.referred_from = l.coded_list;

-- update referred from to match form
UPDATE ncd_patient
set referred_from = replace(referred_from,'Hospitalized','Inpatient Ward');
UPDATE ncd_patient
set referred_from =  replace(referred_from,'Primary care clinic','OPD');

UPDATE ncd_patient t
INNER JOIN temp_latest_coded_list l ON l.person_id = t.patient_id AND l.concept_id = @sicklecell
SET t.sickle_cell_confirmatory_test = l.coded_list;

UPDATE ncd_patient tgt 
INNER JOIN last_echocardiogram lc ON tgt.patient_id = lc.patient_id
SET tgt.most_recent_echocardiogram_date= lc.echocardiogram_date;

UPDATE ncd_patient tgt 
INNER JOIN person p ON tgt.patient_id = p.person_id
AND p.voided=0
SET tgt.birthdate_estimated= p.birthdate_estimated;

-- Diabetes
set @diabetes_question = concept_from_mapping('PIH', '10529');
set @diabetes_answer = concept_from_mapping('PIH', '3720');
UPDATE ncd_patient
SET diabetes = answerEverExists_from_temp_using_concept_id(patient_id, @diabetes_question, @diabetes_answer, NULL);

-- Hypertension
SET @hypertension_question = concept_from_mapping('PIH', '10529');
SET @hypertension_answer   = concept_from_mapping('PIH', '903');

UPDATE ncd_patient
SET hypertension = answerEverExists_from_temp_using_concept_id(patient_id, @hypertension_question, @hypertension_answer, NULL);

-- Heart failure
SET @hf_question = concept_from_mapping('PIH', '10529');
SET @hf_answer   = concept_from_mapping('PIH', '3468');

UPDATE ncd_patient
SET heart_failure = answerEverExists_from_temp_using_concept_id(patient_id, @hf_question, @hf_answer, NULL);


-- Chronic lung disease
SET @cld_question = concept_from_mapping('PIH', '10529');
SET @cld_answer   = concept_from_mapping('PIH', '6768');

UPDATE ncd_patient
SET chronic_lung_disease = answerEverExists_from_temp_using_concept_id(patient_id, @cld_question, @cld_answer, NULL);


-- Chronic kidney disease
SET @ckd_question = concept_from_mapping('PIH', '10529');
SET @ckd_answer   = concept_from_mapping('PIH', '3699');

UPDATE ncd_patient
SET chronic_kidney_disease = answerEverExists_from_temp_using_concept_id(patient_id, @ckd_question, @ckd_answer, NULL);


-- Liver cirrhosis / Hep B
SET @liver_question = concept_from_mapping('PIH', '10529');
SET @liver_answer   = concept_from_mapping('PIH', '3714');

UPDATE ncd_patient
SET liver_cirrhosis_hepb = answerEverExists_from_temp_using_concept_id(patient_id, @liver_question, @liver_answer, NULL);


-- Palliative care
SET @pall_question = concept_from_mapping('PIH', '10529');
SET @pall_answer   = concept_from_mapping('PIH', '10359');

UPDATE ncd_patient
SET palliative_care = answerEverExists_from_temp_using_concept_id(patient_id, @pall_question, @pall_answer, NULL);


-- Sickle cell
SET @sickle_question = concept_from_mapping('PIH', '10529');
SET @sickle_answer   = concept_from_mapping('PIH', '7908');

UPDATE ncd_patient
SET sickle_cell = answerEverExists_from_temp_using_concept_id(patient_id, @sickle_question, @sickle_answer, NULL);


-- Other NCD
SET @other_question = concept_from_mapping('PIH', '10529');
SET @other_answer   = concept_from_mapping('PIH', '5622');

UPDATE ncd_patient
SET other_ncd = answerEverExists_from_temp_using_concept_id(patient_id, @other_question, @other_answer, NULL);

UPDATE ncd_patient
SET all_conditions = 
    CONCAT_WS(', ',
    NULLIF(IF(diabetes=1, 'Diabetes',''),''), 
    NULLIF(IF(hypertension=1, 'Hypertension',''),''), 
    NULLIF(IF(heart_failure=1, 'Heart Failure',''),''),
    NULLIF(IF(chronic_lung_disease=1, 'Chronic Lung Disease',''),''),
    NULLIF(IF(chronic_kidney_disease=1, 'Chronic Kidney Disease',''),''),
    NULLIF(IF(liver_cirrhosis_hepb=1, 'Liver Cirrhosis',''),''),
    NULLIF(IF(palliative_care=1, 'Palliative Care',''),''),        
    NULLIF(IF(sickle_cell=1, 'Sickle Cell',''),''),    
    NULLIF(IF(other_ncd=1, 'Other NCD',''),''));

UPDATE ncd_patient t
INNER JOIN temp_latest_coded_list l ON l.person_id = t.patient_id AND l.concept_id = @hypertensiontype
SET t.hypertension_type = l.coded_list;


SET @diabetes_question      = concept_from_mapping('PIH', '3064');
SET @diabetes_ans_type2     = concept_from_mapping('PIH', '6692');
SET @diabetes_ans_type1     = concept_from_mapping('PIH', '6691');
SET @diabetes_ans_gestational= concept_from_mapping('PIH', '6693');
SET @diabetes_ans_unspecified = concept_from_mapping('PIH', '3720');
UPDATE ncd_patient
SET diabetes_type = CASE
  WHEN answerEverExists_from_temp_using_concept_id(patient_id, @diabetes_question, @diabetes_ans_type2, NULL) THEN 'Type 2 DM'
  WHEN answerEverExists_from_temp_using_concept_id(patient_id, @diabetes_question, @diabetes_ans_type1, NULL) THEN 'Type 1 DM'
  WHEN answerEverExists_from_temp_using_concept_id(patient_id, @diabetes_question, @diabetes_ans_gestational, NULL) THEN 'Gestational DM'
  WHEN answerEverExists_from_temp_using_concept_id(patient_id, @diabetes_question, @diabetes_ans_unspecified, NULL) THEN 'DM not yet specified'
  ELSE NULL
END;

-- Rheumatic heart disease
SET @rhd_question = concept_from_mapping('PIH', '3064');
SET @rhd_answer   = concept_from_mapping('PIH', '221');
UPDATE ncd_patient
SET rheumatic_heart_disease = answerEverExists_from_temp_using_concept_id(patient_id, @rhd_question, @rhd_answer, NULL);

-- Congenital heart disease
SET @chd_question = concept_from_mapping('PIH', '3064');
SET @chd_answer   = concept_from_mapping('PIH', '3131');
UPDATE ncd_patient
SET congenital_heart_disease = answerEverExists_from_temp_using_concept_id(patient_id, @chd_question, @chd_answer, NULL);

UPDATE ncd_patient t
INNER JOIN temp_latest_coded_list l ON l.person_id = t.patient_id AND l.concept_id = @nyha_classification
SET t.nyha_classification = l.coded_list;

UPDATE ncd_patient t
INNER JOIN temp_latest_coded_list l ON l.person_id = t.patient_id AND l.concept_id = @lung_disease_type
SET t.lung_disease_type = l.coded_list;

UPDATE ncd_patient t
INNER JOIN temp_latest_coded_list l ON l.person_id = t.patient_id AND l.concept_id = @ckd_stage
SET t.ckd_stage = l.coded_list;

SET @sickle_question          = concept_from_mapping('PIH', '3064');
SET @sickle_ans_ss           = concept_from_mapping('PIH', '7908');
SET @sickle_ans_as           = concept_from_mapping('PIH', '7915');
SET @sickle_ans_sb           = concept_from_mapping('PIH', '14923');
SET @sickle_ans_sc           = concept_from_mapping('PIH', '12715');
SET @sickle_ans_other        = concept_from_mapping('PIH', '10134');
UPDATE ncd_patient
SET sickle_cell_type =
  CASE
    WHEN answerEverExists_from_temp_using_concept_id(patient_id, @sickle_question, @sickle_ans_ss,    NULL) THEN 'Sickle-cell anemia (SS)'
    WHEN answerEverExists_from_temp_using_concept_id(patient_id, @sickle_question, @sickle_ans_as,    NULL) THEN 'Sickle-cell trait (AS)'
    WHEN answerEverExists_from_temp_using_concept_id(patient_id, @sickle_question, @sickle_ans_sb,    NULL) THEN 'Sickle-cell beta thalassemia (SB)'
    WHEN answerEverExists_from_temp_using_concept_id(patient_id, @sickle_question, @sickle_ans_sc,    NULL) THEN 'Sickle-cell hemoglobin C disease (SC)'
    WHEN answerEverExists_from_temp_using_concept_id(patient_id, @sickle_question, @sickle_ans_other, NULL) THEN 'Other hemoglobinopathy'
    ELSE NULL
  END;

UPDATE ncd_patient t
INNER JOIN temp_latest_obs l ON l.person_id = t.patient_id AND l.concept_id = @return_visit_date
INNER JOIN temp_obs o ON o.obs_id = l.obs_id
SET t.next_appointment_date = CAST(o.value_datetime AS date);

-- each patient's latest NCD program (by date_enrolled, then patient_program_id), as mostRecentPatientProgramId() picks it
drop temporary table if exists temp_ncd_program_latest_date;
create temporary table temp_ncd_program_latest_date (patient_id int primary key, date_enrolled datetime)
select patient_id, max(date_enrolled) as date_enrolled from patient_program
where program_id = @ncd_program and voided = 0 group by patient_id;
UPDATE ncd_patient t
INNER JOIN
	(select pp.patient_id, max(pp.patient_program_id) as patient_program_id
	from patient_program pp
	inner join temp_ncd_program_latest_date d on d.patient_id = pp.patient_id and d.date_enrolled <=> pp.date_enrolled
	where pp.program_id = @ncd_program and pp.voided = 0
	group by pp.patient_id) r on r.patient_id = t.patient_id
SET t.recent_program_id = r.patient_program_id;

UPDATE ncd_patient t
INNER JOIN temp_latest_coded_list l ON l.person_id = t.patient_id AND l.concept_id = @disposition
SET t.disposition = l.coded_list;

UPDATE ncd_patient t
INNER JOIN temp_latest_coded_list l ON l.person_id = t.patient_id AND l.concept_id = @hiv_concept
SET t.hiv = l.coded_list;

UPDATE ncd_patient t
INNER JOIN temp_latest_coded_list l ON l.person_id = t.patient_id AND l.concept_id = @comorbidities_concept
SET t.comorbidities = l.coded_list;

UPDATE ncd_patient t
INNER JOIN temp_latest_obs l ON l.person_id = t.patient_id AND l.concept_id = @other_ncd_type
INNER JOIN temp_obs o ON o.obs_id = l.obs_id
SET t.other_ncd_type = o.value_text;

UPDATE ncd_patient tgt 
INNER JOIN recent_encounter re ON tgt.patient_id = re.patient_id 
SET most_recent_visit_date = re.encounter_datetime ;

UPDATE ncd_patient tgt 
INNER JOIN first_encounter re ON tgt.patient_id = re.patient_id 
SET first_ncd_visit_date = re.encounter_datetime ;

UPDATE ncd_patient tgt 
INNER JOIN temp_mschool_card tm ON tgt.patient_id =tm.person_id 
SET tgt.ever_missed_school=tm.ever_missed_school, tgt.cardiomyopathy=tm.cardiomyopathy;

-- HbA1c results; a temporary table (it was a permanent table in the source database: the DROP removes it)
set @hba1c = concept_from_mapping('PIH','7460');
DROP TABLE IF EXISTS hb1ac_results;
CREATE TEMPORARY TABLE hb1ac_results AS
SELECT e.encounter_id, e.encounter_datetime, cast(e.encounter_datetime AS date) AS encounter_date, CAST(o.obs_datetime AS date) AS obs_date,
o.obs_id, o.person_id, o.value_numeric
FROM encounter e
INNER JOIN obs o ON e.encounter_id = o.encounter_id AND o.voided = 0
WHERE e.encounter_type =@labResultEnc
AND e.voided = 0
AND o.concept_id = @hba1c;

create index hb1ac_results_pi on hb1ac_results(person_id, encounter_datetime);
create index hb1ac_results_oi on hb1ac_results(obs_id);

-- most recent result: the latest encounter, then the latest obs in it
DROP TEMPORARY TABLE IF EXISTS temp_hba1c_latest_datetime;
CREATE TEMPORARY TABLE temp_hba1c_latest_datetime (person_id int, encounter_datetime datetime, index (person_id, encounter_datetime));
INSERT INTO temp_hba1c_latest_datetime (person_id, encounter_datetime)
SELECT person_id, max(encounter_datetime) FROM hb1ac_results GROUP BY person_id;

DROP TEMPORARY TABLE IF EXISTS temp_hba1c_latest;
CREATE TEMPORARY TABLE temp_hba1c_latest (person_id int, obs_id int, index (person_id));
INSERT INTO temp_hba1c_latest (person_id, obs_id)
SELECT h.person_id, max(h.obs_id)
FROM hb1ac_results h
INNER JOIN temp_hba1c_latest_datetime d ON d.person_id = h.person_id AND d.encounter_datetime = h.encounter_datetime
GROUP BY h.person_id;

UPDATE ncd_patient t
INNER JOIN temp_hba1c_latest l ON l.person_id = t.patient_id
INNER JOIN hb1ac_results o ON o.obs_id = l.obs_id
SET t.most_recent_hba1c_value = o.value_numeric,
    t.most_recent_hba1c_date = o.encounter_date;

UPDATE ncd_patient n
inner join patient_program pp on pp.patient_program_id = recent_program_id
set n.date_enrolled = pp.date_enrolled,
    n.outcome_date = date_completed,
	n.outcome = concept_name(outcome_concept_id, @locale);

UPDATE ncd_patient n 
set calculated_reporting_outcome = outcome;

UPDATE ncd_patient n 
set calculated_reporting_outcome = 'Lost to followup'  
where (DATEDIFF(now(), COALESCE(most_recent_visit_date, date_enrolled)) > 180
	OR DATEDIFF(now(),COALESCE(next_appointment_date, most_recent_visit_date, date_enrolled )) > 90)
and outcome_date is null;

SELECT
if(@partition REGEXP '^[0-9]+$' = 1,concat(@partition,'-',patient_id),patient_id) "patient_id",
emr_id,
hiv,
education_level,
read_and_write,
referred_from,
comorbidities,
all_conditions,
diabetes,
hypertension,
heart_failure,
chronic_lung_disease,
chronic_kidney_disease,
liver_cirrhosis_hepb,
palliative_care,
sickle_cell,
other_ncd,
diabetes_type,
hypertension_type,
rheumatic_heart_disease,
congenital_heart_disease,
nyha_classification,
lung_disease_type,
ckd_stage,
sickle_cell_type,
sickle_cell_confirmatory_test,
cast(next_appointment_date as date) as next_appointment_date,
dead,
cast(date_of_death as date) as date_of_death,
cast(birthdate as date) as birthdate,
birthdate_estimated,
current_age,
gender,
other_ncd_type,
cast(most_recent_visit_date as date) as most_recent_visit_date,
cast(first_ncd_visit_date as date) as first_ncd_visit_date,
disposition,
ever_missed_school,
cardiomyopathy,
most_recent_hba1c_value,
most_recent_hba1c_date,
most_recent_echocardiogram_date,
date_enrolled,
outcome_date,
outcome,
calculated_reporting_outcome 
FROM ncd_patient;
