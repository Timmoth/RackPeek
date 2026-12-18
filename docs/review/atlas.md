# RackPeek Web UI — review atlas

Persona throughout: a home-labber documenting their own kit (no sign-in, single user).
Demo data: `RackPeek.Web.Viewer/wwwroot/config/config.yaml` (8 hardware, 6 systems, 6 services, 6 connections).

| # | Workflow | Status | Last reviewed |
|---|---|---|---|
| 1 | See my lab at a glance | not reviewed | — |
| 2 | Document a piece of hardware | not reviewed | — |
| 3 | Document a system (VM / host / container) | not reviewed | — |
| 4 | Document a service | not reviewed | — |
| 5 | Find something | not reviewed | — |
| 6 | See how it's wired (topology) | not reviewed | — |
| 7 | Plan an IP / port | not reviewed | — |
| 8 | Export to my tools (Ansible / SSH / hosts) | not reviewed | — |
| 9 | Edit or import the raw YAML | not reviewed | — |
| 10 | Drive it from the CLI emulator | not reviewed | — |
| 11 | Read the docs | not reviewed | — |

---

## 1. See my lab at a glance
Route: `/`
- Land on Home: totals, tools list, physical + logical diagrams, tags, labels.
- Click a total, a tool, a tag or a label to drill in.

![](screens/overview/overview.jpg)

Open notes (reviewer):
- Totals card stretches to match its neighbour and is mostly empty space.
- Subnet Browser and the three exports are only reachable from Home, not the header nav.

## 2. Document a piece of hardware
Routes: `/hardware/tree`, `/<kind>/list`, `/resources/hardware/{name}`
- Open Hardware; pick a kind tab or a name in the tree.
- On the list or detail page: add by name, then fill CPU, RAM, drives, ports, GPUs, tags, labels, notes inline.
- Rename / clone / delete from the card header.

![](screens/hardware/hardware.jpg) ![](screens/hardware/hardware-detail.jpg)

Open notes (reviewer):
- Detail page shows the name twice (page header and card header).
- Server cards have no "Edit" action while switch cards do; actions differ by kind.
- A markdown `#` heading in notes renders at page-title size.
- Unknown name shows `does-not-exist ()` with empty brackets.
- Empty kind list reads "no laptop found" (lower-case, terse).

## 3. Document a system
Routes: `/systems/list`, `/resources/systems/{name}`
- Add a system, set type / OS / cores / RAM / IP, choose what it runs on.
- Detail page shows a breadcrumb up the runs-on chain and child services below.

![](screens/systems/systems.jpg)

Open notes (reviewer):
- Breadcrumb wraps one word per line at narrower widths.
- "Add Service" and "Add System" forms sit under the detail card, easy to miss what they attach to.

## 4. Document a service
Routes: `/services/list`, `/resources/services/{name}`
- Add a service, set IP / port / protocol / URL, choose its system.

![](screens/services/services.jpg)

## 5. Find something
Routes: header search, `/tags/{tag}`, `/labels/{label}`
- Type in the header search; pick a result.
- Or click a tag / label to list everything carrying it.

![](screens/find/find.jpg) ![](screens/find/find-tags.jpg)

Open notes (reviewer):
- Results say "via name: proxmox-node01" even when the match is simply the name.

## 6. See how it's wired
Routes: `/visualise`, `/visualise/{view}`, `/connections`
- Switch Physical / Logical, zoom, save PNG or Mermaid.
- Connections are added from a port on a hardware card.

![](screens/topology/topology.jpg)

Open notes (reviewer):
- Eyebrow says "KNOWLEDGE BASE" above the diagram.
- `/connections` is an unlinked stub: an "Add Connection" button and no list of the 6 existing links.

## 7. Plan an IP / port
Route: `/subnets`
- See subnets, used addresses, next free IP and port; filter by IP or `:port`.

![](screens/subnets/subnets.jpg)

## 8. Export to my tools
Routes: `/ansible/inventory`, `/ssh/export`, `/hosts/export`
- Set options, press Generate, copy output.

![](screens/exports/exports.jpg)

Open notes (reviewer):
- Output box is an empty black panel until Generate is pressed.
- Ansible: example values are real values (not placeholders); second line of Global Variables is oddly indented.

## 9. Edit or import the raw YAML
Routes: `/yaml`, `/yaml/import`

![](screens/yaml/yaml.jpg)

Open notes (reviewer):
- Header row spreads title and two links across the width awkwardly.

## 10. CLI emulator
Route: `/cli`

![](screens/cli/cli.jpg)

## 11. Docs
Route: `/docs/{page}`

![](screens/docs/docs.jpg)

---

## Cross-cutting (reviewer)
- Browser tab says just "RackPeek" on Subnets, Connections, the three exports and the 404 page.
- Fixed: reconnect overlay script 404'd on every page (wrong path in the shared layout).
