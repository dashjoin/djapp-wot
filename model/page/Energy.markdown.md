Nine **energy sensors** on three floors. They are simulated by this platform: it serves their Thing Descriptions and
property endpoints like a real device (`/rest/app/sim/things`, basic authentication), and the app discovers and
reads them like any other Web of Things device. Floors 1 and 2 are offices, floor 3 is a server room.

The sensors come in two models: one reports power in W and temperature in °C, the other in kW and Kelvin.
The app converts using the units in the Thing Descriptions. Each TD links the sensor's **datasheet**, which gives
its operating temperature range. The history before the first collection is simulated.
