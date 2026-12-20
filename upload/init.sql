-- Web of Things schema. Runs every time the database is connected, so it never drops data.

-- discovery URLs: a Thing Description, a list of them, or a host / Thing Description Directory
create table if not exists source (
  id serial primary key,
  url text not null unique,
  title text,
  status text,
  message text,
  last_run timestamptz
);

-- a discovered device, keyed by the URL of its Thing Description (TD ids are not always stable)
create table if not exists thing (
  url text primary key,
  source integer references source(id) on delete cascade,
  title text not null,
  description text,
  base text,
  protocol text,
  supported boolean,
  td jsonb,
  last_seen timestamptz
);

-- ids of property / action / event are "<thing url>#<name>", so they stay stable across discoveries
create table if not exists property (
  id text primary key,
  thing text not null references thing(url) on delete cascade,
  name text not null,
  title text,
  description text,
  type text,
  unit text,
  writable boolean,
  observable boolean,
  schema jsonb,
  read_href text,
  write_href text,
  write_method text,
  uri_variables jsonb,
  supported boolean
);

create table if not exists action (
  id text primary key,
  thing text not null references thing(url) on delete cascade,
  name text not null,
  title text,
  description text,
  input jsonb,
  output jsonb,
  uri_variables jsonb,
  href text,
  method text,
  supported boolean
);

create table if not exists event (
  id text primary key,
  thing text not null references thing(url) on delete cascade,
  name text not null,
  title text,
  description text,
  data jsonb,
  href text
);

-- one value of a property, collected hourly; number holds numeric values for charts
create table if not exists reading (
  id bigserial primary key,
  thing text not null references thing(url) on delete cascade,
  property text not null references property(id) on delete cascade,
  time timestamptz not null,
  value text,              -- strings as they are, everything else as JSON
  number double precision,
  error text
);
create index if not exists reading_property_time on reading(property, time);


-- demo environment: the public Eclipse Thingweb test things (HTTP, CoAP, MQTT and Modbus), from the Thing Descriptions
-- of the W3C WoT plugfest Dublin 2026 (w3c/wot-testing). The TD files also describe the CoAP, MQTT and Modbus things,
-- which cannot be discovered from the devices themselves over HTTP. The two Express calculators are not in that set:
-- their TDs come from the devices, so that the workflow wf-sync-calculators has three HTTP calculators.
insert into source(url, title) values
  ('https://raw.githubusercontent.com/w3c/wot-testing/main/events/2026.10.Dublin/TDs/Thingweb/http-advanced-coffee-machine.td.json', 'Advanced coffee machine'),
  ('https://raw.githubusercontent.com/w3c/wot-testing/main/events/2026.10.Dublin/TDs/Thingweb/http-simple-coffee-machine.td.json', 'Simple coffee machine'),
  ('https://raw.githubusercontent.com/w3c/wot-testing/main/events/2026.10.Dublin/TDs/Thingweb/http-counter.td.json', 'Counter'),
  ('https://raw.githubusercontent.com/w3c/wot-testing/main/events/2026.10.Dublin/TDs/Thingweb/http-flask-calculator.td.json', 'Calculator (Flask)'),
  ('https://raw.githubusercontent.com/w3c/wot-testing/main/events/2026.10.Dublin/TDs/Thingweb/http-data-schema.td.json', 'Data schema test thing'),
  ('https://raw.githubusercontent.com/w3c/wot-testing/main/events/2026.10.Dublin/TDs/Thingweb/coap-clock.td.json', 'Smart clock (CoAP)'),
  ('https://raw.githubusercontent.com/w3c/wot-testing/main/events/2026.10.Dublin/TDs/Thingweb/coap-calculator.td.json', 'Calculator (CoAP)'),
  ('https://raw.githubusercontent.com/w3c/wot-testing/main/events/2026.10.Dublin/TDs/Thingweb/coap-calculator-content-negotiation.td.json', 'Calculator (CoAP, content negotiation)'),
  ('https://raw.githubusercontent.com/w3c/wot-testing/main/events/2026.10.Dublin/TDs/Thingweb/mqtt-calculator.td.json', 'Calculator (MQTT)'),
  ('https://raw.githubusercontent.com/w3c/wot-testing/main/events/2026.10.Dublin/TDs/Thingweb/mqtt-presence-sensor.td.json', 'Presence sensor (MQTT)'),
  ('https://raw.githubusercontent.com/w3c/wot-testing/main/events/2026.10.Dublin/TDs/Thingweb/modbus-elevator.td.json', 'Elevator (Modbus)'),
  ('https://plugfest.thingweb.io/http-express-calculator-simple', 'Calculator (Express)'),
  ('https://plugfest.thingweb.io/http-express-calculator-content-negotiation', 'Calculator (Express, content negotiation)')
