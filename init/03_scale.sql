\set apply_scale `sh -c 'echo ${APPLY_SCALE:-0}'`
\if :apply_scale
    \echo '>>> data/scale_data.sql'
    \i /repo/data/scale_data.sql
\else
    \echo '>>> scale skipped (APPLY_SCALE != 1)'
\endif