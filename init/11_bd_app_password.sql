\getenv pw BD_APP_PASSWORD
\echo '>>> set bd_app password'
ALTER ROLE bd_app WITH PASSWORD :'pw';