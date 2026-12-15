# Generic and Extensible Web of Things Manager Using JSON Schema & AI

[Andreas Eberhart](https://www.linkedin.com/in/andreas-eberhart-94264a44/), [Dashjoin](https://dashjoin.com/)  
[Ege Korkan](https://www.linkedin.com/in/ege-korkan/), [Siemens](https://www.siemens.com/)

## Introduction

Internet of Things (IoT) describes applying internet technology to devices in homes, factories, or smart cities. Obviously, this space offers tremendous potential for applications like energy management, predictive maintenance, and many more. With IoT being such a wide field, many different vendors are active in it, offering their own platforms, protocols and specifications. The Web of Things (WoT) standards by the World Wide Web Consortium (W3C) aim at overcoming the interoperability challenge resulting from this diversity, where the core Thing Description (TD) specification allows describing protocol interfaces of any IoT device with any protocol.

Consider this [sample TD](https://plugfest.thingweb.io/http-advanced-coffee-machine). It lists a [JSON-LD](https://json-ld.org/) context, device type, description, and security definitions.

```
 "@context": [
    "https://www.w3.org/2019/wot/td/v1",
    "https://www.w3.org/2022/wot/td/v1.1",
    {
      "@language": "en"
    }
  ],
  "@type": "Thing",
  "title": "http-advanced-coffee-machine",
  "securityDefinitions": {
```

This is followed by properties, actions, and events. Properties describe the device sensors by specifying how to query the sensor via a web form and what kind of data to expect via a JSON Schema:

```
  "properties": {
    "allAvailableResources": {
      "type": "object",
      "description": "Current level of all available resources given as an integer percentage for each particular resource.\\nThe data is obtained from the machine's sensors but can be set manually via the availableResourceLevel property in case the sensors are broken.",
      "readOnly": true,
      "properties": {
        "water": {
          "type": "integer",
          "minimum": 0,
          "maximum": 100
        },
        ...
      },
      "forms": [
        {
          "href": "http://plugfest.thingweb.io:80/http-advanced-coffee-machine/properties/allAvailableResources",
          "contentType": "application/json",
          "op": [
            "readproperty"
          ],
          "htv:methodName": "GET"
        },
```

Actions describe device functionality that can be called from a client. Events are asynchronous calls from the device back to the client.

Several [WoT SDKs and tools](https://www.w3.org/WoT/developers/) are already available. We are specifically interested in applications that make use of WoT's generic nature. This means that rather than building a solution for one application area, we want the solution to be able to provide value on top of any WoT device. This concept was introduced by [Sciullo et al](https://arxiv.org/pdf/1910.04617), and it allows for any WoT device to be connected to a management system. The system displays the device properties and displays generic forms for conveniently invoking device actions. We build on their ideas and extend them, specifically by introducing data collection, semantic harmonization, background knowledge, and the ability to leverage artificial intelligence to interact with arbitrary devices more easily.

### Features

In this paper we present WoT Manager. It is a generic application that can be placed into any WoT environment. Specifically, it offers the following features:

* **Discovery**: An important part of the WoT stack is the ability to [discover devices](https://www.w3.org/TR/wot-discovery/). WoT Manager takes a list of discovery URLs. A URL may point to a single TD, to a list of TDs or TD URLs (e.g. the `/things` API of a Thing Description Directory), or to a host, where the well-known locations `/.well-known/wot` and `/things` are tried. Each URL can have its own login.

* **Data Collection and Visualization**: Every readable property is read once an hour and kept for 30 days. A dashboard shows all devices with their latest values, and each device page shows live values and charts over time, generated from the property's JSON Schema.

* **Generic Control**: Forms for invoking actions and writing properties are generated from the JSON Schemas in the TD, including URI variables and input validation.

* **Semantic Data Harmonization**: WoT makes heavy use of semantically annotated JSON-LD. WoT Manager uses the semantic types (e.g. [SAREF](https://saref.etsi.org/)'s `saref:Power`) and the units given in the TDs to compare data from devices that report it differently, for instance power in W and kW.

* **Incorporating Background Knowledge**: Information beyond the live data, such as the operating temperature range found in a device's datasheet or the floor a device is installed on, is linked from the TD and combined with the device data. This makes it possible to show the power consumption per building floor or to check temperatures against the datasheet.

* **Natural Language Commands**: Besides the forms, users can control any device by voice or text. A large language model (LLM) maps the command onto exactly one operation that a TD offers.

* **Automation**: Workflows combine calls to several devices into one step. They are suggested from what the discovered devices offer, for instance brewing on a second coffee machine when the first one runs low, or throttling the floor with the highest load.

## Architecture

```mermaid
flowchart LR
  user([Users: browser, voice]) --> ui
  subgraph platform [Dashjoin platform]
    ui[UI: dashboards, device pages, forms]
    api[REST API]
    logic[JSONata functions: discover, collect, device, command, workflows]
    sim[Simulated devices: App API /rest/app/sim]
    cred[(Credentials)]
    rbac[Roles]
  end
  idm[OpenID IDM] --> rbac
  ui --> logic
  api --> logic
  logic --> db[(PostgreSQL: TDs, readings, background knowledge)]
  logic --> cred
  logic -- HTTP --> devices[WoT devices, e.g. Eclipse Thingweb test things]
  logic -- HTTP --> sim
  logic --> llm[LLM]
  sched[Scheduler: hourly] --> logic
```

The figure shows the WoT Manager architecture. We see the following components:

* The application is built using the [Dashjoin Low Code platform](https://github.com/dashjoin/platform). The main motivation for this approach is the ability to quickly customize the generic management features with more specialized domain specific features. The application itself is a set of configuration files kept in the [WoT Manager GIT repository](https://github.com/dashjoin/djapp-wot): database settings, queries, JSONata functions, and pages. A production instance pulls the repository.
* Users authenticate via any OpenID capable identity management (IDM) or local users. The platform maps the user's claims to roles, which grant access to data, functions and pages.
* The UI and a REST API sit on top of the platform. The API also serves custom endpoints described by an OpenAPI specification, which we use to let the platform act as a device itself (see below).
* The TDs, the collected readings and the background knowledge are stored in a PostgreSQL database.
* The application logic is written in JSONata. A scheduler runs the data collection every hour.
* Devices are reached via HTTP. Logins for devices are kept in the platform's [credential manager](https://dashjoin.github.io/platform/latest/developer-reference/#credentials), so they never reach the browser.
* An LLM maps natural language commands onto device operations.

## Implementation

In this section, we describe the implementation of the features using the architecture presented above. The platform uses [JSONata](https://jsonata.org/) to express application logic in a concise way. JSONata is a functional query and transformation language for JSON data. The platform extends JSONata with a number of [custom functions](https://dashjoin.github.io/platform/latest/developer-reference/#dashjoin-expression-reference) for accessing databases, REST services, and many other features. Reusable functions are kept in a library with unit tests and loaded via `$use`.

### Data Model

The first step is to represent the TDs in the PostgreSQL database. We are using the following schema:

```mermaid
erDiagram
  source ||--o{ thing : "discovers"
  thing ||--o{ property : has
  thing ||--o{ action : has
  thing ||--o{ event : has
  property ||--o{ reading : "collected as"
  thing }o--o| datasheet : "describedby link"
  source {
    text url "discovery URL"
    text credentials "login name"
    text status
  }
  thing {
    text url PK
    text title
    text device_type
    jsonb td
    text credentials
  }
  property {
    text id PK
    text name
    jsonb schema
    text unit
    text semantic_type
    text read_href
    text write_href
  }
  action {
    text id PK
    jsonb input
    jsonb uri_variables
    text href
    text method
  }
  event {
    text id PK
    jsonb data
    text href
  }
  reading {
    bigint id PK
    timestamptz time
    text value
    float number
    text error
  }
  datasheet {
    text url PK
    text name
    float min_temp
    float max_temp
  }
```

The table **source** holds the discovery URLs. The TDs are stored in the table **thing**, keyed by the URL they were found at, along with the child tables **property**, **action** and **event**. Each row keeps the parts of the TD needed to call the device, i.e. the resolved form link and HTTP method, the JSON Schemas and URI variables, as well as the semantic type and unit. The complete TD is kept in the column **td**. The table **reading** holds the collected values, and **datasheet** holds background knowledge about device models.

### Discovery

Given a discovery URL, the app fetches the document and decides what it found: a TD, a list of TDs, or a list of TD URLs. If it is none of these, the well-known locations on the host are tried:

```
$direct := $tdsAt($url, 0, $s.credentials);
$count($direct) ? $direct : (
  $host := $replace($url, /^([a-zA-Z]+:\/\/[^\/]*).*$/, '$1');
  $wk := $tdsAt($host & '/.well-known/wot', 0, $s.credentials);
  $count($wk) ? $wk : $tdsAt($host & '/things', 0, $s.credentials)
)
```

Each TD is then mapped onto the tables. For each property and action, the form to use is selected by its operation type, preferring HTTP and JSON. The link is resolved against the TD's `base`, and the HTTP method is taken from `htv:methodName`, with the defaults from the TD specification:

```
function($forms, $op, $method, $base) {(
  $candidates := $forms[
    ($not($exists(op)) or $op in op) and
    ($not($exists(contentType)) or $contains(contentType, 'json'))
  ].(
    $href := $resolve($base, href);
    {
      'href': $href,
      'method': $exists($.'htv:methodName') ? $.'htv:methodName' : $method,
      'protocol': $lowercase($substringBefore($href, ':'))
    }
  );
  $http := $candidates[protocol in ['http', 'https']];
  $count($http) ? $http[0] : $candidates[0]
)}
```

Devices that only offer CoAP or MQTT forms are listed, but marked as not supported, since the platform reaches devices via HTTP. Devices that disappear from a source are removed, and a first set of values is collected right after discovery.

### Calling Devices and Security

All device calls go through one server-side function. It reads the form information from the database, expands URI templates such as `{?step}`, and attaches the device login:

```
function($p, $vars) {(
  $cred := $read('wot', 'thing', $p.thing).credentials;
  $headers := $merge([{'Accept': 'application/json'}, $cred ? {'Authorization': $cred} : {}]);
  $curl($p.read_method ? $p.read_method : 'GET', $expand($p.read_href, $vars), null, $headers)
)}
```

When managing multiple devices, there are two principal approaches:

* Impersonation: users authenticate with WoT Manager, and the actual call to the device is made using device credentials that are stored in WoT Manager and are not known to the users
* Direct use: users know the secrets to access a device. WoT Manager does not manage any secrets and only passes calls along

We choose the impersonation approach. An administrator sets up the discovery URLs and their logins. In practice, this could be a shop floor manager in a factory or an electrician configuring a smart home. The login is stored once in the platform's [credential manager](https://dashjoin.github.io/platform/latest/developer-reference/#credentials) and referenced by name from the source and thing tables. The `Authorization` header above only carries this name; the platform replaces it with the secret when making the call. Since the call is made on the server, the secret never reaches the browser.

Access is controlled via roles: administrators manage discovery, while every logged in user can see the data, control devices, and run workflows. Since the devices are called on the users' behalf, finer grained rules, such as restricting a device to a role, are enforced by the platform's role-based access control on the tables and functions, not by the devices.

### Generic Properties and Actions

The device page is a generic layout that is applied to every row of the thing table. It shows a widget for every property, which reads the current value through the device function. The properties are listed by a container whose `foreach` expression selects the properties of the current device.

For actions, WoT Manager makes use of the JSON Schema descriptions found in the TDs. These can be fed directly into the platform's button widget, describing the form to display to the user. The form tooltips and select values are taken directly from the JSON Schema property descriptions and enums. The form also automatically performs any input validation defined in the schema. URI variables are merged into the same form:

```
{
  "widget": "button",
  "title": "${value.name}",
  "text": "Run",
  "schemaExpression": "(
    $in := $type(value.input) = 'object' ? value.input;
    $fields := $exists($in.properties) ? $in.properties : $exists($in) ? {'input': $in} : {};
    {'type': 'object', 'properties': $merge([$fields, value.uri_variables]), 'required': $in.required}
  )",
  "onClick": "(
    $names := $keys(value.uri_variables);
    $vars := $sift(form, function($v, $k) { $k in $names });
    $input := $exists(value.input.properties) ? $sift(form, function($v, $k) { $not($k in $names) }) : form.input;
    $call('device', {'op': 'invoke', 'id': value.id, 'input': $input, 'vars': $vars});
    $refresh()
  )"
}
```

The field `schemaExpression` computes the JSON Schema for the form. The field `onClick` performs the action when the button is pressed. It splits the form into the action input and the URI variables, calls the device and refreshes the page, getting potentially updated device values in the process, e.g. the water level being lower after a beverage was brewed. Writable properties get the same kind of form, generated from the property's schema.

### Data Collection and Visualization

A scheduled function reads every supported property once an hour and stores the result in the reading table. Values are kept as JSON text, and numbers are also stored in a numeric column for charts and aggregations. A property that cannot be read is stored with its error, so failing devices become visible. Readings older than 30 days are deleted.

The device page draws a chart for every property whose readings are numeric, boolean, or objects with numeric fields. In the latter case, each field becomes a line of its own, e.g. the water, milk and coffee bean levels of a coffee machine.

### Semantic Data Harmonization

WoT uses semantic annotations to describe Things and their properties by associating them with a concept via the **@type** field. Consider these annotations of an energy meter:

```
"@context": [
  "https://www.w3.org/2022/wot/td/v1.1",
  { "saref": "https://w3id.org/saref#", "schema": "https://schema.org/" }
],
"@type": "saref:Meter",
"schema:floorLevel": "3",
"properties": {
  "activePower": { "@type": "saref:Power", "type": "number", "unit": "kW", ... },
  "temperature": { "@type": "saref:Temperature", "type": "number", "unit": "K", ... }
}
```

It states that the thing is a meter as standardized by the [Smart Applications REFerence Ontology](https://saref.etsi.org/) (SAREF), and that the property `activePower` is a power reading in kW. Another meter might call its property `power` and report in W. The property names differ, but the semantic types and units allow comparing the two. WoT Manager stores the type and unit of every property and converts when querying, e.g. to compute the load per floor:

```
select date_trunc('hour', r.time) as hour, t.td->>'schema:floorLevel' as floor,
  sum(r.number * case p.unit when 'kW' then 1000 when 'MW' then 1000000 else 1 end) as power_w
from reading r
  join property p on p.id = r.property
  join thing t on t.url = r.thing
where p.semantic_type = 'saref:Power'
group by 1, 2
```

The thing's type is also used to group devices. Since many TDs only declare the generic type `Thing`, WoT Manager falls back to recognizing common device kinds from the title (coffee machine, calculator, counter, ...). The dashboard offers a filter by device type, and the navigation groups the devices accordingly.

### Incorporating Background Knowledge

There are some use cases that require additional information beyond the data we receive from WoT properties.

The device is likely to report its serial number or a device type. However, additional information about the type might not be included. This is typically found in datasheets that contain general product information. Consider this datasheet of a Siemens [Smart Home Energy Monitor](https://pdf.lowes.com/productdocuments/feead3af-da41-49fa-a986-ed3b406f65dc/66395900.pdf). It specifies aspects like the operating temperature range (-40 °C to 50 °C) or that the Max Voltage Sensing is 264VAC L-N per channel. This background is typically provided by the device vendor.

Along the same lines, the device might not be aware of the exact location it is installed in or whom to contact in case of an alert. This data is specific to the installation and can be found in building plans, asset management systems or bill of material databases.

The TD offers a natural place to connect this knowledge: links. Our energy meters link their datasheet with the relation type `describedby` and state their floor with `schema:floorLevel`:

```
"links": [{ "rel": "describedby", "href": "https://.../66395900.pdf", "type": "application/pdf" }]
```

WoT Manager follows the link to a table that holds the facts taken from the datasheet, here the operating temperature range. This allows combining live data with background knowledge in a single query, for instance to list the sensors that run close to their datasheet limit. The device page shows the datasheet link and the operating range next to the live values.

### Devices Served by the Platform

To demonstrate these features with devices that have semantic annotations, units, logins and datasheets, the platform also acts as a device. It serves nine simulated energy meters on three floors via its App API, which maps an OpenAPI specification onto JSONata functions:

```
paths:
  /sim/things:
    get:
      operationId: "sim-things"
  /sim/sensor/{id}/{property}:
    get:
      operationId: "sim-read"
    put:
      operationId: "sim-write"
```

The function `sim-things` generates a TD for each meter, and `sim-read` computes the current value from a load curve that follows office hours, with a server room on the top floor that regularly gets close to its datasheet temperature limit. The meters require basic authentication, report in two different unit systems (W and °C vs. kW and K), offer a writable eco mode and a reset action, and link their datasheets. WoT Manager discovers and uses them like any other device. This shows how little it takes to build a WoT device on a low code platform: a TD and a handful of functions.

### Natural Language Commands

We are taking the form-based invocation a step further by introducing natural language commands. The UI shows a single text input that also allows voice input. The command is sent to an LLM together with a catalog of all operations the discovered devices offer: every supported action with its input schema and every property with its schema and whether it can be written. The LLM's [structured output](https://platform.openai.com/docs/guides/structured-outputs) mode forces the answer into a JSON Schema that describes exactly one operation:

```
$catalog := $append(
  $all('wot', 'action')[supported = true].{'operation': 'invoke', 'id': id, 'description': description, 'input': input, 'uri_variables': uri_variables},
  $all('wot', 'property')[supported = true].{'operation': writable ? 'read or write' : 'read', 'id': id, 'description': description, 'schema': schema}
);
$answer := $curl('POST', 'https://api.openai.com/v1/chat/completions', {
  'model': 'gpt-5.4-mini',
  'messages': [
    {'role': 'system', 'content': 'You control Web of Things devices. Map the user request to exactly one operation of this catalog. ... Catalog: ' & $string($catalog)},
    {'role': 'user', 'content': $}
  ],
  'response_format': {'type': 'json_schema', 'json_schema': {'name': 'operation', 'strict': true, 'schema': {
    'type': 'object', 'additionalProperties': false,
    'required': ['operation', 'id', 'input', 'vars', 'explanation'],
    'properties': {
      'operation': {'type': 'string', 'enum': ['invoke', 'read', 'write', 'none']},
      'id': {'type': 'string'}, 'input': {'type': 'string'}, 'vars': {'type': 'string'}, 'explanation': {'type': 'string'}
    }
  }}}
}, {'Authorization': 'openai'}).choices[0].message.content ~> $parseJson();
$call('device', {'op': $answer.operation, 'id': $answer.id, 'input': $parseJson($answer.input), 'vars': $parseJson($answer.vars)})
```

Since the catalog is built from the database, the commands work for any device that was discovered, without device specific code. "Make me a large latte" invokes the coffee machine's `makeDrink` action with the right input, "switch on eco mode for sensor 5" writes a property of an energy meter, and the explanation is returned in the language of the command.

### Automation Workflows

Beyond single operations, many useful tasks combine several devices. WoT Manager offers workflows that were suggested from what the discovered devices offer: their actions, their properties, and the values collected so far. Each workflow is a short JSONata function that uses the same device function as the UI, and it explains why it is useful. Consider the following example, which brews an americano on the advanced coffee machine, or on the simple one when the advanced machine runs low:

```
$r := $dev('read', $adv & 'allAvailableResources');
$r.coffeeBeans < 20 or $r.water < 20 ?
  {'machine': 'simple', 'answer': $dev('invoke', $simple & 'brew', 'americano')} :
  {'machine': 'advanced', 'answer': $dev('invoke', $adv & 'makeDrink', null, {'drinkId': 'americano', 'size': 'm', 'quantity': 1}).message}
```

Other workflows combine live data with background knowledge: one compares the temperature of every energy meter with the range in its datasheet, and another switches on eco mode for the meters that are within 5 °C of their limit. Workflows can be run from the UI or on a schedule.

### Outlook: AI Planning

Taking natural language commands a step further, LLMs can act as agents that plan and execute a sequence of operations to reach a goal, for instance "turn off the lights in offices where people have gone home". Such an agent needs tools with good descriptions. We see the device operations and, in particular, the workflows above as such tools: each one has a clear purpose, a description of when it is useful, and a JSON Schema for its input. Exposing them to an agent is future work.

## Conclusion

In this paper we presented WoT Manager. A [demo version](https://wot.run.dashjoin.com/) is online for you to experiment with. It discovers the public [Eclipse Thingweb test things](https://github.com/eclipse-thingweb/test-things) and the simulated energy meters described above. You can log in with an existing Google user or by registering with any email address.

The key takeaway is twofold. First, leveraging a Low Code approach and standards like WoT and JSON Schema, the cost of developing a powerful and feature rich application is very low. WoT standardizes and simplifies the way to interact with devices. The Low Code platform allows us to use its powerful out of the box features such as role based access control, scheduling, or input forms driven by JSON Schema.

The second takeaway is that a solid basis of WoT actions and their metadata make it possible to interact with the devices in a generic way via large language models. LLMs can replace traditional client code with an intelligent layer that can interface with users in a more natural way.
