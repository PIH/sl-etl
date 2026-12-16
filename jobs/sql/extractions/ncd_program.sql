-- Last reviewed MS 8/1/2024

set @partition = '${partitionNum}';
set @ncd_program = (SELECT program_id FROM program p WHERE uuid = '515796ec-bf3a-11e7-abc4-cec278b6b50a');
set @ncdWorkflow = (select program_workflow_id from program_workflow where uuid = '51579bce-bf3a-11e7-abc4-cec278b6b50a');
SET @locale='en';

DROP TABLE IF EXISTS ncd_program;
CREATE TEMPORARY TABLE ncd_program
(
    patient_id           int,
    patient_program_id   int,
    emr_id               varchar(30),
    program_name         varchar(50),
    date_enrolled        date,
    date_completed       date,
    final_program_status varchar(100),
    clinical_status      varchar(50),
    user_entered         varchar(50),
    index_asc            int,
    index_desc           int
);

set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
insert into ncd_program(patient_id, patient_program_id, program_name, date_enrolled, date_completed, final_program_status, user_entered)
select  pp.patient_id,
        pp.patient_program_id,
		p.name,
		pp.date_enrolled,
		pp.date_completed,
		concept_name(pp.outcome_concept_id, @locale),
		ifnull(u.username, u.system_id)
from patient_program pp
inner join program p on pp.program_id = p.program_id
left join users u on u.user_id = pp.creator
where pp.voided = 0
AND pp.program_id = @ncd_program;

create index ncd_program_pi on ncd_program(patient_id);

-- emr_id: the patients' identifiers of the type read once (P6), then the preferred, then latest, as patient_identifier() picks it
drop temporary table if exists temp_ncd_program_ids;
create temporary table temp_ncd_program_ids (index (patient_id, preferred, date_created, patient_identifier_id))
select i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
from patient_identifier i
inner join patient_identifier_type t on t.patient_identifier_type_id = i.identifier_type
inner join (select distinct patient_id from ncd_program) n on n.patient_id = i.patient_id
where (t.name = @primary_emr_uuid or t.uuid = @primary_emr_uuid)
and i.voided = 0;

update ncd_program t set emr_id =
	(select i.identifier from temp_ncd_program_ids i where i.patient_id = t.patient_id
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

-- clinical_status: the programs' current workflow states read once, then the latest started, as currentProgramState() picks it
drop temporary table if exists temp_ncd_program_states;
create temporary table temp_ncd_program_states (index (patient_program_id, start_date, patient_state_id))
select ps.patient_program_id, ps.start_date, ps.patient_state_id, pws.concept_id
from patient_state ps
inner join program_workflow_state pws on ps.state = pws.program_workflow_state_id and pws.program_workflow_id = @ncdWorkflow
inner join patient_program pp on pp.voided = 0 and pp.patient_program_id = ps.patient_program_id
inner join ncd_program n on n.patient_program_id = ps.patient_program_id
where (ps.end_date is null or ps.end_date = pp.date_completed)
and ps.voided = 0;

update ncd_program t set clinical_status = concept_name(
	(select s.concept_id from temp_ncd_program_states s where s.patient_program_id = t.patient_program_id
	order by s.start_date desc, s.patient_state_id desc limit 1), @locale);

select 
	if(@partition REGEXP '^[0-9]+$' = 1,concat(@partition,'-',patient_program_id),patient_program_id) "ncd_program_id",
	if(@partition REGEXP '^[0-9]+$' = 1,concat(@partition,'-',patient_id),patient_id) "patient_id",
       emr_id,
       program_name,
       date_enrolled,
       date_completed,
       final_program_status,
       clinical_status,
       user_entered,
       index_asc,
       index_desc
from ncd_program;
