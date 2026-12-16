-- set @startDate='2021-01-01';
-- set @endDate='2023-05-22';
set @partition = '${partitionNum}';
set @locale = global_property_value('default_locale', 'en');
set @mhIntake = (select encounter_type_id from encounter_type where uuid = 'a8584ab8-cc2a-11e5-9956-625662870761');
set @mhFollowup = (select encounter_type_id from encounter_type where uuid = '9d701a81-bb83-40ea-9efc-af50f05575f2');
set @mhProgramId = program('Mental Health'); 

drop temporary table if exists temp_mh;
create temporary table temp_mh
(
 patient_id                                   int,           
 emr_id                                       varchar(50),   
 location_registered                          varchar(255),  
 age_at_encounter                             int,           
 address                                      varchar(1000), 
 encounter_id                                 int,           
 encounter_type                               varchar(255),  
 visit_id                                     int,           
 mh_program_id                                int,
 location_id                                  int(11),
 encounter_location                           varchar(255),
 encounter_datetime                           datetime,      
 datetime_entered                             datetime,      
 creator                                      int,           
 user_entered                                 text,          
 provider                                     varchar(255),  
 referred_by_community                        varchar(255),  
 other_community_referral                     text,           
 referred_by_facility                         varchar(255),  
 other_facility_referral                      text,          
 history_of_homelessness                      varchar(100),  
 housing_type                                 varchar(100),   
 hiv_test                                     varchar(255),  
 ARV_start_date                               date,      
 TB_smear_result                              varchar(255),  
 extrapulmonary_tuberculosis                  varchar(255),  
 alcohol_history                              varchar(255),  
 alcohol_duration                             double,        
 marijuana_history                            varchar(255),  
 marijuana_duration                           double,        
 kush_history                                 varchar(255),  
 kush_duration                                double,        
 tramadol_history                             varchar(255),  
 tramadol_duration                            double,         
 other_drug_history                           varchar(255),  
 other_drug_duration                          double,        
 other_drug_name                              varchar(255),  
 traditional_medicine_history                 varchar(255),  
 family_epilepsy                              varchar(255),  
 family_mental_illness                        varchar(255),  
 family_behavioral_problems                   varchar(255),  
 presenting_features                          varchar(1000), 
 other_presenting_features                    text,          
 clinical_impressions                         text,          
 mental_state_exam_findings                   varchar(1000), 
 other_mental_state_exam_finding              text,          
 past_suicidal_ideation                       varchar(255),  
 past_suicidal_attempt                        varchar(255),  
 current_suicidal_ideation                    varchar(255),  
 current_suicidal_attempt                     varchar(255),  
 date_latest_suicidal_attempt                 date,      
 psychosocial_counseling                      varchar(255),  
 interventions                                varchar(255),  
 diagnosis_1                                  varchar(255),  
 diagnosis_2                                  varchar(255),   
 diagnosis_3                                  varchar(255),  
 diagnosis_4                                  varchar(255),  
 noncoded_diagnosis                           varchar(255),  
 seizure_frequency                            double,        
 CGI_S                                        double,        
 CGI_I                                        double,        
 CGI_E                                        double,        
 chlorpromazine_hydrochloride_tab_dose        double,        
 chlorpromazine_hydrochloride_tab_dose_units  varchar(50),   
 chlorpromazine_hydrochloride_tab_freq        varchar(50),   
 chlorpromazine_hydrochloride_tab_duration    double,        
 chlorpromazine_hydrochloride_tab_dur_units   varchar(50),   
 chlorpromazine_hydrochloride_tab_route       varchar(50),   
 chlorpromazine_hydrochloride_sol_dose        double,        
 chlorpromazine_hydrochloride_sol_dose_units  varchar(50),   
 chlorpromazine_hydrochloride_sol_freq        varchar(50),   
 chlorpromazine_hydrochloride_sol_duration    double,        
 chlorpromazine_hydrochloride_sol_dur_units   varchar(50),   
 chlorpromazine_hydrochloride_sol_route       varchar(50),   
 haloperidol_oily_sol_dose                    double,        
 haloperidol_oily_sol_dose_units              varchar(50),   
 haloperidol_oily_sol_freq                    varchar(50),   
 haloperidol_oily_sol_duration                double,        
 haloperidol_oily_sol_dur_units               varchar(50),   
 haloperidol_oily_sol_route                   varchar(50),   
 haloperidol_tab_dose                         double,        
 haloperidol_tab_dose_units                   varchar(50),   
 haloperidol_tab_freq                         varchar(50),   
 haloperidol_tab_duration                     double,        
 haloperidol_tab_dur_units                    varchar(50),   
 haloperidol_tab_route                        varchar(50),   
 haloperidol_sol_dose                         double,        
 haloperidol_sol_dose_units                   varchar(50),   
 haloperidol_sol_freq                         varchar(50),   
 haloperidol_sol_duration                     double,        
 haloperidol_sol_dur_units                    varchar(50),   
 haloperidol_sol_route                        varchar(50),   
 fluphenazine_oily_sol_dose                   double,        
 fluphenazine_oily_sol_dose_units             varchar(50),   
 fluphenazine_oily_sol_freq                   varchar(50),   
 fluphenazine_oily_sol_duration               double,        
 fluphenazine_oily_sol_dur_units              varchar(50),   
 fluphenazine_oily_sol_route                  varchar(50),   
 carbamazepine_tab_dose                       double,        
 carbamazepine_tab_dose_units                 varchar(50),   
 carbamazepine_tab_freq                       varchar(50),   
 carbamazepine_tab_duration                   double,        
 carbamazepine_tab_dur_units                  varchar(50),   
 carbamazepine_tab_route                      varchar(50),   
 sodium_valproate_tab_dose                    double,        
 sodium_valproate_tab_dose_units              varchar(50),   
 sodium_valproate_tab_freq                    varchar(50),   
 sodium_valproate_tab_duration                double,        
 sodium_valproate_tab_dur_units               varchar(50),   
 sodium_valproate_tab_route                   varchar(50),    
 sodium_valproate_sol_dose                    double,        
 sodium_valproate_sol_dose_units              varchar(50),   
 sodium_valproate_sol_freq                    varchar(50),   
 sodium_valproate_sol_duration                double,        
 sodium_valproate_sol_dur_units               varchar(50),   
 sodium_valproate_sol_route                   varchar(50),   
 risperidone_tab_dose                         double,        
 risperidone_tab_dose_units                   varchar(50),   
 risperidone_tab_freq                         varchar(50),   
 risperidone_tab_duration                     double,        
 risperidone_tab_dur_units                    varchar(50),   
 risperidone_tab_route                        varchar(50),   
 fluoxetine_hydrochloride_tab_dose            double,        
 fluoxetine_hydrochloride_tab_dose_units      varchar(50),   
 fluoxetine_hydrochloride_tab_freq            varchar(50),   
 fluoxetine_hydrochloride_tab_duration        double,        
 fluoxetine_hydrochloride_tab_dur_units       varchar(50),   
 fluoxetine_hydrochloride_tab_route           varchar(50),    
 olanzapine_5mg_tab_dose                      double,        
 olanzapine_5mg_tab_dose_units                varchar(50),   
 olanzapine_5mg_tab_freq                      varchar(50),   
 olanzapine_5mg_tab_duration                  double,        
 olanzapine_5mg_tab_dur_units                 varchar(50),   
 olanzapine_5mg_tab_route                     varchar(50),   
 olanzapine_10mg_tab_dose                     double,        
 olanzapine_10mg_tab_dose_units               varchar(50),   
 olanzapine_10mg_tab_freq                     varchar(50),   
 olanzapine_10mg_tab_duration                 double,        
 olanzapine_10mg_tab_dur_units                varchar(50),   
 olanzapine_10mg_tab_route                    varchar(50),   
 diphenhydramine_hydrochloride_tab_dose       double,        
 diphenhydramine_hydrochloride_tab_dose_units varchar(50),   
 diphenhydramine_hydrochloride_tab_freq       varchar(50),   
 diphenhydramine_hydrochloride_tab_duration   double,        
 diphenhydramine_hydrochloride_tab_dur_units  varchar(50),   
 diphenhydramine_hydrochloride_tab_route      varchar(50),   
 diphenhydramine_hydrochloride_sol_dose       double,        
 diphenhydramine_hydrochloride_sol_dose_units varchar(50),   
 diphenhydramine_hydrochloride_sol_freq       varchar(50),   
 diphenhydramine_hydrochloride_sol_duration   double,        
 diphenhydramine_hydrochloride_sol_dur_units  varchar(50),   
 diphenhydramine_hydrochloride_sol_route      varchar(50),    
 phenobarbital_30mg_tab_dose                  double,        
 phenobarbital_30mg_tab_dose_units            varchar(50),   
 phenobarbital_30mg_tab_freq                  varchar(50),   
 phenobarbital_30mg_tab_duration              double,        
 phenobarbital_30mg_tab_dur_units             varchar(50),   
 phenobarbital_30mg_tab_route                 varchar(50),   
 phenobarbital_50mg_tab_dose                  double,        
 phenobarbital_50mg_tab_dose_units            varchar(50),   
 phenobarbital_50mg_tab_freq                  varchar(50),   
 phenobarbital_50mg_tab_duration              double,        
 phenobarbital_50mg_tab_dur_units             varchar(50),   
 phenobarbital_50mg_tab_route                 varchar(50),   
 phenobarbital_sol_dose                       double,        
 phenobarbital_sol_dose_units                 varchar(50),   
 phenobarbital_sol_freq                       varchar(50),   
 phenobarbital_sol_duration                   double,        
 phenobarbital_sol_dur_units                  varchar(50),   
 phenobarbital_sol_route                      varchar(50),    
 phenytoin_sodium_tab_dose                    double,        
 phenytoin_sodium_tab_dose_units              varchar(50),   
 phenytoin_sodium_tab_freq                    varchar(50),   
 phenytoin_sodium_tab_duration                double,        
 phenytoin_sodium_tab_dur_units               varchar(50),   
 phenytoin_sodium_tab_route                   varchar(50),   
 phenytoin_sodium_sol_dose                    double,        
 phenytoin_sodium_sol_dose_units              varchar(50),   
 phenytoin_sodium_sol_freq                    varchar(50),   
 phenytoin_sodium_sol_duration                double,        
 phenytoin_sodium_sol_dur_units               varchar(50),   
 phenytoin_sodium_sol_route                   varchar(50),   
 amitriptyline_hydrochloride_tab_dose         double,        
 amitriptyline_hydrochloride_tab_dose_units   varchar(50),   
 amitriptyline_hydrochloride_tab_freq         varchar(50),   
 amitriptyline_hydrochloride_tab_duration     double,        
 amitriptyline_hydrochloride_tab_dur_units    varchar(50),   
 amitriptyline_hydrochloride_tab_route        varchar(50),    
 diazepam_tab_dose                            double,        
 diazepam_tab_dose_units                      varchar(50),   
 diazepam_tab_freq                            varchar(50),   
 diazepam_tab_duration                        double,        
 diazepam_tab_dur_units                       varchar(50),   
 diazepam_tab_route                           varchar(50),   
 diazepam_sol_dose                            double,        
 diazepam_sol_dose_units                      varchar(50),   
 diazepam_sol_freq                            varchar(50),   
 diazepam_sol_duration                        double,        
 diazepam_sol_dur_units                       varchar(50),   
 diazepam_sol_route                           varchar(50),   
 trihexyphenidyl_tab_dose                     double,        
 trihexyphenidyl_tab_dose_units               varchar(50),   
 trihexyphenidyl_tab_freq                     varchar(50),   
 trihexyphenidyl_tab_duration                 double,        
 trihexyphenidyl_tab_dur_units                varchar(50),   
 trihexyphenidyl_tab_route                    varchar(50),    
 mirtazapine_15mg_tab_dose                    double,        
 mirtazapine_15mg_tab_dose_units              varchar(50),   
 mirtazapine_15mg_tab_freq                    varchar(50),   
 mirtazapine_15mg_tab_duration                double,        
 mirtazapine_15mg_tab_dur_units               varchar(50),   
 mirtazapine_15mg_tab_route                   varchar(50),   
 mirtazapine_30mg_tab_dose                    double,        
 mirtazapine_30mg_tab_dose_units              varchar(50),   
 mirtazapine_30mg_tab_freq                    varchar(50),   
 mirtazapine_30mg_tab_duration                double,        
 mirtazapine_30mg_tab_dur_units               varchar(50),   
 mirtazapine_30mg_tab_route                   varchar(50),   
 quetiapine_fumarate_tab_dose                 double,        
 quetiapine_fumarate_tab_dose_units           varchar(50),   
 quetiapine_fumarate_tab_freq                 varchar(50),   
 quetiapine_fumarate_tab_duration             double,        
 quetiapine_fumarate_tab_dur_units            varchar(50),   
 quetiapine_fumarate_tab_route                varchar(50),   
 additional_medication_comments               text,          
 assigned_chw                                 varchar(50),   
 return_visit_date                            datetime,
 index_asc                                    int,
 index_desc                                   int);  

