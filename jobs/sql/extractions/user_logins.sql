SET sql_safe_updates = 0;

DROP TEMPORARY TABLE IF EXISTS temp_user_logins;

CREATE TEMPORARY TABLE temp_user_logins (
    login_id char(36),
    username varchar(50),
    date_logged_in datetime,
    date_logged_out datetime,
    date_expired datetime,
    active_duration_minutes int,
    ip_address varchar(40),
    index_asc int,
    index_desc int
);

-- Right now, we are only interested in successful logins.
-- Once we introduce Multi-Factor authentication, this may or may not change for this table
INSERT INTO temp_user_logins(login_id, username, date_logged_in, ip_address)
SELECT  login_id, username, event_datetime, ip_address
FROM    authentication_event_log
WHERE   event_type = 'LOGIN_SUCCEEDED'
;

create index temp_user_loginx_login_idx on temp_user_logins(login_id);

-- Update date_expired and date_logged_out, in one pass over the log
-- the first such event of the login, if it has several (P10)
UPDATE temp_user_logins s
inner join (select login_id,
        min(case when event_type = 'LOGIN_EXPIRED' then event_datetime end) as date_expired,
        min(case when event_type = 'LOGOUT_SUCCEEDED' then event_datetime end) as date_logged_out
    from authentication_event_log
    where event_type in ('LOGIN_EXPIRED', 'LOGOUT_SUCCEEDED')
    group by login_id) l on s.login_id = l.login_id
    SET s.date_expired = l.date_expired,
        s.date_logged_out = l.date_logged_out
;

-- Calculate active_duration_minutes

-- If we have date_logged_in and date_logged_out, we use those
UPDATE temp_user_logins s
SET active_duration_minutes = timestampdiff(MINUTE, date_logged_in, date_logged_out)
WHERE date_logged_out is not null and date_logged_in is not null
;

-- If not, we use date_logged_in until 30 minutes prior to session expiry, which is inferred as last activity
UPDATE temp_user_logins s
SET active_duration_minutes = (timestampdiff(MINUTE, date_logged_in, date_expired) - 30)
WHERE active_duration_minutes is null and date_expired is not null and date_logged_in is not null
;

-- If the computed duration above is less than zero, do not adjust for session timeout (likely server restart)
UPDATE temp_user_logins s
SET active_duration_minutes = timestampdiff(MINUTE, date_logged_in, date_expired)
WHERE active_duration_minutes < 0
;

-- Select all out of table
SELECT * FROM temp_user_logins;
