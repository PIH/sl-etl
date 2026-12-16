set @partition = '${partitionNum}';

set @pnc_followup = (select encounter_type_id from encounter_type where uuid = 'b7a7c300-f7e5-4d38-a388-fc178ab02e78');

set @pregnancyProgramId = program('Pregnancy');

DROP TEMPORARY TABLE IF EXISTS temp_anc_encs;
CREATE TEMPORARY TABLE temp_anc_encs
(
    patient_id                               INT,
    emr_id                                   VARCHAR(255),
    encounter_id                             INT,
    visit_id                                 INT,
    pregnancy_program_id                     INT,
    encounter_datetime                       DATETIME,
    encounter_location                       VARCHAR(255),
    datetime_entered                         DATETIME,
    user_entered                             VARCHAR(255),
    provider                                 VARCHAR(255),
    visit_type                               VARCHAR(255),
    age_at_encounter                         INT,
    delivery_datetime                        DATETIME,
    danger_signs                             TEXT,
    high_risk_factors                        TEXT,
    other_risk_factors                       TEXT,
    return_visit_date                        DATE,
    bp_systolic                              INT,
    bp_diastolic                             INT,
    heart_rate                               DOUBLE,
    respiratory_rate                         DOUBLE,
    o2_saturation                            DOUBLE,
    temperature                              DOUBLE,
    urine_glucose                            VARCHAR(255),
    urine_protein                            VARCHAR(255),
    ferrous_sulfate_folic_acid               BOOLEAN,
    hiv_rapid_test_obs_id                    int,
    hiv_rapid_test_obs_group_id              int,
    hiv_rapid_test_result                    varchar(255),
    hiv_rapid_test_reason_not_performed      varchar(255),
    syphilis_rapid_test_obs_id               int,
    syphilis_rapid_test_obs_group_id         int,
    syphilis_rapid_test_result               varchar(255),
    syphilis_rapid_test_reason_not_performed varchar(255),
    hep_b_test_result                        varchar(255),
    hep_b                                    VARCHAR(255),
    sickling                                 VARCHAR(255),
    urine_hcg                                VARCHAR(255),
    iptp_sp_malaria                          BOOLEAN,
    nutrition_counseling                     BOOLEAN,
    hiv_counsel_and_test                     BOOLEAN,
    albendazole                              BOOLEAN,
    malaria_rdt                              VARCHAR(255),
    counseled_danger_signs                   BOOLEAN,
    llin                                     BOOLEAN,
    family_planning_counselling              VARCHAR(255),
    family_planning_accepted                 VARCHAR(255),
    family_planning_method                   VARCHAR(255),
    disposition                              VARCHAR(255),
    disposition_location                     VARCHAR(255),
    index_asc                                INT,
    index_desc                               INT,
    index_asc_patient_program                INT,
    index_desc_patient_program               INT
);

insert into temp_anc_encs(patient_id, encounter_id, visit_id, encounter_datetime,
datetime_entered, user_entered, visit_type)
select e.patient_id, e.encounter_id, e.visit_id, e.encounter_datetime, e.date_created, e.creator, et.name
from encounter e
left join encounter_type et on et.encounter_type_id = e.encounter_type
where e.voided = 0
AND encounter_type IN (@pnc_followup)
ORDER BY encounter_datetime desc;

create index temp_labor_encs_ei on temp_anc_encs(encounter_id);
create index temp_anc_encs_c1 on temp_anc_encs(patient_id, pregnancy_program_id,encounter_datetime);