-- load temporary table with all mh encounters within the date range 
insert into temp_mh (
    patient_id,
    encounter_id,
    encounter_datetime,
    encounter_type,
    visit_id,
    datetime_entered,
    creator,
    location_id,
    encounter_location,
    age_at_encounter
)
select
    e.patient_id,
    e.encounter_id,
    e.encounter_datetime,
    et.name,
    e.visit_id,
    e.date_created,
    e.creator,
    e.location_id,
    l.name,
    TIMESTAMPDIFF(YEAR, p.birthdate, e.encounter_datetime)
from
    encounter e
left join encounter_type et on et.encounter_type_id = e.encounter_type
left join location l on l.location_id = e.location_id
left join person p on p.person_id = e.patient_id
where e.encounter_type in (@mhIntake, @mhFollowup)
and e.voided = 0;

create index temp_mh_patient on temp_mh(patient_id);
create index temp_mh_encounter_id on temp_mh(encounter_id);

-- user entered: the creators' non-voided names, then the preferred, then latest, as person_name_of_user() picks it (P6)
drop temporary table if exists temp_mh_user_names;
create temporary table temp_mh_user_names (index (user_id, preferred, date_created, person_name_id))
select u.user_id, pn.preferred, pn.date_created, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as name
from users u
inner join (select distinct creator from temp_mh) c on c.creator = u.user_id
inner join person_name pn on pn.person_id = u.person_id and pn.voided = 0;

