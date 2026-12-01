#!/usr/bin/env python3
"""Regenerate ClassCodex/Data/Abilities.lua and Data/Talents.lua from WoW Forever's
own client tables (DB2), as published by wago.tools for the `wowf` product.

    python3 dev/tools/generate.py --fetch            # download the latest wowf build's tables, then build
    python3 dev/tools/generate.py --fetch 1.60.1.71139
    python3 dev/tools/generate.py                    # rebuild from the newest build in dev/tools/source/wago/

Data/*.lua are fully generated: never hand-edit them.
  * build-time corrections: dev/tools/overrides.json (spells to add to / drop from class spell lists)
  * runtime corrections:    Data/Overrides.lua
Nothing in dev/tools/ ships with the addon (see .pkgmeta).
"""
import csv
import json
import os
import re
import sys
import urllib.request
from collections import defaultdict

TOOLS = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(TOOLS))  # the addon folder: this file is in dev/tools/
SRC_DIR = os.path.join(TOOLS, "source", "wago")
OVERRIDES = os.path.join(TOOLS, "overrides.json")
WAGO = "https://wago.tools"
PRODUCT = "wowf"

# Class spell tabs (SkillLine IDs), in spellbook order. Stable since 1.x.
CLASS_SKILLS = {
    "WARRIOR": [26, 256, 257], "PALADIN": [594, 267, 184], "HUNTER": [50, 163, 51],
    "ROGUE": [253, 38, 39, 40], "PRIEST": [613, 56, 78], "SHAMAN": [375, 373, 374],
    "MAGE": [237, 8, 6], "WARLOCK": [355, 354, 593], "DRUID": [574, 134, 573],
}
CLASS_ID = {"WARRIOR": 1, "PALADIN": 2, "HUNTER": 3, "ROGUE": 4, "PRIEST": 5, "SHAMAN": 7, "MAGE": 8, "WARLOCK": 9, "DRUID": 11}
CLASS_ORDER = list(CLASS_SKILLS)
NODE_SPACING = 600

TABLES = ["SkillLine", "SkillLineAbility", "SpellLevels", "SpellName", "Spell", "SpellEffect", "SpellMisc",
          "SpellDuration", "SpellRadius", "SpellCooldowns", "SpellAuraOptions", "TalentTab", "SkillLineXTraitTree", "TraitNode",
          "TraitNodeEntry", "TraitNodeXTraitNodeEntry", "TraitEdge", "TraitCond", "TraitNodeGroupXTraitNode",
          "TraitNodeGroupXTraitCond", "TraitDefinition", "TraitDefinitionEffectPoints", "CurvePoint",
          "SkillRaceClassInfo"]


# --------------------------------------------------------------------------- fetching
def http(url):
    req = urllib.request.Request(url, headers={"User-Agent": "ClassCodex-datagen"})
    return urllib.request.urlopen(req, timeout=300).read().decode("utf-8")


def latest_build():
    builds = json.loads(http(WAGO + "/api/builds"))[PRODUCT]
    return builds[0]["version"]


BUILD_RE = re.compile(r"^\d+(\.\d+){3}$")


def check_build(build):
    # the build string names a folder and goes into a URL: allow only "1.60.1.71139" shapes
    if not BUILD_RE.match(str(build)):
        raise SystemExit("not a build number: %r" % (build,))
    return build


def lua_comment(s):
    # a Lua line comment ends at a newline: keep names on one line
    return re.sub(r"[\r\n]+", " ", str(s))


def fetch(build):
    out = os.path.join(SRC_DIR, check_build(build))
    os.makedirs(out, exist_ok=True)
    for t in TABLES:
        text = http("%s/db2/%s/csv?build=%s" % (WAGO, t, build)).replace("\r", "")
        with open(os.path.join(out, t + ".csv"), "w", encoding="utf-8") as f:
            f.write(text)
        print("fetched", t, len(text), "bytes")
    return out


# --------------------------------------------------------------------------- loading
class DB:
    def __init__(self, path):
        self.path = path

    def rows(self, name):
        with open(os.path.join(self.path, name + ".csv"), encoding="utf-8", newline="") as f:
            return list(csv.DictReader(f))


def I(v):
    try:
        return int(v)
    except (TypeError, ValueError):
        return int(float(v or 0))


