set @partition = '${partitionNum}';

SET @mother = (SELECT relationship_type_id FROM relationship_type WHERE uuid = '9a4b3b84-8a9f-11e8-9a94-a6cf71072f73');
SET @parent = (SELECT relationship_type_id FROM relationship_type WHERE uuid = '8d91a210-c2cc-11de-8d13-0010c6dffd0f');

drop temporary table if exists temp_mc_relation;
create temporary table temp_mc_relation
(
 relationship_id                    int PRIMARY KEY AUTO_INCREMENT,  
 emr_id                             varchar(255),         
 patient_id                         int,          
 patient_uuid                       char(38),     
 emr_id_mother                      varchar(255),         
 patient_id_mother                  int,          
 relationship_source                varchar(255),         
 creator                            int(11),      
 user_entered                       text,                 
 datetime_entered                   datetime,  
 child_dob                          datetime,
 child_age_at_relationship_creation double,       
 child_age_current                  double                
);

insert into temp_mc_relation(patient_id,patient_id_mother, creator, datetime_entered)
select person_b, person_a, creator, date_created
from relationship r
where relationship in (@mother, @parent)
and voided = 0
order by r.relationship_id;

-- delete rows where the "mother" is male
delete t from temp_mc_relation t 
inner join person p on t.patient_id_mother = p.person_id 
where gender = 'M';

-- update information from person table
update temp_mc_relation t 
inner join person p on t.patient_id = p.person_id 
set child_dob = p.birthdate; 

set @primary_emr_uuid = metadata_uuid('org.openmrs.module.emrapi', 'emr.primaryIdentifierType');
-- the children's and mothers' identifiers read once (P6), then each patient's preferred, then latest,
-- as patient_identifier() picks it
set @primary_emr_id_type = (select patient_identifier_type_id from patient_identifier_type where uuid = @primary_emr_uuid);
drop temporary table if exists temp_mc_patients;
create temporary table temp_mc_patients (patient_id int primary key);
insert ignore into temp_mc_patients select patient_id from temp_mc_relation;
insert ignore into temp_mc_patients select patient_id_mother from temp_mc_relation;

drop temporary table if exists temp_patient_identifiers;
create temporary table temp_patient_identifiers (index (patient_id, preferred, date_created, patient_identifier_id))
select i.patient_id, i.preferred, i.date_created, i.patient_identifier_id, i.identifier
from patient_identifier i
where i.voided = 0
and i.identifier_type = @primary_emr_id_type
and i.patient_id in (select patient_id from temp_mc_patients);

update temp_mc_relation t set emr_id =
	(select i.identifier from temp_patient_identifiers i where i.patient_id = t.patient_id
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

update temp_mc_relation t set emr_id_mother =
	(select i.identifier from temp_patient_identifiers i where i.patient_id = t.patient_id_mother
	order by i.preferred desc, i.date_created desc, i.patient_identifier_id desc limit 1);

-- the creators' names read once (P6), then each user's preferred, then latest, as person_name_of_user() picks it
drop temporary table if exists temp_user_names;
create temporary table temp_user_names (index (user_id, preferred, date_created, person_name_id))
select u.user_id, pn.preferred, pn.date_created, pn.person_name_id, pn.given_name, pn.family_name
from users u
inner join person_name pn on pn.person_id = u.person_id and pn.voided = 0
where u.user_id in (select creator from temp_mc_relation);

update temp_mc_relation t set user_entered =
	(select concat(n.given_name, ' ', n.family_name) from temp_user_names n where n.user_id = t.creator
	order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

update temp_mc_relation t
inner join person p on p.person_id = t.patient_id
set patient_uuid = p.uuid;

set @person_exists_question = concept_from_mapping('PIH','20150');

-- children registered on the delivery form: their uuids, read once and indexed
drop temporary table if exists temp_delivery_form_child;
create temporary table temp_delivery_form_child (patient_uuid varchar(255), index (patient_uuid));
insert into temp_delivery_form_child (patient_uuid)
select distinct o.comments from obs o where o.concept_id = @person_exists_question and o.voided = 0 and o.comments is not null;

create index temp_mc_relation_pu on temp_mc_relation(patient_uuid);

update temp_mc_relation t
inner join temp_delivery_form_child d on d.patient_uuid = t.patient_uuid
set relationship_source = 'Delivery Form';

update temp_mc_relation t
set relationship_source = 'Manual Input'
where relationship_source is null;

update temp_mc_relation t
set child_age_current = format(DATEDIFF(now(),child_dob)/365,2);

update temp_mc_relation t
set child_age_at_relationship_creation = format(DATEDIFF(datetime_entered,child_dob)/365,2);  

select 
 concat(@partition,"-",relationship_id) relationship_id,
 emr_id,
 concat(@partition,"-",patient_id) patient_id,
 emr_id_mother, 
 concat(@partition,"-",patient_id_mother) patient_id_mother,
 relationship_source, 
 user_entered,         
 datetime_entered,     
 child_age_at_relationship_creation,   
 child_age_current
from temp_mc_relation;