update temp_mh t SET user_entered = (select n.name from temp_mh_user_names n where n.user_id = t.creator
	order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

-- demographics
-- emr_id: the patients' identifiers of the type read once, then the preferred, then latest, as patient_identifier() picks it
set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
drop temporary table if exists temp_mh_identifiers;
create temporary table temp_mh_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
select i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
from patient_identifier i
inner join patient_identifier_type pit on pit.patient_identifier_type_id = i.identifier_type
inner join (select distinct patient_id from temp_mh) t on t.patient_id = i.patient_id
where (pit.name = @primary_emr_uuid or pit.uuid = @primary_emr_uuid)
and i.voided = 0;

update temp_mh t set emr_id = (select i.identifier from temp_mh_identifiers i where i.patient_id = t.patient_id
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);
-- registration location: each patient's first registration encounter, found in one grouped pass, as loc_registered() picks it (P6)
set @registration_enc_type = (select encounter_type_id from encounter_type where uuid = '873f968a-73a8-4f9c-ac78-9f4778b751b6');
drop temporary table if exists temp_first_registration;
create temporary table temp_first_registration (patient_id int primary key, encounter_id int)
select e.patient_id, min(e.encounter_id) as encounter_id
from encounter e
inner join (select distinct patient_id as patient_id from temp_mh) p on p.patient_id = e.patient_id
where e.encounter_type = @registration_enc_type
and e.voided = 0
group by e.patient_id;
update temp_mh t
inner join temp_first_registration r on r.patient_id = t.patient_id
inner join encounter e on e.encounter_id = r.encounter_id
inner join location l on l.location_id = e.location_id
set t.location_registered = l.name;

-- address: the patients' non-voided addresses read once, then the preferred, then latest, as person_address() picks it
drop temporary table if exists temp_mh_addresses;
create temporary table temp_mh_addresses (index (person_id, preferred, date_created, person_address_id))
select a.person_id, a.preferred, a.date_created, a.person_address_id,
	concat(IFNULL(a.state_province,''), ',' ,IFNULL(a.city_village,''), ',', IFNULL(a.address3,''), ',', IFNULL(a.address1,''), ',',IFNULL(a.address2,'')) as address
from person_address a
inner join (select distinct patient_id from temp_mh) t on t.patient_id = a.person_id
where a.voided = 0;

update temp_mh t set address = (select a.address from temp_mh_addresses a where a.person_id = t.patient_id
	order by a.preferred desc, a.date_created desc, a.person_address_id desc limit 1);

-- provider: the encounters' providers' names, then the first encounter provider, as provider() picks it
drop temporary table if exists temp_mh_providers;
create temporary table temp_mh_providers (index (encounter_id, encounter_provider_id, person_name_id))
select ep.encounter_id, ep.encounter_provider_id, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as name
from encounter_provider ep
inner join temp_mh t on t.encounter_id = ep.encounter_id
inner join provider pv on pv.provider_id = ep.provider_id
inner join person_name pn on pn.person_id = pv.person_id and pn.voided = 0
where ep.voided = 0;

update temp_mh t set provider = (select p.name from temp_mh_providers p where p.encounter_id = t.encounter_id
	order by p.encounter_provider_id, p.person_name_id limit 1);

-- the patients' mental health programs read once, then the latest enrolled one the encounter falls in,
-- as patient_program_id_from_encounter() picks it
drop temporary table if exists temp_mh_programs;
create temporary table temp_mh_programs (index (patient_id, date_enrolled, patient_program_id))
select pp.patient_id, pp.patient_program_id, pp.date_enrolled, pp.date_completed
from patient_program pp
inner join (select distinct patient_id from temp_mh) t on t.patient_id = pp.patient_id
where pp.program_id = @mhProgramId;

update temp_mh t
set mh_program_id = (select pp.patient_program_id from temp_mh_programs pp
	where pp.patient_id = t.patient_id
	and date(pp.date_enrolled) <= date(t.encounter_datetime)
	and (date(pp.date_completed) >= date(t.encounter_datetime) or pp.date_completed is null)
	order by pp.date_enrolled desc, pp.patient_program_id desc limit 1);

-- obs level columns
DROP TEMPORARY TABLE IF EXISTS temp_obs;
create temporary table temp_obs
select o.obs_id, o.voided, o.obs_group_id, o.encounter_id, o.person_id, o.concept_id, o.value_coded, o.value_numeric, o.value_drug,
       o.value_text,o.value_datetime, o.comments, o.date_created, o.obs_datetime
from obs o
inner join temp_mh t on t.encounter_id = o.encounter_id
where o.voided = 0;

create index temp_obs_encs_ei on temp_obs(encounter_id);
create index temp_obs_encs_c1 on temp_obs(encounter_id, obs_group_id);
create index temp_obs_encs_c2 on temp_obs(encounter_id, concept_id);

-- referrals
set @rbc = concept_from_mapping('PIH','Role of referring person');
set @ocr = concept_from_mapping('PIH','Role of referring person');
set @rbf = concept_from_mapping('PIH','10635');
set @ofr = concept_from_mapping('PIH','Role of referring person');
set @other = concept_from_mapping('PIH','OTHER');
update temp_mh set referred_by_community = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @rbc,@locale);
update temp_mh set other_community_referral = obs_comments_from_temp_using_concept_id(encounter_id, @rbc, @other);
update temp_mh set referred_by_facility = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @rbf ,@locale);
update temp_mh set other_facility_referral = obs_comments_from_temp_using_concept_id(encounter_id, @rbf, @other);

-- patient History
set @hiv_test = concept_from_mapping('PIH','1040');
set @arv_start_date = concept_from_mapping('PIH','2516');
set @tb_smear_result = concept_from_mapping('PIH','3052');
set @extrapulmonary_tuberculosis = concept_from_mapping('PIH','1547');
set @alcohol_history = concept_from_mapping('PIH','1552');
set @alcohol_duration = concept_from_mapping('PIH','2241');
set @marijuana_history = concept_from_mapping('PIH','12391');
set @marijuana_duration = concept_from_mapping('PIH','13239');
set @kush_history = concept_from_mapping('PIH','20106');
set @kush_duration = concept_from_mapping('PIH','20109');
set @tramadol_history = concept_from_mapping('PIH','20107');
set @tramadol_duration = concept_from_mapping('PIH','20110');
set @other_drug_history = concept_from_mapping('PIH','2546');
set @other_drug_duration = concept_from_mapping('PIH','12997');
set @other_drug_name = concept_from_mapping('PIH','6489');
set @traditional_medicine_history = concept_from_mapping('PIH','13242');

