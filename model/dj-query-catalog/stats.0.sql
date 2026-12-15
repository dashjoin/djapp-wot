select
  (select count(*) from thing) as devices,
  (select count(*) from property where supported) as properties,
  (select count(*) from action where supported) as actions,
  (select count(*) from reading) as readings,
  (select max(time) from reading) as last_collection
