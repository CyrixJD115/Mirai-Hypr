# Skulk

One engine, `skulkd`, and three things that show what it knows:

| | |
|---|---|
| `skulk` | The window: globe, connections, open ports, tailnet, history, traceroute, last hour |
| Widget **Skulk** | The globe with weather, sea cables, quakes and a map down to the streets |
| Widget **Skulk Mini** | Only the globe, your sites, your tailnet and the live net |

    ./install.sh --apps-only     # from the Mirai-Hypr root on Arch Linux
    den widget add skulk-mini    # or: den widget add skulk

`skulkd` starts with the first window or widget and ends 20 seconds after the
last. **Setup → Keep running** makes it a user service. In a terminal:
`skulkd now`, `ports`, `tailnet`, `trace HOST`, `past`, each also with `--json`.

Drag turns the globe, the wheel zooms to the pointer, a click tells what is
there. In the window: `/` searches, `S` hides names and your place for streams,
`H` hides the panels, `Home` flies home. All colours are those of the Den theme.

## What is measured and what is not

- TCP is counted by the kernel for each connection. UDP (QUIC, calls, games) is
  only known as a sum, unless **deep capture** is on.
- Deep capture gives the helper `skulk-sniff` the right `cap_net_raw`. That, and
  nothing else, asks for the password, when it is switched. The helper reads
  headers, DNS answers and TLS greetings, and stores nothing.
- An address is placed by a table on this computer (DB-IP), which knows the city
  at best. If a host answers sooner than light could, Skulk says so.
- Tailnet computers are placed by their public address. If only a relay is
  known, Skulk says that it is the relay's place.
- Many mobile providers let no router answer: then a trace ends at their door.
- "The live internet" is a sample: route changes from two or more RIPE
  collectors, pings between RIPE Atlas probes, traffic of the exchanges that
  publish it.
- Never call `resolvectl show-cache` in here: it asks for the password each time.

## What leaves this computer

No list of your connections is sent anywhere. Addresses without a name are asked
from your own name server (Setup switches that off). The weather service learns
which cities you look at, the map servers which part of the map, and everybody
that is asked sees your public address, as any website does.

## Sources

DB-IP (CC BY 4.0) · GeoNames (CC BY 4.0) · Natural Earth · OpenStreetMap
contributors, OpenMapTiles, OpenFreeMap · TeleGeography (CC BY-NC-SA) · RIPE NCC
RIS Live and Atlas · IODA · PeeringDB and the exchanges · Open-Meteo · RainViewer
· EUMETSAT by clouds.matteason.co.uk · NOAA SWPC · USGS · NASA EONET, GIBS and
Black Marble · CelesTrak · Feodo Tracker, Spamhaus DROP, DShield, Tor Project

## For developers

`apps/crates/skulk-core` is the engine, `apps/skulk` the window (Rust, `cxx`, Qt
Quick 6.8+). The globe in `shell/widgets/skulk/globe` serves both: it must not
import `qs.*`. After a change to a shader:

    /usr/lib/qt6/bin/qsb --glsl "300 es,330" -o NAME.qsb NAME

`tests/skulk.sh OUT.png [WAIT ms] [SCRIPT]` photographs the window in an
invisible KWin. The pictures of the land are made by `skulk-core/data/make.py`.