update temp_mh set hiv_test = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @hiv_test, @locale);
update temp_mh set ARV_start_date = obs_value_datetime_from_temp_using_concept_id(encounter_id, @arv_start_date);
update temp_mh set TB_smear_result = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @tb_smear_result, @locale);
update temp_mh set extrapulmonary_tuberculosis = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @extrapulmonary_tuberculosis, @locale);
update temp_mh set alcohol_history = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @alcohol_history, @locale);
update temp_mh set alcohol_duration = obs_value_numeric_from_temp_using_concept_id(encounter_id, @alcohol_duration);
update temp_mh set marijuana_history = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @marijuana_history, @locale);
update temp_mh set marijuana_duration = obs_value_numeric_from_temp_using_concept_id(encounter_id, @marijuana_duration);
update temp_mh set kush_history = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @kush_history, @locale);
update temp_mh set kush_duration = obs_value_numeric_from_temp_using_concept_id(encounter_id, @kush_duration);
update temp_mh set tramadol_history = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @tramadol_history, @locale);
update temp_mh set tramadol_duration = obs_value_numeric_from_temp_using_concept_id(encounter_id, @tramadol_duration);
update temp_mh set other_drug_history = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @other_drug_history, @locale);
update temp_mh set other_drug_duration = obs_value_numeric_from_temp_using_concept_id(encounter_id, @other_drug_duration);
update temp_mh set other_drug_name = obs_value_text_from_temp_using_concept_id(encounter_id, @other_drug_name);
update temp_mh set traditional_medicine_history = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @traditional_medicine_history, @locale);

set @clinical_impressions = concept_from_mapping('PIH','1364');	
set @current_suicidal_attempt = concept_from_mapping('CIEL','148143');	
set @current_suicidal_ideation = concept_from_mapping('CIEL','125562');	
set @date_latest_suicidal_attempt = concept_from_mapping('CIEL','165530');	
set @family_behavioral_problems = concept_from_mapping('CIEL','152465');	
set @family_epilepsy = concept_from_mapping('CIEL','152450');	
set @family_mental_illness = concept_from_mapping('CIEL','140526');	
set @history_of_homelessness = concept_from_mapping('PIH','14697');	
set @housing_type = concept_from_mapping('CIEL','163577');	
set @interventions = concept_from_mapping('PIH','Mental health intervention');	
set @mental_state_exam_findings = concept_from_mapping('CIEL','163043');	
set @other_mental_state_exam_finding = concept_from_mapping('CIEL','163043');	
set @other_presenting_features = concept_from_mapping('PIH','11505');	
set @past_suicidal_attempt = concept_from_mapping('CIEL','129176');	
set @past_suicidal_ideation = concept_from_mapping('CIEL','165529');	

set @clinical_impressions = concept_from_mapping('PIH','1364');	
set @current_suicidal_attemp_using_concept_idt = concept_from_mapping('CIEL','148143');	
set @current_suicidal_ideation = concept_from_mapping('CIEL','125562');	
set @date_latest_suicidal_attemp_using_concept_idt = concept_from_mapping('CIEL','165530');	
set @family_behavioral_problems = concept_from_mapping('CIEL','152465');	
set @family_epilepsy = concept_from_mapping('CIEL','152450');	
set @family_mental_illness = concept_from_mapping('CIEL','140526');	
set @history_of_homelessness = concept_from_mapping('PIH','14697');	
set @housing_type = concept_from_mapping('CIEL','163577');	
set @interventions = concept_from_mapping('PIH','Mental health intervention');	
set @mental_state_exam_findings = concept_from_mapping('CIEL','163043');	
set @other_mental_state_exam_finding = concept_from_mapping('CIEL','163043');	
set @other_presenting_features = concept_from_mapping('PIH','11505');	
set @past_suicidal_attemp_using_concept_idt = concept_from_mapping('CIEL','129176');	
set @past_suicidal_ideation = concept_from_mapping('CIEL','165529');	
-- the concepts these columns used before SL-904 (4d09edb)
set @presenting_features = concept_from_mapping('PIH','11505');
set @psychosocial_counseling = concept_from_mapping('PIH','5490');

-- homeless
 update temp_mh set history_of_homelessness = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @history_of_homelessness, @locale);
 update temp_mh set housing_type = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @housing_type, @locale);

-- family history
update temp_mh set family_epilepsy = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @family_epilepsy, @locale);
update temp_mh set family_mental_illness = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @family_mental_illness, @locale);
update temp_mh set family_behavioral_problems = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @family_behavioral_problems, @locale);

-- presenting features
update temp_mh set presenting_features = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @presenting_features, @locale);
update temp_mh set other_presenting_features = obs_comments_from_temp_using_concept_id(encounter_id, @other_presenting_features, @other);

-- clinical impressions
update temp_mh set clinical_impressions = obs_value_text_from_temp_using_concept_id(encounter_id, @clinical_impressions );

-- mental state exam
update temp_mh set mental_state_exam_findings = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @mental_state_exam_findings, @locale);

-- other mental state finding
update temp_mh set other_mental_state_exam_finding = obs_comments_from_temp_using_concept_id(encounter_id, @other_mental_state_exam_finding, @other); 

-- suicidal evaluation
update temp_mh set past_suicidal_ideation = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @past_suicidal_ideation, @locale);
update temp_mh set past_suicidal_attempt = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @past_suicidal_attempt, @locale);
update temp_mh set current_suicidal_ideation = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @current_suicidal_ideation, @locale);
update temp_mh set current_suicidal_attempt = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @current_suicidal_attempt, @locale);
update temp_mh set date_latest_suicidal_attempt = obs_value_datetime_from_temp_using_concept_id(encounter_id, @date_latest_suicidal_attempt);
update temp_mh set psychosocial_counseling = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @psychosocial_counseling, @locale);

-- interventions
update temp_mh set interventions = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @interventions, @locale);





-- diagnoses
set @diagnosis = concept_from_mapping('PIH','10594');
set @psych_diagnosis_set = concept_from_mapping('PIH','HUM Psychological diagnosis');
set @other_diagnosis = concept_from_mapping('PIH','OTHER');

drop temporary table if exists temp_mh_diagnosis;
create temporary table temp_mh_diagnosis
(
 encounter_id       int,
 diagnosis_1        int,
 diagnosis_2        int,
 diagnosis_3        int,
 diagnosis_4        int,
 noncoded_obs_id    int,
 index (encounter_id)
);

-- the psychological diagnosis set's members, and the members of its member sets, found once (concept_in_set() looked them up for each obs)
drop temporary table if exists temp_psych_diagnosis_concepts;
create temporary table temp_psych_diagnosis_concepts (concept_id int primary key)
select cs.concept_id from concept_set cs where cs.concept_set = @psych_diagnosis_set
union
select cs2.concept_id from concept_set cs inner join concept_set cs2 on cs2.concept_set = cs.concept_id where cs.concept_set = @psych_diagnosis_set;

-- a temporary table can be read only once per statement, hence one update per column
insert into temp_mh_diagnosis (encounter_id)
select encounter_id from temp_mh;

