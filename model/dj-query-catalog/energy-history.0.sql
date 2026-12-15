-- hourly power (W) per floor over the last days (argument days): the hourly average of each device, summed per floor
with hourly as (
  select date_trunc('hour', r.time) as hour, r.thing,
    avg(r.number * case p.unit when 'kW' then 1000 when 'MW' then 1000000 when 'mW' then 0.001 else 1 end) as w
  from reading r join property p on p.id = r.property
  where p.semantic_type = 'saref:Power' and r.number is not null and r.time > now() - make_interval(days => ${days})
  group by 1, 2
)
select h.hour, coalesce(t.td->>'schema:floorLevel', '?') as floor, round(sum(h.w)::numeric, 1) as power_w
from hourly h join thing t on t.url = h.thing
group by 1, 2
order by 1, 2