-- user_entered: the creators' names read once, then each picked as person_name_of_user() does (P6)
drop temporary table if exists temp_user_names;
create temporary table temp_user_names (index (user_id, preferred, date_created, person_name_id))
select u.user_id, pn.preferred, pn.date_created, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as name
from (select distinct user_entered from temp_anc_encs) c
inner join users u on u.user_id = c.user_entered
inner join person_name pn on pn.person_id = u.person_id and pn.voided = 0;
UPDATE temp_anc_encs t SET t.user_entered =
    (select n.name from temp_user_names n where n.user_id = t.user_entered
    order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

-- provider: the encounters' providers read once, then each encounter's first picked as provider() does (P6)
drop temporary table if exists temp_enc_providers;
create temporary table temp_enc_providers (index (encounter_id, encounter_provider_id, person_name_id))
select ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as name
from temp_anc_encs t
inner join encounter_provider ep on ep.encounter_id = t.encounter_id and ep.voided = 0
inner join provider pv on pv.provider_id = ep.provider_id
inner join person_name pn on pn.person_id = pv.person_id and pn.voided = 0;
UPDATE temp_anc_encs t SET t.provider =
    (select p.name from temp_enc_providers p where p.encounter_id = t.encounter_id
    order by p.encounter_provider_id, p.person_name_id limit 1);

set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
-- emr_id: the patients' identifiers of that type read once, then each picked as patient_identifier() does (P6)
drop temporary table if exists temp_emr_ids;
create temporary table temp_emr_ids (index (patient_id, preferred, date_created, patient_identifier_id))
select i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
from (select distinct patient_id from temp_anc_encs) p
inner join patient_identifier i on i.patient_id = p.patient_id and i.voided = 0
inner join patient_identifier_type pit on pit.patient_identifier_type_id = i.identifier_type
    and (pit.name = @primary_emr_uuid or pit.uuid = @primary_emr_uuid);
UPDATE temp_anc_encs t SET t.emr_id =
    (select i.identifier from temp_emr_ids i where i.patient_id = t.patient_id
    order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

UPDATE temp_anc_encs t
inner join encounter e on e.encounter_id = t.encounter_id
inner join location l on l.location_id = e.location_id
SET t.encounter_location = l.name;

-- pregnancy_program_id: the patients' pregnancy programs read once, then each encounter's picked as
-- patient_program_id_from_encounter() does (P6)
drop temporary table if exists temp_pregnancy_programs;
create temporary table temp_pregnancy_programs (index (patient_id, date_enrolled, patient_program_id))
select pp.patient_id, pp.patient_program_id, pp.date_enrolled, pp.date_completed
from (select distinct patient_id from temp_anc_encs) p
inner join patient_program pp on pp.patient_id = p.patient_id
where pp.program_id = @pregnancyProgramId;
UPDATE temp_anc_encs t
inner join encounter e on e.encounter_id = t.encounter_id
SET t.pregnancy_program_id =
    (select pp.patient_program_id from temp_pregnancy_programs pp
    where pp.patient_id = t.patient_id
    and date(pp.date_enrolled) <= date(e.encounter_datetime)
    and (date(pp.date_completed) >= date(e.encounter_datetime) or pp.date_completed is null)
    order by pp.date_enrolled desc, pp.patient_program_id desc limit 1);

-- as age_at_enc() computes it
UPDATE temp_anc_encs t
inner join encounter e on e.encounter_id = t.encounter_id
inner join person p on p.person_id = e.patient_id and p.person_id = t.patient_id
SET t.age_at_encounter = TIMESTAMPDIFF(YEAR, p.birthdate, e.encounter_datetime);

DROP TEMPORARY TABLE IF EXISTS temp_obs;
create temporary table temp_obs
select o.obs_id, o.voided ,o.obs_group_id , o.encounter_id, o.person_id, o.concept_id, o.value_coded, o.value_numeric,
o.value_text,o.value_datetime, o.comments, o.date_created, o.obs_datetime
from obs o
inner join temp_anc_encs t on t.encounter_id = o.encounter_id
where o.voided = 0;

create index temp_obs_encs_ei on temp_obs(encounter_id);
create index temp_obs_encs_eobs on temp_obs(encounter_id, obs_group_id);

-- obs_value_coded_as_boolean_from_temp_using_concept_id() read obs: the same pick (latest entered) from temp_obs, which holds
-- the encounters' non-voided obs (P6)
set @pih_1065 = concept_from_mapping('PIH','1065');
set @pih_1066 = concept_from_mapping('PIH','1066');

SET @albendazole = concept_from_mapping('PIH','10570');
SET @bp_diastolic = concept_from_mapping('PIH','5086');
SET @bp_systolic = concept_from_mapping('PIH','5085');
SET @counseled_danger_signs = concept_from_mapping('PIH','12750');
SET @danger_signs = concept_from_mapping('PIH','3064');
SET @ferrous_sulfate_folic_acid = concept_from_mapping('PIH','20073');
SET @high_risk_factors = concept_from_mapping('PIH','11673');
SET @hiv_counsel_and_test = concept_from_mapping('PIH','11381');
SET @hiv_rapid_test_result = concept_from_mapping('CIEL','163722');
SET @hiv_rapid_test_reason_not_performed = concept_from_mapping('CIEL','165182');
SET @syphilis_rapid_test_result = concept_from_mapping('CIEL','165303');
SET @syphilis_rapid_test_reason_not_performed = concept_from_mapping('CIEL','165182');
SET @hep_b_test_result = concept_from_mapping('CIEL','159430');
SET @iptp_sp_malaria = concept_from_mapping('PIH','20074');
SET @llin = concept_from_mapping('PIH','13053');
SET @malaria_rdt = concept_from_mapping('PIH','11464');
SET @nutrition_counseling = concept_from_mapping('PIH','12878');
SET @return_visit_date = concept_from_mapping('PIH','5096');
SET @urine_glucose = concept_from_mapping('PIH','12292');
SET @urine_protein = concept_from_mapping('PIH','12272');
SET @family_planning_counselling = concept_from_mapping('CIEL','1382');
SET @family_planning_accepted = concept_from_mapping('CIEL','166421');
SET @family_planning_method = concept_from_mapping('CIEL','374');
SET @delivery_datetime = concept_from_mapping('CIEL','5599');
SET @temp =  concept_from_mapping('PIH', '5088');
SET @hr =  concept_from_mapping('PIH', '5087');
SET @rr =  concept_from_mapping('PIH', '5242');
SET @o2 =  concept_from_mapping('PIH', '5092');
SET @hep_b =  concept_from_mapping('PIH', '2439');
SET @sickling =  concept_from_mapping('PIH', '11420');
SET @urine_hcg =  concept_from_mapping('PIH', '45');
SET @disposition = concept_from_mapping('PIH', '8620');
SET @disposition_location = concept_from_mapping('PIH', '14424');

UPDATE temp_anc_encs t SET heart_rate = obs_value_numeric_from_temp_using_concept_id(encounter_id, @hr);
UPDATE temp_anc_encs t SET respiratory_rate = obs_value_numeric_from_temp_using_concept_id(encounter_id, @rr);
UPDATE temp_anc_encs t SET o2_saturation = obs_value_numeric_from_temp_using_concept_id(encounter_id, @o2);
UPDATE temp_anc_encs t SET temperature = obs_value_numeric_from_temp_using_concept_id(encounter_id, @temp);
UPDATE temp_anc_encs t SET delivery_datetime = obs_value_datetime_from_temp_using_concept_id(encounter_id, @delivery_datetime);
UPDATE temp_anc_encs t SET albendazole = (select case o.value_coded when @pih_1065 then 1 when @pih_1066 then 0 end from temp_obs o where o.encounter_id = t.encounter_id and o.concept_id = @albendazole order by o.date_created desc, o.obs_id desc limit 1);
UPDATE temp_anc_encs t SET bp_diastolic = obs_value_numeric_from_temp_using_concept_id(encounter_id, @bp_diastolic);
UPDATE temp_anc_encs t SET bp_systolic = obs_value_numeric_from_temp_using_concept_id(encounter_id, @bp_systolic);
UPDATE temp_anc_encs t SET counseled_danger_signs = (select case o.value_coded when @pih_1065 then 1 when @pih_1066 then 0 end from temp_obs o where o.encounter_id = t.encounter_id and o.concept_id = @counseled_danger_signs order by o.date_created desc, o.obs_id desc limit 1);
UPDATE temp_anc_encs t SET danger_signs = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @danger_signs,'en');
UPDATE temp_anc_encs t SET ferrous_sulfate_folic_acid = (select case o.value_coded when @pih_1065 then 1 when @pih_1066 then 0 end from temp_obs o where o.encounter_id = t.encounter_id and o.concept_id = @ferrous_sulfate_folic_acid order by o.date_created desc, o.obs_id desc limit 1);
UPDATE temp_anc_encs t SET high_risk_factors = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @high_risk_factors,'en');
UPDATE temp_anc_encs t SET hiv_counsel_and_test = (select case o.value_coded when @pih_1065 then 1 when @pih_1066 then 0 end from temp_obs o where o.encounter_id = t.encounter_id and o.concept_id = @hiv_counsel_and_test order by o.date_created desc, o.obs_id desc limit 1);
UPDATE temp_anc_encs t SET hiv_rapid_test_obs_id = obs_id_from_temp_using_concept_id(encounter_id, @hiv_rapid_test_result, 0);
-- rapid tests' obs groups, results and reasons not performed, from temp_obs, which holds the groups' members (P6)
-- (value_coded_name() used @locale whatever locale it was given)
create index temp_obs_oi on temp_obs(obs_id);
UPDATE temp_anc_encs t
INNER JOIN temp_obs o ON o.obs_id = t.hiv_rapid_test_obs_id
SET t.hiv_rapid_test_obs_group_id = o.obs_group_id,
    t.hiv_rapid_test_result = concept_name(o.value_coded, @locale);