update temp_mh_diagnosis d set diagnosis_1 =
  (select o2.value_coded from temp_obs o2 where o2.encounter_id = d.encounter_id and o2.concept_id = @diagnosis
   and o2.value_coded in (select c.concept_id from temp_psych_diagnosis_concepts c) order by o2.obs_id limit 1 offset 0);
update temp_mh_diagnosis d set diagnosis_2 =
  (select o2.value_coded from temp_obs o2 where o2.encounter_id = d.encounter_id and o2.concept_id = @diagnosis
   and o2.value_coded in (select c.concept_id from temp_psych_diagnosis_concepts c) order by o2.obs_id limit 1 offset 1);
update temp_mh_diagnosis d set diagnosis_3 =
  (select o2.value_coded from temp_obs o2 where o2.encounter_id = d.encounter_id and o2.concept_id = @diagnosis
   and o2.value_coded in (select c.concept_id from temp_psych_diagnosis_concepts c) order by o2.obs_id limit 1 offset 2);
update temp_mh_diagnosis d set diagnosis_4 =
  (select o2.value_coded from temp_obs o2 where o2.encounter_id = d.encounter_id and o2.concept_id = @diagnosis
   and o2.value_coded in (select c.concept_id from temp_psych_diagnosis_concepts c) order by o2.obs_id limit 1 offset 3);
update temp_mh_diagnosis d set noncoded_obs_id =
  (select o2.obs_id from temp_obs o2 where o2.encounter_id = d.encounter_id and o2.concept_id = @diagnosis
   and o2.value_coded = @other_diagnosis order by o2.obs_datetime desc, o2.obs_id desc limit 1);

create index temp_obs_encs_oi on temp_obs(obs_id);

update temp_mh t
inner join temp_mh_diagnosis d on d.encounter_id = t.encounter_id
left outer join temp_obs o on o.obs_id = d.noncoded_obs_id
set t.diagnosis_1 = concept_name(d.diagnosis_1, @locale),
    t.diagnosis_2 = concept_name(d.diagnosis_2, @locale),
    t.diagnosis_3 = concept_name(d.diagnosis_3, @locale),
    t.diagnosis_4 = concept_name(d.diagnosis_4, @locale),
    t.noncoded_diagnosis = o.comments;

-- improvement
set @seizure_frequency = concept_from_mapping('PIH','6797');
set @CGI_S = concept_from_mapping('PIH','Mental Health CGI-S');
set @CGI_I = concept_from_mapping('PIH','Mental Health CGI-I');
set @CGI_E = concept_from_mapping('PIH','163224');
update temp_mh set seizure_frequency = obs_value_numeric_from_temp_using_concept_id(encounter_id, @seizure_frequency );
update temp_mh set CGI_S = obs_value_numeric_from_temp_using_concept_id(encounter_id, @CGI_S);
update temp_mh set CGI_I = obs_value_numeric_from_temp_using_concept_id(encounter_id, @CGI_I);
update temp_mh set CGI_E = obs_value_numeric_from_temp_using_concept_id(encounter_id, @CGI_E);

-- medication
set @qty = concept_from_mapping('CIEL','160856');
set @dose_units = concept_from_mapping('PIH','10744');
set @freq = concept_from_mapping('PIH','9363');
set @duration = concept_from_mapping('CIEL','159368');
set @dur_units = concept_from_mapping('PIH','6412');
set @route = concept_from_mapping('PIH','12651');

-- each encounter's latest obs group per drug answer (as obs_group_id_with_drug_answer), and its values, once
drop temporary table if exists temp_drug_obs;
create temporary table temp_drug_obs
select obs_id, encounter_id, value_drug, obs_group_id, obs_datetime from temp_obs where value_drug is not null;
create index temp_drug_obs_ed on temp_drug_obs(encounter_id, value_drug, obs_datetime, obs_id);
create index temp_obs_encs_gc on temp_obs(obs_group_id, concept_id);

drop temporary table if exists temp_drug_values;
create temporary table temp_drug_values
(
 encounter_id int,
 drug_id      int,
 obs_group_id int,
 dose         double,
 dose_units   text,
 freq         text,
 duration     double,
 dur_units    text,
 route        text,
 index (encounter_id, drug_id)
);

insert into temp_drug_values (encounter_id, drug_id, obs_group_id)
select d.encounter_id, d.value_drug,
       (select o.obs_group_id from temp_drug_obs o
        where o.encounter_id = d.encounter_id and o.value_drug = d.value_drug
        order by o.obs_datetime desc, o.obs_id desc limit 1)
from (select distinct encounter_id, value_drug from temp_obs where value_drug is not null) d;

update temp_drug_values v set dose =
  (select o.value_numeric from temp_obs o where o.obs_group_id = v.obs_group_id and o.concept_id = @qty
   order by o.obs_datetime desc, o.obs_id desc limit 1);
update temp_drug_values v set dose_units =
  (select group_concat(distinct concept_name(o.value_coded, @locale) order by concept_name(o.value_coded, @locale) separator ' | ')
   from temp_obs o where o.obs_group_id = v.obs_group_id and o.concept_id = @dose_units);
update temp_drug_values v set freq =
  (select group_concat(distinct concept_name(o.value_coded, @locale) order by concept_name(o.value_coded, @locale) separator ' | ')
   from temp_obs o where o.obs_group_id = v.obs_group_id and o.concept_id = @freq);
update temp_drug_values v set duration =
  (select o.value_numeric from temp_obs o where o.obs_group_id = v.obs_group_id and o.concept_id = @duration
   order by o.obs_datetime desc, o.obs_id desc limit 1);
update temp_drug_values v set dur_units =
  (select group_concat(distinct concept_name(o.value_coded, @locale) order by concept_name(o.value_coded, @locale) separator ' | ')
   from temp_obs o where o.obs_group_id = v.obs_group_id and o.concept_id = @dur_units);
update temp_drug_values v set route =
  (select group_concat(distinct concept_name(o.value_coded, @locale) order by concept_name(o.value_coded, @locale) separator ' | ')
   from temp_obs o where o.obs_group_id = v.obs_group_id and o.concept_id = @route);

set @drug_id = drugId('6a2a96d1-c01f-48d3-b3b9-2741bce4e064');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.chlorpromazine_hydrochloride_tab_dose = v.dose, t.chlorpromazine_hydrochloride_tab_dose_units = v.dose_units, t.chlorpromazine_hydrochloride_tab_freq = v.freq,
    t.chlorpromazine_hydrochloride_tab_duration = v.duration, t.chlorpromazine_hydrochloride_tab_dur_units = v.dur_units, t.chlorpromazine_hydrochloride_tab_route = v.route;

set @drug_id = drugId('526d37fd-d378-441d-8af4-423a46447cbc');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.chlorpromazine_hydrochloride_sol_dose = v.dose, t.chlorpromazine_hydrochloride_sol_dose_units = v.dose_units, t.chlorpromazine_hydrochloride_sol_freq = v.freq,
    t.chlorpromazine_hydrochloride_sol_duration = v.duration, t.chlorpromazine_hydrochloride_sol_dur_units = v.dur_units, t.chlorpromazine_hydrochloride_sol_route = v.route;

