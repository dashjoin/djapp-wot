select distinct on (r.property)
  r.thing as device, p.name as pname, r.time as at, r.value as val, r.number as num, r.error as err
from reading r join property p on p.id = r.property
order by r.property, r.time desc
