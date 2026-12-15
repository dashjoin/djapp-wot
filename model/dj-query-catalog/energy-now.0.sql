-- current power (W) and temperature (degC) of every device with saref:Power / saref:Temperature properties,
-- with its floor (TD schema:floorLevel) and the operating temperature range of its datasheet (TD link rel describedby)
with latest as (
  select distinct on (r.property) r.thing, p.semantic_type, r.time,
    case
      when p.semantic_type = 'saref:Power' then r.number * case p.unit when 'kW' then 1000 when 'MW' then 1000000 when 'mW' then 0.001 else 1 end
      when p.unit = 'K' then r.number - 273.15
      when p.unit in ('°F', 'degF') then (r.number - 32) * 5 / 9
      else r.number
    end as v
  from reading r join property p on p.id = r.property
  where p.semantic_type in ('saref:Power', 'saref:Temperature') and r.number is not null
  order by r.property, r.time desc
), dev as (
  select t.url, t.title, coalesce(t.td->>'schema:floorLevel', '?') as floor,
    (select l->>'href' from jsonb_array_elements(case when jsonb_typeof(t.td->'links') = 'array' then t.td->'links' else '[]'::jsonb end) l where l->>'rel' = 'describedby' limit 1) as datasheet
  from thing t
  where exists (select 1 from latest where latest.thing = t.url)
)
select dev.url as device, dev.title as label, dev.floor,
  round((select v from latest where thing = dev.url and semantic_type = 'saref:Power')::numeric, 1) as power_w,
  round((select v from latest where thing = dev.url and semantic_type = 'saref:Temperature')::numeric, 1) as temp_c,
  (select max(time) from latest where thing = dev.url) as at,
  dev.datasheet, d.name as model, d.min_temp as tmin, d.max_temp as tmax
from dev left join datasheet d on d.url = dev.datasheet
order by dev.floor, dev.title
