set @partition = '${partitionNum}';

set @surgical_note_enc_type = (SELECT encounter_type_id FROM encounter_type WHERE uuid = 'c4941dee-7a9b-4c1c-aa6f-8193e9e5e4e5');
set @pregnancyProgramId = program('Pregnancy');

set @attendingSurgeon = (select encounter_role_id from encounter_role where uuid = '9b135b19-7ebe-4a51-aea2-69a53f9383af');
set @assistingSurgeon = (select encounter_role_id from encounter_role where uuid = '6e630e03-5182-4cb3-9a82-a5b1a85c09a7');
set @nurse = (select encounter_role_id from encounter_role where uuid = '98bf2792-3f0a-4388-81bb-c78b29c0df92');
set @anesthesiologist = (select encounter_role_id from encounter_role where uuid = 'de11b25c-a641-4630-9524-5b85ece9a4f8');

drop temporary table if exists temp_surgical_note;
create temporary table temp_surgical_note
(
    patient_id                          int,
    emr_id                              varchar(255),
    encounter_id                        int,
    visit_id                            int,
    pregnancy_program_id                int,
    encounter_datetime                  datetime,
    encounter_location                  varchar(255),
    datetime_entered                    datetime,
    user_entered                        varchar(255),
    attending_surgeon                   text,
    assisting_surgeon_1                 text,
    assisting_surgeon_2                 text,  
    nurse_1                             text,
    nurse_2                             text,
    anesthesiologist_1                  text,
    anesthesiologist_2                  text,    
    age_at_encounter                    int,
    -- Service / Team
    surgical_service                    varchar(255),
    assistant_surgeon_other             varchar(255),
    -- Description
    admission_status                    varchar(255),
    emergency                           varchar(255),
    scheduled_surgery                   varchar(255),
    planned_return_to_or                varchar(255),
    pre_op_diagnoses                    text,
    post_op_diagnoses                   text,
    procedures_performed                text,
    anesthesia_type                     varchar(255),
    anesthesia_complications            varchar(255),
    wound_classification                varchar(255),
    -- Ins / Outs: IVF
    ivf_type                            varchar(255),
    -- Ins / Outs: Transfusion
    transfusion_given                   boolean,
    whole_blood_transfusion             boolean,
    prbc_transfusion                    boolean,
    plasma_transfusion                  boolean,
    platelet_transfusion                boolean,
    -- Antibiotics / VTE
    pre_op_antibiotic_given             boolean,
    antibiotics_given                   text,
    vte_prophylaxis                     varchar(255),
    -- Plan / Findings
    findings_comments                   text,
    instructions                        text,
    baby_observations                   text,
    drainage_removal_date               date,
    stitches_removal_date               date,
    -- indices
    index_asc                           int,
    index_desc                          int,
    creator                             int
);

insert into temp_surgical_note(patient_id, encounter_id, visit_id, encounter_datetime,
    datetime_entered, creator, encounter_location, age_at_encounter)
select e.patient_id, e.encounter_id, e.visit_id, e.encounter_datetime, e.date_created, e.creator, l.name,
    TIMESTAMPDIFF(YEAR, p.birthdate, e.encounter_datetime)
from encounter e
left join location l on l.location_id = e.location_id
left join person p on p.person_id = e.patient_id
where e.voided = 0
  AND e.encounter_type = @surgical_note_enc_type
ORDER BY e.encounter_datetime desc;

create index temp_surgical_note_ei on temp_surgical_note(encounter_id);
create index temp_surgical_note_pi on temp_surgical_note(patient_id);

-- the patients' pregnancy programs read once, then the latest enrolled one the encounter falls in,
-- as patient_program_id_from_encounter() picks it (P6)
drop temporary table if exists temp_surgical_programs;
create temporary table temp_surgical_programs (index (patient_id, date_enrolled, patient_program_id))
select pp.patient_id, pp.patient_program_id, pp.date_enrolled, pp.date_completed
from patient_program pp
inner join (select distinct patient_id from temp_surgical_note) t on t.patient_id = pp.patient_id
where pp.program_id = @pregnancyProgramId;

update temp_surgical_note t
set pregnancy_program_id = (select pp.patient_program_id from temp_surgical_programs pp
	where pp.patient_id = t.patient_id
	and date(pp.date_enrolled) <= date(t.encounter_datetime)
	and (date(pp.date_completed) >= date(t.encounter_datetime) or pp.date_completed is null)
	order by pp.date_enrolled desc, pp.patient_program_id desc limit 1);