set @drug_id = drugId('671d7b24-6266-4af5-a998-4997f2cd6d48');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.haloperidol_oily_sol_dose = v.dose, t.haloperidol_oily_sol_dose_units = v.dose_units, t.haloperidol_oily_sol_freq = v.freq,
    t.haloperidol_oily_sol_duration = v.duration, t.haloperidol_oily_sol_dur_units = v.dur_units, t.haloperidol_oily_sol_route = v.route;

set @drug_id = drugId('23f2d94b-3072-4e86-b737-d5ccded81bc0');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.haloperidol_tab_dose = v.dose, t.haloperidol_tab_dose_units = v.dose_units, t.haloperidol_tab_freq = v.freq,
    t.haloperidol_tab_duration = v.duration, t.haloperidol_tab_dur_units = v.dur_units, t.haloperidol_tab_route = v.route;

set @drug_id = drugId('a8541367-1eb0-4144-9cc7-41a909902d5d');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.haloperidol_sol_dose = v.dose, t.haloperidol_sol_dose_units = v.dose_units, t.haloperidol_sol_freq = v.freq,
    t.haloperidol_sol_duration = v.duration, t.haloperidol_sol_dur_units = v.dur_units, t.haloperidol_sol_route = v.route;

set @drug_id = drugId('fd58488b-b6ee-4a73-bf77-ab1eb44ec0b7');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.fluphenazine_oily_sol_dose = v.dose, t.fluphenazine_oily_sol_dose_units = v.dose_units, t.fluphenazine_oily_sol_freq = v.freq,
    t.fluphenazine_oily_sol_duration = v.duration, t.fluphenazine_oily_sol_dur_units = v.dur_units, t.fluphenazine_oily_sol_route = v.route;

set @drug_id = drugId('e371d811-d32c-4f6e-8493-2fa667b7b44c');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.carbamazepine_tab_dose = v.dose, t.carbamazepine_tab_dose_units = v.dose_units, t.carbamazepine_tab_freq = v.freq,
    t.carbamazepine_tab_duration = v.duration, t.carbamazepine_tab_dur_units = v.dur_units, t.carbamazepine_tab_route = v.route;

set @drug_id = drugId('09b9f018-6aa5-4bcf-9292-d74e07707591');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.sodium_valproate_tab_dose = v.dose, t.sodium_valproate_tab_dose_units = v.dose_units, t.sodium_valproate_tab_freq = v.freq,
    t.sodium_valproate_tab_duration = v.duration, t.sodium_valproate_tab_dur_units = v.dur_units, t.sodium_valproate_tab_route = v.route;

set @drug_id = drugId('355b9a8a-6e4e-4db8-a2cd-64f61456ef53');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.sodium_valproate_sol_dose = v.dose, t.sodium_valproate_sol_dose_units = v.dose_units, t.sodium_valproate_sol_freq = v.freq,
    t.sodium_valproate_sol_duration = v.duration, t.sodium_valproate_sol_dur_units = v.dur_units, t.sodium_valproate_sol_route = v.route;

set @drug_id = drugId('bb5094d6-efdd-458e-ab4e-f9916cd904ab');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.risperidone_tab_dose = v.dose, t.risperidone_tab_dose_units = v.dose_units, t.risperidone_tab_freq = v.freq,
    t.risperidone_tab_duration = v.duration, t.risperidone_tab_dur_units = v.dur_units, t.risperidone_tab_route = v.route;

set @drug_id = drugId('7f7178bd-a1f8-44dd-85a9-02e49065e56b');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.fluoxetine_hydrochloride_tab_dose = v.dose, t.fluoxetine_hydrochloride_tab_dose_units = v.dose_units, t.fluoxetine_hydrochloride_tab_freq = v.freq,
    t.fluoxetine_hydrochloride_tab_duration = v.duration, t.fluoxetine_hydrochloride_tab_dur_units = v.dur_units, t.fluoxetine_hydrochloride_tab_route = v.route;

set @drug_id = drugId('9c9f85ed-945a-4701-9c4e-1548023e68de');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.olanzapine_5mg_tab_dose = v.dose, t.olanzapine_5mg_tab_dose_units = v.dose_units, t.olanzapine_5mg_tab_freq = v.freq,
    t.olanzapine_5mg_tab_duration = v.duration, t.olanzapine_5mg_tab_dur_units = v.dur_units, t.olanzapine_5mg_tab_route = v.route;

set @drug_id = drugId('6192369d-c0fe-4d11-86b9-7765940ae73d');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.olanzapine_10mg_tab_dose = v.dose, t.olanzapine_10mg_tab_dose_units = v.dose_units, t.olanzapine_10mg_tab_freq = v.freq,
    t.olanzapine_10mg_tab_duration = v.duration, t.olanzapine_10mg_tab_dur_units = v.dur_units, t.olanzapine_10mg_tab_route = v.route;

set @drug_id = drugId('81694757-3336-4195-ac6b-ea574b9b8597');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.diphenhydramine_hydrochloride_tab_dose = v.dose, t.diphenhydramine_hydrochloride_tab_dose_units = v.dose_units, t.diphenhydramine_hydrochloride_tab_freq = v.freq,
    t.diphenhydramine_hydrochloride_tab_duration = v.duration, t.diphenhydramine_hydrochloride_tab_dur_units = v.dur_units, t.diphenhydramine_hydrochloride_tab_route = v.route;

set @drug_id = drugId('b476d417-800f-4e2e-89ec-09de8fd07607');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.diphenhydramine_hydrochloride_sol_dose = v.dose, t.diphenhydramine_hydrochloride_sol_dose_units = v.dose_units, t.diphenhydramine_hydrochloride_sol_freq = v.freq,
    t.diphenhydramine_hydrochloride_sol_duration = v.duration, t.diphenhydramine_hydrochloride_sol_dur_units = v.dur_units, t.diphenhydramine_hydrochloride_sol_route = v.route;

set @drug_id = drugId('c6a90f40-fce4-11e9-8f0b-362b9e155667');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.phenobarbital_30mg_tab_dose = v.dose, t.phenobarbital_30mg_tab_dose_units = v.dose_units, t.phenobarbital_30mg_tab_freq = v.freq,
    t.phenobarbital_30mg_tab_duration = v.duration, t.phenobarbital_30mg_tab_dur_units = v.dur_units, t.phenobarbital_30mg_tab_route = v.route;

set @drug_id = drugId('9a499fca-699e-4809-8175-732ef43d5c14');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.phenobarbital_50mg_tab_dose = v.dose, t.phenobarbital_50mg_tab_dose_units = v.dose_units, t.phenobarbital_50mg_tab_freq = v.freq,
    t.phenobarbital_50mg_tab_duration = v.duration, t.phenobarbital_50mg_tab_dur_units = v.dur_units, t.phenobarbital_50mg_tab_route = v.route;

set @drug_id = drugId('4eb3c71f-b716-4f01-beb7-394cebd6c191');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.phenobarbital_sol_dose = v.dose, t.phenobarbital_sol_dose_units = v.dose_units, t.phenobarbital_sol_freq = v.freq,
    t.phenobarbital_sol_duration = v.duration, t.phenobarbital_sol_dur_units = v.dur_units, t.phenobarbital_sol_route = v.route;