UPDATE temp_anc_encs t
INNER JOIN
    (select obs_group_id, group_concat(distinct concept_name(value_coded, 'en') order by concept_name(value_coded, 'en') separator ' | ') as reasons
    from temp_obs where concept_id = @hiv_rapid_test_reason_not_performed and obs_group_id is not null group by obs_group_id) r
    ON r.obs_group_id = t.hiv_rapid_test_obs_group_id
SET t.hiv_rapid_test_reason_not_performed = r.reasons;
UPDATE temp_anc_encs t SET syphilis_rapid_test_obs_id = obs_id_from_temp_using_concept_id(encounter_id, @syphilis_rapid_test_result, 0);
UPDATE temp_anc_encs t
INNER JOIN temp_obs o ON o.obs_id = t.syphilis_rapid_test_obs_id
SET t.syphilis_rapid_test_obs_group_id = o.obs_group_id,
    t.syphilis_rapid_test_result = concept_name(o.value_coded, @locale);
UPDATE temp_anc_encs t
INNER JOIN
    (select obs_group_id, group_concat(distinct concept_name(value_coded, 'en') order by concept_name(value_coded, 'en') separator ' | ') as reasons
    from temp_obs where concept_id = @syphilis_rapid_test_reason_not_performed and obs_group_id is not null group by obs_group_id) r
    ON r.obs_group_id = t.syphilis_rapid_test_obs_group_id
