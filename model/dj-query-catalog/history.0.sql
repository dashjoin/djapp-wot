select r.time as at, r.value as val, r.number as num, r.error as err
from reading r
where r.property = ${property}
order by r.time