-- the creators' non-voided names, then the preferred, then latest, as person_name_of_user() picks it
drop temporary table if exists temp_surgical_user_names;
create temporary table temp_surgical_user_names (index (user_id, preferred, date_created, person_name_id))
select u.user_id, pn.preferred, pn.date_created, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as name
from users u
inner join (select distinct creator from temp_surgical_note) c on c.creator = u.user_id
inner join person_name pn on pn.person_id = u.person_id and pn.voided = 0;

UPDATE temp_surgical_note t
set user_entered = (select n.name from temp_surgical_user_names n where n.user_id = t.creator
	order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

-- the encounters' providers of these roles with their names, then by role the latest added at the given offset,
-- as provider_name_of_type() picks it
drop temporary table if exists temp_surgical_providers;
create temporary table temp_surgical_providers (index (encounter_id, encounter_role_id, date_created, encounter_provider_id, person_name_id))
select ep.encounter_id, ep.encounter_role_id, ep.date_created, ep.encounter_provider_id, pn.person_name_id,
	concat(pn.given_name, ' ', pn.family_name) as name
from encounter_provider ep
inner join temp_surgical_note t on t.encounter_id = ep.encounter_id
inner join provider pv on pv.provider_id = ep.provider_id
inner join person_name pn on pn.person_id = pv.person_id and pn.voided = 0
where ep.voided = 0
and ep.encounter_role_id in (@attendingSurgeon, @assistingSurgeon, @nurse, @anesthesiologist);

UPDATE temp_surgical_note t SET attending_surgeon = (select p.name from temp_surgical_providers p
	where p.encounter_id = t.encounter_id and p.encounter_role_id = @attendingSurgeon
	order by p.date_created desc, p.encounter_provider_id desc, p.person_name_id limit 1 offset 0);
UPDATE temp_surgical_note t SET assisting_surgeon_1 = (select p.name from temp_surgical_providers p
	where p.encounter_id = t.encounter_id and p.encounter_role_id = @assistingSurgeon
	order by p.date_created desc, p.encounter_provider_id desc, p.person_name_id limit 1 offset 0);
UPDATE temp_surgical_note t SET assisting_surgeon_2 = (select p.name from temp_surgical_providers p
	where p.encounter_id = t.encounter_id and p.encounter_role_id = @assistingSurgeon
	order by p.date_created desc, p.encounter_provider_id desc, p.person_name_id limit 1 offset 1);
UPDATE temp_surgical_note t SET nurse_1 = (select p.name from temp_surgical_providers p
	where p.encounter_id = t.encounter_id and p.encounter_role_id = @nurse
	order by p.date_created desc, p.encounter_provider_id desc, p.person_name_id limit 1 offset 0);
UPDATE temp_surgical_note t SET nurse_2 = (select p.name from temp_surgical_providers p
	where p.encounter_id = t.encounter_id and p.encounter_role_id = @nurse
	order by p.date_created desc, p.encounter_provider_id desc, p.person_name_id limit 1 offset 1);
UPDATE temp_surgical_note t SET anesthesiologist_1 = (select p.name from temp_surgical_providers p
	where p.encounter_id = t.encounter_id and p.encounter_role_id = @anesthesiologist
	order by p.date_created desc, p.encounter_provider_id desc, p.person_name_id limit 1 offset 0);
UPDATE temp_surgical_note t SET anesthesiologist_2 = (select p.name from temp_surgical_providers p
	where p.encounter_id = t.encounter_id and p.encounter_role_id = @anesthesiologist
	order by p.date_created desc, p.encounter_provider_id desc, p.person_name_id limit 1 offset 1);

-- the patients' identifiers of the type read once, then the preferred, then latest, as patient_identifier() picks it
set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
drop temporary table if exists temp_surgical_identifiers;
create temporary table temp_surgical_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
select i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
from patient_identifier i
inner join patient_identifier_type pit on pit.patient_identifier_type_id = i.identifier_type
inner join (select distinct patient_id from temp_surgical_note) t on t.patient_id = i.patient_id
where (pit.name = @primary_emr_uuid or pit.uuid = @primary_emr_uuid)
and i.voided = 0;

UPDATE temp_surgical_note t
SET emr_id = (select i.identifier from temp_surgical_identifiers i where i.patient_id = t.patient_id
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

DROP TEMPORARY TABLE IF EXISTS temp_obs;
create temporary table temp_obs
select o.obs_id, o.voided, o.obs_group_id, o.encounter_id, o.person_id, o.concept_id,
       o.value_coded, o.value_numeric, o.value_text, o.value_datetime, o.comments,
       o.date_created, o.obs_datetime
from obs o
inner join temp_surgical_note t on t.encounter_id = o.encounter_id
where o.voided = 0;

create index temp_obs_surgical_ei   on temp_obs(encounter_id);
create index temp_obs_surgical_eobs on temp_obs(encounter_id, obs_group_id);

-- obs_value_coded_as_boolean_from_temp_using_concept_id() read obs: the same pick (latest entered) from temp_obs, which holds
-- the encounters' non-voided obs (P6)
set @pih_1065 = concept_from_mapping('PIH','1065');
set @pih_1066 = concept_from_mapping('PIH','1066');

-- concept mappings
SET @surgical_service            = concept_from_mapping('PIH', 'Surgical service');
SET @assistant_surgeon_other     = concept_from_mapping('PIH', 'Name of assistant surgeon');
SET @admission_status            = concept_from_mapping('PIH', 'TYPE OF PATIENT');
SET @emergency                   = concept_from_mapping('PIH', 'Emergency');
SET @planned_return_to_or        = concept_from_mapping('PIH', 'Planned return to operating room');
SET @scheduled_surgery           = concept_from_mapping('PIH', 'Scheduled surgery');
SET @pre_op_diagnosis            = concept_from_mapping('PIH', 'Pre-surgery diagnosis');
SET @post_op_diagnosis           = concept_from_mapping('PIH', 'Post-surgery diagnosis');
SET @surgical_procedure          = concept_from_mapping('PIH', 'Surgical procedure');
SET @anesthesia_type             = concept_from_mapping('PIH', 'Type of anesthesia');
SET @anesthesia_complications    = concept_from_mapping('PIH', '21118');
SET @wound_classification        = concept_from_mapping('PIH', 'Classifications of surgical wounds');
SET @ivf_administered            = concept_from_mapping('PIH', 'IVF administered');
SET @transfusion_status          = concept_from_mapping('PIH', 'Transfusion status');
SET @transfusion_of_fluid        = concept_from_mapping('PIH', 'Transfusion of fluid');
SET @whole_blood                 = concept_from_mapping('PIH', 'Whole blood');
SET @prbc                        = concept_from_mapping('PIH', 'Packed red blood cells');
SET @plasma                      = concept_from_mapping('PIH', 'Plasma');
SET @platelets                   = concept_from_mapping('PIH', 'Platelets');
SET @pre_op_antibiotic           = concept_from_mapping('PIH', 'Pre-operative antibiotic administered');
SET @surgery_antibiotics         = concept_from_mapping('PIH', 'Surgery antibiotics');
SET @vte_prophylaxis             = concept_from_mapping('PIH', 'Venous thromboembolism prophylaxis');
SET @findings_comments           = concept_from_mapping('PIH', 'Additional Surgery Comments');
SET @instructions                = concept_from_mapping('CIEL', '163106');
SET @baby_observations           = concept_from_mapping('PIH', '21120');
SET @drainage_removal_date       = concept_from_mapping('PIH', '20926');
SET @stitches_removal_date       = concept_from_mapping('PIH', '20927');

-- Service / Team
UPDATE temp_surgical_note t SET surgical_service        = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @surgical_service, 'en');
UPDATE temp_surgical_note t SET assistant_surgeon_other = obs_value_text_from_temp_using_concept_id(encounter_id, @assistant_surgeon_other);

-- Description
UPDATE temp_surgical_note t SET admission_status        = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @admission_status, 'en');
UPDATE temp_surgical_note t SET emergency               = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @emergency, 'en');
UPDATE temp_surgical_note t SET scheduled_surgery       = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @scheduled_surgery, 'en');
UPDATE temp_surgical_note t SET planned_return_to_or    = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @planned_return_to_or, 'en');
UPDATE temp_surgical_note t SET pre_op_diagnoses        = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @pre_op_diagnosis, 'en');
UPDATE temp_surgical_note t SET post_op_diagnoses       = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @post_op_diagnosis, 'en');
UPDATE temp_surgical_note t SET procedures_performed    = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @surgical_procedure, 'en');
UPDATE temp_surgical_note t SET anesthesia_type         = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @anesthesia_type, 'en');
UPDATE temp_surgical_note t SET anesthesia_complications = obs_value_text_from_temp_using_concept_id(encounter_id, @anesthesia_complications);
UPDATE temp_surgical_note t SET wound_classification    = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @wound_classification, 'en');

