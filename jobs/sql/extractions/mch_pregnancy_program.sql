SET sql_safe_updates = 0;
SET SESSION group_concat_max_len = 100000;
set @partition = '${partitionNum}';

set @postpartum_state = (select program_workflow_state_id from program_workflow_state where uuid = 'a735b5f6-0b63-4d9a-ae2e-70d08c947aed');
set @anc_state = (select program_workflow_state_id from program_workflow_state where uuid = 'a83896bf-9094-4a3c-b843-e75509a52b32');
set @pregnancy_program_id = program('Pregnancy');
set @type_of_tx_workflow_id = (select program_workflow_id from program_workflow where uuid = '9a3f8252-1588-4f7b-b02c-9e99c437d4ef');


drop temporary table if exists temp_pregnancy_program;
create temporary table temp_pregnancy_program
(   patient_program_id                         int,
    emr_id                                     varchar(30),
    patient_id                                 int,    
    location_id                                int,
    reg_location                               varchar(255),
    date_enrolled                              date,
    date_completed                             date,
    outcome_concept_id                         int,
    outcome                                    varchar(255),
    current_state_concept_id                   int,
    current_state                              varchar(255),
	anc_start_date                             date,
	anc_end_date                               date,
	postpartum_start_date                      date,
	postpartum_end_date                        date,
	index_asc                                  int,
	index_desc                                 int);

insert into temp_pregnancy_program 
(patient_program_id, patient_id, location_id, date_enrolled, date_completed, outcome_concept_id)
select patient_program_id, patient_id, location_id, date_enrolled, date_completed, outcome_concept_id
from patient_program pp 
where pp.program_id = @pregnancy_program_id
and voided = 0;

create index temp_pregnancy_program_ppi on temp_pregnancy_program(patient_program_id);

set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
-- the patients' identifiers read once (P6), then each patient's preferred, then latest, as patient_identifier() picks it
set @primary_emr_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = @primary_emr_uuid);
DROP TEMPORARY TABLE IF EXISTS temp_patient_identifiers;
CREATE TEMPORARY TABLE temp_patient_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
SELECT i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
FROM patient_identifier i
WHERE i.voided = 0
AND i.identifier_type = @primary_emr_id_type
AND i.patient_id IN (SELECT patient_id FROM temp_pregnancy_program);

update temp_pregnancy_program t
set t.emr_id = (SELECT i.identifier FROM temp_patient_identifiers i WHERE i.patient_id = t.patient_id
              ORDER BY i.preferred DESC, i.date_created DESC, i.patient_identifier_id DESC LIMIT 1);

update temp_pregnancy_program t
inner join location l on l.location_id = t.location_id
set t.reg_location = l.name;
update temp_pregnancy_program set outcome = concept_name(outcome_concept_id, 'en');

-- the states of these enrollments read once (P6)
drop temporary table if exists temp_pregnancy_states;
create temporary table temp_pregnancy_states (index (patient_program_id, program_workflow_id, start_date, patient_state_id))
select ps.patient_state_id, ps.patient_program_id, ps.state, ps.start_date, ps.end_date, pws.concept_id, pws.program_workflow_id
from patient_state ps
inner join patient_program pp on pp.patient_program_id = ps.patient_program_id and pp.program_id = @pregnancy_program_id and pp.voided = 0
left join program_workflow_state pws on pws.program_workflow_state_id = ps.state
where ps.voided = 0;

update temp_pregnancy_program p set p.current_state_concept_id = (
    select ps.concept_id
    from temp_pregnancy_states ps
    where ps.patient_program_id = p.patient_program_id
    and ps.program_workflow_id = @type_of_tx_workflow_id
    and (ps.end_date is null or ps.end_date = p.date_completed)
    order by ps.start_date desc, ps.patient_state_id desc
    limit 1
);

update temp_pregnancy_program p set p.current_state = concept_name(current_state_concept_id, @locale); 

update temp_pregnancy_program p
inner join
	(select patient_program_id,
		max(case when state = @anc_state then start_date end) as anc_start_date,
		max(case when state = @anc_state then end_date end) as anc_end_date,
		max(case when state = @postpartum_state then start_date end) as postpartum_start_date,
		max(case when state = @postpartum_state then end_date end) as postpartum_end_date
	from temp_pregnancy_states
	group by patient_program_id) s on s.patient_program_id = p.patient_program_id
set p.anc_start_date = s.anc_start_date,
	p.anc_end_date = s.anc_end_date,
	p.postpartum_start_date = s.postpartum_start_date,
	p.postpartum_end_date = s.postpartum_end_date;

select
concat(@partition,'-',patient_program_id) as pregnancy_program_id,
emr_id,
concat(@partition,'-',patient_id) as patient_id,
reg_location,
date_enrolled,
date_completed,
outcome,
current_state,
anc_start_date,
anc_end_date,
postpartum_start_date,
postpartum_end_date,
index_asc,
index_desc
from temp_pregnancy_program;