on conflict (url) do nothing;
-- the sources used before, now replaced by the Dublin TDs
delete from source where url in (
  'https://plugfest.thingweb.io/http-advanced-coffee-machine',
  'https://plugfest.thingweb.io/smart-home-simple-coffee-machine',
  'https://plugfest.thingweb.io/counter',
  'https://plugfest.thingweb.io/http-flask-calculator',
  'https://plugfest.thingweb.io/http-data-schema-thing',
  'coap://plugfest.thingweb.io:5685/smart-home-smart-clock',
  'coap://plugfest.thingweb.io:5683/coap-calculator-simple',
  'mqtt://plugfest.thingweb.io/mqtt-calculator',
  'mqtt://plugfest.thingweb.io/smart-home-presence-sensor'
);

-- added later: logins per discovery URL, HTTP method of property reads, semantic type of properties
alter table source add column if not exists credentials text;
alter table thing add column if not exists credentials text;
alter table property add column if not exists read_method text;
alter table property add column if not exists semantic_type text;

-- background knowledge: datasheets of the sensor models, linked from the Thing Descriptions (rel describedby)
create table if not exists datasheet (
  url text primary key,
  name text not null,
  min_temp double precision,
  max_temp double precision
);
insert into datasheet(url, name, min_temp, max_temp) values
  ('https://pdf.lowes.com/productdocuments/feead3af-da41-49fa-a986-ed3b406f65dc/66395900.pdf', 'Siemens Inhab energy monitor (EMV3-A)', -40, 50),
  ('https://assets.new.siemens.com/siemens/assets/api/uuid:add7ae8b-ea57-44ea-90e3-d174f4d69540/smart7ktcatalog2019.pdf', 'Siemens SENTRON 7KT (smart7kt)', -20, 60)
on conflict (url) do update set name = excluded.name, min_temp = excluded.min_temp, max_temp = excluded.max_temp;

-- simulated energy sensors served by this platform (App API /rest/app/sim/...), see function sim-api
-- model A reports power in W and temperature in degC, model B activePower in kW and temperature in K
create table if not exists simulator (
  id integer primary key,
  model text not null,
  floor integer not null,
  base_load double precision not null,
  datasheet text references datasheet(url),
  eco boolean,
  meter_wh double precision,
  updated timestamptz
);
insert into simulator(id, model, floor, base_load, datasheet, eco, meter_wh) values
  (1, 'A', 1, 300, 'https://pdf.lowes.com/productdocuments/feead3af-da41-49fa-a986-ed3b406f65dc/66395900.pdf', false, 0),
  (2, 'A', 1, 450, 'https://pdf.lowes.com/productdocuments/feead3af-da41-49fa-a986-ed3b406f65dc/66395900.pdf', false, 0),
  (3, 'B', 1, 380, 'https://assets.new.siemens.com/siemens/assets/api/uuid:add7ae8b-ea57-44ea-90e3-d174f4d69540/smart7ktcatalog2019.pdf', false, 0),
  (4, 'B', 2, 800, 'https://assets.new.siemens.com/siemens/assets/api/uuid:add7ae8b-ea57-44ea-90e3-d174f4d69540/smart7ktcatalog2019.pdf', false, 0),
  (5, 'A', 2, 950, 'https://pdf.lowes.com/productdocuments/feead3af-da41-49fa-a986-ed3b406f65dc/66395900.pdf', false, 0),
  (6, 'B', 2, 700, 'https://assets.new.siemens.com/siemens/assets/api/uuid:add7ae8b-ea57-44ea-90e3-d174f4d69540/smart7ktcatalog2019.pdf', false, 0),
  (7, 'A', 3, 1500, 'https://pdf.lowes.com/productdocuments/feead3af-da41-49fa-a986-ed3b406f65dc/66395900.pdf', false, 0),
  (8, 'A', 3, 1700, 'https://pdf.lowes.com/productdocuments/feead3af-da41-49fa-a986-ed3b406f65dc/66395900.pdf', false, 0),
  (9, 'B', 3, 1600, 'https://assets.new.siemens.com/siemens/assets/api/uuid:add7ae8b-ea57-44ea-90e3-d174f4d69540/smart7ktcatalog2019.pdf', false, 0)
on conflict (id) do nothing;

insert into source(url, title, credentials) values
  ('platform:/rest/app/sim/things', 'Simulated energy sensors (served by this platform)', 'simulator')
on conflict (url) do nothing;
alter table reading add column if not exists simulated boolean;  -- true for history generated by sim-backfill

-- the old InhabEM datasheet link is gone (404): move existing installations to the current spec sheet
update simulator set datasheet = 'https://pdf.lowes.com/productdocuments/feead3af-da41-49fa-a986-ed3b406f65dc/66395900.pdf' where datasheet = 'https://cache.industry.siemens.com/dl/files/239/109973239/att_1293296/v1/SIE_DS_InhabEM.pdf';
delete from datasheet where url = 'https://cache.industry.siemens.com/dl/files/239/109973239/att_1293296/v1/SIE_DS_InhabEM.pdf';
alter table thing add column if not exists device_type text;  -- set by discover, from the TD @type or the title