-- IVF (obs members live directly inside the IVF obsgroup)
UPDATE temp_surgical_note t SET ivf_type      = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @ivf_administered, 'en');

-- Transfusion header
UPDATE temp_surgical_note t SET transfusion_given = (select case o.value_coded when @pih_1065 then 1 when @pih_1066 then 0 end from temp_obs o where o.encounter_id = t.encounter_id and o.concept_id = @transfusion_status order by o.date_created desc, o.obs_id desc limit 1);

-- Transfusion subtypes: boolean presence + volume per product, joining sibling obs via shared obs_group_id
UPDATE temp_surgical_note t
SET whole_blood_transfusion = IF(EXISTS(
    SELECT 1 FROM temp_obs WHERE encounter_id = t.encounter_id
      AND concept_id = @transfusion_of_fluid AND value_coded = @whole_blood), 1, 0);

UPDATE temp_surgical_note t
SET prbc_transfusion = IF(EXISTS(
    SELECT 1 FROM temp_obs WHERE encounter_id = t.encounter_id
      AND concept_id = @transfusion_of_fluid AND value_coded = @prbc), 1, 0);

UPDATE temp_surgical_note t
SET plasma_transfusion = IF(EXISTS(
    SELECT 1 FROM temp_obs WHERE encounter_id = t.encounter_id
      AND concept_id = @transfusion_of_fluid AND value_coded = @plasma), 1, 0);