SET t.syphilis_rapid_test_reason_not_performed = r.reasons;
UPDATE temp_anc_encs t SET hep_b_test_result = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @hep_b_test_result,'en');
UPDATE temp_anc_encs t SET iptp_sp_malaria = (select case o.value_coded when @pih_1065 then 1 when @pih_1066 then 0 end from temp_obs o where o.encounter_id = t.encounter_id and o.concept_id = @iptp_sp_malaria order by o.date_created desc, o.obs_id desc limit 1);
UPDATE temp_anc_encs t SET llin = (select case o.value_coded when @pih_1065 then 1 when @pih_1066 then 0 end from temp_obs o where o.encounter_id = t.encounter_id and o.concept_id = @llin order by o.date_created desc, o.obs_id desc limit 1);
UPDATE temp_anc_encs t SET malaria_rdt = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @malaria_rdt,'en');
UPDATE temp_anc_encs t SET nutrition_counseling = (select case o.value_coded when @pih_1065 then 1 when @pih_1066 then 0 end from temp_obs o where o.encounter_id = t.encounter_id and o.concept_id = @nutrition_counseling order by o.date_created desc, o.obs_id desc limit 1);
UPDATE temp_anc_encs t SET return_visit_date = obs_value_datetime_from_temp_using_concept_id(encounter_id, @return_visit_date);
UPDATE temp_anc_encs t SET urine_glucose = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @urine_glucose,'en');
UPDATE temp_anc_encs t SET urine_protein = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @urine_protein,'en');
UPDATE temp_anc_encs t SET urine_hcg = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @urine_hcg,'en');
UPDATE temp_anc_encs t SET sickling = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @sickling,'en');
UPDATE temp_anc_encs t SET hep_b = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @hep_b,'en');
set @pih_11673 = concept_from_mapping('PIH','11673');
set @pih_5622 = concept_from_mapping('PIH','5622');

UPDATE temp_anc_encs t SET other_risk_factors = obs_comments_from_temp_using_concept_id(encounter_id, @pih_11673,@pih_5622);
UPDATE temp_anc_encs t SET family_planning_counselling = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @family_planning_counselling,'en');
UPDATE temp_anc_encs t SET family_planning_accepted = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @family_planning_accepted,'en');
UPDATE temp_anc_encs t SET family_planning_method = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @family_planning_method,'en');
UPDATE temp_anc_encs t SET disposition = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @disposition,'en');
UPDATE temp_anc_encs t SET disposition_location = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @disposition_location,'en');

SELECT
concat(@partition,"-",patient_id) as patient_id,
emr_id,
concat(@partition,"-",encounter_id) as encounter_id,
concat(@partition,"-",visit_id)  as visit_id,
concat(@partition,"-",pregnancy_program_id)  as pregnancy_program_id,
encounter_datetime,
encounter_location,
datetime_entered,
user_entered,
provider,
age_at_encounter,
visit_type,
delivery_datetime,
bp_systolic,
bp_diastolic,
temperature,
heart_rate,
respiratory_rate,
o2_saturation,
danger_signs,
high_risk_factors,
other_risk_factors,
urine_glucose,
urine_protein,
urine_hcg,
hep_b,
sickling,
ferrous_sulfate_folic_acid,
iptp_sp_malaria,
hiv_rapid_test_result,
hiv_rapid_test_reason_not_performed,
syphilis_rapid_test_result,
syphilis_rapid_test_reason_not_performed,
hep_b_test_result,
nutrition_counseling,
hiv_counsel_and_test,
albendazole,
malaria_rdt,
counseled_danger_signs,
llin,
family_planning_counselling,
family_planning_accepted,
family_planning_method,
disposition,
disposition_location,
return_visit_date,
index_asc,
index_desc,
index_asc_patient_program,
index_desc_patient_program
FROM temp_anc_encs;