set @drug_id = drugId('34dd5905-c28d-4cf8-8ebe-0b83e5093e17');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.phenytoin_sodium_tab_dose = v.dose, t.phenytoin_sodium_tab_dose_units = v.dose_units, t.phenytoin_sodium_tab_freq = v.freq,
    t.phenytoin_sodium_tab_duration = v.duration, t.phenytoin_sodium_tab_dur_units = v.dur_units, t.phenytoin_sodium_tab_route = v.route;

set @drug_id = drugId('d8297181-0a3f-48fc-89c5-cc283e5a8d42');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.phenytoin_sodium_sol_dose = v.dose, t.phenytoin_sodium_sol_dose_units = v.dose_units, t.phenytoin_sodium_sol_freq = v.freq,
    t.phenytoin_sodium_sol_duration = v.duration, t.phenytoin_sodium_sol_dur_units = v.dur_units, t.phenytoin_sodium_sol_route = v.route;

set @drug_id = drugId('5edb194a-70bf-4fbf-b2ca-4dce586af7f3');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.amitriptyline_hydrochloride_tab_dose = v.dose, t.amitriptyline_hydrochloride_tab_dose_units = v.dose_units, t.amitriptyline_hydrochloride_tab_freq = v.freq,
    t.amitriptyline_hydrochloride_tab_duration = v.duration, t.amitriptyline_hydrochloride_tab_dur_units = v.dur_units, t.amitriptyline_hydrochloride_tab_route = v.route;

set @drug_id = drugId('39d7a7ee-b0ff-48e0-a7ca-685688147c8f');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.diazepam_tab_dose = v.dose, t.diazepam_tab_dose_units = v.dose_units, t.diazepam_tab_freq = v.freq,
    t.diazepam_tab_duration = v.duration, t.diazepam_tab_dur_units = v.dur_units, t.diazepam_tab_route = v.route;

set @drug_id = drugId('923e3e90-8b5c-4ae6-b17f-b6d547803437');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.diazepam_sol_dose = v.dose, t.diazepam_sol_dose_units = v.dose_units, t.diazepam_sol_freq = v.freq,
    t.diazepam_sol_duration = v.duration, t.diazepam_sol_dur_units = v.dur_units, t.diazepam_sol_route = v.route;

set @drug_id = drugId('8893bad4-a63d-4da6-9d10-96f709b20173');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.trihexyphenidyl_tab_dose = v.dose, t.trihexyphenidyl_tab_dose_units = v.dose_units, t.trihexyphenidyl_tab_freq = v.freq,
    t.trihexyphenidyl_tab_duration = v.duration, t.trihexyphenidyl_tab_dur_units = v.dur_units, t.trihexyphenidyl_tab_route = v.route;

set @drug_id = drugId('cd09b1b3-ceed-436c-bb57-3e5ca1684c86');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.mirtazapine_15mg_tab_dose = v.dose, t.mirtazapine_15mg_tab_dose_units = v.dose_units, t.mirtazapine_15mg_tab_freq = v.freq,
    t.mirtazapine_15mg_tab_duration = v.duration, t.mirtazapine_15mg_tab_dur_units = v.dur_units, t.mirtazapine_15mg_tab_route = v.route;

set @drug_id = drugId('95dbfe7e-68ac-485c-af73-9057cbe591b2');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.mirtazapine_30mg_tab_dose = v.dose, t.mirtazapine_30mg_tab_dose_units = v.dose_units, t.mirtazapine_30mg_tab_freq = v.freq,
    t.mirtazapine_30mg_tab_duration = v.duration, t.mirtazapine_30mg_tab_dur_units = v.dur_units, t.mirtazapine_30mg_tab_route = v.route;

set @drug_id = drugId('66ca3d3e-f594-403b-823c-8b6104738b6f');
update temp_mh t inner join temp_drug_values v on v.encounter_id = t.encounter_id and v.drug_id = @drug_id
set t.quetiapine_fumarate_tab_dose = v.dose, t.quetiapine_fumarate_tab_dose_units = v.dose_units, t.quetiapine_fumarate_tab_freq = v.freq,
    t.quetiapine_fumarate_tab_duration = v.duration, t.quetiapine_fumarate_tab_dur_units = v.dur_units, t.quetiapine_fumarate_tab_route = v.route;

set @med_comments = concept_from_mapping('PIH','10637');
update temp_mh set additional_medication_comments = obs_value_text_from_temp_using_concept_id(encounter_id, @med_comments);

-- outcome

set @asgn_chw = concept_from_mapping('PIH','3293');
set @ret_visit = concept_from_mapping('PIH','5096');
update temp_mh set assigned_chw = obs_value_coded_list_from_temp_using_concept_id(encounter_id, @asgn_chw, @locale);
update temp_mh set return_visit_date = obs_value_datetime_from_temp_using_concept_id(encounter_id, @ret_visit);
    
