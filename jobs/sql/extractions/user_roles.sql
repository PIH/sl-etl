SET sql_safe_updates = 0;

DROP TEMPORARY TABLE IF EXISTS temp_user_roles;

CREATE TEMPORARY TABLE temp_user_roles (
    user_id             int,
    username            varchar(50),
    first_name          varchar(50),
    last_name           varchar(50),
    role_type           varchar(50),
    role_value          varchar(255),
    account_enabled     bit,
    created_date        datetime,
    created_by          varchar(50),
    last_login_date     datetime,
    num_logins_recorded int
);

INSERT INTO temp_user_roles(user_id, role_type, role_value)
SELECT      ur.user_id, 'Application Role', substring_index(ur.role, 'Application Role: ', -1)
FROM        user_role ur
WHERE       ur.role like 'Application Role: %'
;

INSERT INTO temp_user_roles(user_id, role_type, role_value)
SELECT      ur.user_id, 'Privilege Level', substring_index(ur.role, 'Privilege Level: ', -1)
FROM        user_role ur
WHERE       ur.role like 'Privilege Level: %'
;

INSERT INTO temp_user_roles(user_id, role_type, role_value)
SELECT      ur.user_id, 'Privilege Level', ur.role
FROM        user_role ur
WHERE       ur.role not like 'Application Role: %' and ur.role not like 'Privilege Level: %'
;

-- provider role names, from provider_role or, where that table doesn't exist, providermanagement_provider_role,
-- as provider_role_name() reads them, joined in one prepared insert
DROP TEMPORARY TABLE IF EXISTS temp_user_roles_provider_roles;
CREATE TEMPORARY TABLE temp_user_roles_provider_roles (provider_role_id int primary key, provider_role varchar(255));
SET @provider_role_table = IF(table_exists('provider_role'), 'provider_role', 'providermanagement_provider_role');
SET @provider_role_sql = CONCAT('INSERT INTO temp_user_roles_provider_roles ',
    'SELECT r.provider_role_id, pr.name ',
    'FROM (select distinct provider_role_id from provider where provider_role_id is not null) r ',
    'LEFT JOIN ', @provider_role_table, ' pr on pr.provider_role_id = r.provider_role_id');
PREPARE user_roles_roles_stmt FROM @provider_role_sql;
EXECUTE user_roles_roles_stmt;
DEALLOCATE PREPARE user_roles_roles_stmt;

INSERT INTO temp_user_roles(user_id, role_type, role_value)
SELECT      u.user_id, 'Provider Type', r.provider_role
FROM        provider p
INNER JOIN  users u on u.person_id = p.person_id
LEFT JOIN   temp_user_roles_provider_roles r on r.provider_role_id = p.provider_role_id
;

create index temp_user_roles_ui on temp_user_roles(user_id);

-- one row per user, filled by joins and grouped passes (P6)
DROP TEMPORARY TABLE IF EXISTS temp_user_roles_users;
CREATE TEMPORARY TABLE temp_user_roles_users (
    user_id             int primary key,
    person_id           int,
    person_name_id      int,
    username            varchar(50),
    first_name          varchar(50),
    last_name           varchar(50),
    account_enabled     bit,
    created_date        datetime,
    created_by          varchar(50),
    last_login_date     datetime,
    num_logins_recorded int,
    index (person_id)
);

INSERT INTO temp_user_roles_users(user_id, person_id, username, account_enabled, created_date, created_by)
SELECT      u.user_id, u.person_id, ifnull(u.username, u.system_id), if(u.retired, false, true), u.date_created,
            ifnull(c.username, c.system_id)
FROM        users u
INNER JOIN  (select distinct user_id from temp_user_roles) r on r.user_id = u.user_id
LEFT JOIN   users c on c.user_id = u.creator
;

-- names: the users' non-voided names read once, then the preferred, then latest, as person_given_name() picks it
DROP TEMPORARY TABLE IF EXISTS temp_user_roles_names;
CREATE TEMPORARY TABLE temp_user_roles_names (index (person_id, preferred, date_created, person_name_id))
SELECT      n.person_id, n.preferred, n.date_created, n.person_name_id
FROM        person_name n
INNER JOIN  temp_user_roles_users u on u.person_id = n.person_id
WHERE       n.voided = 0
;

UPDATE temp_user_roles_users u SET u.person_name_id =
    (select n.person_name_id from temp_user_roles_names n where n.person_id = u.person_id
    order by n.preferred desc, n.date_created desc, n.person_name_id desc limit 1);

UPDATE temp_user_roles_users u INNER JOIN person_name n on n.person_name_id = u.person_name_id
SET u.first_name = n.given_name, u.last_name = n.family_name;

UPDATE temp_user_roles_users u
INNER JOIN  (select user_id, max(event_datetime) as last_login_date, count(*) as num_logins
            from authentication_event_log
            where event_type = 'LOGIN_SUCCEEDED'
            group by user_id) l on l.user_id = u.user_id
SET u.last_login_date = l.last_login_date, u.num_logins_recorded = l.num_logins;
UPDATE temp_user_roles_users u SET u.num_logins_recorded = 0 where u.num_logins_recorded is null;

UPDATE temp_user_roles ur INNER JOIN temp_user_roles_users u on ur.user_id = u.user_id
SET
    ur.username = u.username,
    ur.first_name = u.first_name,
    ur.last_name = u.last_name,
    ur.account_enabled = u.account_enabled,
    ur.created_date = u.created_date,
    ur.created_by = u.created_by,
    ur.last_login_date = u.last_login_date,
    ur.num_logins_recorded = u.num_logins_recorded
;

ALTER TABLE temp_user_roles DROP COLUMN user_id;

-- Select all out of table
SELECT * FROM temp_user_roles;