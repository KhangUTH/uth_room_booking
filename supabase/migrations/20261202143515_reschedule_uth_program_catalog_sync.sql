-- pg_cron uses GMT. 22:00 and 22:02 GMT are 05:00 and 05:02 in Vietnam.
select cron.alter_job(jobid, schedule := '0 22 * * *')
from cron.job
where jobname = 'uth-program-catalog-fetch';

select cron.alter_job(jobid, schedule := '2 22 * * *')
from cron.job
where jobname = 'uth-program-catalog-finish';
