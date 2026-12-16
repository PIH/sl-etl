set @partition = '${partitionNum}';

DROP temporary TABLE IF EXISTS temp_appointments;
create temporary table temp_appointments
(
    appointment_id       int,
    patient_id           int,
    emr_id               varchar(50),
    date_issued          date,
    location             varchar(255),
    service              varchar(50),
    type                 varchar(45),
    recurring            bit,
    appointment_datetime datetime,
    duration             int,
    provider_id          int,
    provider             varchar(255),
    status               varchar(45),
    note                 text,
    datetime_entered     datetime,
    creator              int,
    user_entered         varchar(255),
    index_asc            int,
    index_desc           int
);

insert into temp_appointments(
      appointment_id,
      patient_id,
 --     date_issued,
      location,
      service,
      type,
      recurring,
      appointment_datetime,
      duration,
      provider_id,
      status,
      note,
      datetime_entered,
      creator
)
select
    a.patient_appointment_id as appointment_id,
    a.patient_id,
--    date(a.date_appointment_scheduled) as date_issued,
    l.name as location,
    s.name as service,
    a.appointment_kind as type,
    0 as recurring,
    a.start_date_time as appointment_datetime,
    TIMESTAMPDIFF(MINUTE, a.start_date_time, a.end_date_time) as duration,
    a.provider_id,
    a.status,
    a.comments as note,
    a.date_created as datetime_entered,  
    a.creator
from patient_appointment a
inner join patient p on a.patient_id = p.patient_id
left join appointment_service s on a.appointment_service_id = s.appointment_service_id
left join location l on l.location_id = a.location_id
WHERE a.voided = 0 and p.voided = 0;

create index temp_appointments_ai on temp_appointments(appointment_id);

-- note the date_appointment_scheduled function will return the date appointement scheduled only if that column exists on the patient_appointment table
-- otherwise it will return null
-- the update statement can be moved into the insert statement above at some point after that column is added in all databases
-- the column is checked once (date_appointment_scheduled() checked it for every appointment), then one joined update
set @date_issued_column = if(column_exists('patient_appointment','date_appointment_scheduled'), 'date_appointment_scheduled', 'date_created');
set @date_issued_sql = concat('update temp_appointments t inner join patient_appointment a on a.patient_appointment_id = t.appointment_id set t.date_issued = date(a.', @date_issued_column, ')');
prepare date_issued_stmt from @date_issued_sql;
execute date_issued_stmt;
deallocate prepare date_issued_stmt;

set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
-- primary identifiers read once (P6), then the preferred, then latest, as patient_identifier() picks it
drop temporary table if exists temp_appt_identifiers;
create temporary table temp_appt_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
select i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
from patient_identifier i
inner join patient_identifier_type it on it.patient_identifier_type_id = i.identifier_type
inner join (select distinct patient_id from temp_appointments) p on p.patient_id = i.patient_id
where (it.name = @primary_emr_uuid or it.uuid = @primary_emr_uuid)
and i.voided = 0;

update temp_appointments a set emr_id =
	(select i.identifier from temp_appt_identifiers i where i.patient_id = a.patient_id
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

update temp_appointments a inner join patient_appointment_occurrence o on a.appointment_id = o.patient_appointment_id set a.recurring = 1;

-- user entered: the creators' names read once, then the preferred, then latest, as person_name_of_user() picks it
drop temporary table if exists temp_appt_user_names;
create temporary table temp_appt_user_names (index (user_id, preferred, date_created, person_name_id))
select u.user_id, pn.preferred, pn.date_created, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as user_name
from (select distinct creator from temp_appointments) c
inner join users u on u.user_id = c.creator
inner join person_name pn on pn.person_id = u.person_id
where pn.voided = 0;

update temp_appointments a set user_entered =
	(select n.user_name from temp_appt_user_names n where n.user_id = a.creator
	order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

-- providers: the appointment's own provider and its listed providers, each named once,
-- the preferred, then latest name, as provider_name_from_provider_id() picks it
drop temporary table if exists temp_appt_providers;
create temporary table temp_appt_providers (index (appointment_id))
select p.patient_appointment_id as appointment_id, p.provider_id
from patient_appointment_provider p
inner join temp_appointments a on a.appointment_id = p.patient_appointment_id
where p.response in ('AWAITING', 'ACCEPTED', 'TENTATIVE');

drop temporary table if exists temp_appt_provider_names;
create temporary table temp_appt_provider_names (provider_id int primary key, provider_name text)
select provider_id from temp_appointments where provider_id is not null
union
select provider_id from temp_appt_providers;

drop temporary table if exists temp_appt_provider_person_names;
create temporary table temp_appt_provider_person_names (index (provider_id, preferred, date_created, person_name_id))
select pv.provider_id, pn.preferred, pn.date_created, pn.person_name_id, concat(pn.given_name, ' ', pn.family_name) as provider_name
from provider pv
inner join temp_appt_provider_names t on t.provider_id = pv.provider_id
inner join person_name pn on pn.person_id = pv.person_id
where pn.voided = 0;

update temp_appt_provider_names t set provider_name =
	(select n.provider_name from temp_appt_provider_person_names n where n.provider_id = t.provider_id
	order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

update temp_appointments a
inner join temp_appt_provider_names n on n.provider_id = a.provider_id
set a.provider = n.provider_name;

update temp_appointments a
inner join
	(select p.appointment_id, group_concat(distinct n.provider_name order by n.provider_name separator ' | ') as provider_names
	from temp_appt_providers p
	inner join temp_appt_provider_names n on n.provider_id = p.provider_id
	group by p.appointment_id) g on g.appointment_id = a.appointment_id
set a.provider = g.provider_names
where a.provider is null;

select 
concat(@partition,'-',appointment_id) as appointment_id,
concat(@partition,'-',patient_id) as patient_id,
emr_id,
date_issued,
location,
service,
type,
recurring,
appointment_datetime,
duration,
provider,
status,
note,
datetime_entered,
user_entered,
index_asc,
index_desc
from temp_appointments;