select 
    concat(@partition,"-",patient_id)  "patient_id",
    emr_id,
    location_registered,
    age_at_encounter,
    address,
    concat(@partition,"-",encounter_id)  "encounter_id",
    encounter_type,
    concat(@partition,"-",visit_id)  "visit_id",
    concat(@partition,"-",mh_program_id)  "mh_program_id",
    encounter_location,
    encounter_datetime,
    datetime_entered,
    user_entered,
    provider,
    referred_by_community,
    other_community_referral, 
    referred_by_facility,
    other_facility_referral,
    history_of_homelessness,
    housing_type, 
    hiv_test,
    ARV_start_date,
    TB_smear_result,
    extrapulmonary_tuberculosis,
    alcohol_history,
    alcohol_duration,
    marijuana_history,
    marijuana_duration,
    kush_history,
    kush_duration,
    tramadol_history,
    tramadol_duration, 
    other_drug_history,
    other_drug_duration,
    other_drug_name,
    traditional_medicine_history,
    family_epilepsy,
    family_mental_illness,
    family_behavioral_problems,
    presenting_features,
    other_presenting_features,
    clinical_impressions,
    mental_state_exam_findings,
    other_mental_state_exam_finding,
    past_suicidal_ideation,
    past_suicidal_attempt,
    current_suicidal_ideation,
    current_suicidal_attempt,
    date_latest_suicidal_attempt,
    psychosocial_counseling,
    interventions,
    diagnosis_1,
    diagnosis_2, 
    diagnosis_3,
    diagnosis_4,
    noncoded_diagnosis,
    seizure_frequency,
    CGI_S,
    CGI_I,
    CGI_E,
    chlorpromazine_hydrochloride_tab_dose,
    chlorpromazine_hydrochloride_tab_dose_units,
    chlorpromazine_hydrochloride_tab_freq,
    chlorpromazine_hydrochloride_tab_duration,
    chlorpromazine_hydrochloride_tab_dur_units,
    chlorpromazine_hydrochloride_tab_route,
    chlorpromazine_hydrochloride_sol_dose,
    chlorpromazine_hydrochloride_sol_dose_units,
    chlorpromazine_hydrochloride_sol_freq,
    chlorpromazine_hydrochloride_sol_duration,
    chlorpromazine_hydrochloride_sol_dur_units,
    chlorpromazine_hydrochloride_sol_route,
    haloperidol_oily_sol_dose,
    haloperidol_oily_sol_dose_units,
    haloperidol_oily_sol_freq,
    haloperidol_oily_sol_duration,
    haloperidol_oily_sol_dur_units,
    haloperidol_oily_sol_route,
    haloperidol_tab_dose,
    haloperidol_tab_dose_units,
    haloperidol_tab_freq,
    haloperidol_tab_duration,
    haloperidol_tab_dur_units,
    haloperidol_tab_route,
    haloperidol_sol_dose,
    haloperidol_sol_dose_units,
    haloperidol_sol_freq,
    haloperidol_sol_duration,
    haloperidol_sol_dur_units,
    haloperidol_sol_route,
    fluphenazine_oily_sol_dose,
    fluphenazine_oily_sol_dose_units,
    fluphenazine_oily_sol_freq,
    fluphenazine_oily_sol_duration,
    fluphenazine_oily_sol_dur_units,
    fluphenazine_oily_sol_route,
    carbamazepine_tab_dose,
    carbamazepine_tab_dose_units,
    carbamazepine_tab_freq,
    carbamazepine_tab_duration,
    carbamazepine_tab_dur_units,
    carbamazepine_tab_route,
    sodium_valproate_tab_dose,
    sodium_valproate_tab_dose_units,
    sodium_valproate_tab_freq,
    sodium_valproate_tab_duration,
    sodium_valproate_tab_dur_units,
    sodium_valproate_tab_route,   
    sodium_valproate_sol_dose,
    sodium_valproate_sol_dose_units,
    sodium_valproate_sol_freq,
    sodium_valproate_sol_duration,
    sodium_valproate_sol_dur_units,
    sodium_valproate_sol_route,
    risperidone_tab_dose,
    risperidone_tab_dose_units,
    risperidone_tab_freq,
    risperidone_tab_duration,
    risperidone_tab_dur_units,
    risperidone_tab_route,
    fluoxetine_hydrochloride_tab_dose,
    fluoxetine_hydrochloride_tab_dose_units,
    fluoxetine_hydrochloride_tab_freq,
    fluoxetine_hydrochloride_tab_duration,
    fluoxetine_hydrochloride_tab_dur_units,
    fluoxetine_hydrochloride_tab_route,  
    olanzapine_5mg_tab_dose,
    olanzapine_5mg_tab_dose_units,
    olanzapine_5mg_tab_freq,
    olanzapine_5mg_tab_duration,
    olanzapine_5mg_tab_dur_units,
    olanzapine_5mg_tab_route,
    olanzapine_10mg_tab_dose,
    olanzapine_10mg_tab_dose_units,
    olanzapine_10mg_tab_freq,
    olanzapine_10mg_tab_duration,
    olanzapine_10mg_tab_dur_units,
    olanzapine_10mg_tab_route,
    diphenhydramine_hydrochloride_tab_dose,
    diphenhydramine_hydrochloride_tab_dose_units,
    diphenhydramine_hydrochloride_tab_freq,
    diphenhydramine_hydrochloride_tab_duration,
    diphenhydramine_hydrochloride_tab_dur_units,
    diphenhydramine_hydrochloride_tab_route,
    diphenhydramine_hydrochloride_sol_dose,
    diphenhydramine_hydrochloride_sol_dose_units,
    diphenhydramine_hydrochloride_sol_freq,
    diphenhydramine_hydrochloride_sol_duration,
    diphenhydramine_hydrochloride_sol_dur_units,
    diphenhydramine_hydrochloride_sol_route,   
    phenobarbital_30mg_tab_dose,
    phenobarbital_30mg_tab_dose_units,
    phenobarbital_30mg_tab_freq,
    phenobarbital_30mg_tab_duration,
    phenobarbital_30mg_tab_dur_units,
    phenobarbital_30mg_tab_route,
    phenobarbital_50mg_tab_dose,
    phenobarbital_50mg_tab_dose_units,
    phenobarbital_50mg_tab_freq,
    phenobarbital_50mg_tab_duration,
    phenobarbital_50mg_tab_dur_units,
    phenobarbital_50mg_tab_route,
    phenobarbital_sol_dose,
    phenobarbital_sol_dose_units,
    phenobarbital_sol_freq,
    phenobarbital_sol_duration,
    phenobarbital_sol_dur_units,
    phenobarbital_sol_route,   
    phenytoin_sodium_tab_dose,
    phenytoin_sodium_tab_dose_units,
    phenytoin_sodium_tab_freq,
    phenytoin_sodium_tab_duration,
    phenytoin_sodium_tab_dur_units,
    phenytoin_sodium_tab_route,
    phenytoin_sodium_sol_dose,
    phenytoin_sodium_sol_dose_units,
    phenytoin_sodium_sol_freq,
    phenytoin_sodium_sol_duration,
    phenytoin_sodium_sol_dur_units,
    phenytoin_sodium_sol_route,
    amitriptyline_hydrochloride_tab_dose,
    amitriptyline_hydrochloride_tab_dose_units,
    amitriptyline_hydrochloride_tab_freq,
    amitriptyline_hydrochloride_tab_duration,
    amitriptyline_hydrochloride_tab_dur_units,
    amitriptyline_hydrochloride_tab_route,  
    diazepam_tab_dose,
    diazepam_tab_dose_units,
    diazepam_tab_freq,
    diazepam_tab_duration,
    diazepam_tab_dur_units,
    diazepam_tab_route,
    diazepam_sol_dose,
    diazepam_sol_dose_units,
    diazepam_sol_freq,
    diazepam_sol_duration,
    diazepam_sol_dur_units,
    diazepam_sol_route,
    trihexyphenidyl_tab_dose,
    trihexyphenidyl_tab_dose_units,
    trihexyphenidyl_tab_freq,
    trihexyphenidyl_tab_duration,
    trihexyphenidyl_tab_dur_units,
    trihexyphenidyl_tab_route,  
    mirtazapine_15mg_tab_dose,
    mirtazapine_15mg_tab_dose_units,
    mirtazapine_15mg_tab_freq,
    mirtazapine_15mg_tab_duration,
    mirtazapine_15mg_tab_dur_units,
    mirtazapine_15mg_tab_route,
    mirtazapine_30mg_tab_dose,
    mirtazapine_30mg_tab_dose_units,
    mirtazapine_30mg_tab_freq,
    mirtazapine_30mg_tab_duration,
    mirtazapine_30mg_tab_dur_units,
    mirtazapine_30mg_tab_route,
    quetiapine_fumarate_tab_dose,
    quetiapine_fumarate_tab_dose_units,
    quetiapine_fumarate_tab_freq,
    quetiapine_fumarate_tab_duration,
    quetiapine_fumarate_tab_dur_units,
    quetiapine_fumarate_tab_route,
    additional_medication_comments,
    assigned_chw,
    return_visit_date,
    index_asc,
    index_desc
from temp_mh;
