SET sql_safe_updates = 0;

DROP TEMPORARY TABLE IF EXISTS temp_users;

CREATE TEMPORARY TABLE temp_users (
    user_id             int,
    person_id           int,
    person_name_id      int,
    username            varchar(50),
    first_name          varchar(50),
    last_name           varchar(50),
    email               varchar(500),
    account_enabled     bit,
    created_date        datetime,
    created_by          varchar(50),
    provider_type       varchar(255),
    last_login_date     datetime,
    num_logins_recorded int,
    mfa_status          varchar(50)
);

INSERT INTO temp_users(user_id, person_id, username, account_enabled, created_date, created_by, email)
SELECT      u.user_id,
            u.person_id,
            ifnull(u.username, u.system_id),
            if(u.retired, false, true),
            u.date_created,
            ifnull(c.username, c.system_id),
            u.email
FROM        users u
LEFT JOIN   users c on c.user_id = u.creator
;

create index temp_users_ui on temp_users(user_id);
create index temp_users_pi on temp_users(person_id);

-- names: the users' non-voided names read once (P6), then the preferred, then latest, as person_given_name() picks it
DROP TEMPORARY TABLE IF EXISTS temp_users_names;
CREATE TEMPORARY TABLE temp_users_names (index (person_id, preferred, date_created, person_name_id))
SELECT      n.person_id, n.preferred, n.date_created, n.person_name_id
FROM        person_name n
INNER JOIN  (select distinct person_id from users) p on p.person_id = n.person_id
WHERE       n.voided = 0
;

UPDATE temp_users u SET u.person_name_id =
    (select n.person_name_id from temp_users_names n where n.person_id = u.person_id
    order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

UPDATE temp_users u INNER JOIN person_name n on n.person_name_id = u.person_name_id
SET u.first_name = n.given_name, u.last_name = n.family_name;

-- provider role names, from provider_role or, where that table doesn't exist, providermanagement_provider_role,
-- as provider_role_name() reads them, joined in one prepared insert
DROP TEMPORARY TABLE IF EXISTS temp_users_roles;
CREATE TEMPORARY TABLE temp_users_roles (provider_role_id int primary key, provider_role varchar(255));
SET @provider_role_table = IF(table_exists('provider_role'), 'provider_role', 'providermanagement_provider_role');
SET @provider_role_sql = CONCAT('INSERT INTO temp_users_roles ',
    'SELECT r.provider_role_id, pr.name ',
    'FROM (select distinct provider_role_id from provider where provider_role_id is not null) r ',
    'LEFT JOIN ', @provider_role_table, ' pr on pr.provider_role_id = r.provider_role_id');
PREPARE users_roles_stmt FROM @provider_role_sql;
EXECUTE users_roles_stmt;
DEALLOCATE PREPARE users_roles_stmt;

-- provider type of the person's latest provider (a person can have several)
UPDATE temp_users u
INNER JOIN  (select person_id, max(provider_id) as provider_id from provider group by person_id) lp on lp.person_id = u.person_id
INNER JOIN  provider p on p.provider_id = lp.provider_id
INNER JOIN  temp_users_roles r on r.provider_role_id = p.provider_role_id
SET u.provider_type = r.provider_role;

UPDATE temp_users u
INNER JOIN  (select user_id, max(event_datetime) as last_login_date, count(*) as num_logins
            from authentication_event_log
            where event_type = 'LOGIN_SUCCEEDED'
            group by user_id) l on l.user_id = u.user_id
SET u.last_login_date = l.last_login_date, u.num_logins_recorded = l.num_logins;
UPDATE temp_users u SET u.num_logins_recorded = 0 where u.num_logins_recorded is null;

-- as user_property_value(user_id, 'authentication.secondaryType', 'disabled') reads it
UPDATE temp_users u
LEFT JOIN   user_property p on p.user_id = u.user_id and p.property = 'authentication.secondaryType'
SET u.mfa_status = if(p.property_value is null or p.property_value = '', 'disabled', p.property_value);
UPDATE temp_users u SET u.mfa_status = 'question' where u.mfa_status = 'secret';
UPDATE temp_users u SET u.mfa_status = 'authenticator' where u.mfa_status = 'totp';

ALTER TABLE temp_users DROP COLUMN user_id, DROP COLUMN person_id, DROP COLUMN person_name_id;

-- Select all out of table
SELECT * FROM temp_users;