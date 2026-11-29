#!/usr/bin/env python3
"""Checks the game data in src/shared/Data for broken references and makes
sure the whole progression can be completed, from bare hands on Earth to the
wormhole generator.

Run: python3 tools/validate_data.py
Exits with status 1 and a list of problems if anything is wrong.
"""

import json
import sys
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "src" / "shared" / "Data"

# Places where books can be read, and what is needed to get there.
BOOK_PLACES = {
    "escola": None,  # on Earth, always reachable
    "universidade": None,
    "biblioteca": None,
    "estacao_espacial": "estacao_espacial",  # the item must have been built
    "base_lunar": "base_lunar",
}

STATIONS = {"mao", "bancada", "fornalha", "laboratorio", "estaleiro"}


def load(name):
    with open(DATA / f"{name}.json", encoding="utf-8") as f:
        return json.load(f)


def main():
    resources = load("resources")
    sciences = load("sciences")
    items = load("items")
    bodies = load("bodies")

    problems = []

    def by_id(rows, kind):
        out = {}
        for row in rows:
            rid = row["id"]
            if rid in out:
                problems.append(f"{kind}: duplicate id '{rid}'")
            out[rid] = row
        return out

    res = by_id(resources, "resource")
    sci = by_id(sciences, "science")
    itm = by_id(items, "item")
    bod = by_id(bodies, "body")

    for rid in set(res) & set(itm):
        problems.append(f"id '{rid}' is both a resource and an item")
    things = {**res, **itm}

    # --- references -------------------------------------------------------
    for r in resources:
        for b in r["bodies"]:
            if b not in bod:
                problems.append(f"resource {r['id']}: unknown body '{b}'")
        d = r.get("discovers")
        if d and d not in sci:
            problems.append(f"resource {r['id']}: discovers unknown science '{d}'")

    for s in sciences:
        for req in s["requires"]:
            if req not in sci:
                problems.append(f"science {s['id']}: requires unknown '{req}'")
        learn = s["learn"]
        t = learn["type"]
        if t == "book":
            if learn["place"] not in BOOK_PLACES:
                problems.append(f"science {s['id']}: unknown book place '{learn['place']}'")
        elif t == "discover":
            r = learn["resource"]
            if r not in res:
                problems.append(f"science {s['id']}: discover unknown resource '{r}'")
            elif res[r].get("discovers") != s["id"]:
                problems.append(
                    f"science {s['id']}: resource '{r}' does not list it in 'discovers'"
                )
        elif t == "research":
            for c in learn["cost"]:
                if c not in things:
                    problems.append(f"science {s['id']}: research cost unknown '{c}'")
        elif t == "feat":
            pass
        else:
            problems.append(f"science {s['id']}: unknown learn type '{t}'")

    for i in items:
        if i["station"] not in STATIONS:
            problems.append(f"item {i['id']}: unknown station '{i['station']}'")
        for ing in i["ingredients"]:
            if ing not in things:
                problems.append(f"item {i['id']}: unknown ingredient '{ing}'")
            if ing == i["id"]:
                problems.append(f"item {i['id']}: uses itself")
        for req in i["requires"]:
            if req not in sci:
                problems.append(f"item {i['id']}: requires unknown science '{req}'")
        for b in i.get("stats", {}).get("reach", []):
            if b not in bod:
                problems.append(f"item {i['id']}: reaches unknown body '{b}'")

    for b in bodies:
        parent = b.get("parent")
        if parent is not None and parent not in bod:
            problems.append(f"body {b['id']}: unknown parent '{parent}'")
        for m in b["minerals"]:
            if m not in res:
                problems.append(f"body {b['id']}: unknown mineral '{m}'")
            elif b["id"] not in res[m]["bodies"]:
                problems.append(f"body {b['id']}: mineral '{m}' does not list this body")
        for key in ("reachedBy", "suit"):
            v = b.get(key)
            if v is not None and v not in itm:
                problems.append(f"body {b['id']}: {key} unknown item '{v}'")
    for r in resources:
        for b in r["bodies"]:
            if b in bod and r["id"] not in bod[b]["minerals"]:
                problems.append(f"resource {r['id']}: body '{b}' does not list it")

    # science prerequisite graph must have no cycles
    state = {}

    def visit(node, path):
        if state.get(node) == "done":
            return
        if state.get(node) == "active":
            problems.append("science cycle: " + " -> ".join(path + [node]))
            return
        state[node] = "active"
        for req in sci.get(node, {}).get("requires", []):
            visit(req, path + [node])
        state[node] = "done"

    for s in sci:
        visit(s, [])

    if problems:
        report(problems)

    # --- progression: can everything be reached? ---------------------------
    known = set()
    built = set()  # items crafted at least once
    reachable_bodies = {"earth"}

    def mining_tier():
        tiers = [itm[i]["stats"].get("mining", 0) for i in built]
        return max([0] + tiers)

    def suit_ok(body):
        suit = body.get("suit")
        return suit is None or suit in built

    def obtainable_resources():
        tier = mining_tier()
        out = set()
        for r in resources:
            if r["tier"] > tier:
                continue
            if any(b in reachable_bodies and suit_ok(bod[b]) for b in r["bodies"]):
                out.add(r["id"])
        return out

    def have(thing, avail):
        return thing in avail or thing in built

    steps = []
    changed = True
    while changed:
        changed = False
        avail = obtainable_resources()

        for s in sciences:
            if s["id"] in known or not all(r in known for r in s["requires"]):
                continue
            learn = s["learn"]
            ok = False
            if learn["type"] == "book":
                need = BOOK_PLACES[learn["place"]]
                ok = need is None or need in built
            elif learn["type"] == "discover":
                ok = learn["resource"] in avail
            elif learn["type"] == "research":
                ok = "laboratorio" in built and all(have(c, avail) for c in learn["cost"])
            elif learn["type"] == "feat":
                ok = True
            if ok:
                known.add(s["id"])
                steps.append(f"ciência  {s['id']}")
                changed = True

        for i in items:
            if i["id"] in built:
                continue
            if i["station"] != "mao" and i["station"] not in built:
                continue
            if not all(r in known for r in i["requires"]):
                continue
            if not all(have(c, avail) for c in i["ingredients"]):
                continue
            built.add(i["id"])
            steps.append(f"item     {i['id']}")
            for b in i.get("stats", {}).get("reach", []):
                reachable_bodies.add(b)
            changed = True

    final_avail = obtainable_resources()
    for s in sciences:
        if s["id"] not in known:
            problems.append(f"progression: science '{s['id']}' can never be learned")
    for i in items:
        if i["id"] not in built:
            problems.append(f"progression: item '{i['id']}' can never be built")
    for r in resources:
        if r["id"] not in final_avail:
            problems.append(f"progression: resource '{r['id']}' can never be collected")
    for b in bodies:
        if b["id"] not in reachable_bodies:
            problems.append(f"progression: body '{b['id']}' can never be reached")

    if problems:
        report(problems)

    if "--steps" in sys.argv:
        print("\n".join(steps))
    print(
        f"OK: {len(resources)} recursos, {len(sciences)} ciências, "
        f"{len(items)} itens, {len(bodies)} corpos; progressão completa em {len(steps)} passos."
    )


def report(problems):
    print(f"{len(problems)} problema(s) nos dados do jogo:")
    for p in problems:
        print("  -", p)
    sys.exit(1)


if __name__ == "__main__":
    main()