# --------------------------------------------------------------------------- tooltip text rendering
class Renderer:
    """Renders the $-tokens of a spell description that talent tooltips use."""

    def __init__(self, db):
        self.effects = defaultdict(dict)
        for r in db.rows("SpellEffect"):
            if I(r["DifficultyID"]) == 0:
                self.effects[I(r["SpellID"])][I(r["EffectIndex"])] = r
        self.desc = {I(r["ID"]): r["Description_lang"] for r in db.rows("Spell")}
        dur = {I(r["ID"]): I(r["Duration"]) for r in db.rows("SpellDuration")}
        self.duration = {}
        for r in db.rows("SpellMisc"):
            if I(r["DifficultyID"]) == 0:
                self.duration[I(r["SpellID"])] = dur.get(I(r["DurationIndex"]), 0)
        self.radius = {I(r["ID"]): float(r["Radius"]) for r in db.rows("SpellRadius")}
        self.aura = {I(r["SpellID"]): r for r in db.rows("SpellAuraOptions") if I(r["DifficultyID"]) == 0}

    @staticmethod
    def num(v):
        v = abs(v)
        if abs(v - round(v)) < 1e-6:
            return str(int(round(v)))
        return ("%.2f" % v).rstrip("0").rstrip(".")

    @staticmethod
    def secs(ms):
        s = ms / 1000.0
        if s >= 60 and s % 60 == 0:
            m = int(s // 60)
            return "%d min" % m
        return Renderer.num(s) + " sec"

    def value(self, spell, letter, idx, over):
        """Effect value for $s/$m/$o/$t/$a etc. `over` maps effect index -> rank value for the talent spell."""
        eff = self.effects.get(spell, {}).get(idx - 1)
        if letter in "smSM":
            if over is not None and (idx - 1) in over:
                return over[idx - 1]
            return float(eff["EffectBasePointsF"]) if eff else None
        if letter in "oO" and eff:
            base = over.get(idx - 1, float(eff["EffectBasePointsF"])) if over else float(eff["EffectBasePointsF"])
            period = I(eff["EffectAuraPeriod"]) or 1
            return base * (self.duration.get(spell, 0) // period)
        if letter in "tT" and eff:
            return I(eff["EffectAuraPeriod"]) / 1000.0
        if letter in "aA" and eff:
            return self.radius.get(I(eff["EffectRadiusIndex_0"]))
        return None

    def render(self, spell, over=None):
        text = self.desc.get(spell, "")
        if not text:
            return None
        unresolved = []

        def tok(m):
            ref = I(m.group("ref")) if m.group("ref") else spell
            o = over if ref == spell else None
            letter, idx = m.group("l"), I(m.group("i") or 1)
            if letter in "dD":
                ms = self.duration.get(ref)
                return self.secs(ms) if ms else unresolved.append(m.group(0)) or m.group(0)
            if letter in "uU":
                a = self.aura.get(ref)
                return str(I(a["CumulativeAura"])) if a else m.group(0)
            if letter in "nN":
                a = self.aura.get(ref)
                return str(I(a["ProcCharges"])) if a else m.group(0)
            v = self.value(ref, letter, idx, o)
            if v is None:
                unresolved.append(m.group(0))
                return m.group(0)
            return self.num(v)

        def div(m):  # $/1000;S1
            inner = re.sub(r"\$(?P<ref>\d+)?(?P<l>[a-zA-Z])(?P<i>\d)?", tok, "$" + m.group(2))
            try:
                return self.num(float(inner) / float(m.group(1)))
            except ValueError:
                unresolved.append(m.group(0))
                return m.group(0)

        def expr(m):  # ${$m1/-10}
            inner = re.sub(r"\$(?P<ref>\d+)?(?P<l>[a-zA-Z])(?P<i>\d)?", tok, m.group(1))
            if re.fullmatch(r"[\d\s.+\-*/()]+", inner):
                try:
                    return self.num(eval(inner, {"__builtins__": {}}))  # arithmetic only, checked above
                except Exception:
                    pass
            unresolved.append(m.group(0))
            return "?"

        # $?a5487|a9634[shown if you have it][shown if not]: keep the first branch
        text = re.sub(r"\$\?[^\[\s]*\[([^\]]*)\]\[[^\]]*\]", r"\1", text)
        # $@spelltooltip414924 embeds another spell's tooltip, which we can't render here
        text = re.sub(r"\$@spell(?:tooltip|desc)\d+", "", text)
        text = re.sub(r"\$\{([^}]*)\}(\.\d)?", expr, text)
        text = re.sub(r"\$/(\d+);(\d*[a-zA-Z]\d?)", div, text)
        text = re.sub(r"\$(?P<ref>\d+)?(?P<l>[sSmMoOtTaAdDuUnN])(?P<i>\d)?(?![a-zA-Z])", tok, text)
        # conditionals / player-dependent tokens: drop the markup, keep it readable
        text = re.sub(r"\$[lL]([^:;]+):([^;]+);", r"\2", text)
        text = re.sub(r"\$\??[a-zA-Z<][^\s.,]*", "?", text)
        text = text.replace("|C", "|c").replace("|R", "|r")
        return text.replace("\r", "").strip()


# --------------------------------------------------------------------------- abilities
# --------------------------------------------------------------------------- roles
# Each ability gets one role for the "Group by role" view. Curated names in
# overrides.json "roles" win; otherwise the English tooltip text decides, in
# this order. The client has no cooldown table in our export, so "bigcd" is
# curated only.
ROLE_ORDER = ["interrupt", "cc", "defensive", "bigcd", "mobility", "healing", "core", "utility"]
ROLE_RULES = [
    ("interrupt", r"\binterrupts? (?:the )?spell|\binterrupts? (?:spell)?casting"),
    ("cc", r"\bstun|incapacitat|\bfear|run in fear|flee|polymorph|\bsleep|disorient|horrif|\bbanish|seduc|\bcharm|"
           r"\bsilenc|\broots?\b|immobiliz|cannot move|knock(?:ed|s)? (?:back|down)|\bconfus|daze"),
    ("mobility", r"your (?:movement|run) speed|movement speed (?:of you|by)|\bcharge[s]? (?:an|to|at)|teleport|"
                 r"\bleap|swim speed"),
    ("defensive", r"damage taken|dodge chance|parry chance|\babsorb|\bimmun|invulnerab|chance to be (?:hit|critically)|"
                  r"block chance|reduc\w* (?:all )?(?:physical )?damage (?:done to|you take)|increases? (?:your )?armor"),
    ("healing", r"\bheal"),
    ("core", r"\bdamage\b|\bdeals?\b|\bcaus\w+ \$?\w+ (?:to \$?\w+ )?\w+ damage"),
    ("cc", r"\bslow|movement (?:speed )?(?:reduced|slowed)|reduc\w+ (?:its|their|the target's) movement"),
]


# SpellEffect.Effect / EffectAura values used to recognise roles
E_HEAL, E_RESURRECT, E_TELEPORT, E_INTERRUPT, E_CHARGE, E_LEAP, E_SUMMON = 10, 18, 5, 68, 96, 29, 28
E_DAMAGE = {2, 17, 31, 58, 121, 9}          # school / weapon damage, health leech
A_HARD_CC = {12, 5, 7, 26, 27, 6, 95}       # stun, confuse, fear, root, silence, charm, ghost
A_SLOW = {33}
A_SPEED = {31, 129}
A_DEFENSIVE = {87, 69, 49, 47, 51, 39, 41, 77, 184, 186}  # dmg taken, absorb, dodge, parry, block, immunities, attacker miss
A_HOT = {8}
A_DOT = {3, 53}
BIG_CD_MS = 120000


def effect_facts(db):
    facts = defaultdict(lambda: {"effects": set(), "auras": set(), "self_auras": set(), "cd": 0})
    for r in db.rows("SpellEffect"):
        f = facts[I(r["SpellID"])]
        f["effects"].add(I(r["Effect"]))
        aura = I(r["EffectAura"])
        if aura:
            f["auras"].add(aura)
            if I(r["ImplicitTarget_0"]) == 1:  # TARGET_UNIT_CASTER
                f["self_auras"].add(aura)
    for r in db.rows("SpellCooldowns"):
        f = facts[I(r["SpellID"])]
        f["cd"] = max(f["cd"], I(r["RecoveryTime"]), I(r["CategoryRecoveryTime"]))
    return facts


def classify(name, desc, curated, fx=None):
    if name in curated:
        return curated[name]
    if name.startswith(("Teleport:", "Portal:", "Track ", "Conjure ")):
        return "utility"
    if fx:
        e, a = fx["effects"], fx["auras"]
        if E_INTERRUPT in e:
            return "interrupt"
        if a & A_HARD_CC:
            return "cc"
        if E_RESURRECT in e or E_SUMMON in e or (E_TELEPORT in e and not e & E_DAMAGE):
            return "utility"
        if E_CHARGE in e or E_LEAP in e or fx["self_auras"] & A_SPEED:
            return "mobility"
        if fx["self_auras"] & A_DEFENSIVE or (a & A_DEFENSIVE and fx["cd"] >= 60000):
            return "defensive"
        if (E_HEAL in e or a & A_HOT) and not e & E_DAMAGE:
            return "healing"
        if fx["cd"] >= BIG_CD_MS and not e & E_DAMAGE:
            return "bigcd"
        if e & E_DAMAGE or a & A_DOT:
            return "core"
        if a & A_SLOW:
            return "cc"
    text = (desc or "").replace("\n", " ")
    for role, pat in ROLE_RULES:
        if re.search(pat, text, re.I):
            return role
    return "utility"


PLAYABLE_RACES = 0x7FF  # races 1-11, the ones WoW Forever's character creation offers


def build_abilities(db, ov, talent_levels=None):
    """talent_levels: talent spell ID -> level it can first be learned. Active talents
    (Stormstrike, Adrenaline Rush...) are spells in their own right, so they're listed
    too; passive talents are not."""
    talent_levels = talent_levels or {}
    names = {I(r["ID"]): r["Name_lang"] for r in db.rows("SpellName")}
    levels = {I(r["SpellID"]): r for r in db.rows("SpellLevels") if I(r["DifficultyID"]) == 0}
    trait_spells = {I(r["SpellID"]) for r in db.rows("TraitDefinition")}
    misc_rows = db.rows("SpellMisc")
    # The cached SpellMisc.csv is trimmed (mostly talents), so the passive flag of many class
    # spells (Reincarnation, Safe Fall...) is missing from it. SpellMiscPassive.csv holds the
    # SpellMisc rows (ID, Attributes_0, DifficultyID, DurationIndex, SpellID only) of every
    # listed class spell that is passive, taken from the full table for this build.
    if os.path.exists(os.path.join(db.path, "SpellMiscPassive.csv")):
        misc_rows = misc_rows + db.rows("SpellMiscPassive")
    passive = {I(r["SpellID"]) for r in misc_rows if I(r["Attributes_0"]) & 0x40}
    has_misc = {I(r["SpellID"]) for r in misc_rows}
    skill_names = {I(r["ID"]): r["DisplayName_lang"] for r in db.rows("SkillLine")}
    subtext = {I(r["ID"]): r["NameSubtext_lang"] for r in db.rows("Spell")}
    desc = {I(r["ID"]): r["Description_lang"] for r in db.rows("Spell")}
    curated = ov.get("roles", {})
    facts = effect_facts(db)
    unknown = set(curated.values()) - set(ROLE_ORDER)
    if unknown:
        raise SystemExit("overrides.json roles: unknown role(s) %s" % sorted(unknown))
    include, exclude = set(ov.get("includeSpells", [])), set(ov.get("excludeSpells", []))
    rows = db.rows("SkillLineAbility")

    out = ["local _, ns = ...", "-- GENERATED by tools/generate.py from WoW Forever client tables. Do not edit.",
           "-- ns.Abilities[CLASS] = { {name, spells = { {{id, level, id, level, ...}, role = \"core\", race = {raceIDs}, talent = talentSpellID}, ...}}, ... }",
           "ns.Abilities = {"]
    for cls in CLASS_ORDER:
        cbit = 1 << (CLASS_ID[cls] - 1)
        out.append('["%s"]={' % cls)
        for skill in CLASS_SKILLS[cls]:
            picked = {}
            for r in rows:
                if I(r["SkillLine"]) != skill:
                    continue
                sp, cm = I(r["Spell"]), I(r["ClassMask"])
                if cm and not cm & cbit:
                    continue
                lv = levels.get(sp)
                lvl = I(lv["SpellLevel"]) if lv else 0
                if sp in trait_spells and sp in talent_levels and sp not in passive and sp not in exclude:
                    lvl = talent_levels[sp]  # an active talent: list it at the level it unlocks
                elif sp not in include:
                    if sp in exclude or lvl == 0 or sp in trait_spells or "DND" in names.get(sp, ""):
                        continue
                    if lv and r["AcquireMethod"] == "3" and I(lv["BaseLevel"]) == 0:
                        continue  # rune / engraving spells
                # race mask: 0 or all bits = every race. A spell can have several rows
                # (e.g. one per faction), so combine them instead of keeping the first.
                race = I(r["RaceMasks_0"]) & 0xFFFFFFFF
                if race == 0xFFFFFFFF or race & PLAYABLE_RACES == PLAYABLE_RACES:
                    race = 0
                if sp in picked:
                    old = picked[sp]["race"]
                    both = 0 if (old == 0 or race == 0) else old | race
                    picked[sp]["race"] = 0 if both & PLAYABLE_RACES == PLAYABLE_RACES else both
                    continue
                picked[sp] = {"id": sp, "level": max(lvl, 1), "race": race}
            groups = {}
            for s in sorted(picked.values(), key=lambda s: (s["level"], s["id"])):
                # poisons name their ranks "Instant Poison II" etc.: group those as ranks too
                base = re.sub(r" (?:I|II|III|IV|V|VI|VII|VIII)$", "", names.get(s["id"], str(s["id"])))
                key = (base, s["race"])
                groups.setdefault(key, []).append(s)
            # a race-only variant of a spell everyone has (e.g. a starting rank) joins the main entry
            for (name, race) in [k for k in groups if k[1]]:
                if (name, 0) in groups:
                    merged = groups[(name, 0)] + groups.pop((name, race))
                    groups[(name, 0)] = sorted(merged, key=lambda s: (s["level"], s["id"]))
            entries = []
            for (name, race), members in groups.items():
                ranks, seen = [], set()
                for m in members:
                    # one entry per rank: variants of a rank (e.g. off-hand halves) share its subtext and level
                    key = (subtext.get(m["id"], ""), m["level"])
                    if key in seen:
                        continue
                    seen.add(key)
                    ranks.append(m)
                races = [b + 1 for b in range(32) if race > 0 and race & (1 << b)]
                entries.append((ranks[0]["level"], name, ranks, races))
            entries.sort(key=lambda e: (e[0], e[1].casefold()))
            out.append('{name=%s,spells={' % lua_str(skill_names.get(skill, "")))
            for _, name, ranks, races in entries:
                rk = ",".join("%d,%d" % (m["id"], m["level"]) for m in ranks)
                extra = ',role="%s"' % classify(name, desc.get(ranks[-1]["id"]) or desc.get(ranks[0]["id"]), curated,
                                                facts.get(ranks[-1]["id"]))
                if races:
                    extra += ",race={%s}" % ",".join(map(str, races))
                if ranks[-1]["id"] in passive:
                    extra += ",passive=true"  # drawn round, with a "Passive" subtitle, like the native book
                out.append("{{%s}%s}, -- %s" % (rk, extra, lua_comment(name)))
            out.append("}},")
        out.append("},")
    out.append("}")
    if talent_levels:  # second pass only, so the warning prints once
        listed = {int(x) for x in re.findall(r"\{\{(\d+),", "\n".join(out))}
        missing = sorted(listed - has_misc)
        if missing:
            print("note: %d listed spells have no row in the trimmed SpellMisc.csv. Their passive flag "
                  "comes from SpellMiscPassive.csv, which was checked against the full table for "
                  "1.60.1.71139; for a new build, run --fetch to get the full table" % len(missing))
    return "\n".join(out) + "\n"


# --------------------------------------------------------------------------- weapon skills
# weapon skill lines (SkillLine.CategoryID 6), named here only for the generated comments
WEAPON_SKILLS = {43: "Swords", 55: "Two-Handed Swords", 44: "Axes", 172: "Two-Handed Axes", 54: "Maces",
                 160: "Two-Handed Maces", 229: "Polearms", 136: "Staves", 173: "Daggers", 473: "Fist Weapons",
                 45: "Bows", 46: "Guns", 226: "Crossbows", 176: "Thrown", 228: "Wands", 118: "Dual Wield"}


def build_weapons(db, ov=None):
    """Which classes can learn each weapon skill (SkillLineAbility class masks), which start
    with it and from what level (SkillRaceClassInfo). Where to learn it isn't in the client
    data: it comes from the curated weaponTrainers map in overrides.json."""
    trainers = (ov or {}).get("weaponTrainers", {})
    sla = defaultdict(list)
    for r in db.rows("SkillLineAbility"):
        if I(r["SkillLine"]) in WEAPON_SKILLS:
            sla[I(r["SkillLine"])].append(r)
    info = defaultdict(list)
    for r in db.rows("SkillRaceClassInfo"):
        if I(r["SkillID"]) in WEAPON_SKILLS and I(r["RaceMasks_0"]) == -1:
            info[I(r["SkillID"])].append(r)  # rows for every race; race-specific ones are starting kits
    out = ["local _, ns = ...", "-- GENERATED by tools/generate.py. Do not edit.",
           "-- ns.Weapons = { {spell = proficiency spell, classes = class bit mask, starts = classes that",
           "--   begin with it, levels = {[classID] = min level}, classTrainer = true (learned from the class trainer),",
           "--   trainers = {Alliance = {cities}, Horde = {cities}} (weapon master cities, from overrides.json)}, ... }",
           "ns.Weapons = {"]
    for skill, name in WEAPON_SKILLS.items():
        rows = sla.get(skill)
        if not rows:
            continue
        best = sorted(rows, key=lambda r: (r["AcquireMethod"] != "2", -I(r["ClassMask"]), I(r["ID"])))[0]
        classes = 0
        for r in rows:
            # AcquireMethod 3 rows are never learned normally (e.g. Season of Discovery rune
            # plumbing that gives Shamans Dual Wield); they'd add classes that can't use it
            if r["AcquireMethod"] != "3":
                classes |= I(r["ClassMask"])
        starts, levels = 0, {}
        for r in info.get(skill, []):
            cm = I(r["ClassMask"]) & classes  # ignore rows for classes that can't learn it
            if r["Availability"] == "1":
                starts |= cm
            if I(r["MinLevel"]):
                for cid in range(1, 12):
                    if cm & (1 << (cid - 1)):
                        levels[cid] = I(r["MinLevel"])
        extra = ""
        if levels:
            extra += ",levels={%s}" % ",".join("[%d]=%d" % kv for kv in sorted(levels.items()))
        if skill == 118:
            extra += ",classTrainer=true"
        t = trainers.get(str(skill))
        if t:
            extra += ",trainers={%s}" % ",".join(
                "%s={%s}" % (f, ",".join(lua_str(c) for c in t[f])) for f in ("Alliance", "Horde") if t.get(f))
        out.append("{spell=%s,classes=%d,starts=%d%s}, -- %s" % (best["Spell"], classes, starts, extra, lua_comment(name)))
    out.append("}")
    return "\n".join(out) + "\n"


# --------------------------------------------------------------------------- talents
def lua_str(s):
    out = []
    for ch in str(s):
        if ch == "\\":
            out.append("\\\\")
        elif ch == '"':
            out.append('\\"')
        elif ch == "\n":
            out.append("\\n")
        elif 0x20 <= ord(ch) <= 0x7E:
            out.append(ch)
        else:
            out.append("".join("\\%d" % b for b in ch.encode("utf-8")))
    return '"' + "".join(out) + '"'


def build_talents(db, ability_names):
    rnd = Renderer(db)
    names = {I(r["ID"]): r["Name_lang"] for r in db.rows("SpellName")}
    tree_of_skill = {I(r["SkillLineID"]): I(r["TraitTreeID"]) for r in db.rows("SkillLineXTraitTree")}
    nodes = defaultdict(list)
    for r in db.rows("TraitNode"):
        nodes[I(r["TraitTreeID"])].append(r)
    node_entries = defaultdict(list)
    for r in sorted(db.rows("TraitNodeXTraitNodeEntry"), key=lambda r: I(r["_Index"])):
        node_entries[I(r["TraitNodeID"])].append(I(r["TraitNodeEntryID"]))
    entries = {I(r["ID"]): r for r in db.rows("TraitNodeEntry")}
    defs = {I(r["ID"]): r for r in db.rows("TraitDefinition")}
    edges = defaultdict(list)
    for r in db.rows("TraitEdge"):
        # types 2 and 3: left node is a prerequisite of the right node (0 is the visual back-link)
        if I(r["Type"]) in (2, 3):
            edges[I(r["RightTraitNodeID"])].append(I(r["LeftTraitNodeID"]))
    groups = defaultdict(list)
    for r in db.rows("TraitNodeGroupXTraitNode"):
        groups[I(r["TraitNodeID"])].append(I(r["TraitNodeGroupID"]))
    cond_of_group = defaultdict(list)
    for r in db.rows("TraitNodeGroupXTraitCond"):
        cond_of_group[I(r["TraitNodeGroupID"])].append(I(r["TraitCondID"]))
    conds = {I(r["ID"]): r for r in db.rows("TraitCond")}
    curve = defaultdict(list)
    for r in db.rows("CurvePoint"):
        curve[I(r["CurveID"])].append((I(r["OrderIndex"]), float(r["Pos_0"]), float(r["Pos_1"])))
    points = defaultdict(dict)
    for r in db.rows("TraitDefinitionEffectPoints"):
        points[I(r["TraitDefinitionID"])][I(r["EffectIndex"])] = sorted(curve[I(r["CurveID"])])
    tabs = defaultdict(list)
    for r in db.rows("TalentTab"):
        tabs[I(r["ClassMask"])].append(r)

    def at_rank(defn, rank):
        out = {}
        for idx, pts in points.get(defn, {}).items():
            val = None
            for _, x, y in pts:
                if x <= rank:
                    val = y
            if val is not None:
                out[idx] = val
        return out

    out = ["local _, ns = ...", "-- GENERATED by tools/generate.py from WoW Forever client tables. Do not edit.",
           "-- ns.Talents[CLASS] = { {key, talents = { {name, icon, row, col, maxRank, rank1Text, maxRankText,",
           "--   req = {row, col, points}, spell = id, pts = treePointsRequired, mods = {first-rank spell IDs of abilities it modifies}}, ... }}, x3 }",
           "ns.Talents = {"]
    problems = []
    for cls in CLASS_ORDER:
        tree = next(tree_of_skill[s] for s in CLASS_SKILLS[cls] if s in tree_of_skill)
        ns_ = nodes[tree]
        xs = sorted({I(n["PosX"]) for n in ns_})
        bands, start = [], xs[0]
        for a, b in zip(xs, xs[1:] + [None]):
            if b is None or b - a > NODE_SPACING * 2:
                bands.append((start, a))
                start = b
        # drop stray nodes far outside the three 4-column tabs (e.g. hidden helper nodes)
        counts = [sum(1 for n in ns_ if lo <= I(n["PosX"]) <= hi) for lo, hi in bands]
        for (lo, hi), c in zip(bands, counts):
            if c < 3:
                problems.append("%s: ignored %d stray node(s) at x=%d" % (cls, c, lo))
        bands = [b for b, c in zip(bands, counts) if c >= 3]
        ns_ = [n for n in ns_ if any(lo <= I(n["PosX"]) <= hi for lo, hi in bands)]
        if len(bands) != 3:
            sys.exit("%s: expected 3 talent tabs, found %d" % (cls, len(bands)))
        min_y = min(I(n["PosY"]) for n in ns_)
        stray = [n for n in ns_ if (I(n["PosY"]) - min_y) // NODE_SPACING > 6]
        if stray:
            problems.append("%s: ignored %d node(s) below the 7th row" % (cls, len(stray)))
            ns_ = [n for n in ns_ if n not in stray]
        ctabs = sorted(tabs[1 << (CLASS_ID[cls] - 1)], key=lambda r: I(r["OrderIndex"]))
        out.append('["%s"]={' % cls)
        pos = {}
        for n in ns_:
            x, y = I(n["PosX"]), I(n["PosY"])
            t = next(i for i, (lo, hi) in enumerate(bands) if lo <= x <= hi)
            pos[I(n["ID"])] = (t, (y - min_y) // NODE_SPACING, (x - bands[t][0]) // NODE_SPACING)
        for t, (lo, hi) in enumerate(bands):
            # anchor columns on the tab's left edge: a 4-wide tab spans 3 gaps
            width = (hi - lo) // NODE_SPACING
            if width != 3:
                problems.append("%s tab %d spans %d columns" % (cls, t, width + 1))
            out.append("{key=%s,talents={" % lua_str(ctabs[t]["BackgroundFile"]))
            for n in sorted((n for n in ns_ if pos[I(n["ID"])][0] == t), key=lambda n: pos[I(n["ID"])][1:]):
                nid = I(n["ID"])
                _, row, col = pos[nid]
                entry = entries[node_entries[nid][0]]
                d = defs[I(entry["TraitDefinitionID"])]
                spell, max_rank = I(d["SpellID"]), I(entry["MaxRanks"])
                name = d["OverrideName_lang"] or names.get(spell, "?")
                r1 = rnd.render(spell, at_rank(I(d["ID"]), 1)) or ""
                rmax = rnd.render(spell, at_rank(I(d["ID"]), max_rank)) if max_rank > 1 else None
                if "?" in r1:
                    problems.append("partial text: %s %s" % (cls, name))
                req = ""
                if edges.get(nid):
                    p = edges[nid][0]
                    pe = entries[node_entries[p][0]]
                    req = ",req={%d,%d,%d}" % (pos[p][1], pos[p][2], I(pe["MaxRanks"]))
                pts = max([I(conds[c]["SpentAmountRequired"]) for g in groups[nid] for c in cond_of_group[g]
                           if I(conds[c]["CondType"]) == 0] or [0])
                text = (r1 or "") + " " + (rmax or "")
                mods = sorted(fid for a, fid in ability_names[cls].items()
                              if a != name and re.search(r"(?<![A-Za-z])%s(?![A-Za-z])" % re.escape(a), text))
                icon = I(d["OverrideIcon"])
                out.append("{%s,%s,%d,%d,%d,%s,%s%s,spell=%d,pts=%d%s}," % (
                    lua_str(name), str(icon) if icon else "nil", row, col, max_rank, lua_str(r1),
                    lua_str(rmax) if rmax else "nil", req, spell, pts,
                    (",mods={%s}" % ",".join(str(m) for m in mods)) if mods else ""))
            out.append("}},")
        out.append("},")
    out.append("}")
    return "\n".join(out) + "\n", problems


def ability_names_from(lua_text):
    """class -> {ability name: first-rank spell ID}, read back from the generated Abilities.lua."""
    names, cls = defaultdict(dict), None
    for line in lua_text.split("\n"):
        m = re.match(r'\["(\w+)"\]=\{', line)
        if m:
            cls = m.group(1)
        m = re.match(r"\{\{(\d+),.*\}, -- (.+)$", line)
        if m and cls:
            names[cls].setdefault(m.group(2), int(m.group(1)))
    return names


def talent_unlock_levels(talents):
    """talent spell ID -> character level it unlocks at (10 + points required)."""
    out = {}
    for line in talents.split("\n"):
        m = re.search(r"\bspell=(\d+),pts=(\d+)", line)
        if m:
            out[int(m.group(1))] = 10 + int(m.group(2))
    return out


def mark_talent_spells(abilities, talents):
    """Tag abilities a talent grants (same name as one of the class's talents)
    with talent=<talent spell ID>, so the UI can mark them."""
    taught, cls = defaultdict(dict), None
    for line in talents.split("\n"):
        m = re.match(r'\["(\w+)"\]=\{', line)
        if m:
            cls = m.group(1)
        m = re.match(r'\{"((?:[^"\\]|\\.)*)",.*\bspell=(\d+)', line)
        if m and cls:
            taught[cls][m.group(1)] = int(m.group(2))
    out, cls = [], None
    for line in abilities.split("\n"):
        m = re.match(r'\["(\w+)"\]=\{', line)
        if m:
            cls = m.group(1)
        m = re.match(r"^(\{\{.*?)(\}, -- )(.+)$", line)
        if m and cls and m.group(3) in taught[cls]:
            line = "%s,talent=%d%s%s" % (m.group(1), taught[cls][m.group(3)], m.group(2), m.group(3))
        out.append(line)
    return "\n".join(out)


def main():
    args = sys.argv[1:]
    if "--fetch" in args:
        args.remove("--fetch")
        build = args[0] if args else latest_build()
        path = fetch(build)
    else:
        builds = sorted(os.listdir(SRC_DIR), key=lambda b: [int(x) for x in b.split(".")])
        build = args[0] if args else builds[-1]
        path = os.path.join(SRC_DIR, check_build(build))
    db = DB(path)
    ov = json.load(open(OVERRIDES)) if os.path.exists(OVERRIDES) else {}
    abilities = build_abilities(db, ov)
    talents, problems = build_talents(db, ability_names_from(abilities))
    # second pass: now that talent tiers are known, list active talents as spells too,
    # then rebuild talents so their modifier links can point at them
    abilities = build_abilities(db, ov, talent_unlock_levels(talents))
    talents, problems = build_talents(db, ability_names_from(abilities))
    abilities = mark_talent_spells(abilities, talents)
    header = "-- Source: WoW Forever client build %s (wago.tools)\n" % build
    weapons = build_weapons(db, ov)
    for name, text in (("Abilities.lua", abilities), ("Talents.lua", talents), ("Weapons.lua", weapons)):
        text = text.replace("\n", "\n" + header, 1)
        path = os.path.join(ROOT, "Data", name)
        old = open(path, encoding="utf-8").read() if os.path.exists(path) else None
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)
        print(name, "unchanged" if old == text else "updated", len(text), "bytes")
    for p in problems:
        print("warning:", p)


if __name__ == "__main__":
    main()
