# Web of Things Management Application

A [Dashjoin](https://github.com/dashjoin/platform) app that can be placed into any [Web of Things](https://www.w3.org/WoT/) environment:

1. **Discover**: enter discovery URLs (a Thing Description, a list of TDs or TD URLs, or a host /
   Thing Description Directory, where `/.well-known/wot` and `/things` are tried)
2. **Collect**: every readable property is read once an hour (and right after discovery) and kept for 30 days
3. **Dashboard**: the home page shows every device with its latest values; each device page shows live values,
   charts over time, and its events
4. **Control**: forms generated from each device's actions and writable properties, plus voice / text commands
   that an LLM maps to one device operation
5. **Automate**: workflows that combine calls to several devices, suggested from what the devices offer

The [paper](paper.md) describes the motivation and the original architecture.

## Demo

* Visit the [online demo](https://wot.run.dashjoin.com/#/login)
* Login with a Google user or create a user with any email

The demo discovers the public [Eclipse Thingweb test things](https://github.com/eclipse-thingweb/test-things) from
the [Thing Descriptions of the W3C WoT plugfest in Dublin 2026](https://github.com/w3c/wot-testing/tree/main/events/2026.10.Dublin/TDs/Thingweb):
two coffee machines, a counter, a calculator and a data schema test thing (HTTP), plus two more HTTP calculators
whose TDs come from the devices themselves. The CoAP, MQTT and Modbus things of that set are discovered too, but not
supported: the platform reaches devices over HTTP only.

## Simulated energy sensors

So that the demo also has devices of its own, the platform acts as a device too: it serves nine simulated energy
sensors on three floors (offices on floors 1 and 2, a server room on floor 3) via its App API at `/rest/app/sim`
([upload/openapi.yaml](upload/openapi.yaml)). The app discovers them like any other device, from the discovery URL
`platform:/rest/app/sim/things` (`platform:` is replaced by the setting `platform-url`).

* the Thing Descriptions use SAREF types (`saref:Power`, `saref:Temperature`, `saref:Energy`), `schema:floorLevel`,
  basic authentication, a writable `ecoMode` (cuts the load by 30 %) and a `resetEnergy` action
* two models report in different units (W / °C and kW / K); the Energy page and workflows convert using the TD units
* each TD links the sensor's Siemens datasheet (`rel: describedby`); the table `datasheet` holds the operating
  temperature range taken from the PDF. The server room regularly gets close to the 50 °C limit of the InhabEM sensors
* the load follows a daily curve (library `sim-model`); `sim-tick` advances the energy meters every 15 minutes;
  `sim-backfill` generates 30 days of history, marked `simulated` in the `reading` table (admin, run once after discovery)

Requests to the sensors need a login with the role `device`: the platform user `device` (only this role), whose
password is stored in the function `simulator` (Credentials). The discovery URL refers to it in `source.credentials`.

## How it is built

| Part | Where |
|------|-------|
| Tables (`source`, `thing`, `property`, `action`, `event`, `reading`) | [upload/init.sql](upload/init.sql), Postgres database `wot` |
| Discovery, hourly collection | functions `discover`, `collect` |
| Device access (resolving links, URI templates, HTTP methods from the TD forms) | library `wot-*`, function `device` |
| Voice / text commands | function `command` (OpenAI credential `openai`) |
| Workflows | functions `wf-*`, list with descriptions in library `wot-workflows` |
| Simulated sensors | functions `sim-*`, library `sim-model`, tables `simulator` and `datasheet` |
| Pages | `Home`, `Energy`, `Discovery`, `Control`, `Workflows`, and the generated pages of `thing` and `property` |

Roles: `admin` manages discovery URLs; every logged in user (`authenticated`) sees all data, controls devices,
uses voice control and runs workflows.

## Running locally

Start Postgres (e.g. `docker run -d --name wot -e POSTGRES_PASSWORD=password -p 5432:5432 postgres`) and point
the platform's database `wot` at it, e.g. with the environment variables
`dashjoin.database.wot.url=jdbc:postgresql://localhost:5432/postgres` and `dashjoin.database.wot.password=password`.
Set `platform-url` to the platform's address as seen from the platform itself (e.g. `http://localhost:8080`;
the file `model/dj-config/platform-url.json` is not committed since it differs per installation).
Create the platform user `device` with the role `device` and save its password in the function `simulator`.
Then open the Discovery page, click "Discover all", and run `sim-backfill` once.

## About Dashjoin

[Dashjoin](https://dashjoin.com): build the software you need with AI, on an open ontology of your data. Verifiable agentic engineering, open source. See the [platform](https://github.com/dashjoin/platform) and the [documentation](https://dashjoin.github.io/platform).
