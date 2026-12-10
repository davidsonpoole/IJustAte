# IJustAte

An iOS calorie and macro tracker. One log per day, holding foods picked from a
local catalog that syncs from [ijustate-server](https://github.com/davidsonpoole/ijustate-server).

Three ways to log:

- **Search**: tap Add Food, tap foods. The sheet stays open for a whole meal.
- **Siri**: "Log oatmeal in IJustAte", "IJustAte banana", or "Log food in
  IJustAte" and answer the question. Works without setup in the Shortcuts app.
- **Photo**: tap Snap Plate (or say "Snap my plate in IJustAte"). The server
  asks Claude what is on the plate, matches each item to your catalog where it
  can, and estimates servings. You review and fix the list before it is logged.

SwiftUI + Core Data + App Intents, iOS 17+, no third-party dependencies.

There is also a [web version](#web-app) in `web/`, served by ijustate-server
to any browser on the tailnet.

## Setup

The server address is not committed. Create your own config before building:

```sh
cp IJustAte/Shared/ServerConfig.example.swift IJustAte/Shared/ServerConfig.swift
```

Then set `baseURL` to your server. `ServerConfig.swift` is gitignored, and the
project will not compile until it exists.

Open `IJustAte.xcodeproj` and run the `IJustAte` scheme.

### Reaching the server

The server is published on a Tailscale tailnet over HTTPS (`make expose` in the
server repo), so `baseURL` is its MagicDNS name — one address that works at
home and on cellular, with no port forwarding and no certificate to manage.

**This device must have Tailscale installed and connected**, or the app cannot
reach the server at all; there is no fallback path by design.

Photo logging also needs `ANTHROPIC_API_KEY` set on the server (see its
README). Without it the rest of the app works and the photo screen says what is
missing.

## Layout

| Folder | What's there |
| --- | --- |
| `App/` | App entry point, `AppRouter` (lets Siri open the camera) |
| `Data/` | `Persistence` (Core Data stack), `FoodStore` (every write), `CatalogSync`, `ServerAPI` |
| `Model/` | Core Data entities, `Macros`, the data model |
| `Intents/` | App Intents and the Siri phrases (`IJustAteShortcuts`) |
| `Views/` | Screens; `Views/Plate/` is the camera and photo review flow |

Siri runs in the app's own process through App Intents, so there is no
extension target. The store stays in the app group container
`group.com.davidsonpoole.ijustate`, where earlier versions kept it.

Log entries have a `servings` count (data model version 2). Existing entries
migrate automatically with 1 serving.

## Food catalog

Foods are either **local** (`FoodEntity.local == true`, created on-device) or
**global** (synced from the server, approved there first). Creating a food saves
it locally and, unless you turn off "Share with the catalog", submits it to the
server for approval. Foods created from a photo stay local. When an approved food
arrives with the same name as a local one, `mergeDuplicateFood` promotes it:
existing log entries are repointed at the global copy and the local one is
deleted.

The client sends the last timestamp it received as `?time=` to fetch only what
changed. A `reset` in the response means "replace the global catalog with this
payload"; the client ignores a reset that arrives with no foods.

## Web app

`web/` is the same app for any browser: plain HTML, CSS and ES modules, no
build step and no dependencies. ijustate-server serves it at its site root
(set `WEB_APP_DIR` to this folder; see the server README), so it shares an
origin with the API and has no server address to configure.

It covers search, new foods, servings, day navigation, and Snap Plate. On a
phone, Snap Plate opens the camera and the button beside it opens the photo
library; on a computer both open a file picker. Siri is iOS-only.

The catalog and your log live in the browser's `localStorage`, the way the iOS
app keeps them on the phone: nothing is logged on the server, and each browser
has its own log, separate from the iOS app's. Add the page to your home screen
to install it as an app; installed web apps are exempt from Safari's
clearing of site data for sites you haven't visited in a while.

| File | What's there |
| --- | --- |
| `js/store.js` | The catalog and log, and every write (the port of `FoodStore`) |
| `js/sync.js` | Catalog sync (`CatalogSync`) |
| `js/api.js` | Server calls (`ServerAPI`) |
| `js/app.js` | Home: the day's totals and entries, entry detail |
| `js/picker.js` | Add Food, New Food, and the food chooser |
| `js/plate.js` | Snap Plate review and the per-item editor |
| `js/ui.js` | DOM helpers, formatting, and the screen stack |

The server reads these files at startup, so run `make restart` in the server
repo after changing them.
