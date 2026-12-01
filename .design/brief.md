# Design Brief — Smart Car

## Product

- **Core job:** Monitor a car through an OBD-II adapter, record trips, and review telemetry and fuel usage.
- **Primary screen / entry point:** Home dashboard for connection status; live-data screen during a trip; settings for adapter selection and diagnostics.
- **Success looks like:** The app only offers live telemetry or command diagnostics after the adapter is genuinely connected, and clearly distinguishes connecting, connected, and failed states.

## Context of use

- **Moment:** Before and during a drive, often while the phone is mounted or handled briefly.
- **Environment:** Changing daylight, glare, vibration, and limited attention.
- **Device & input:** Android phone at arm's length, one-handed touch interaction.
- **User state:** Practical driver who needs a trustworthy status and a clear next action, not protocol details.
- **Content character:** Dense numeric telemetry, status labels, buttons, and diagnostic logs.

## Direction

- **Register:** Calm, precise, reassuring automotive instrumentation.
- **Unlike:** Generic dashboard cards with decorative charts or ambiguous green indicators.
- **Thesis:** For a driver preparing or monitoring a trip, the connection flow should feel precise and reassuring because a false “connected” state wastes a drive; the signature move is an explicit adapter state with one primary next action.
- **Signature element:** A prominent, honest OBD connection state paired with a single context-appropriate action: connect, open live data, or disconnect.

## Dials

| Dial | Setting (0–10) | Why |
|---|---|---|
| Density | 7/10 | Status must be glanceable; settings remain compact. |
| Contrast | 8/10 | Dark theme must survive sunlight and glare. |
| Chroma | 5/10 | Reserve icy blue for actions, green for success, orange for progress, red for failure. |
| Type voice | 7/10 | Direct Polish labels with compact supporting text. |
| Motion | 2/10 | Only subtle progress indication; no decorative motion while driving. |
| Depth / ornament | 3/10 | Existing flat cards and borders are sufficient. |
| Literalism | 8/10 | Use concrete labels such as “Połącz z OBD II” and “Rozłącz OBD II”. |
| Data-to-chrome | 8/10 | Telemetry and connection truth matter more than ornament. |
| Expressiveness | 3/10 | Restrained instrumentation aesthetic. |

## Constraints

- **Brand assets:** Existing dark Material 3 theme; icy blue primary, orange warning, green success, red error.
- **Non-negotiables:** Preserve the current visual language, Polish copy, Android Bluetooth permissions, native auto-service socket ownership, and local replay mode. Never imply a live session before the socket is connected.
- **References:** Existing `lib/app/resources/app_theme.dart`, `lib/app.dart`, and `lib/pages/settings/ui/settings_page.dart`.

## Evidence & assumptions

- **Evidence:** Dark Material 3 theme and automotive dashboard in `lib/app/resources/app_theme.dart`; existing OBD status card and settings device tile; user-reported false-positive Bluetooth connection.
- **ASSUMED — confirm:** The phone is primarily used at arm's length in a car, and connection setup happens before driving rather than as a distraction while moving.
