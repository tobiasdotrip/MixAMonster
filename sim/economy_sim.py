#!/usr/bin/env python3
"""
Simulateur économique exact pour MixAMonster (Agent B — Économie).
Utilise des entiers exacts arbitraires (int Python) et valide également la
représentation BigInt base 10_000_000 (10^7) et le formatage court contractuel
(K..Vg puis notation scientifique dès 1e66, troncature floor / arrondi ceil).
"""

from __future__ import annotations

import json
import math
import os
import random
import re
import statistics
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, List, Optional, Tuple

ROOT_DIR = Path(__file__).resolve().parent.parent
TABLES_PATH = ROOT_DIR / "docs" / "EconomyTables.json"
RESULTS_PATH = ROOT_DIR / "sim" / "sim_results.json"

BIGINT_BASE = 10_000_000  # 10^7, identique au contrat Luau
CANONICAL_DEC_RE = re.compile(r"^(0|[1-9][0-9]*)$")

SHORT_SCALE_SUFFIXES: List[Tuple[int, str]] = [
    (3, "K"),
    (6, "M"),
    (9, "B"),
    (12, "T"),
    (15, "Qa"),
    (18, "Qi"),
    (21, "Sx"),
    (24, "Sp"),
    (27, "Oc"),
    (30, "No"),
    (33, "Dc"),
    (36, "Ud"),
    (39, "Dd"),
    (42, "Td"),
    (45, "Qad"),
    (48, "Qid"),
    (51, "Sxd"),
    (54, "Spd"),
    (57, "Ocd"),
    (60, "Nod"),
    (63, "Vg"),
]
SUFFIX_BY_EXP: Dict[int, str] = {exp: suf for exp, suf in SHORT_SCALE_SUFFIXES}


# =============================================================================
# 1. Implémentation BigInt base 10^7 (validation de parité avec Luau)
# =============================================================================


class BigIntBase1e7:
    """Représentation exacte little-endian en base 10_000_000 (contrat §2)."""

    def __init__(self, limbs: Optional[List[int]] = None):
        self.limbs = list(limbs) if limbs else [0]
        self._normalize()

    def _normalize(self) -> None:
        while len(self.limbs) > 1 and self.limbs[-1] == 0:
            self.limbs.pop()
        if not self.limbs:
            self.limbs = [0]

    @classmethod
    def from_str(cls, s: str) -> "BigIntBase1e7":
        if not isinstance(s, str) or not CANONICAL_DEC_RE.match(s):
            raise ValueError(f"Chaîne BigInt invalide: {s!r}")
        if s == "0":
            return cls([0])
        limbs: List[int] = []
        i = len(s)
        while i > 0:
            start = max(0, i - 7)
            limbs.append(int(s[start:i]))
            i = start
        return cls(limbs)

    def to_str(self) -> str:
        if len(self.limbs) == 1 and self.limbs[0] == 0:
            return "0"
        parts = [str(self.limbs[-1])]
        for limb in reversed(self.limbs[:-1]):
            parts.append(f"{limb:07d}")
        return "".join(parts)

    def to_int(self) -> int:
        return int(self.to_str())

    def add(self, other: "BigIntBase1e7") -> "BigIntBase1e7":
        n = max(len(self.limbs), len(other.limbs))
        out: List[int] = []
        carry = 0
        for i in range(n):
            a = self.limbs[i] if i < len(self.limbs) else 0
            b = other.limbs[i] if i < len(other.limbs) else 0
            s = a + b + carry
            if s >= BIGINT_BASE:
                carry = 1
                s -= BIGINT_BASE
            else:
                carry = 0
            out.append(s)
        if carry:
            out.append(carry)
        return BigIntBase1e7(out)

    def sub(self, other: "BigIntBase1e7") -> "BigIntBase1e7":
        if not self.gte(other):
            raise ValueError("Soustraction BigInt négative interdite")
        out: List[int] = []
        borrow = 0
        for i in range(len(self.limbs)):
            a = self.limbs[i]
            b = other.limbs[i] if i < len(other.limbs) else 0
            diff = a - b - borrow
            if diff < 0:
                diff += BIGINT_BASE
                borrow = 1
            else:
                borrow = 0
            out.append(diff)
        return BigIntBase1e7(out)

    def mul(self, other: "BigIntBase1e7") -> "BigIntBase1e7":
        out = [0] * (len(self.limbs) + len(other.limbs))
        for i, a in enumerate(self.limbs):
            carry = 0
            for j, b in enumerate(other.limbs):
                prod = out[i + j] + a * b + carry
                carry = prod // BIGINT_BASE
                out[i + j] = prod % BIGINT_BASE
            if carry:
                out[i + len(other.limbs)] += carry
        return BigIntBase1e7(out)

    def gte(self, other: "BigIntBase1e7") -> bool:
        if len(self.limbs) != len(other.limbs):
            return len(self.limbs) > len(other.limbs)
        for a, b in zip(reversed(self.limbs), reversed(other.limbs)):
            if a != b:
                return a > b
        return True


# =============================================================================
# 2. Formatage contractuel (floor pour soldes/revenus, ceil pour coûts)
# =============================================================================


def _format_mantissa_3sig(top3: int, rem: int) -> str:
    """Formate un entier top3 dans [100..999] avec rem in {0, 1, 2} chiffres avant la virgule."""
    assert 100 <= top3 <= 999
    if rem == 0:
        whole = top3 // 100
        frac = top3 % 100
        if frac == 0:
            return str(whole)
        frac_str = f"{frac:02d}".rstrip("0")
        return f"{whole}.{frac_str}"
    if rem == 1:
        whole = top3 // 10
        frac = top3 % 10
        if frac == 0:
            return str(whole)
        return f"{whole}.{frac}"
    return str(top3)