UPDATE temp_surgical_note t
SET platelet_transfusion = IF(EXISTS(
    SELECT 1 FROM temp_obs WHERE encounter_id = t.encounter_id
      AND concept_id = @transfusion_of_fluid AND value_coded = @platelets), 1, 0);

-- Antibiotics / VTE
UPDATE temp_surgical_note t SET pre_op_antibiotic_given = (select case o.value_coded when @pih_1065 then 1 when @pih_1066 then 0 end from temp_obs o where o.encounter_id = t.encounter_id and o.concept_id = @pre_op_antibiotic order by o.date_created desc, o.obs_id desc limit 1);
UPDATE temp_surgical_note t SET antibiotics_given       = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @surgery_antibiotics, 'en');
UPDATE temp_surgical_note t SET vte_prophylaxis         = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @vte_prophylaxis, 'en');

-- Plan / Findings
UPDATE temp_surgical_note t SET findings_comments     = obs_value_text_from_temp_using_concept_id(encounter_id, @findings_comments);
UPDATE temp_surgical_note t SET instructions          = obs_value_text_from_temp_using_concept_id(encounter_id, @instructions);
UPDATE temp_surgical_note t SET baby_observations     = obs_value_text_from_temp_using_concept_id(encounter_id, @baby_observations);
UPDATE temp_surgical_note t SET drainage_removal_date = date(obs_value_datetime_from_temp_using_concept_id(encounter_id, @drainage_removal_date));
UPDATE temp_surgical_note t SET stitches_removal_date = date(obs_value_datetime_from_temp_using_concept_id(encounter_id, @stitches_removal_date));

SELECT
    concat(@partition, '-', patient_id)    AS patient_id,
    emr_id,
    concat(@partition, '-', encounter_id)  AS encounter_id,
    concat(@partition, '-', visit_id)      AS visit_id,
    concat(@partition,"-",pregnancy_program_id)  as pregnancy_program_id,
    encounter_datetime,
    encounter_location,
    datetime_entered,
    user_entered,
    attending_surgeon,
    assisting_surgeon_1,
    assisting_surgeon_2,  
    nurse_1,
    nurse_2,
    anesthesiologist_1,
    anesthesiologist_2, 
    age_at_encounter,
    surgical_service,
    assistant_surgeon_other,
    admission_status,
    emergency,
    scheduled_surgery,
    planned_return_to_or,
    pre_op_diagnoses,
    post_op_diagnoses,
    procedures_performed,
    anesthesia_type,
    anesthesia_complications,
    wound_classification,
    ivf_type,
    transfusion_given,
    whole_blood_transfusion,
    prbc_transfusion,
    plasma_transfusion,
    platelet_transfusion,
    pre_op_antibiotic_given,
    antibiotics_given,
    vte_prophylaxis,
    findings_comments,
    instructions,
    baby_observations,
    drainage_removal_date,
    stitches_removal_date,
    index_asc,
    index_desc
FROM temp_surgical_note;
