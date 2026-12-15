Enter the URLs where devices can be found. The app understands three kinds:

* the URL of a **Thing Description**, e.g. `https://plugfest.thingweb.io/counter`
* a URL returning a **JSON list** of Thing Descriptions or of TD URLs, e.g. the `/things` API of a Thing Description Directory
* a **host**: the app then tries `/.well-known/wot` and `/things` on it

Discovery reads the Thing Descriptions, adds or updates the devices and removes the ones that disappeared. It then collects a first set of values; after that, values are collected every hour.
Devices are reached over HTTP(S). CoAP and MQTT URLs are listed but not supported.