def format_compact_floor(n: int) -> str:
    """Troncature vers le bas à 3 chiffres significatifs (soldes et revenus)."""
    if n < 0:
        raise ValueError("Valeur négative interdite")
    if n < 1000:
        return str(n)
    s = str(n)
    d = len(s)
    exp = d - 1
    top3 = int(s[:3])
    if exp >= 66:
        mantissa = _format_mantissa_3sig(top3, 0)
        return f"{mantissa}e{exp}"
    tier_exp = (exp // 3) * 3
    rem = exp - tier_exp
    mantissa = _format_mantissa_3sig(top3, rem)
    return f"{mantissa} {SUFFIX_BY_EXP[tier_exp]}"


def format_compact_ceil(n: int) -> str:
    """Arrondi vers le haut à 3 chiffres significatifs (coûts, anti-faux-positif)."""
    if n < 0:
        raise ValueError("Valeur négative interdite")
    if n < 1000:
        return str(n)
    s = str(n)
    d = len(s)
    exp = d - 1
    scale = 10 ** (d - 3)
    top3 = (n + scale - 1) // scale
    if top3 == 1000:
        top3 = 100
        exp += 1
    if exp >= 66:
        mantissa = _format_mantissa_3sig(top3, 0)
        return f"{mantissa}e{exp}"
    tier_exp = (exp // 3) * 3
    rem = exp - tier_exp
    mantissa = _format_mantissa_3sig(top3, rem)
    return f"{mantissa} {SUFFIX_BY_EXP[tier_exp]}"


# =============================================================================
# 3. Chargement et validation de EconomyTables.json
# =============================================================================


def load_and_validate_tables(path: Path = TABLES_PATH) -> dict:
    with path.open("r", encoding="utf-8") as f:
        data = json.load(f)

    # Vérification stricte des chaînes BigInt
    def check_bigint_str(val: str, label: str) -> int:
        if not isinstance(val, str) or not CANONICAL_DEC_RE.match(val):
            raise AssertionError(f"BigInt invalide pour {label}: {val!r}")
        return int(val)

    # 1. Espèces (12)
    expected_species = {
        "brindille", "braison", "voltine", "givreau", "ferroc", "lumelle",
        "pinflamme", "foudroche", "vapeurix", "sylvamp", "pyrotonnerre", "astralys",
    }
    assert set(data["species"].keys()) == expected_species, "Ensemble des 12 espèces non conforme"
    for sp_id, sp in data["species"].items():
        val = check_bigint_str(sp["baseCoinsPerSec"], f"species.{sp_id}.baseCoinsPerSec")
        assert val >= 1

    # 2. Œufs (3, somme des poids = 10000 bps)
    assert set(data["eggs"].keys()) == {"egg_meadow", "egg_storm", "egg_abyss"}
    for egg_id, egg in data["eggs"].items():
        check_bigint_str(egg["cost"], f"eggs.{egg_id}.cost")
        assert sum(egg["speciesWeightsBps"].values()) == 10000

    # 3. Recettes (6, somme = 10000 bps)
    assert len(data["recipes"]) == 6
    for rec_id, rec in data["recipes"].items():
        total = rec["successBps"] + rec["fallbackParentABps"] + rec["fallbackParentBBps"]
        assert total == 10000, f"Recette {rec_id} somme != 10000"

    # 4. Tailles (somme = 10000 bps)
    assert sum(sz["baseWeightBps"] for sz in data["sizes"]["items"].values()) == 10000
    for k, w in data["sizes"]["fusionWeightsBps"].items():
        assert sum(w.values()) == 10000, f"Fusion size weights {k} != 10000"

    # 5. Upgrades & monotonie des coûts
    for up_name in ("plotSlots", "incubatorLevel", "lineageAmpLevel", "resonanceLevel"):
        prev_cost = -1
        for row in data["upgrades"][up_name]:
            c = check_bigint_str(row["cost"], f"upgrades.{up_name}")
            assert c >= prev_cost, f"Coût non monotone dans {up_name}: {c} < {prev_cost}"
            prev_cost = c

    # 6. Post-Dc unlocks exacts
    post_dc = data["upgrades"]["postDcUnlocks"]
    assert check_bigint_str(post_dc["dual_mutation_zone"]["unlockCost"], "dual_mutation_zone") == 10**33
    assert check_bigint_str(post_dc["trait_stabilizer"]["unlockCost"], "trait_stabilizer") == 10**35
    assert check_bigint_str(post_dc["dual_climate_incubator"]["unlockCost"], "dual_climate_incubator") == 10**42

    # 7. Couverture jusqu'au-delà de Vg (10^63) et 1e66
    max_res_cost = int(data["upgrades"]["resonanceLevel"][-1]["cost"])
    assert max_res_cost >= 10**66, f"Max resonance cost {max_res_cost} < 1e66"

    return data


# =============================================================================
# 4. Moteur économique exact (fidèle au contrat Luau)
# =============================================================================


@dataclass
class Creature:
    id: str
    species_id: str
    mutations: Tuple[str, ...]
    size: str
    generation: int
    origin_weather: str = "clear"
    arc_charged: bool = False
    locked: bool = False


@dataclass
class PendingEgg:
    egg_id: str
    incubator_slot: int  # 1 ou 2
    ready_at: int
    guaranteed_species: Optional[str] = None
    arc_charged: bool = False


@dataclass
class PlayerState:
    tables: dict
    rng: random.Random
    profile_name: str

    time_sec: int = 0
    active_time_sec: int = 0
    coins: int = 0
    total_earned: int = 0

    plot_slots: int = 4
    incubator_level: int = 1
    resonance_level: int = 0
    lineage_amp_level: int = 0
    dual_mutation_zone: bool = False
    trait_stabilizer: bool = False
    stabilizer_tier: int = 0
    dual_climate_incubator: bool = False

    first_fusion_done: bool = False
    creatures: List[Creature] = field(default_factory=list)
    plot_ids: List[str] = field(default_factory=list)
    pending_eggs: List[PendingEgg] = field(default_factory=list)

    discovered_species: set = field(default_factory=set)
    discovered_recipes: set = field(default_factory=set)

    # Météo et balise
    beacon_weather: Optional[str] = None
    beacon_until: int = 0
    beacon_cooldown_until: int = 0

    # Compteurs et jalons
    next_creature_seq: int = 1
    hatches_count: int = 0
    fusions_count: int = 0
    stabilized_fusions_count: int = 0
    offline_claims_count: int = 0
    milestones_active: Dict[str, Optional[int]] = field(default_factory=dict)
    milestones_wall: Dict[str, Optional[int]] = field(default_factory=dict)

    def current_weather(self) -> str:
        if self.beacon_weather and self.time_sec < self.beacon_until:
            return self.beacon_weather
        # Cycle météo naturel déterministe: clear(180s) -> storm(120s) -> clear(180s) -> blizzard(120s) = 600s
        phase = self.time_sec % 600
        if phase < 180:
            return "clear"
        if phase < 300:
            return "storm"
        if phase < 480:
            return "clear"
        return "blizzard"

    def plot_creatures(self) -> List[Creature]:
        id_map = {c.id: c for c in self.creatures}
        return [id_map[cid] for cid in self.plot_ids if cid in id_map]

    def conductive_count_on_plot(self) -> int:
        sp_tbl = self.tables["species"]
        return sum(1 for c in self.plot_creatures() if sp_tbl[c.species_id]["isConductive"])

    def is_arc_active(self) -> bool:
        w = self.current_weather()
        if w not in ("storm", "boreal"):
            return False
        return self.conductive_count_on_plot() >= 2

    def max_incubators(self) -> int:
        return 2 if self.dual_mutation_zone else 1

    def effective_hatch_seconds(self, egg_id: str) -> int:
        base_s = self.tables["eggs"][egg_id]["baseHatchSeconds"]
        inc_row = self.tables["upgrades"]["incubatorLevel"][self.incubator_level - 1]
        inc_bonus = inc_row["speedBonusPct"]
        tiny_count = sum(1 for c in self.plot_creatures() if c.size == "Tiny")
        tiny_cap = self.tables["sizes"]["items"]["Tiny"]["hatchSpeedCapPct"]
        tiny_per = self.tables["sizes"]["items"]["Tiny"]["hatchSpeedBonusPct"]
        tiny_bonus = min(tiny_cap, tiny_count * tiny_per)
        eff = (base_s * 100) // (100 + inc_bonus + tiny_bonus)
        return max(3, eff)

    def creature_base_contribution_frac(self, c: Creature) -> Tuple[int, int]:
        """Revenu d'une créature AVANT multiplicateurs globaux (fraction exacte num/den)."""
        sp = self.tables["species"][c.species_id]
        num = int(sp["baseCoinsPerSec"])
        den = 1

        # Mutations cumulables
        mut_items = self.tables["mutations"]["items"]
        for m in c.mutations:
            num *= mut_items[m]["multNum"]
            den *= mut_items[m]["multDen"]

        # Synergie multi-mutations
        syn = self.tables["mutations"]["synergyByCount"][str(len(c.mutations))]
        num *= syn["num"]
        den *= syn["den"]

        # Taille
        sz = self.tables["sizes"]["items"][c.size]
        num *= sz["multNum"]
        den *= sz["multDen"]

        # Bonus génération
        gen_cfg = self.tables["generationBonus"]
        eff_gen = min(c.generation, gen_cfg["maxEffectiveGeneration"])
        num *= (gen_cfg["perGenerationDen"] + gen_cfg["perGenerationNum"] * (eff_gen - 1))
        den *= gen_cfg["perGenerationDen"]

        # Post-Dc #1 : dual_mutation_zone (résonance croisée sur >= 2 mutations + bonus Galaxy/Void)
        if self.dual_mutation_zone:
            dmz = self.tables["upgrades"]["postDcUnlocks"]["dual_mutation_zone"]
            if len(c.mutations) >= dmz["crossResonanceMinMutations"]:
                num *= dmz["crossResonanceBaseMultNum"]
                den *= dmz["crossResonanceBaseMultDen"]
                if "Galaxy" in c.mutations:
                    num *= dmz["crossResonanceGalaxyExtraMultNum"]
                    den *= dmz["crossResonanceGalaxyExtraMultDen"]
                if "Void" in c.mutations:
                    num *= dmz["crossResonanceVoidExtraMultNum"]
                    den *= dmz["crossResonanceVoidExtraMultDen"]

        # Post-Dc #2 : trait_stabilizer (bonus sur lignées stabilisées : gen >= 2 et (>= 2 mut ou Titanic))
        if self.trait_stabilizer and self.stabilizer_tier >= 1:
            ts_cfg = self.tables["upgrades"]["postDcUnlocks"]["trait_stabilizer"]
            crit = ts_cfg["stabilizedLineageCriteria"]
            qualifies = (c.generation >= crit["minGeneration"]) and (
                len(c.mutations) >= 2 or c.size == "Titanic"
            )
            if qualifies:
                tier_row = ts_cfg["tiers"][self.stabilizer_tier - 1]
                num *= int(tier_row["lineageMultNum"])
                den *= int(tier_row["lineageMultDen"])

        # Post-Dc #3 : dual_climate_incubator (bonus hybrides T2 & conducteurs)
        if self.dual_climate_incubator:
            dci = self.tables["upgrades"]["postDcUnlocks"]["dual_climate_incubator"]
            is_t2 = sp["category"] == "hybrid_t2"
            is_cond = sp["isConductive"]
            if is_t2:
                num *= dci["hybridT2MultNum"]
                den *= dci["hybridT2MultDen"]
                # Synergie boréale (Astralys: Frozen + Galaxy/Void ou né sous boreal ; Pyrotonnerre: Electric + Galaxy/Void ou arc/boreal)
                has_high = ("Galaxy" in c.mutations) or ("Void" in c.mutations)
                boreal_syn = (
                    c.origin_weather == "boreal"
                    or ("Frozen" in c.mutations and has_high)
                    or ("Electric" in c.mutations and has_high)
                    or c.arc_charged
                )
                if boreal_syn:
                    num *= dci["hybridT2BorealSynergyMultNum"]
                    den *= dci["hybridT2BorealSynergyMultDen"]
                if is_cond:
                    num *= dci["conductiveT2ExtraMultNum"]
                    den *= dci["conductiveT2ExtraMultDen"]
            elif is_cond:
                num *= dci["conductiveT1MultNum"]
                den *= dci["conductiveT1MultDen"]

        g = math.gcd(num, den)
        return num // g, den // g

    def global_multiplier_frac(self, plot_creatures: List[Creature]) -> Tuple[int, int]:
        """Multiplicateurs globaux du terrain (resonance, lineageAmp, arc conducteur)."""
        num = 1
        den = 1

        # 1. resonanceLevel
        res_row = self.tables["upgrades"]["resonanceLevel"][self.resonance_level]
        num *= int(res_row["multNum"])
        den *= int(res_row["multDen"])

        # 2. lineageAmpLevel (codex + diversité du terrain)
        if self.lineage_amp_level >= 1:
            la_row = self.tables["upgrades"]["lineageAmpLevel"][self.lineage_amp_level]
            base_n = int(la_row["baseMultNum"])
            base_d = int(la_row["baseMultDen"])
            codex_cnt = max(1, len(self.discovered_species))
            unique_plot = max(1, len({c.species_id for c in plot_creatures}))
            div_den = self.tables["upgrades"]["lineageAmpFormula"]["diversityDenominator"]
            offset = self.tables["upgrades"]["lineageAmpFormula"]["plotBaseOffset"]
            diversity_num = codex_cnt * (offset + unique_plot)
            num *= (div_den * base_d + (base_n - base_d) * diversity_num)
            den *= (div_den * base_d)

        # 3. Résonance d'arc conducteur globale
        if self.is_arc_active():
            w = self.current_weather()
            if self.dual_climate_incubator:
                dci = self.tables["upgrades"]["postDcUnlocks"]["dual_climate_incubator"]
                if w == "boreal":
                    num *= dci["arcGlobalMultBorealNum"]
                    den *= dci["arcGlobalMultBorealDen"]
                else:
                    num *= dci["arcGlobalMultStormNum"]
                    den *= dci["arcGlobalMultStormDen"]
            else:
                ac = self.tables["weather"]["arcConductor"]
                num *= ac["preDualClimateGlobalMultNum"]
                den *= ac["preDualClimateGlobalMultDen"]

        g = math.gcd(num, den)
        return num // g, den // g

    def active_coins_per_sec(self) -> int:
        """Revenu actif total par seconde (entier exact floor)."""
        pcs = self.plot_creatures()
        if not pcs:
            return 0
        sum_num = 0
        sum_den = 1
        for c in pcs:
            cn, cd = self.creature_base_contribution_frac(c)
            sum_num = sum_num * cd + cn * sum_den
            sum_den *= cd
            g = math.gcd(sum_num, sum_den)
            sum_num //= g
            sum_den //= g
        gn, gd = self.global_multiplier_frac(pcs)
        total_num = sum_num * gn
        total_den = sum_den * gd
        return max(1, total_num // total_den)

    def stabilization_fee(self) -> int:
        if not self.trait_stabilizer or self.stabilizer_tier < 1:
            return 0
        tier_row = self.tables["upgrades"]["postDcUnlocks"]["trait_stabilizer"]["tiers"][
            self.stabilizer_tier - 1
        ]
        min_fee = int(tier_row["fusionMinFee"])
        dyn_fee = self.active_coins_per_sec() * tier_row["fusionFeeSecondsOfIncome"]
        return max(min_fee, dyn_fee)

    # -------------------------------------------------------------------------
    # Tirages génétiques (100 % alignés avec CONTRACTS.md §3)
    # -------------------------------------------------------------------------

    def _spontaneous_mutation_rate_bps(
        self, mut_id: str, weather: str, arc_charged: bool, in_zone2: bool
    ) -> int:
        m = self.tables["mutations"]["items"][mut_id]
        rate = m["baseRateBps"]
        if weather in ("storm", "boreal"):
            rate += m["stormBonusBps"]
            if arc_charged:
                rate += m["arcBonusBps"]
        if weather in ("blizzard", "boreal"):
            rate += m["blizzardBonusBps"]
        if weather == "boreal":
            rate += m["borealExtraBonusBps"]
        if in_zone2:
            rate += m["zone2BonusBps"]

        inc_row = self.tables["upgrades"]["incubatorLevel"][self.incubator_level - 1]
        tier = m["incubatorTier"]
        if tier == "common":
            rate += inc_row["commonMutBonusBps"]
        elif tier == "rare":
            rate += inc_row["rareMutBonusBps"]
        elif tier == "void":
            rate += inc_row["voidMutBonusBps"]

        return min(9500, rate)

    def _roll_size(self, titanic_parents: int, stabilized_titanic: bool) -> str:
        if stabilized_titanic:
            return "Titanic"
        weights = self.tables["sizes"]["fusionWeightsBps"][str(titanic_parents)]
        r = self.rng.randrange(10000)
        acc = 0
        for sz in ("Tiny", "Normal", "Titanic"):
            acc += weights[sz]
            if r < acc:
                return sz
        return "Normal"

    def hatch_egg(self, egg: PendingEgg) -> Creature:
        weather = self.current_weather()
        in_zone2 = egg.incubator_slot == 2
        arc = egg.arc_charged or self.is_arc_active()

        if egg.guaranteed_species:
            sp_id = egg.guaranteed_species
        else:
            weights = self.tables["eggs"][egg.egg_id]["speciesWeightsBps"]
            r = self.rng.randrange(10000)
            acc = 0
            sp_id = next(iter(weights.keys()))
            for sid, w in weights.items():
                acc += w
                if r < acc:
                    sp_id = sid
                    break

        muts: List[str] = []
        for m_id in self.tables["mutations"]["canonicalOrder"]:
            rate = self._spontaneous_mutation_rate_bps(m_id, weather, arc, in_zone2)
            if self.rng.randrange(10000) < rate:
                muts.append(m_id)

        size = self._roll_size(0, False)
        c = Creature(
            id=f"cr_{self.next_creature_seq}",
            species_id=sp_id,
            mutations=tuple(muts),
            size=size,
            generation=1,
            origin_weather=weather,
            arc_charged=arc,
        )
        self.next_creature_seq += 1
        self.creatures.append(c)
        self.discovered_species.add(sp_id)
        self.hatches_count += 1
        if self.hatches_count == 1:
            self._record_milestone("first_hatch")
        self._optimize_plot()
        return c

    def _find_recipe(self, sp_a: str, sp_b: str) -> Optional[Tuple[str, dict]]:
        pair = {sp_a, sp_b}
        for rec_id, rec in self.tables["recipes"].items():
            if set(rec["parents"]) == pair and sp_a != sp_b:
                return rec_id, rec
        return None

    def fuse_creatures(
        self, a: Creature, b: Creature, stabilized_trait: Optional[str] = None
    ) -> Creature:
        assert a.id != b.id
        fee = 0
        if stabilized_trait is not None:
            assert self.trait_stabilizer and self.stabilizer_tier >= 1
            fee = self.stabilization_fee()
            assert self.coins >= fee
            self.coins -= fee
            self.stabilized_fusions_count += 1

        weather = self.current_weather()
        arc = self.is_arc_active()
        in_zone2 = self.dual_mutation_zone

        rec_match = self._find_recipe(a.species_id, b.species_id)
        if rec_match is not None:
            rec_id, rec = rec_match
            if not self.first_fusion_done and rec.get("firstFusionGuaranteed"):
                sp_id = rec["result"]
                self.discovered_recipes.add(rec_id)
            else:
                r = self.rng.randrange(10000)
                if r < rec["successBps"]:
                    sp_id = rec["result"]
                    self.discovered_recipes.add(rec_id)
                elif r < rec["successBps"] + rec["fallbackParentABps"]:
                    sp_id = a.species_id
                else:
                    sp_id = b.species_id
        else:
            sp_id = a.species_id if self.rng.randrange(2) == 0 else b.species_id

        # Héritage des mutations
        mut_cfg = self.tables["mutations"]
        muts: List[str] = []
        set_a = set(a.mutations)
        set_b = set(b.mutations)
        for m_id in mut_cfg["canonicalOrder"]:
            in_a = m_id in set_a
            in_b = m_id in set_b
            if stabilized_trait == m_id and (in_a or in_b):
                muts.append(m_id)
            elif in_a and in_b:
                if self.rng.randrange(10000) < mut_cfg["inheritBothParentsBps"]:
                    muts.append(m_id)
            elif in_a or in_b:
                if self.rng.randrange(10000) < mut_cfg["inheritOneParentBps"]:
                    muts.append(m_id)
            else:
                rate = self._spontaneous_mutation_rate_bps(m_id, weather, arc, in_zone2)
                if self.rng.randrange(10000) < rate:
                    muts.append(m_id)

        titanic_parents = int(a.size == "Titanic") + int(b.size == "Titanic")
        stab_titanic = (stabilized_trait == "Titanic") and (titanic_parents >= 1)
        size = self._roll_size(titanic_parents, stab_titanic)

        child = Creature(
            id=f"cr_{self.next_creature_seq}",
            species_id=sp_id,
            mutations=tuple(muts),
            size=size,
            generation=max(a.generation, b.generation) + 1,
            origin_weather=weather,
            arc_charged=arc or a.arc_charged or b.arc_charged,
        )
        self.next_creature_seq += 1

        # Consommation atomique des parents
        self.creatures = [c for c in self.creatures if c.id not in (a.id, b.id)]
        self.plot_ids = [cid for cid in self.plot_ids if cid not in (a.id, b.id)]
        self.creatures.append(child)
        self.discovered_species.add(sp_id)
        self.fusions_count += 1
        if not self.first_fusion_done:
            self.first_fusion_done = True
            self._record_milestone("first_fusion")

        # Limite douce d'inventaire (garde les meilleures + utiles pour recettes)
        self._prune_inventory()
        self._optimize_plot()
        return child

    def _prune_inventory(self, max_size: int = 36) -> None:
        if len(self.creatures) <= max_size:
            return
        # Garde toujours toutes les créatures placées + au moins 1 exemplaire par espèce
        plot_set = set(self.plot_ids)
        kept: List[Creature] = []
        seen_species: Dict[str, int] = {}
        scored = sorted(
            self.creatures,
            key=lambda c: (
                c.id in plot_set,
                self._creature_score(c),
            ),
            reverse=True,
        )
        for c in scored:
            if len(kept) < max_size or c.id in plot_set:
                kept.append(c)
                seen_species[c.species_id] = seen_species.get(c.species_id, 0) + 1
            elif seen_species.get(c.species_id, 0) < 1:
                kept.append(c)
                seen_species[c.species_id] = 1
        self.creatures = kept

    def _creature_score(self, c: Creature) -> float:
        n, d = self.creature_base_contribution_frac(c)
        return n / d

    def _optimize_plot(self) -> None:
        """Sélectionne un placement réaliste selon le profil du joueur."""
        if not self.creatures:
            self.plot_ids = []
            return

        sp_tbl = self.tables["species"]
        by_score = sorted(self.creatures, key=self._creature_score, reverse=True)
        chosen: List[Creature] = []
        chosen_ids = set()

        # 1. Garder 2 conducteurs si disponibles (surtout pour l'arc conducteur !)
        conductives = [c for c in by_score if sp_tbl[c.species_id]["isConductive"]]
        need_conductors = 2 if (len(conductives) >= 2 and self.plot_slots >= 5) else 0
        for c in conductives[:need_conductors]:
            chosen.append(c)
            chosen_ids.add(c.id)

        # 2. Diversité pour lineageAmpLevel (plus marquée chez le collectionneur, modérée chez actif)
        if self.lineage_amp_level >= 1:
            target_unique = (
                min(self.plot_slots, 10)
                if self.profile_name == "collectionneur"
                else min(self.plot_slots - 2, 6)
                if self.profile_name == "actif"
                else min(self.plot_slots - 2, 4)
            )
            seen_sp = {c.species_id for c in chosen}
            for c in by_score:
                if len(chosen) >= self.plot_slots or len(seen_sp) >= target_unique:
                    break
                if c.id not in chosen_ids and c.species_id not in seen_sp:
                    chosen.append(c)
                    chosen_ids.add(c.id)
                    seen_sp.add(c.species_id)

        # 3. Compléter les emplacements restants par les meilleurs revenus unitaires
        for c in by_score:
            if len(chosen) >= self.plot_slots:
                break
            if c.id not in chosen_ids:
                chosen.append(c)
                chosen_ids.add(c.id)

        self.plot_ids = [c.id for c in chosen]

    def _record_milestone(self, key: str) -> None:
        if key not in self.milestones_active:
            self.milestones_active[key] = self.active_time_sec
            self.milestones_wall[key] = self.time_sec

    def _check_currency_milestones(self) -> None:
        thresholds = [
            ("M", 10**6),
            ("B", 10**9),
            ("T", 10**12),
            ("Dc", 10**33),
            ("Ud", 10**36),
            ("Td", 10**42),
            ("Vg", 10**63),
            ("1e66", 10**66),
        ]
        peak = max(self.coins, self.total_earned)
        for label, val in thresholds:
            if label not in self.milestones_active and peak >= val:
                self._record_milestone(label)

    def advance_time(self, dt: int, is_active: bool = True) -> None:
        if dt <= 0:
            return
        if is_active:
            inc = self.active_coins_per_sec()
            earned = inc * dt
            self.coins += earned
            self.total_earned += earned
            self.time_sec += dt
            self.active_time_sec += dt
        else:
            # Absence hors ligne : plafonnée à 4h (14400s) à 50 %
            off_cfg = self.tables["offlineRewards"]
            capped = min(dt, off_cfg["maxSeconds"])
            if capped >= off_cfg["minSeconds"]:
                inc = self.active_coins_per_sec()
                earned = (inc * capped * off_cfg["rateNum"]) // off_cfg["rateDen"]
                self.coins += earned
                self.total_earned += earned
                self.offline_claims_count += 1
            self.time_sec += dt
        self._check_currency_milestones()


# =============================================================================
# 5. Politique de décision des 3 profils (actif, occasionnel, collectionneur)
# =============================================================================


MILESTONE_ORDER = [
    "first_hatch", "first_fusion", "M", "B", "T", "Dc", "Ud", "Td", "Vg", "1e66"
]


def _pick_stabilized_trait(a: Creature, b: Creature) -> Optional[str]:
    union_m = set(a.mutations) | set(b.mutations)
    for pref in ("Void", "Galaxy", "Electric", "Frozen", "Golden"):
        if pref in union_m:
            return pref
    if a.size == "Titanic" or b.size == "Titanic":
        return "Titanic"
    return None


def _try_best_fusion(state: PlayerState) -> bool:
    """Choisit une fusion pertinente selon le stade et le profil du joueur."""
    if len(state.creatures) < 2:
        return False

    # 1. Première fusion tutoriel garantie (brindille + braison -> pinflamme)
    if not state.first_fusion_done:
        br = next((c for c in state.creatures if c.species_id == "brindille"), None)
        ba = next((c for c in state.creatures if c.species_id == "braison"), None)
        if br and ba:
            state.fuse_creatures(br, ba)
            return True
        return False

    # Évite de casser le terrain si on n'a pas encore rempli la moitié des slots (sauf si recette manquante)
    by_sp: Dict[str, List[Creature]] = {}
    for c in state.creatures:
        by_sp.setdefault(c.species_id, []).append(c)

    # Priorité absolue aux recettes NON encore découvertes, puis aux hybrides T2
    recipe_priority = [
        ("rec_astralys", "sylvamp", "vapeurix"),
        ("rec_pyrotonnerre", "pinflamme", "voltine"),
        ("rec_sylvamp", "brindille", "lumelle"),
        ("rec_foudroche", "voltine", "ferroc"),
        ("rec_vapeurix", "braison", "givreau"),
        ("rec_pinflamme", "brindille", "braison"),
    ]
    ordered_recipes = sorted(
        recipe_priority,
        key=lambda item: (item[0] in state.discovered_recipes,),
    )

    for rec_id, sp_a, sp_b in ordered_recipes:
        if sp_a in by_sp and sp_b in by_sp:
            if len(state.creatures) <= 2 and rec_id in state.discovered_recipes:
                continue
            is_t2 = rec_id in ("rec_astralys", "rec_pyrotonnerre")
            is_ingredient_t2 = rec_id in ("rec_sylvamp", "rec_vapeurix", "rec_pinflamme")
            undiscovered = rec_id not in state.discovered_recipes
            want = (
                undiscovered
                or (is_t2 and len(by_sp.get(state.tables["recipes"][rec_id]["result"], [])) < 5)
                or (is_ingredient_t2 and len(by_sp.get("astralys", [])) < 4)
                or len(state.creatures) >= state.plot_slots + 4
            )
            if not want:
                continue

            pa = max(by_sp[sp_a], key=lambda c: (len(c.mutations), c.size == "Titanic", c.generation))
            pb = max(by_sp[sp_b], key=lambda c: (len(c.mutations), c.size == "Titanic", c.generation))
            stab = None
            if state.trait_stabilizer and is_t2:
                cand = _pick_stabilized_trait(pa, pb)
                if cand and state.coins >= state.stabilization_fee() * 4:
                    stab = cand
            state.fuse_creatures(pa, pb, stabilized_trait=stab)
            return True

    # Fusion de raffinement génétique (même espèce T2 ou hybride T1 pour cumuler mutations/gen/Titanic)
    if len(state.creatures) >= state.plot_slots + 3:
        for target_sp in ("astralys", "pyrotonnerre", "foudroche", "sylvamp", "vapeurix"):
            pool = by_sp.get(target_sp, [])
            if len(pool) >= 2:
                pool_sorted = sorted(
                    pool,
                    key=lambda c: (len(c.mutations), c.size == "Titanic", c.generation),
                    reverse=True,
                )
                pa, pb = pool_sorted[0], pool_sorted[1]
                can_improve = (
                    len(set(pa.mutations) | set(pb.mutations)) > len(pa.mutations)
                    or (pa.size != "Titanic" and pb.size == "Titanic")
                    or (pa.generation < 12 and len(pool) >= 3)
                )
                if not can_improve:
                    continue
                stab = None
                if state.trait_stabilizer:
                    cand = _pick_stabilized_trait(pa, pb)
                    if cand and state.coins >= state.stabilization_fee() * 4:
                        stab = cand
                state.fuse_creatures(pa, pb, stabilized_trait=stab)
                return True

        # Fusion de nettoyage sur surplus d'espèces de base
        for sp_id, pool in by_sp.items():
            if len(pool) >= 3:
                pool_sorted = sorted(pool, key=lambda c: (len(c.mutations), c.size == "Titanic"))
                state.fuse_creatures(pool_sorted[0], pool_sorted[1])
                return True

    return False


def _buy_next_egg_if_needed(state: PlayerState) -> bool:
    """Achète un œuf pertinent pour alimenter une couveuse libre."""
    if len(state.pending_eggs) >= state.max_incubators():
        return False
    if len(state.creatures) >= 30:
        return False

    used_slots = {e.incubator_slot for e in state.pending_eggs}
    free_slot = 2 if (state.dual_mutation_zone and 2 not in used_slots) else 1

    # Règle anti-softlock
    if len(state.creatures) == 0 and len(state.pending_eggs) == 0 and state.coins < 25:
        eff = state.effective_hatch_seconds("egg_meadow")
        state.pending_eggs.append(PendingEgg("egg_meadow", free_slot, state.time_sec + eff))
        return True

    # Rythme d'achat d'œufs humain une fois le carnet complet et le terrain mature
    if len(state.discovered_species) == 12 and len(state.creatures) >= state.plot_slots + 2:
        # Vérifier si on chasse encore des mutations rares sur le terrain
        top_plot = state.plot_creatures()
        avg_muts = sum(len(c.mutations) for c in top_plot) / max(1, len(top_plot))
        has_void_t2 = any(
            c.species_id in ("astralys", "pyrotonnerre") and "Void" in c.mutations
            for c in top_plot
        )
        # Dès que l'équipe est bien mutée, le joueur achète des œufs par vagues plutôt que chaque seconde
        if avg_muts >= 2.5 and has_void_t2 and (state.active_time_sec % 90) > 20:
            return False

    sp_counts: Dict[str, int] = {}
    for c in state.creatures:
        sp_counts[c.species_id] = sp_counts.get(c.species_id, 0) + 1

    # Choix d'œuf selon besoins de collection / recettes
    wanted_egg = "egg_meadow"
    cost_abyss = int(state.tables["eggs"]["egg_abyss"]["cost"])
    cost_storm = int(state.tables["eggs"]["egg_storm"]["cost"])
    cost_meadow = int(state.tables["eggs"]["egg_meadow"]["cost"])

    need_abyss = (
        "ferroc" not in state.discovered_species
        or "lumelle" not in state.discovered_species
        or sp_counts.get("lumelle", 0) < 2
        or sp_counts.get("ferroc", 0) < 1
    )
    need_storm = (
        "voltine" not in state.discovered_species
        or "givreau" not in state.discovered_species
        or sp_counts.get("voltine", 0) < 2
        or sp_counts.get("givreau", 0) < 2
    )
    need_meadow = sp_counts.get("brindille", 0) < 2 or sp_counts.get("braison", 0) < 2

    if need_abyss and state.coins >= cost_abyss:
        wanted_egg = "egg_abyss"
    elif need_storm and state.coins >= cost_storm:
        wanted_egg = "egg_storm"
    elif need_meadow and state.coins >= cost_meadow:
        wanted_egg = "egg_meadow"
    elif state.coins >= cost_abyss * 10:
        # Cycle équilibré pour produire des parents mutés pour T2
        cycle = ["egg_abyss", "egg_storm", "egg_meadow"]
        wanted_egg = cycle[state.hatches_count % 3]
    elif state.coins >= cost_storm * 4:
        wanted_egg = "egg_storm" if (state.hatches_count % 2 == 0) else "egg_meadow"
    elif state.coins >= cost_meadow:
        wanted_egg = "egg_meadow"
    else:
        return False

    egg_cost = int(state.tables["eggs"][wanted_egg]["cost"])
    # Ne pas bloquer un upgrade critique si on est déjà riche : œuf doit coûter <= 40 % du solde après 1re fusion
    if state.first_fusion_done and state.coins < egg_cost * 2 and len(state.creatures) >= 4:
        return False
    if state.coins < egg_cost:
        return False

    state.coins -= egg_cost
    eff = state.effective_hatch_seconds(wanted_egg)
    state.pending_eggs.append(
        PendingEgg(
            egg_id=wanted_egg,
            incubator_slot=free_slot,
            ready_at=state.time_sec + eff,
            arc_charged=state.is_arc_active(),
        )
    )
    return True


def _try_buy_upgrades(state: PlayerState) -> bool:
    """Achète l'upgrade le plus pertinent abordable selon le profil."""
    ups = state.tables["upgrades"]
    bought_any = False

    while True:
        candidates: List[Tuple[float, str, int]] = []
        inc = max(1, state.active_coins_per_sec())

        # 1. Post-Dc unlocks (priorité haute dès abordable !)
        post_dc = ups["postDcUnlocks"]
        if not state.dual_mutation_zone:
            c = int(post_dc["dual_mutation_zone"]["unlockCost"])
            candidates.append((0.1, "dual_mutation_zone", c))
        if not state.trait_stabilizer:
            c = int(post_dc["trait_stabilizer"]["unlockCost"])
            candidates.append((0.15, "trait_stabilizer", c))
        elif state.stabilizer_tier < len(post_dc["trait_stabilizer"]["tiers"]):
            c = int(post_dc["trait_stabilizer"]["tiers"][state.stabilizer_tier]["cost"])
            candidates.append((0.4, "stabilizer_tier", c))
        if not state.dual_climate_incubator:
            c = int(post_dc["dual_climate_incubator"]["unlockCost"])
            candidates.append((0.12, "dual_climate_incubator", c))

        # 2. plotSlots
        next_slot_row = next(
            (r for r in ups["plotSlots"] if r["slotCount"] == state.plot_slots + 1), None
        )
        if next_slot_row:
            prio = 0.25 if state.profile_name == "collectionneur" else 0.35
            candidates.append((prio, "plot_slot", int(next_slot_row["cost"])))

        # 3. resonanceLevel
        if state.resonance_level + 1 < len(ups["resonanceLevel"]):
            c = int(ups["resonanceLevel"][state.resonance_level + 1]["cost"])
            prio = 0.55 if state.profile_name == "collectionneur" else 0.30
            candidates.append((prio, "resonance", c))

        # 4. lineageAmpLevel
        if state.lineage_amp_level + 1 < len(ups["lineageAmpLevel"]):
            c = int(ups["lineageAmpLevel"][state.lineage_amp_level + 1]["cost"])
            prio = 0.22 if state.profile_name == "collectionneur" else 0.38
            candidates.append((prio, "lineage_amp", c))

        # 5. incubatorLevel
        if state.incubator_level < len(ups["incubatorLevel"]):
            c = int(ups["incubatorLevel"][state.incubator_level]["cost"])
            prio = 0.45 if state.profile_name == "collectionneur" else 0.65
            candidates.append((prio, "incubator", c))

        # Filtrer les candidats abordables ; éviter d'acheter un upgrade très faible si un énorme déblocage est presque prêt
        affordable = [item for item in candidates if state.coins >= item[2]]
        if not affordable:
            break

        # Score = priorité * (coût / revenu) ; on achète le meilleur rapport priorité/coût
        affordable.sort(key=lambda x: (x[0], x[2]))
        _, kind, cost = affordable[0]

        state.coins -= cost
        if kind == "dual_mutation_zone":
            state.dual_mutation_zone = True
        elif kind == "trait_stabilizer":
            state.trait_stabilizer = True
            state.stabilizer_tier = 1
        elif kind == "stabilizer_tier":
            state.stabilizer_tier += 1
        elif kind == "dual_climate_incubator":
            state.dual_climate_incubator = True
        elif kind == "plot_slot":
            state.plot_slots += 1
            state._optimize_plot()
        elif kind == "resonance":
            state.resonance_level += 1
        elif kind == "lineage_amp":
            state.lineage_amp_level += 1
            state._optimize_plot()
        elif kind == "incubator":
            state.incubator_level += 1

        bought_any = True
        state._optimize_plot()

    return bought_any


def _maybe_activate_beacon(state: PlayerState) -> None:
    if state.time_sec < state.beacon_cooldown_until:
        return
    if state.time_sec < state.beacon_until:
        return
    if state.profile_name == "occasionnel" and state.rng.random() < 0.55:
        return

    w_cfg = state.tables["weather"]
    if state.dual_climate_incubator:
        w = "boreal"
    elif state.conductive_count_on_plot() >= 2:
        w = "storm" if (state.fusions_count % 3 != 2) else "blizzard"
    else:
        w = "blizzard"

    dur = w_cfg[w]["beaconDurationSeconds"]
    cd = w_cfg[w]["beaconCooldownSeconds"]
    state.beacon_weather = w
    state.beacon_until = state.time_sec + dur
    state.beacon_cooldown_until = state.time_sec + cd


def _next_affordable_upgrade_wait(state: PlayerState) -> Optional[int]:
    """Calcule le délai en secondes avant que le prochain upgrade le moins cher soit abordable."""
    inc = state.active_coins_per_sec()
    if inc <= 0:
        return None
    ups = state.tables["upgrades"]
    costs: List[int] = []
    post_dc = ups["postDcUnlocks"]
    if not state.dual_mutation_zone:
        costs.append(int(post_dc["dual_mutation_zone"]["unlockCost"]))
    if not state.trait_stabilizer:
        costs.append(int(post_dc["trait_stabilizer"]["unlockCost"]))
    elif state.stabilizer_tier < len(post_dc["trait_stabilizer"]["tiers"]):
        costs.append(int(post_dc["trait_stabilizer"]["tiers"][state.stabilizer_tier]["cost"]))
    if not state.dual_climate_incubator:
        costs.append(int(post_dc["dual_climate_incubator"]["unlockCost"]))
    if state.resonance_level + 1 < len(ups["resonanceLevel"]):
        costs.append(int(ups["resonanceLevel"][state.resonance_level + 1]["cost"]))
    if state.lineage_amp_level + 1 < len(ups["lineageAmpLevel"]):
        costs.append(int(ups["lineageAmpLevel"][state.lineage_amp_level + 1]["cost"]))
    next_slot = next((r for r in ups["plotSlots"] if r["slotCount"] == state.plot_slots + 1), None)
    if next_slot:
        costs.append(int(next_slot["cost"]))
    if state.incubator_level < len(ups["incubatorLevel"]):
        costs.append(int(ups["incubatorLevel"][state.incubator_level]["cost"]))

    if not costs:
        return None
    min_cost = min(costs)
    if state.coins >= min_cost:
        return 1
    return (min_cost - state.coins + inc - 1) // inc


def simulate_run(tables: dict, profile: str, seed: int, max_active_hours: int = 40) -> dict:
    rng = random.Random(seed)
    state = PlayerState(tables=tables, rng=rng, profile_name=profile)

    # 2 œufs de départ gratuits réconciliés avec SaveService & HatchFusionService :
    # - 1er œuf prêt immédiatement à l'arrivée (0 s d'incubation)
    # - 2e œuf lancé automatiquement pour 8 s après la 1re éclosion
    starter_eggs = list(tables["starterTutorial"]["freeEggs"])
    state.pending_eggs.append(
        PendingEgg(
            egg_id=starter_eggs[0]["eggId"],
            incubator_slot=1,
            ready_at=0,
            guaranteed_species=starter_eggs[0]["guaranteedSpecies"],
        )
    )
    starter_queue = starter_eggs[1:]

    max_active_sec = max_active_hours * 3600
    # Séparation explicite : délai de décision simulé par action humaine vs attentes d'incubation
    human_action_delay = 3 if profile == "actif" else (5 if profile == "collectionneur" else 8)
    decision_step = 15 if profile == "actif" else (20 if profile == "collectionneur" else 45)
    session_limit = 1200 if profile == "occasionnel" else 10**9  # 20 min par session pour occasionnel
    offline_gap = 21600 if profile == "occasionnel" else 0       # 6h d'absence -> 4h cap à 50 %
    session_elapsed = 0

    # Suivi séparé des temps : incubation vs décisions simulées vs intervalles entre décisions utiles
    cumulative_incubation_sec = 0
    cumulative_decision_delay_sec = 0
    last_useful_decision_active_sec = 0
    decision_intervals: List[int] = []
    intervals_during_storm_egg: List[int] = []
    intervals_during_abyss_egg: List[int] = []
    action_counts = {"hatch": 0, "fusion": 0, "buy_egg": 0, "upgrade": 0, "beacon": 0}

    # Temps initial avant le 1er geste humain (lecture de l'écran d'arrivée)
    state.advance_time(human_action_delay, is_active=True)
    cumulative_decision_delay_sec += human_action_delay
    session_elapsed += human_action_delay

    while state.active_time_sec < max_active_sec and "1e66" not in state.milestones_active:
        did_useful_action = False
        had_storm_egg = any(e.egg_id == "egg_storm" and e.ready_at > state.time_sec for e in state.pending_eggs)
        had_abyss_egg = any(e.egg_id == "egg_abyss" and e.ready_at > state.time_sec for e in state.pending_eggs)

        # 1. Éclore les œufs prêts
        ready = [e for e in state.pending_eggs if e.ready_at <= state.time_sec]
        if ready:
            state.pending_eggs = [e for e in state.pending_eggs if e.ready_at > state.time_sec]
            for e in ready:
                state.hatch_egg(e)
                action_counts["hatch"] += 1
                did_useful_action = True
            # File des œufs tutoriels gratuits : 8 s exacts comme HatchFusionService.luau
            if starter_queue and len(state.pending_eggs) < state.max_incubators():
                nxt = starter_queue.pop(0)
                starter_2_sec = 8
                cumulative_incubation_sec += starter_2_sec
                state.pending_eggs.append(
                    PendingEgg(
                        egg_id=nxt["eggId"],
                        incubator_slot=1,
                        ready_at=state.time_sec + starter_2_sec,
                        guaranteed_species=nxt["guaranteedSpecies"],
                    )
                )

        # 2. Actions joueur (avec comptage séparé des décisions utiles)
        prev_beacon_until = state.beacon_until
        _maybe_activate_beacon(state)
        if state.beacon_until != prev_beacon_until:
            action_counts["beacon"] += 1
            did_useful_action = True
        if _try_buy_upgrades(state):
            action_counts["upgrade"] += 1
            did_useful_action = True
        if _try_best_fusion(state):
            action_counts["fusion"] += 1
            did_useful_action = True
        prev_eggs_len = len(state.pending_eggs)
        if _buy_next_egg_if_needed(state):
            action_counts["buy_egg"] += 1
            did_useful_action = True
            if len(state.pending_eggs) > prev_eggs_len:
                newest = state.pending_eggs[-1]
                cumulative_incubation_sec += max(0, newest.ready_at - state.time_sec)
        if _try_buy_upgrades(state):
            action_counts["upgrade"] += 1
            did_useful_action = True

        if did_useful_action:
            interval = state.active_time_sec - last_useful_decision_active_sec
            if interval > 0:
                decision_intervals.append(interval)
                if had_storm_egg:
                    intervals_during_storm_egg.append(interval)
                if had_abyss_egg:
                    intervals_during_abyss_egg.append(interval)
            last_useful_decision_active_sec = state.active_time_sec
            # Petit délai humain de décision séparé de l'attente pure d'incubation
            if state.active_time_sec < 300:
                state.advance_time(human_action_delay, is_active=True)
                cumulative_decision_delay_sec += human_action_delay
                session_elapsed += human_action_delay

        state._check_currency_milestones()
        if "1e66" in state.milestones_active:
            break

        # 3. Avancer au prochain événement pertinent
        candidates_dt = [decision_step]
        for e in state.pending_eggs:
            if e.ready_at > state.time_sec:
                candidates_dt.append(e.ready_at - state.time_sec)
        if state.beacon_until > state.time_sec:
            candidates_dt.append(state.beacon_until - state.time_sec)

        # Saut intelligent si aucun œuf n'est en cours et qu'on épargne pour un palier
        if not state.pending_eggs:
            wait_up = _next_affordable_upgrade_wait(state)
            if wait_up is not None and wait_up > decision_step:
                candidates_dt = [min(wait_up, 120)]
        dt = max(1, min(candidates_dt))

        # Gestion de session pour le profil occasionnel
        if profile == "occasionnel" and session_elapsed + dt >= session_limit:
            rem = max(1, session_limit - session_elapsed)
            state.advance_time(rem, is_active=True)
            session_elapsed = 0
            if "1e66" in state.milestones_active:
                break
            state.advance_time(offline_gap, is_active=False)
            continue

        state.advance_time(dt, is_active=True)
        session_elapsed += dt

    return {
        "profile": profile,
        "seed": seed,
        "reached_1e66": "1e66" in state.milestones_active,
        "milestones_active_sec": {k: state.milestones_active.get(k) for k in MILESTONE_ORDER},
        "milestones_wall_sec": {k: state.milestones_wall.get(k) for k in MILESTONE_ORDER},
        "pacing_breakdown": {
            "starter_egg_1_incubation_sec": 0,
            "starter_egg_2_incubation_sec": 8,
            "simulated_decision_delay_per_early_action_sec": human_action_delay,
            "cumulative_incubation_sec": cumulative_incubation_sec,
            "cumulative_simulated_decision_delay_sec": cumulative_decision_delay_sec,
            "median_interval_between_decisions_sec": int(statistics.median(decision_intervals)) if decision_intervals else 0,
            "p90_interval_between_decisions_sec": percentile_nearest_rank(decision_intervals, 90) or 0,
            "median_interval_during_25s_storm_egg_sec": int(statistics.median(intervals_during_storm_egg)) if intervals_during_storm_egg else None,
            "median_interval_during_45s_abyss_egg_sec": int(statistics.median(intervals_during_abyss_egg)) if intervals_during_abyss_egg else None,
            "action_counts": action_counts,
        },
        "final_stats": {
            "active_time_sec": state.active_time_sec,
            "wall_time_sec": state.time_sec,
            "coins_floor": format_compact_floor(state.coins),
            "total_earned_floor": format_compact_floor(state.total_earned),
            "income_per_sec_floor": format_compact_floor(state.active_coins_per_sec()),
            "plot_slots": state.plot_slots,
            "incubator_level": state.incubator_level,
            "resonance_level": state.resonance_level,
            "lineage_amp_level": state.lineage_amp_level,
            "dual_mutation_zone": state.dual_mutation_zone,
            "trait_stabilizer": state.trait_stabilizer,
            "stabilizer_tier": state.stabilizer_tier,
            "dual_climate_incubator": state.dual_climate_incubator,
            "discovered_species_count": len(state.discovered_species),
            "discovered_recipes_count": len(state.discovered_recipes),
            "hatches_count": state.hatches_count,
            "fusions_count": state.fusions_count,
            "stabilized_fusions_count": state.stabilized_fusions_count,
            "offline_claims_count": state.offline_claims_count,
            "unique_species_on_plot": len({c.species_id for c in state.plot_creatures()}),
        },
    }


# =============================================================================
# 6. Tests des cas limites et anti-monoculture
# =============================================================================


def run_edge_case_tests(tables: dict) -> dict:
    results = {}

    # 1. 10^63 - 1 + 1 == 10^63 (BigInt base 10^7 + int)
    vg_minus_1 = 10**63 - 1
    b_minus = BigIntBase1e7.from_str(str(vg_minus_1))
    b_one = BigIntBase1e7.from_str("1")
    b_vg = b_minus.add(b_one)
    assert b_vg.to_str() == str(10**63)
    assert format_compact_floor(vg_minus_1) == "999 Nod"
    assert format_compact_floor(10**63) == "1 Vg"
    results["vg_carry_10e63_minus_1_plus_1"] = {
        "ok": True,
        "before_floor": format_compact_floor(vg_minus_1),
        "after_floor": format_compact_floor(b_vg.to_int()),
        "limbs_count": len(b_vg.limbs),
    }

    # 2. Transitions exactes de suffixes
    transitions = [
        ("999_to_1K", 999, 1000, "999", "1 K"),
        ("999K_to_1M", 999_999, 1_000_000, "999 K", "1 M"),
        ("999No_to_1Dc", 10**33 - 1, 10**33, "999 No", "1 Dc"),
        ("999Dc_to_1Ud", 10**36 - 1, 10**36, "999 Dc", "1 Ud"),
        ("999Vg_to_1e66", 10**66 - 1, 10**66, "999 Vg", "1e66"),
    ]
    trans_out = {}
    for name, before, after, exp_b, exp_a in transitions:
        fb = format_compact_floor(before)
        fa = format_compact_floor(after)
        assert fb == exp_b, f"{name} before: {fb} != {exp_b}"
        assert fa == exp_a, f"{name} after: {fa} != {exp_a}"
        trans_out[name] = {
            "before_floor": fb,
            "after_floor": fa,
            "before_ceil": format_compact_ceil(before),
            "after_ceil": format_compact_ceil(after),
            "ok": True,
        }
    results["suffix_transitions"] = trans_out

    # 3. Anti-faux-positif (coût arrondi ceil vs solde tronqué floor, achat exact vs -1 pièce)
    purchase_checks = {}
    for label, cost in [
        ("egg_meadow", int(tables["eggs"]["egg_meadow"]["cost"])),
        ("dual_mutation_zone_1Dc", int(tables["upgrades"]["postDcUnlocks"]["dual_mutation_zone"]["unlockCost"])),
        ("post_vg_resonance", int(tables["upgrades"]["resonanceLevel"][-1]["cost"])),
        ("unaligned_1B_plus_1", 10**9 + 1),
    ]:
        b_cost = BigIntBase1e7.from_str(str(cost))
        b_exact = BigIntBase1e7.from_str(str(cost))
        b_short = BigIntBase1e7.from_str(str(cost - 1))
        can_buy_exact = b_exact.gte(b_cost)
        can_buy_short = b_short.gte(b_cost)
        rem_exact = b_exact.sub(b_cost).to_str()
        assert can_buy_exact is True and rem_exact == "0"
        assert can_buy_short is False
        purchase_checks[label] = {
            "cost_ceil": format_compact_ceil(cost),
            "balance_minus_1_floor": format_compact_floor(cost - 1),
            "exact_accepted": can_buy_exact,
            "minus_1_rejected": not can_buy_short,
            "remaining_after_exact": rem_exact,
            "ok": True,
        }
    results["exact_vs_minus_1_purchase"] = purchase_checks

    # 4. Filet anti-softlock (terrain vide, inventaire vide, 0 œuf, 0 pièce)
    soft_state = PlayerState(tables=tables, rng=random.Random(42), profile_name="actif")
    assert soft_state.coins == 0 and len(soft_state.creatures) == 0 and len(soft_state.pending_eggs) == 0
    granted = _buy_next_egg_if_needed(soft_state)
    assert granted is True and len(soft_state.pending_eggs) == 1
    egg = soft_state.pending_eggs.pop(0)
    soft_state.time_sec = egg.ready_at
    c = soft_state.hatch_egg(egg)
    recovered_income = soft_state.active_coins_per_sec()
    assert recovered_income >= 2
    results["empty_plot_anti_softlock"] = {
        "free_egg_granted": granted,
        "hatched_species": c.species_id,
        "recovered_income_per_sec": recovered_income,
        "ok": True,
    }

    # 5. Revenus hors ligne plafonnés à 4h (50 %) + garde-fou anti-double-crédit
    off_state = PlayerState(tables=tables, rng=random.Random(7), profile_name="actif")
    off_state.creatures.append(Creature("cr_1", "astralys", ("Void",), "Normal", 1))
    off_state.plot_ids = ["cr_1"]
    inc = off_state.active_coins_per_sec()
    expected_4h = (inc * 14400 * 50) // 100
    off_state.advance_time(36000, is_active=False)  # 10h d'absence -> cap à 4h
    assert off_state.coins == expected_4h
    coins_after_first = off_state.coins
    off_state.advance_time(0, is_active=False)  # 2e tentative au même timestamp -> 0
    assert off_state.coins == coins_after_first
    results["offline_cap_and_single_claim"] = {
        "active_income": inc,
        "absence_seconds": 36000,
        "credited_coins": off_state.coins,
        "expected_4h_50pct": expected_4h,
        "second_claim_delta": off_state.coins - coins_after_first,
        "ok": True,
    }

    # 6. Anti-monoculture endgame : 12x Astralys vs Écosystème varié + Arc conducteur
    def make_endgame_state(creatures: List[Creature]) -> int:
        st = PlayerState(tables=tables, rng=random.Random(1), profile_name="actif")
        st.plot_slots = 12
        st.resonance_level = 38
        st.lineage_amp_level = 18
        st.dual_mutation_zone = True
        st.trait_stabilizer = True
        st.stabilizer_tier = 5
        st.dual_climate_incubator = True
        st.discovered_species = set(tables["species"].keys())
        st.beacon_weather = "boreal"
        st.beacon_until = 180
        st.creatures = creatures
        st.plot_ids = [c.id for c in creatures]
        return st.active_coins_per_sec()

    top_muts = ("Golden", "Frozen", "Electric", "Galaxy", "Void")
    mono_creatures = [
        Creature(f"m_{i}", "astralys", top_muts, "Titanic", 20, origin_weather="boreal")
        for i in range(12)
    ]
    diverse_species = [
        "astralys", "astralys", "astralys", "astralys", "astralys",
        "pyrotonnerre", "pyrotonnerre", "foudroche",
        "sylvamp", "vapeurix", "pinflamme", "lumelle",
    ]
    eco_creatures = [
        Creature(f"e_{i}", sp, top_muts, "Titanic", 20, origin_weather="boreal", arc_charged=True)
        for i, sp in enumerate(diverse_species)
    ]
    mono_inc = make_endgame_state(mono_creatures)
    eco_inc = make_endgame_state(eco_creatures)
    ratio = round(eco_inc / mono_inc, 2)
    assert eco_inc > mono_inc, f"Écosystème ({eco_inc}) devrait surpasser monoculture ({mono_inc})"
    results["anti_monoculture_check"] = {
        "monoculture_12_astralys_income": format_compact_floor(mono_inc),
        "diverse_ecosystem_with_arc_income": format_compact_floor(eco_inc),
        "ecosystem_advantage_ratio": ratio,
        "ok": True,
    }

    return results


# =============================================================================
# 7. Agrégation statistique et exécution principale
# =============================================================================


def percentile_nearest_rank(values: List[int], p: float) -> Optional[int]:
    if not values:
        return None
    s = sorted(values)
    idx = min(len(s) - 1, max(0, math.ceil((p / 100.0) * len(s)) - 1))
    return s[idx]


def fmt_duration(sec: Optional[float]) -> str:
    if sec is None:
        return "N/A"
    s = int(round(sec))
    if s < 60:
        return f"{s}s"
    if s < 3600:
        return f"{s // 60}m{s % 60:02d}s"
    h = s // 3600
    m = (s % 3600) // 60
    return f"{h}h{m:02d}m"


def main() -> int:
    tables = load_and_validate_tables(TABLES_PATH)
    edge_cases = run_edge_case_tests(tables)

    profiles = ["actif", "occasionnel", "collectionneur"]
    seeds = [101, 202, 303, 404, 505]

    runs: List[dict] = []
    summary_by_profile: Dict[str, dict] = {}

    for prof in profiles:
        prof_runs = []
        for sd in seeds:
            r = simulate_run(tables, prof, sd)
            runs.append(r)
            prof_runs.append(r)

        ms_summary = {}
        for key in MILESTONE_ORDER:
            act_vals = [r["milestones_active_sec"][key] for r in prof_runs if r["milestones_active_sec"][key] is not None]
            wall_vals = [r["milestones_wall_sec"][key] for r in prof_runs if r["milestones_wall_sec"][key] is not None]
            ms_summary[key] = {
                "reached_count": len(act_vals),
                "total_seeds": len(seeds),
                "active_median_sec": int(statistics.median(act_vals)) if act_vals else None,
                "active_p90_sec": percentile_nearest_rank(act_vals, 90),
                "active_max_sec": max(act_vals) if act_vals else None,
                "active_min_sec": min(act_vals) if act_vals else None,
                "wall_median_sec": int(statistics.median(wall_vals)) if wall_vals else None,
                "wall_max_sec": max(wall_vals) if wall_vals else None,
            }

        storm_ivs = [
            r["pacing_breakdown"]["median_interval_during_25s_storm_egg_sec"]
            for r in prof_runs
            if r["pacing_breakdown"]["median_interval_during_25s_storm_egg_sec"] is not None
        ]
        abyss_ivs = [
            r["pacing_breakdown"]["median_interval_during_45s_abyss_egg_sec"]
            for r in prof_runs
            if r["pacing_breakdown"]["median_interval_during_45s_abyss_egg_sec"] is not None
        ]

        summary_by_profile[prof] = {
            "seeds": seeds,
            "all_reached_1e66": all(r["reached_1e66"] for r in prof_runs),
            "milestones": ms_summary,
            "pacing_summary": {
                "starter_egg_1_incubation_sec": 0,
                "starter_egg_2_incubation_sec": 8,
                "median_decision_interval_sec": int(
                    statistics.median(r["pacing_breakdown"]["median_interval_between_decisions_sec"] for r in prof_runs)
                ),
                "median_interval_during_25s_storm_egg_sec": int(statistics.median(storm_ivs)) if storm_ivs else None,
                "median_interval_during_45s_abyss_egg_sec": int(statistics.median(abyss_ivs)) if abyss_ivs else None,
            },
            "avg_discovered_species": round(
                statistics.mean(r["final_stats"]["discovered_species_count"] for r in prof_runs), 2
            ),
            "avg_fusions": round(
                statistics.mean(r["final_stats"]["fusions_count"] for r in prof_runs), 1
            ),
            "avg_stabilized_fusions": round(
                statistics.mean(r["final_stats"]["stabilized_fusions_count"] for r in prof_runs), 1
            ),
        }

    output = {
        "tables_path": str(TABLES_PATH),
        "methodology_note": (
            "Simulation reconciliee avec le jeu (1er oeuf pret a 0 s, 2e oeuf 8 s apres la 1re eclosion). "
            "Les temps d'incubation et les delais de decision simules sont suivis separement des durees mesurees en jeu dans Studio. "
            "Limite assumee : le bot connait les 6 recettes a l'avance et ne mesure pas leur facilite de decouverte par un vrai joueur."
        ),
        "profiles": profiles,
        "seeds": seeds,
        "edge_cases": edge_cases,
        "summary_by_profile": summary_by_profile,
        "runs": runs,
    }

    RESULTS_PATH.parent.mkdir(parents=True, exist_ok=True)
    with RESULTS_PATH.open("w", encoding="utf-8") as f:
        json.dump(output, f, indent=2, ensure_ascii=False)

    # Affichage lisible console
    print("=== MixAMonster — Résultats de simulation économique (mesures réelles) ===")
    print("Cas limites:", "TOUS OK" if all(v.get("ok", True) for v in edge_cases.values()) else "ÉCHEC")
    print(
        f"Anti-monoculture endgame: Écosystème varié+Arc = "
        f"{edge_cases['anti_monoculture_check']['diverse_ecosystem_with_arc_income']}/s vs "
        f"Monoculture 12x Astralys = {edge_cases['anti_monoculture_check']['monoculture_12_astralys_income']}/s "
        f"(ratio x{edge_cases['anti_monoculture_check']['ecosystem_advantage_ratio']})"
    )
    print()

    for prof in profiles:
        sp = summary_by_profile[prof]
        print(f"--- Profil: {prof.upper()} (5 graines, 1e66 atteint: {sp['all_reached_1e66']}, espèces moy: {sp['avg_discovered_species']}/12, fusions moy: {sp['avg_fusions']}) ---")
        header = f"{'Jalon':<14} {'Médiane actif':<15} {'P90/Max actif':<15} {'Médiane total':<15} {'Atteint':<8}"
        print(header)
        for key in MILESTONE_ORDER:
            m = sp["milestones"][key]
            print(
                f"{key:<14} {fmt_duration(m['active_median_sec']):<15} "
                f"{fmt_duration(m['active_max_sec']):<15} "
                f"{fmt_duration(m['wall_median_sec']):<15} "
                f"{m['reached_count']}/{m['total_seeds']}"
            )
        print()

    return 0


if __name__ == "__main__":
    sys.exit(main())
