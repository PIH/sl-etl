set @partition = '${partitionNum}';
set @locale = global_property_value('default_locale', 'en');
set @pregnancyProgramId = (select program_id from program p where uuid = '6a5713c2-3fd5-46e7-8f25-36a0f7871e12');

drop temporary table if exists temp_ps;
create temporary table temp_ps
(pregnancy_program_state_id int(11) NOT NULL AUTO_INCREMENT, 
emr_id                      varchar(50),  
patient_id                  int(11),      
pregnancy_program_id        int(11),      
state_id                    int(11),      
state                       varchar(255), 
creator                     int(11),      
user_entered                varchar(255), 
date_entered                datetime,     
state_start_date            date,     
state_end_date              date,     
program_enrollment_date     datetime,         
program_completion_date     datetime,     
index_asc                   int,          
index_desc                  int,       
index_asc_patient_program   int,          
index_desc_patient_program  int,          
PRIMARY KEY (pregnancy_program_state_id)
);

insert into temp_ps (
	patient_id,
	pregnancy_program_id,
	state_id,
	creator,
	date_entered,
	state_start_date,
	state_end_date,
	program_enrollment_date,
	program_completion_date)
select pp.patient_id, 
	pp.patient_program_id, 
	ps.state, 
	ps.creator, 
	ps.date_created, 
	ps.start_date, 
	ps.end_date, 
	pp.date_enrolled, 
	pp.date_completed 
from patient_state ps
inner join patient_program pp on pp.patient_program_id = ps.patient_program_id 
	and pp.program_id  = @pregnancyProgramId
	and pp.voided = 0
where ps.voided = 0
order by ps.patient_state_id;

create index temp_ps_pi on temp_ps(patient_id);

-- the patients' identifiers read once (P6), then each patient's preferred, then latest, as patient_identifier() picks it
set @kgh_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = 'c09a1d24-7162-11eb-8aa6-0242ac110002');
DROP TEMPORARY TABLE IF EXISTS temp_patient_identifiers;
CREATE TEMPORARY TABLE temp_patient_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
SELECT i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
FROM patient_identifier i
WHERE i.voided = 0
AND i.identifier_type = @kgh_id_type
AND i.patient_id IN (SELECT patient_id FROM temp_ps);

UPDATE temp_ps t
SET t.emr_id = (SELECT i.identifier FROM temp_patient_identifiers i WHERE i.patient_id = t.patient_id
              ORDER BY i.preferred DESC, i.date_created DESC, i.patient_identifier_id DESC LIMIT 1);

-- the users' names read once (P6), then each user's preferred, then latest, as person_name_of_user() picks it
DROP TEMPORARY TABLE IF EXISTS temp_user_names;
CREATE TEMPORARY TABLE temp_user_names (index (user_id, preferred, date_created, person_name_id))
SELECT u.user_id, pn.preferred, pn.date_created, pn.person_name_id, pn.given_name, pn.family_name
FROM users u
INNER JOIN person_name pn ON pn.person_id = u.person_id AND pn.voided = 0
WHERE u.user_id IN (SELECT creator FROM temp_ps);

UPDATE temp_ps t
SET t.user_entered = (SELECT concat(n.given_name, ' ', n.family_name) FROM temp_user_names n WHERE n.user_id = t.creator
                    ORDER BY n.preferred DESC, n.date_created DESC, n.person_name_id DESC LIMIT 1);

update temp_ps t
inner join  program_workflow_state pws on t.state_id = pws.program_workflow_state_id
set state = concept_name(concept_id, @locale);

select
pregnancy_program_state_id,
emr_id,
concat(@partition, '-', patient_id) as patient_id,
concat(@partition, '-', pregnancy_program_id) as pregnancy_program_id,
state,
user_entered,
date_entered,
state_start_date,
state_end_date,
program_enrollment_date,
program_completion_date,
index_asc,          
index_desc,       
index_asc_patient_program,          
index_desc_patient_program
from temp_ps;
