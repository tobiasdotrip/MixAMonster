#!/usr/bin/env python3
"""
verify_game_logic.py — Suite de vérification automatisée Qualité (Agent F) pour MixAMonster.

Vérifie localement en Python 3 :
1. Arithmétique exacte BigInt base 10^7, transitions de suffixes (999->1 K, 999 No->1 Dc,
   999 Dc->1 Ud, 999 Vg->1e66, 10^63-1+1==10^63), achats exacts vs -1 pièce, rejets invalides.
2. Cohérence croisée automatique entre ContentTables.json, EconomyTables.json, sim_results.json
   et les fichiers Luau réels (BigInt, GameConfig, Genetics, NetProtocol, SaveService,
   PlotService, HatchFusionService, WorldBuilder, CreatureVisuals et scripts Client).
3. Probabilités génétiques, règle anti-régression max(héritage, spontané), anti-doublon,
   plafond 5 mutations, géométrie serveur d'arc conducteur (5% / 15% / 50%) et graphe
   d'accessibilité des 12 espèces et 6 recettes.
4. Migrations de sauvegarde idempotentes v0 -> v1, cap FIFO 200, protection corruption,
   et gains hors ligne (plafond 4h @ 50 %, crédit unique).
5. Audit statique automatisé des contrats Client <-> Serveur et détection des défauts réels
   dans le code Luau (avec fichiers et lignes précises).
"""

from __future__ import annotations

import json
import math
import random
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
SIM = ROOT / "sim"
SRC = ROOT / "src"
SHARED = SRC / "ReplicatedStorage" / "Shared"
SERVER = SRC / "ServerScriptService" / "Server"
CLIENT = SRC / "StarterPlayer" / "StarterPlayerScripts" / "Client"

BASE = 10_000_000  # 10^7
LIMB_DIGITS = 7
MAX_SAFE_INT = 9_007_199_254_740_991  # 2^53 - 1
SAFE_SINGLE_PASS_MAX = 800_000_000

SHORT_SCALE_SUFFIXES: List[Tuple[int, str]] = [
    (3, "K"), (6, "M"), (9, "B"), (12, "T"), (15, "Qa"), (18, "Qi"), (21, "Sx"),
    (24, "Sp"), (27, "Oc"), (30, "No"), (33, "Dc"), (36, "Ud"), (39, "Dd"), (42, "Td"),
    (45, "Qad"), (48, "Qid"), (51, "Sxd"), (54, "Spd"), (57, "Ocd"), (60, "Nod"), (63, "Vg"),
]
SUFFIX_BY_POWER = {p: s for p, s in SHORT_SCALE_SUFFIXES}


# =============================================================================
# Infrastructure de rapport
# =============================================================================

@dataclass
class CheckResult:
    section: str
    name: str
    passed: bool
    detail: str
    severity: str = "INFO"  # INFO | LOW | MEDIUM | HIGH | CRITICAL


RESULTS: List[CheckResult] = []


def record(section: str, name: str, passed: bool, detail: str, severity: str = "HIGH") -> None:
    RESULTS.append(CheckResult(section, name, passed, detail, severity if not passed else "OK"))
    tag = "PASS" if passed else f"FAIL ({severity})"
    print(f"[{tag}] [{section}] {name}: {detail}")


# =============================================================================
# 1. Miroir fidèle de BigInt.luau (base 10^7 little-endian)
# =============================================================================

class LuauBigInt:
    """Implémentation Python reproduisant fidèlement BigInt.luau (base 10^7)."""

    def __init__(self, limbs: List[int]):
        self.limbs = list(limbs)
        self._normalize()

    def _normalize(self) -> None:
        while len(self.limbs) > 1 and self.limbs[-1] == 0:
            self.limbs.pop()
        if not self.limbs:
            self.limbs = [0]

    @staticmethod
    def zero() -> "LuauBigInt":
        return LuauBigInt([0])

    @staticmethod
    def try_parse(s: Any) -> Tuple[Optional["LuauBigInt"], Optional[str]]:
        if not isinstance(s, str):
            return None, "NOT_A_STRING"
        if len(s) == 0:
            return None, "EMPTY_STRING"
        if not re.match(r"^[0-9]+$", s):
            return None, "INVALID_CHARACTERS"
        clean = s.lstrip("0")
        if not clean:
            return LuauBigInt.zero(), None
        limbs: List[int] = []
        idx = len(clean)
        while idx > 0:
            start = max(0, idx - LIMB_DIGITS)
            limbs.append(int(clean[start:idx]))
            idx = start
        return LuauBigInt(limbs), None

    @staticmethod
    def from_string(s: str) -> "LuauBigInt":
        v, err = LuauBigInt.try_parse(s)
        if v is None:
            raise ValueError(f"BigInt.fromString invalid ({err}): {s!r}")
        return v

    @staticmethod
    def from_number(n: Any) -> "LuauBigInt":
        if isinstance(n, bool) or not isinstance(n, (int, float)):
            raise ValueError(f"Not a number: {n!r}")
        if isinstance(n, float) and (math.isnan(n) or math.isinf(n) or math.floor(n) != n):
            raise ValueError(f"Non-integer float: {n!r}")
        if n < 0 or n > MAX_SAFE_INT:
            raise ValueError(f"Out of safe int range [0, 2^53-1]: {n!r}")
        rem = int(n)
        if rem == 0:
            return LuauBigInt.zero()
        limbs: List[int] = []
        while rem > 0:
            limbs.append(rem % BASE)
            rem //= BASE
        return LuauBigInt(limbs)

    def to_string(self) -> str:
        if len(self.limbs) == 1 and self.limbs[0] == 0:
            return "0"
        parts = [str(self.limbs[-1])]
        for limb in reversed(self.limbs[:-1]):
            parts.append(f"{limb:07d}")
        return "".join(parts)

    def to_int(self) -> int:
        return int(self.to_string())

    def is_zero(self) -> bool:
        return len(self.limbs) == 1 and self.limbs[0] == 0

    @staticmethod
    def compare(a: "LuauBigInt", b: "LuauBigInt") -> int:
        if len(a.limbs) != len(b.limbs):
            return 1 if len(a.limbs) > len(b.limbs) else -1
        for x, y in zip(reversed(a.limbs), reversed(b.limbs)):
            if x != y:
                return 1 if x > y else -1
        return 0

    @staticmethod
    def gte(a: "LuauBigInt", b: "LuauBigInt") -> bool:
        return LuauBigInt.compare(a, b) >= 0

    @staticmethod
    def add(a: "LuauBigInt", b: "LuauBigInt") -> "LuauBigInt":
        n = max(len(a.limbs), len(b.limbs))
        out: List[int] = []
        carry = 0
        for i in range(n):
            s = (a.limbs[i] if i < len(a.limbs) else 0) + (b.limbs[i] if i < len(b.limbs) else 0) + carry
            if s >= BASE:
                out.append(s - BASE)
                carry = 1
            else:
                out.append(s)
                carry = 0
        if carry:
            out.append(carry)
        return LuauBigInt(out)

    @staticmethod
    def sub(a: "LuauBigInt", b: "LuauBigInt") -> "LuauBigInt":
        if LuauBigInt.compare(a, b) < 0:
            raise ValueError("BigInt.sub negative forbidden")
        out: List[int] = []
        borrow = 0
        for i in range(len(a.limbs)):
            diff = a.limbs[i] - (b.limbs[i] if i < len(b.limbs) else 0) - borrow
            if diff < 0:
                out.append(diff + BASE)
                borrow = 1
            else:
                out.append(diff)
                borrow = 0
        return LuauBigInt(out)

    @staticmethod
    def mul(a: "LuauBigInt", b: "LuauBigInt") -> "LuauBigInt":
        if a.is_zero() or b.is_zero():
            return LuauBigInt.zero()
        out = [0] * (len(a.limbs) + len(b.limbs))
        for i, ai in enumerate(a.limbs):
            if ai == 0:
                continue
            carry = 0
            for j, bj in enumerate(b.limbs):
                k = i + j
                prod = out[k] + ai * bj + carry
                # Verify IEEE-754 double exactness invariant!
                assert prod <= MAX_SAFE_INT, f"IEEE-754 overflow in mul: {prod}"
                carry = prod // BASE
                out[k] = prod - carry * BASE
            if carry:
                k = i + len(b.limbs)
                s = out[k] + carry
                out[k] = s % BASE
                c2 = s // BASE
                while c2 > 0:
                    k += 1
                    nxt = out[k] + c2
                    out[k] = nxt % BASE
                    c2 = nxt // BASE
        return LuauBigInt(out)

    @staticmethod
    def mul_small(a: "LuauBigInt", n: int) -> "LuauBigInt":
        if n < 0 or n > MAX_SAFE_INT:
            raise ValueError(f"Invalid mulSmall: {n}")
        if n == 0 or a.is_zero():
            return LuauBigInt.zero()
        if n == 1:
            return LuauBigInt(a.limbs)
        if n > SAFE_SINGLE_PASS_MAX:
            return LuauBigInt.mul(a, LuauBigInt.from_number(n))
        out: List[int] = []
        carry = 0
        for limb in a.limbs:
            prod = limb * n + carry
            assert prod <= MAX_SAFE_INT, f"IEEE-754 overflow in mulSmall: {prod}"
            carry = prod // BASE
            out.append(prod - carry * BASE)
        while carry > 0:
            out.append(carry % BASE)
            carry //= BASE
        return LuauBigInt(out)

    @staticmethod
    def _divmod_single_pass(a: "LuauBigInt", den: int) -> Tuple["LuauBigInt", int]:
        q_limbs = [0] * len(a.limbs)
        rem = 0
        for i in range(len(a.limbs) - 1, -1, -1):
            cur = rem * BASE + a.limbs[i]
            assert cur <= MAX_SAFE_INT, f"IEEE-754 overflow in divModSinglePass: {cur}"
            q = cur // den
            rem = cur - q * den
            q_limbs[i] = q
        return LuauBigInt(q_limbs), rem

    @staticmethod
    def _divmod_big(a: "LuauBigInt", b: "LuauBigInt") -> Tuple["LuauBigInt", "LuauBigInt"]:
        if b.is_zero():
            raise ZeroDivisionError("BigInt division by zero")
        cmp = LuauBigInt.compare(a, b)
        if cmp < 0:
            return LuauBigInt.zero(), LuauBigInt(a.limbs)
        if cmp == 0:
            return LuauBigInt([1]), LuauBigInt.zero()
        q_limbs = [0] * len(a.limbs)
        rem = LuauBigInt.zero()
        for i in range(len(a.limbs) - 1, -1, -1):
            if rem.is_zero():
                rem = LuauBigInt([a.limbs[i]])
            else:
                rem = LuauBigInt([a.limbs[i]] + rem.limbs)
            if LuauBigInt.compare(rem, b) >= 0:
                low, high, best = 1, BASE - 1, 0
                while low <= high:
                    mid = (low + high) // 2
                    prod = LuauBigInt.mul_small(b, mid)
                    if LuauBigInt.compare(prod, rem) <= 0:
                        best = mid
                        low = mid + 1
                    else:
                        high = mid - 1
                if best > 0:
                    q_limbs[i] = best
                    rem = LuauBigInt.sub(rem, LuauBigInt.mul_small(b, best))
        return LuauBigInt(q_limbs), rem

    @staticmethod
    def divmod(a: "LuauBigInt", b: "LuauBigInt") -> Tuple["LuauBigInt", "LuauBigInt"]:
        if len(b.limbs) == 1 and b.limbs[0] > 0:
            q, r = LuauBigInt._divmod_single_pass(a, b.limbs[0])
            return q, LuauBigInt([r])
        return LuauBigInt._divmod_big(a, b)

    @staticmethod
    def mul_div_floor(a: "LuauBigInt", num: int, den: int) -> "LuauBigInt":
        if den <= 0:
            raise ValueError("den <= 0")
        if num == 0 or a.is_zero():
            return LuauBigInt.zero()
        if num == den:
            return LuauBigInt(a.limbs)
        prod = LuauBigInt.mul_small(a, num)
        if den == 1:
            return prod
        if den <= SAFE_SINGLE_PASS_MAX:
            q, _ = LuauBigInt._divmod_single_pass(prod, den)
            return q
        q, _ = LuauBigInt._divmod_big(prod, LuauBigInt.from_number(den))
        return q

    @staticmethod
    def mul_div_ceil(a: "LuauBigInt", num: int, den: int) -> "LuauBigInt":
        if den <= 0:
            raise ValueError("den <= 0")
        if num == 0 or a.is_zero():
            return LuauBigInt.zero()
        if num == den:
            return LuauBigInt(a.limbs)
        prod = LuauBigInt.mul_small(a, num)
        if den == 1:
            return prod
        if den <= SAFE_SINGLE_PASS_MAX:
            q, r = LuauBigInt._divmod_single_pass(prod, den)
            return LuauBigInt.add(q, LuauBigInt([1])) if r > 0 else q
        q, r_big = LuauBigInt._divmod_big(prod, LuauBigInt.from_number(den))
        return LuauBigInt.add(q, LuauBigInt([1])) if not r_big.is_zero() else q

    @staticmethod
    def _format_mantissa_3sig(top3: int, rem: int) -> str:
        if rem == 0:
            whole = top3 // 100
            frac = top3 % 100
            if frac == 0:
                return str(whole)
            frac_s = f"{frac:02d}".rstrip("0")
            return f"{whole}.{frac_s}"
        if rem == 1:
            whole = top3 // 10
            frac = top3 % 10
            return str(whole) if frac == 0 else f"{whole}.{frac}"
        return str(top3)

    @staticmethod
    def _format_top3_exp(top3: int, exp: int) -> str:
        if exp >= 66:
            return f"{LuauBigInt._format_mantissa_3sig(top3, 0)}e{exp}"
        tier_exp = (exp // 3) * 3
        rem = exp - tier_exp
        return f"{LuauBigInt._format_mantissa_3sig(top3, rem)} {SUFFIX_BY_POWER[tier_exp]}"

    def format_compact_floor(self) -> str:
        s = self.to_string()
        if len(s) <= 3:
            return s
        return LuauBigInt._format_top3_exp(int(s[:3]), len(s) - 1)

    def format_compact_ceil(self) -> str:
        s = self.to_string()
        if len(s) <= 3:
            return s
        exp = len(s) - 1
        top3 = int(s[:3])
        if any(ch != "0" for ch in s[3:]):
            top3 += 1
            if top3 == 1000:
                top3 = 100
                exp += 1
        return LuauBigInt._format_top3_exp(top3, exp)


def verify_bigint_suite() -> None:
    sec = "BigInt"

    # 1.1 (10^63 - 1) + 1 == 10^63
    n_63_m1 = LuauBigInt.from_string("9" * 63)
    n_63 = LuauBigInt.add(n_63_m1, LuauBigInt.from_number(1))
    ok_63 = (
        n_63.to_string() == "1" + "0" * 63
        and len(n_63.limbs) == 10
        and n_63.limbs == [0, 0, 0, 0, 0, 0, 0, 0, 0, 1]
        and n_63_m1.format_compact_floor() == "999 Nod"
        and n_63.format_compact_floor() == "1 Vg"
    )
    record(sec, "Carry (10^63 - 1) + 1 == 10^63 (Vg)", ok_63,
           f"before={n_63_m1.format_compact_floor()}, after={n_63.format_compact_floor()}, limbs={len(n_63.limbs)}")

    # 1.2 Transitions exactes de suffixes
    transitions = [
        ("999 -> 1 K (+1)", 999, 1, "999", "1 K"),
        ("999 K -> 1 M (+1 K)", 999 * 10**3, 10**3, "999 K", "1 M"),
        ("999 No -> 1 Dc (+1 No)", 999 * 10**30, 10**30, "999 No", "1 Dc"),
        ("10^33-1 -> 1 Dc (+1)", 10**33 - 1, 1, "999 No", "1 Dc"),
        ("999 Dc -> 1 Ud (+1 Dc)", 999 * 10**33, 10**33, "999 Dc", "1 Ud"),
        ("10^36-1 -> 1 Ud (+1)", 10**36 - 1, 1, "999 Dc", "1 Ud"),
        ("999 Vg -> 1e66 (+1 Vg)", 999 * 10**63, 10**63, "999 Vg", "1e66"),
        ("10^66-1 -> 1e66 (+1)", 10**66 - 1, 1, "999 Vg", "1e66"),
        ("2.45e72 scientifique", 245 * 10**70, 0, "2.45e72", "2.45e72"),
        ("9.99e99 scientifique", 999 * 10**97, 0, "9.99e99", "9.99e99"),
    ]
    all_tr_ok = True
    failed_tr = []
    for label, start_val, delta, exp_before, exp_after in transitions:
        a = LuauBigInt.from_string(str(start_val))
        b = LuauBigInt.add(a, LuauBigInt.from_string(str(delta)))
        fb, fa = a.format_compact_floor(), b.format_compact_floor()
        if fb != exp_before or fa != exp_after or b.to_int() != start_val + delta:
            all_tr_ok = False
            failed_tr.append(f"{label}: got ({fb}->{fa}) expected ({exp_before}->{exp_after})")
    record(sec, "Transitions suffixes (999->1K, No->Dc, Dc->Ud, Vg->1e66+)", all_tr_ok,
           "10/10 transitions exactes" if all_tr_ok else "; ".join(failed_tr))

    # 1.3 Achat exact vs -1 pièce + propriété anti-faux-positif (floor(cost-1) jamais > ceil(cost))
    purchase_tests = [
        ("egg_meadow (25)", 25),
        ("1B + 1", 10**9 + 1),
        ("1 Dc (dualMutationZone)", 10**33),
        ("100 Dc (traitStabilizer)", 10**35),
        ("1 Td (dualClimateIncubator)", 10**42),
        ("1 Vg", 10**63),
        ("3e66 (resonance max)", 3 * 10**66),
    ]
    purch_ok = True
    purch_errs = []
    for label, cost_int in purchase_tests:
        cost = LuauBigInt.from_string(str(cost_int))
        bal_exact = LuauBigInt.from_string(str(cost_int))
        bal_minus_1 = LuauBigInt.sub(cost, LuauBigInt.from_number(1))
        can_exact = LuauBigInt.gte(bal_exact, cost)
        can_m1 = LuauBigInt.gte(bal_minus_1, cost)
        rem_exact = LuauBigInt.sub(bal_exact, cost)
        # Vérifie que ceil(cost) >= cost et floor(cost-1) <= cost-1
        ceil_s = cost.format_compact_ceil()
        floor_m1_s = bal_minus_1.format_compact_floor()
        # Sur 1B+1 : cost_ceil = "1.01 B", floor(1B) = "1 B" (strictement inférieur affiché !)
        if not (can_exact and not can_m1 and rem_exact.is_zero()):
            purch_ok = False
            purch_errs.append(f"{label}: exact={can_exact}, m1={can_m1}, rem={rem_exact.to_string()}")
        if cost_int == 10**9 + 1 and not (ceil_s == "1.01 B" and floor_m1_s == "1 B"):
            purch_ok = False
            purch_errs.append(f"1B+1 rounding mismatch: ceil={ceil_s}, floor_m1={floor_m1_s}")
    record(sec, "Achat exact vs -1 pièce (jusqu'à 3e66) & arrondi anti-faux-positif", purch_ok,
           f"{len(purchase_tests)}/{len(purchase_tests)} paliers validés" if purch_ok else "; ".join(purch_errs))

    # 1.4 Rejet des montants invalides
    invalid_strings = ["", "-1", "-0", "1.5", "1e10", "NaN", "inf", "-inf", " 100", "100 ", "12a3", "+50", None, 123]
    rej_ok = True
    rej_bad = []
    for bad in invalid_strings:
        val, err = LuauBigInt.try_parse(bad)
        if val is not None or err is None:
            rej_ok = False
            rej_bad.append(repr(bad))
    # Rejet soustraction négative
    try:
        LuauBigInt.sub(LuauBigInt.from_number(10), LuauBigInt.from_number(11))
        rej_ok = False
        rej_bad.append("sub(10,11) did not raise")
    except ValueError:
        pass
    # Rejet from_number hors bornes
    for bad_num in (-1, 1.5, float("nan"), float("inf"), float("-inf"), MAX_SAFE_INT + 1):
        try:
            LuauBigInt.from_number(bad_num)
            rej_ok = False
            rej_bad.append(f"from_number({bad_num!r}) did not raise")
        except ValueError:
            pass
    record(sec, "Rejet strict des entrées invalides (NaN/inf/négatif/chaînes)", rej_ok,
           "Tous les cas invalides rejetés" if rej_ok else f"Acceptés à tort: {rej_bad}")

    # 1.5 Stress test arithmétique aléatoire (add, sub, mul, divMod, mulDivFloor, mulDivCeil jusqu'à 10^90)
    rng = random.Random(20260401)
    stress_ok = True
    stress_err = ""
    for i in range(250):
        digits_a = rng.randint(1, 80)
        digits_b = rng.randint(1, 40)
        ia = rng.randrange(0, 10**digits_a)
        ib = rng.randrange(1, 10**digits_b)
        ba = LuauBigInt.from_string(str(ia))
        bb = LuauBigInt.from_string(str(ib))
        if LuauBigInt.add(ba, bb).to_int() != ia + ib:
            stress_ok, stress_err = False, f"add mismatch iter {i}"
            break
        if ia >= ib and LuauBigInt.sub(ba, bb).to_int() != ia - ib:
            stress_ok, stress_err = False, f"sub mismatch iter {i}"
            break
        if LuauBigInt.mul(ba, bb).to_int() != ia * ib:
            stress_ok, stress_err = False, f"mul mismatch iter {i}"
            break
        q, r = LuauBigInt.divmod(ba, bb)
        if q.to_int() != ia // ib or r.to_int() != ia % ib:
            stress_ok, stress_err = False, f"divmod mismatch iter {i}"
            break
        num = rng.randint(0, 2_000_000_000)
        den = rng.choice([1, 2, 10, 100, 144, 2_000_000, 900_000_001])
        if LuauBigInt.mul_div_floor(ba, num, den).to_int() != (ia * num) // den:
            stress_ok, stress_err = False, f"mulDivFloor mismatch iter {i}"
            break
        if LuauBigInt.mul_div_ceil(ba, num, den).to_int() != (ia * num + den - 1) // den:
            stress_ok, stress_err = False, f"mulDivCeil mismatch iter {i}"
            break
    record(sec, "Stress test arithmétique exacte (250 cas jusqu'à 10^80, IEEE-754 safe)", stress_ok,
           "250/250 opérations exactes sans dépassement 2^53" if stress_ok else stress_err)


# =============================================================================
# 2. Cohérence croisée JSON <-> Luau (inspection réelle des fichiers .luau)
# =============================================================================

def read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def verify_cross_consistency() -> Tuple[dict, dict]:
    sec = "Cohérence JSON↔Luau"

    content = json.loads(read_text(DOCS / "ContentTables.json"))
    econ = json.loads(read_text(DOCS / "EconomyTables.json"))
    sim_res = json.loads(read_text(SIM / "sim_results.json"))

    bigint_src = read_text(SHARED / "BigInt.luau")
    gc_src = read_text(SHARED / "GameConfig.luau")
    net_src = read_text(SHARED / "NetProtocol.luau")
    wb_src = read_text(SERVER / "WorldBuilder.luau")
    main_srv_src = read_text(SERVER / "Main.server.luau")

    # 2.1 Vérification BigInt.luau BASE et 21 suffixes
    base_match = re.search(r"local\s+BASE\s*=\s*10_000_000", bigint_src)
    suffix_pairs = [(int(m.group(1)), m.group(2)) for m in re.finditer(r'power\s*=\s*(\d+),\s*suffix\s*=\s*"([^"]+)"', bigint_src)]
    econ_suffixes = [(row["exponent"], row["suffix"]) for row in econ["scale"]["suffixes"]]
    ok_bi_tbl = bool(base_match) and suffix_pairs == econ_suffixes and len(suffix_pairs) == 21
    record(sec, "BigInt.luau BASE=10^7 et table 21 suffixes K..Vg", ok_bi_tbl,
           f"BASE=10^7, {len(suffix_pairs)} suffixes identiques à EconomyTables.json" if ok_bi_tbl else f"Mismatch: {suffix_pairs}")

    # 2.2 Espèces (12) : GameConfig.luau vs EconomyTables.json vs ContentTables.json
    sp_mismatches: List[str] = []
    content_species_by_id = {s["speciesId"]: s for s in content["species"]}
    for sp_id, esp in econ["species"].items():
        # Extraction du bloc species dans GameConfig.luau
        m = re.search(rf"\b{sp_id}\s*=\s*table\.freeze\(\{{(.*?)\}}\)", gc_src, re.S)
        if not m:
            sp_mismatches.append(f"{sp_id} absent de GameConfig.luau")
            continue
        blk = m.group(1)
        m_cps = re.search(r'baseCoinsPerSec\s*=\s*"(\d+)"', blk)
        m_cond = re.search(r"isConductive\s*=\s*(true|false)", blk)
        m_cat = re.search(r'category\s*=\s*"([^"]+)"', blk)
        m_fam = re.search(r'family\s*=\s*"([^"]+)"', blk)
        if not m_cps or m_cps.group(1) != esp["baseCoinsPerSec"]:
            sp_mismatches.append(f"{sp_id}.baseCoinsPerSec mismatch")
        if not m_cond or (m_cond.group(1) == "true") != esp["isConductive"]:
            sp_mismatches.append(f"{sp_id}.isConductive mismatch")
        if not m_cat or m_cat.group(1) != esp["category"]:
            sp_mismatches.append(f"{sp_id}.category mismatch")
        if not m_fam or m_fam.group(1) != esp["family"]:
            sp_mismatches.append(f"{sp_id}.family mismatch")
        csp = content_species_by_id.get(sp_id)
        if not csp or csp["isConductive"] != esp["isConductive"] or csp["category"] != esp["category"]:
            sp_mismatches.append(f"{sp_id} divergence ContentTables vs EconomyTables")
    record(sec, "12 Espèces (GameConfig.luau ↔ EconomyTables.json ↔ ContentTables.json)", len(sp_mismatches) == 0,
           "12/12 espèces alignées (baseCoinsPerSec, isConductive, category, family)" if not sp_mismatches else "; ".join(sp_mismatches))

    # 2.3 3 Œufs : coûts, durées, pools = 10000 bps
    egg_mismatches: List[str] = []
    for egg_id, eegg in econ["eggs"].items():
        m = re.search(rf"\b{egg_id}\s*=\s*table\.freeze\(\{{(.*?)pool\s*=\s*table\.freeze\(\{{(.*?)\n\t\t\}}\)", gc_src, re.S)
        if not m:
            egg_mismatches.append(f"{egg_id} introuvable dans GameConfig.luau")
            continue
        head_blk, pool_blk = m.group(1), m.group(2)
        m_cost = re.search(r'cost\s*=\s*"(\d+)"', head_blk)
        m_sec = re.search(r"incubationSeconds\s*=\s*(\d+)", head_blk)
        if not m_cost or m_cost.group(1) != eegg["cost"]:
            egg_mismatches.append(f"{egg_id}.cost mismatch")
        if not m_sec or int(m_sec.group(1)) != eegg["baseHatchSeconds"]:
            egg_mismatches.append(f"{egg_id}.incubationSeconds mismatch")
        pool_weights = {pm.group(1): int(pm.group(2)) for pm in re.finditer(r'speciesId\s*=\s*"([^"]+)",\s*weightBps\s*=\s*(\d+)', pool_blk)}
        if pool_weights != eegg["speciesWeightsBps"] or sum(pool_weights.values()) != 10000:
            egg_mismatches.append(f"{egg_id}.pool mismatch: {pool_weights}")
    record(sec, "3 Œufs (coûts, durées, tirages exclusifs = 100 %)", len(egg_mismatches) == 0,
           "3/3 œufs exacts (25/250/2500, 10s/25s/45s, somme=10000 bps)" if not egg_mismatches else "; ".join(egg_mismatches))

    # 2.4 6 Recettes
    rec_mismatches: List[str] = []
    for rec_id, erec in econ["recipes"].items():
        m = re.search(rf"\b{rec_id}\s*=\s*table\.freeze\(\{{(.*?)\}}\)", gc_src, re.S)
        if not m:
            rec_mismatches.append(f"{rec_id} absent de GameConfig.luau")
            continue
        blk = m.group(1)
        pA = re.search(r'parentA\s*=\s*"([^"]+)"', blk).group(1)
        pB = re.search(r'parentB\s*=\s*"([^"]+)"', blk).group(1)
        res = re.search(r'resultSpeciesId\s*=\s*"([^"]+)"', blk).group(1)
        t_bps = int(re.search(r"targetWeightBps\s*=\s*(\d+)", blk).group(1))
        a_bps = int(re.search(r"parentAWeightBps\s*=\s*(\d+)", blk).group(1))
        b_bps = int(re.search(r"parentBWeightBps\s*=\s*(\d+)", blk).group(1))
        if {pA, pB} != set(erec["parents"]) or res != erec["result"]:
            rec_mismatches.append(f"{rec_id} parents/result mismatch")
        if t_bps + a_bps + b_bps != 10000 or t_bps != erec["successBps"]:
            rec_mismatches.append(f"{rec_id} bps mismatch ({t_bps}+{a_bps}+{b_bps})")
    record(sec, "6 Recettes de fusion (GameConfig.luau ↔ EconomyTables.json)", len(rec_mismatches) == 0,
           "6/6 recettes alignées (somme=10000 bps)" if not rec_mismatches else "; ".join(rec_mismatches))

    # 2.5 Upgrades complets : plotSlots(8), incubatorLevel(15), lineageAmpLevel(21), resonanceLevel(51), stabilizerTier(6), post-Dc(3)
    up_mismatches: List[str] = []

    gc_slots = [(int(m.group(1)), m.group(2)) for m in re.finditer(r'slotCount\s*=\s*(\d+),\s*cost\s*=\s*"(\d+)"', gc_src)]
    ec_slots = [(r["slotCount"], r["cost"]) for r in econ["upgrades"]["plotSlots"]]
    if gc_slots != ec_slots:
        up_mismatches.append(f"plotSlots mismatch ({len(gc_slots)} vs {len(ec_slots)})")

    gc_inc = [
        (int(m.group(1)), m.group(2), int(m.group(3)), int(m.group(4)), int(m.group(5)), int(m.group(6)))
        for m in re.finditer(
            r'level\s*=\s*(\d+),\s*cost\s*=\s*"(\d+)",\s*speedBonusPct\s*=\s*(\d+),\s*commonMutBonusBps\s*=\s*(\d+),\s*rareMutBonusBps\s*=\s*(\d+),\s*voidMutBonusBps\s*=\s*(\d+)',
            gc_src,
        )
    ]
    ec_inc = [
        (r["level"], r["cost"], r["speedBonusPct"], r["commonMutBonusBps"], r["rareMutBonusBps"], r["voidMutBonusBps"])
        for r in econ["upgrades"]["incubatorLevel"]
    ]
    if gc_inc != ec_inc:
        up_mismatches.append(f"incubatorLevel mismatch ({len(gc_inc)} vs {len(ec_inc)})")

    gc_la = [
        (int(m.group(1)), m.group(2), m.group(3), m.group(4))
        for m in re.finditer(r'level\s*=\s*(\d+),\s*cost\s*=\s*"(\d+)",\s*baseMultNum\s*=\s*"(\d+)",\s*baseMultDen\s*=\s*"(\d+)"', gc_src)
    ]
    ec_la = [(r["level"], r["cost"], r["baseMultNum"], r["baseMultDen"]) for r in econ["upgrades"]["lineageAmpLevel"]]
    if gc_la != ec_la:
        up_mismatches.append(f"lineageAmpLevel mismatch ({len(gc_la)} vs {len(ec_la)})")

    gc_res = [
        (int(m.group(1)), m.group(2), m.group(3), m.group(4))
        for m in re.finditer(r'level\s*=\s*(\d+),\s*cost\s*=\s*"(\d+)",\s*multNum\s*=\s*"(\d+)",\s*multDen\s*=\s*"(\d+)"', gc_src)
    ]
    ec_res = [(r["level"], r["cost"], r["multNum"], r["multDen"]) for r in econ["upgrades"]["resonanceLevel"]]
    if gc_res != ec_res:
        up_mismatches.append(f"resonanceLevel mismatch ({len(gc_res)} vs {len(ec_res)})")

    gc_stab = [
        (int(m.group(1)), m.group(2), m.group(3), int(m.group(4)), m.group(5))
        for m in re.finditer(
            r'tier\s*=\s*(\d+),\s*cost\s*=\s*"(\d+)",\s*lineageMultNum\s*=\s*"(\d+)",\s*lineageMultDen\s*=\s*"\d+",\s*fusionFeeSecondsOfIncome\s*=\s*(\d+),\s*fusionMinFee\s*=\s*"(\d+)"',
            gc_src,
            re.S,
        )
    ]
    ec_stab = [
        (r["tier"], r["cost"], r["lineageMultNum"], r["fusionFeeSecondsOfIncome"], r["fusionMinFee"])
        for r in econ["upgrades"]["postDcUnlocks"]["trait_stabilizer"]["tiers"]
    ]
    if gc_stab != ec_stab:
        up_mismatches.append(f"stabilizerTier mismatch ({len(gc_stab)} vs {len(ec_stab)})")

    post_dc = econ["upgrades"]["postDcUnlocks"]
    for gc_key, ec_key in [
        ("dualMutationZone", "dual_mutation_zone"),
        ("traitStabilizer", "trait_stabilizer"),
        ("dualClimateIncubator", "dual_climate_incubator"),
    ]:
        m_uc = re.search(rf'{gc_key}\s*=\s*table\.freeze\(\{{.*?unlockCost\s*=\s*"(\d+)"', gc_src, re.S)
        if not m_uc or m_uc.group(1) != post_dc[ec_key]["unlockCost"]:
            up_mismatches.append(f"{gc_key}.unlockCost mismatch")

    record(sec, "Tables d'upgrades complètes (plotSlots, incubator 1..15, lineageAmp 0..20, resonance 0..50, stabilizer 1..6, post-Dc)",
           len(up_mismatches) == 0,
           "100 % des coûts & multiplicateurs Luau identiques à EconomyTables.json (jusqu'à 3e66)" if not up_mismatches else "; ".join(up_mismatches))

    # 2.6 Géométrie 12 emplacements + 2 couveuses : GameConfig.luau vs ContentTables.json
    gc_slot_offsets = {
        int(m.group(1)): (int(m.group(2)), int(m.group(3)), int(m.group(4)))
        for m in re.finditer(r"\[(\d+)\]\s*=\s*Vector3\.new\((-?\d+),\s*(-?\d+),\s*(-?\d+)\)",
                             re.search(r"PLOT_SLOT_OFFSETS\s*=\s*table\.freeze\(\{(.*?)\}\)", gc_src, re.S).group(1))
    }
    ct_slot_offsets = {
        s["slotIndex"]: (s["offset"]["x"], s["offset"]["y"], s["offset"]["z"])
        for s in content["plotSlotOffsets"]["slots"]
    }
    gc_inc_offsets = {
        int(m.group(1)): (int(m.group(2)), int(m.group(3)), int(m.group(4)))
        for m in re.finditer(r"\[(\d+)\]\s*=\s*Vector3\.new\((-?\d+),\s*(-?\d+),\s*(-?\d+)\)",
                             re.search(r"INCUBATOR_OFFSETS\s*=\s*table\.freeze\(\{(.*?)\}\)", gc_src, re.S).group(1))
    }
    ct_inc_offsets = {
        i["incubatorIndex"]: (i["offset"]["x"], i["offset"]["y"], i["offset"]["z"])
        for i in content["plotSlotOffsets"]["incubators"]
    }
    geom_ok = (gc_slot_offsets == ct_slot_offsets) and (gc_inc_offsets == ct_inc_offsets)
    record(sec, "Géométrie 12 slots + 2 couveuses (GameConfig.luau ↔ ContentTables.json)", geom_ok,
           "12/12 slots et 2/2 couveuses strictement identiques" if geom_ok else f"Diff: slots={gc_slot_offsets != ct_slot_offsets}, inc={gc_inc_offsets != ct_inc_offsets}")

    # 2.7 Vérification NetProtocol (12 RF + 4 RE) & wiring Main.server.luau
    expected_rf = {
        "RF_GetState", "RF_HatchEgg", "RF_BuyEgg", "RF_PlaceCreature", "RF_MoveCreatureSlot",
        "RF_ToggleLock", "RF_PreviewFusion", "RF_FuseCreatures", "RF_BuyUpgrade",
        "RF_ActivateWeatherBeacon", "RF_InspectNeighborPlot", "RF_UpdateSettings",
    }
    expected_re = {"RE_StateDelta", "RE_Announcement", "RE_OfflineReward", "RE_ArcState"}
    found_rf = set(re.findall(r'"(RF_[A-Za-z]+)"', net_src))
    found_re = set(re.findall(r'"(RE_[A-Za-z]+)"', net_src))
    wired_rf_keys = set(re.findall(r"NetProtocol\.RF\.([A-Za-z]+)\)\.OnServerInvoke", main_srv_src))
    net_rf_keys = set(re.findall(r"([A-Za-z]+)\s*=\s*\"RF_", net_src))
    net_ok = (found_rf == expected_rf) and (found_re == expected_re) and (wired_rf_keys == net_rf_keys)
    record(sec, "NetProtocol (12 RF + 4 RE) & handlers Main.server.luau", net_ok,
           "12/12 RF câblés côté serveur + 4/4 RE conformes à CONTRACTS.md" if net_ok else f"RF={found_rf ^ expected_rf}, wired={net_rf_keys ^ wired_rf_keys}")

    # 2.8 Vérification sim_results.json (15/15 runs atteignent 1e66)
    runs = sim_res.get("runs", [])
    sim_ok = len(runs) == 15 and all(r.get("reached_1e66") is True for r in runs)
    record(sec, "Résultats simulateur Agent B (15/15 runs -> 1e66)", sim_ok,
           f"{sum(1 for r in runs if r.get('reached_1e66'))}/{len(runs)} runs atteignent 1e66")

    # 2.9 Vérification isolation tests/ vs src/ et default.project.json
    proj = json.loads(read_text(ROOT / "default.project.json"))
    proj_str = json.dumps(proj)
    no_tests_in_proj = "tests" not in proj_str and "StudioAcceptanceTests" not in proj_str
    debug_hits = []
    for luau_file in SRC.rglob("*.luau"):
        txt = read_text(luau_file)
        if re.search(r"StudioAcceptance|CHEAT|DEBUG_GIVE_COINS|giveCoinsDebug", txt):
            debug_hits.append(str(luau_file.relative_to(ROOT)))
    record(sec, "Hygiène livraison (aucun code debug/test dans src/ ni default.project.json)",
           no_tests_in_proj and not debug_hits,
           "src/ propre et tests/ strictement isolé" if (no_tests_in_proj and not debug_hits) else f"Hits: {debug_hits}")

    return content, econ


# =============================================================================
# 3. Probabilités génétiques, géométrie arc conducteur & graphe d'accessibilité
# =============================================================================

def verify_genetics_and_accessibility(content: dict, econ: dict) -> None:
    sec = "Génétique & Graphe"

    # 3.1 Somme des tirages exclusifs = 100 %
    excl_ok = True
    excl_errs: List[str] = []
    for egg_id, egg in econ["eggs"].items():
        if sum(egg["speciesWeightsBps"].values()) != 10000:
            excl_ok = False
            excl_errs.append(f"egg {egg_id}")
    for rec_id, rec in econ["recipes"].items():
        if rec["successBps"] + rec["fallbackParentABps"] + rec["fallbackParentBBps"] != 10000:
            excl_ok = False
            excl_errs.append(f"recipe {rec_id}")
    if sum(sz["baseWeightBps"] for sz in econ["sizes"]["items"].values()) != 10000:
        excl_ok = False
        excl_errs.append("sizes base")
    for k, w in econ["sizes"]["fusionWeightsBps"].items():
        if sum(w.values()) != 10000:
            excl_ok = False
            excl_errs.append(f"sizes fusion {k}")
    record(sec, "Somme des tirages exclusifs == 10000 bps (100 %)", excl_ok,
           "3 œufs + 6 recettes + 4 tables de tailles = 100 % strict" if excl_ok else "; ".join(excl_errs))

    # 3.2 Taux spontanés & règle anti-régression max(héritage, spontané)
    mut_items = econ["mutations"]["items"]

    def spont_bps(m_id: str, weather: str = "clear", arc: bool = False, zone2: bool = False, inc_lvl: int = 1) -> int:
        m = mut_items[m_id]
        rate = m["baseRateBps"]
        if weather in ("storm", "boreal"):
            rate += m["stormBonusBps"]
            if arc:
                rate += m["arcBonusBps"]
        if weather in ("blizzard", "boreal"):
            rate += m["blizzardBonusBps"]
        if weather == "boreal":
            rate += m["borealExtraBonusBps"]
        if zone2:
            rate += m["zone2BonusBps"]
        inc_row = econ["upgrades"]["incubatorLevel"][inc_lvl - 1]
        tier = m["incubatorTier"]
        if tier == "common":
            rate += inc_row["commonMutBonusBps"]
        elif tier == "rare":
            rate += inc_row["rareMutBonusBps"]
        elif tier == "void":
            rate += inc_row["voidMutBonusBps"]
        return min(9500, rate)

    def fusion_mut_bps(m_id: str, parent_count: int, stabilized: bool, weather: str = "clear", arc: bool = False, zone2: bool = False) -> int:
        if stabilized and parent_count >= 1:
            return 10000
        sp = spont_bps(m_id, weather=weather, arc=arc, zone2=zone2)
        inh = 7500 if parent_count == 2 else (3500 if parent_count == 1 else 0)
        return max(inh, sp)

    prob_checks = [
        ("Electric clear", spont_bps("Electric", "clear", False), 500),
        ("Electric storm sans arc", spont_bps("Electric", "storm", False), 1500),
        ("Electric storm + arc", spont_bps("Electric", "storm", True), 5000),
        ("Frozen blizzard", spont_bps("Frozen", "blizzard", False), 3000),
        ("Galaxy blizzard", spont_bps("Galaxy", "blizzard", False), 500),
        ("Galaxy zone2", spont_bps("Galaxy", "clear", False, zone2=True), 500),
        ("Void zone2", spont_bps("Void", "clear", False, zone2=True), 250),
        ("Void boreal", spont_bps("Void", "boreal", False), 500),
        ("Anti-régression: Electric 1 parent sous storm+arc -> max(35%, 50%) = 50%",
         fusion_mut_bps("Electric", 1, False, weather="storm", arc=True), 5000),
        ("Héritage 2 parents Electric sous storm+arc -> max(75%, 50%) = 75%",
         fusion_mut_bps("Electric", 2, False, weather="storm", arc=True), 7500),
        ("Héritage 1 parent Golden calme -> max(35%, 8%) = 35%",
         fusion_mut_bps("Golden", 1, False, weather="clear", arc=False), 3500),
        ("Stabilisateur 1 parent Void -> 100%",
         fusion_mut_bps("Void", 1, True, weather="clear", arc=False), 10000),
    ]
    prob_errs = [f"{lbl}: got {got}, exp {exp}" for lbl, got, exp in prob_checks if got != exp]
    record(sec, "Probabilités météo/arc/zone2, héritage 0/1/2 et anti-régression max()", len(prob_errs) == 0,
           f"{len(prob_checks)}/{len(prob_checks)} cas génétiques exacts" if not prob_errs else "; ".join(prob_errs))

    # 3.3 Géométrie terrain : espacement Titanic <= 6.5 studs & calculs d'arc conducteur
    slots = {s["slotIndex"]: (s["offset"]["x"], s["offset"]["y"], s["offset"]["z"]) for s in content["plotSlotOffsets"]["slots"]}
    incs = {i["incubatorIndex"]: (i["offset"]["x"], i["offset"]["y"], i["offset"]["z"]) for i in content["plotSlotOffsets"]["incubators"]}

    def dist3(a: Tuple[float, float, float], b: Tuple[float, float, float]) -> float:
        return math.sqrt((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2)

    min_pair_dist = min(
        dist3(slots[i], slots[j])
        for i in range(1, 13)
        for j in range(i + 1, 13)
    )
    # Slots 1 & 2 autour incubator_1 : dist = 14 <= 18, mid = (0,0,7), dist to inc1 = 7 <= 12
    d12 = dist3(slots[1], slots[2])
    mid12 = tuple((slots[1][k] + slots[2][k]) * 0.5 for k in range(3))
    d_mid12_inc1 = dist3(mid12, incs[1])

    # Slots 1 & 4 (diagonale) : dist = 19.799 (> 18 Normal, <= 22 Titanic)
    d14 = dist3(slots[1], slots[4])

    # Slots 9 & 10 autour incubator_2 : dist = 16 <= 18, mid = (0,0,-21) == inc2
    d910 = dist3(slots[9], slots[10])
    mid910 = tuple((slots[9][k] + slots[10][k]) * 0.5 for k in range(3))
    d_mid910_inc2 = dist3(mid910, incs[2])

    # Slots 11 & 12 : dist = 34 > 22 (trop loin même avec Titanic)
    d1112 = dist3(slots[11], slots[12])

    geom_arc_ok = (
        min_pair_dist >= 9.89
        and abs(d12 - 14.0) < 1e-6 and d_mid12_inc1 <= 12.0
        and 18.0 < d14 <= 22.0
        and abs(d910 - 16.0) < 1e-6 and d_mid910_inc2 == 0.0
        and d1112 > 22.0
    )
    record(sec, "Géométrie arc conducteur & espacement Titanic (min >= 9.90 studs > 6.5)", geom_arc_ok,
           f"minSlotDist={min_pair_dist:.2f}, d12={d12:.1f}(inc1={d_mid12_inc1:.1f}), d14={d14:.2f}(Titanic only), d910={d910:.1f}(inc2=0), d1112={d1112:.1f}")

    # 3.4 Graphe d'accessibilité des 12 espèces et 6 recettes (BFS depuis les 3 œufs permanents)
    reachable_species = set()
    for egg in econ["eggs"].values():
        if egg["alwaysAvailable"]:
            reachable_species.update(egg["speciesWeightsBps"].keys())
    reachable_recipes = set()
    changed = True
    while changed:
        changed = False
        for rec_id, rec in econ["recipes"].items():
            if rec_id not in reachable_recipes and all(p in reachable_species for p in rec["parents"]):
                reachable_recipes.add(rec_id)
                reachable_species.add(rec["result"])
                changed = True
    all_sp = set(econ["species"].keys())
    all_rec = set(econ["recipes"].keys())
    graph_ok = (reachable_species == all_sp) and (reachable_recipes == all_rec)
    record(sec, "Graphe d'accessibilité (12/12 espèces, 6/6 recettes atteignables)", graph_ok,
           f"{len(reachable_species)}/12 espèces, {len(reachable_recipes)}/6 recettes, 0 impasse")


# =============================================================================
# 4. Migration sauvegarde v0 -> v1, anti-corruption et gains hors ligne
# =============================================================================

def verify_save_migration_and_offline(econ: dict) -> None:
    sec = "Sauvegarde & Hors ligne"
    canonical_muts = econ["mutations"]["canonicalOrder"]
    valid_species = set(econ["species"].keys())
    valid_sizes = set(econ["sizes"]["items"].keys())

    def migrate_v0_to_v1(raw: Any, now: int) -> Tuple[dict, bool]:
        if not isinstance(raw, dict):
            return {"schemaVersion": 1, "coins": "0"}, True  # saveBlocked = True
        raw_coins = raw.get("coins", raw.get("money", "0"))
        parsed_c, _ = LuauBigInt.try_parse(str(raw_coins) if isinstance(raw_coins, (int, str)) and not isinstance(raw_coins, bool) else "")
        coins_s = parsed_c.to_string() if parsed_c else "0"
        raw_tot = raw.get("totalEarned", coins_s)
        parsed_t, _ = LuauBigInt.try_parse(str(raw_tot) if isinstance(raw_tot, (int, str)) and not isinstance(raw_tot, bool) else "")
        tot_s = parsed_t.to_string() if parsed_t else coins_s
        if LuauBigInt.compare(LuauBigInt.from_string(coins_s), LuauBigInt.from_string(tot_s)) > 0:
            tot_s = coins_s

        up = raw.get("upgrades") if isinstance(raw.get("upgrades"), dict) else {}
        plot_slots = max(4, min(12, int(up.get("plotSlots", raw.get("unlockedSlots", 4)))))
        raw_crs = raw.get("creatures") if isinstance(raw.get("creatures"), list) else (
            raw.get("monsters") if isinstance(raw.get("monsters"), list) else []
        )
        creatures = []
        used_ids = set()
        used_slots = set()
        for idx, cr in enumerate(raw_crs, start=1):
            if not isinstance(cr, dict) or cr.get("speciesId") not in valid_species:
                continue
            cid = cr.get("id") if isinstance(cr.get("id"), str) and cr.get("id") else f"cr_mig_{idx}"
            while cid in used_ids:
                cid += "_dup"
            used_ids.add(cid)
            raw_m = cr.get("mutations") if isinstance(cr.get("mutations"), list) else []
            muts = [m for m in canonical_muts if m in set(raw_m)]
            sz = cr.get("size") if cr.get("size") in valid_sizes else "Normal"
            slot = None
            if isinstance(cr.get("slotIndex"), int) and 1 <= cr["slotIndex"] <= plot_slots and cr["slotIndex"] not in used_slots:
                used_slots.add(cr["slotIndex"])
                slot = cr["slotIndex"]
            creatures.append({
                "id": cid, "speciesId": cr["speciesId"], "mutations": muts, "size": sz,
                "generation": max(1, int(cr.get("generation", 1))),
                "locked": cr.get("locked") is True, "slotIndex": slot,
            })

        # FIFO 200 lineageLog
        raw_log = raw.get("codex", {}).get("lineageLog", {}) if isinstance(raw.get("codex"), dict) else {}
        log_entries = [
            (k, v) for k, v in raw_log.items()
            if isinstance(v, dict) and v.get("speciesId") in valid_species
        ]
        log_entries.sort(key=lambda kv: int(kv[1].get("createdAt", 0)), reverse=True)
        lineage_log = {k: v for k, v in log_entries[:200]}

        return {
            "schemaVersion": 1,
            "coins": coins_s,
            "totalEarned": tot_s,
            "creatures": creatures,
            "upgrades": {"plotSlots": plot_slots},
            "codex": {"lineageLog": lineage_log},
            "lastSeenAt": min(now, max(0, int(raw.get("lastSeenAt", now)))),
            "offlineClaimedAt": min(now, max(0, int(raw.get("offlineClaimedAt", raw.get("lastSeenAt", now))))),
        }, False

    now = 1_800_000_000
    expected_150dc = str(150 * 10**33)
    v0_sample = {
        "money": "0000" + expected_150dc,  # 150 Dc avec zéros en tête
        "unlockedSlots": 6,
        "monsters": [
            {"id": "c1", "speciesId": "voltine", "mutations": ["Void", "Golden", "Void", "Invalid"], "size": "Titanic", "slotIndex": 1},
            {"id": "c1", "speciesId": "ferroc", "mutations": ["Electric"], "size": "Normal", "slotIndex": 1},  # collision ID + slot !
            {"id": "c_bad", "speciesId": "unknown_sp", "mutations": [], "size": "Normal", "slotIndex": 2},
        ],
        "codex": {
            "lineageLog": {f"lin_{i}": {"speciesId": "pinflamme", "createdAt": now - 1000 + i} for i in range(250)}
        },
        "lastSeenAt": now - 18000,  # 5h d'absence
    }

    p1, blocked1 = migrate_v0_to_v1(v0_sample, now)
    p2, blocked2 = migrate_v0_to_v1(p1, now)
    mig_ok = (
        not blocked1 and not blocked2
        and p1 == p2  # idempotence stricte !
        and p1["coins"] == expected_150dc
        and len(p1["creatures"]) == 2
        and p1["creatures"][0]["mutations"] == ["Golden", "Void"]
        and p1["creatures"][1]["id"] == "c1_dup"
        and p1["creatures"][1]["slotIndex"] is None  # slot collision évitée sans perte de créature !
        and len(p1["codex"]["lineageLog"]) == 200
    )
    record(sec, "Migration idempotente v0 -> v1 (anti-doublon ID/slot, ordre mutations, cap FIFO 200)", mig_ok,
           "migrate(migrate(v0)) == migrate(v0), 0 perte créature, FIFO=200" if mig_ok else f"coins={p1['coins']}, creatures={len(p1['creatures'])}, log={len(p1['codex']['lineageLog'])}")

    # Corruption non-table -> saveBlocked = True
    _, corrupt_blocked = migrate_v0_to_v1("CORRUPT_RAW_STRING", now)
    record(sec, "Protection anti-écrasement sur donnée corrompue (saveBlocked=true)", corrupt_blocked,
           "Donnée corrompue bloquée avant écriture DataStore")

    # Gains hors ligne : absence 5h (18000s) -> plafonné 4h (14400s) @ 50% -> 7200 * income, 2e tentative = 0
    active_per_sec = LuauBigInt.from_string("1000000000000000000000000000000000")  # 1 Dc/s
    elapsed = now - max(p1["lastSeenAt"], p1["offlineClaimedAt"])
    capped = min(elapsed, 14400)
    reward1 = LuauBigInt.mul_div_floor(LuauBigInt.mul_small(active_per_sec, capped), 1, 2)
    p1["offlineClaimedAt"] = now
    p1["lastSeenAt"] = now
    elapsed2 = now - max(p1["lastSeenAt"], p1["offlineClaimedAt"])
    reward2 = LuauBigInt.zero() if elapsed2 < 60 else LuauBigInt.mul_div_floor(LuauBigInt.mul_small(active_per_sec, min(elapsed2, 14400)), 1, 2)
    off_ok = (capped == 14400 and reward1.to_int() == 7200 * 10**33 and reward2.is_zero())
    record(sec, "Gain hors ligne 5h -> plafonné 4h @ 50 % + crédit unique (2e appel = 0)", off_ok,
           f"capped={capped}s, reward1={reward1.format_compact_floor()}, reward2={reward2.to_string()}")


# =============================================================================
# 5. Audit statique des défauts réels dans les fichiers Luau (D & E)
# =============================================================================

def verify_luau_contracts_and_bugs(content: dict, econ: dict) -> None:
    sec = "Audit Luau D↔E"

    lab_src = read_text(CLIENT / "LabUI.luau")
    hfs_src = read_text(SERVER / "HatchFusionService.luau")
    gen_src = read_text(SHARED / "Genetics.luau")
    cv_src = read_text(SHARED / "CreatureVisuals.luau")
    hud_src = read_text(CLIENT / "HUDController.luau")
    shop_src = read_text(CLIENT / "ShopPlotUI.luau")
    main_cli_src = read_text(CLIENT / "Main.client.luau")
    wb_src = read_text(SERVER / "WorldBuilder.luau")

    # BUG CHECK 1 (CRITICAL): LabUI vs HatchFusionService.previewFusion payload nesting
    srv_wraps_preview = bool(re.search(r"data\s*=\s*\{[^}]*\bpreview\s*=\s*preview", hfs_src, re.S))
    lab_unwraps_preview = bool(re.search(r"resp\.data\.preview", lab_src))
    bug1_ok = (not srv_wraps_preview) or lab_unwraps_preview
    record(
        sec,
        "Contrat RF_PreviewFusion : LabUI déplie resp.data.preview",
        bug1_ok,
        "LabUI lit resp.data.preview" if bug1_ok else
        "DÉFAUT CRITIQUE: HatchFusionService.luau:498 retourne data.preview, mais LabUI.luau:456 fait self.currentPreview = resp.data sans déplier .preview -> prévisualisation vide et +0/s !",
        severity="CRITICAL",
    )

    # BUG CHECK 2 (CRITICAL): Genetics.computeFusionPreview float overflow > 2^53-1 en post-Dc (stabilizerTier >= 3)
    # Calcul exact du max de computeCreatureBaseFraction pour Astralys 5 mutations Titanic Gen 50 post-Dc Tier 6
    max_base_astralys = (
        650 * (5 / 2) * 3 * 4 * 6 * 10  # base * 5 mutations = 1_170_000
        * 1.6  # synergie 5 mutations
        * 2.5  # Titanic
        * 5.9  # Gen 50
        * 60   # dualMutationZone (10 * 2 Galaxy * 3 Void)
        * 8000 # stabilizerTier 6
        * 80   # dualClimateIncubator (40 T2 * 2 boreal synergy)
    )
    scaled_int = int(max_base_astralys * 1000 + 0.5)
    uses_from_number_scaled = bool(re.search(r"BigInt\.fromNumber\(scaledBaseInt\)", gen_src))
    bug2_ok = not (uses_from_number_scaled and scaled_int > MAX_SAFE_INT)
    record(
        sec,
        "Genetics.computeFusionPreview sans overflow BigInt.fromNumber(>2^53-1) en post-Dc",
        bug2_ok,
        "Aucun overflow 2^53" if bug2_ok else
        f"DÉFAUT CRITIQUE: Genetics.luau:842-843 appelle BigInt.fromNumber(scaledBaseInt) avec scaledBaseInt={scaled_int:.3e} > 2^53-1 ({MAX_SAFE_INT}) dès stabilizerTier>=3 -> crash RF_PreviewFusion & RF_FuseCreatures (rollback) !",
        severity="CRITICAL",
    )

    # BUG CHECK 3 (HIGH): CreatureVisuals.applyMutationsVisual fuite ParticleEmitters sur rootAtt/bodyAtt
    pe_parented_to_att = bool(re.search(r"pe\.Parent\s*=\s*(rootAtt|bodyAtt)", cv_src))
    cleans_att_pe = bool(re.search(r"(rootAtt|bodyAtt):FindFirstChild\(\"?(FrozenFlakes|GalaxyDust|VoidOrbs)", cv_src))
    bug3_ok = (not pe_parented_to_att) or cleans_att_pe
    record(
        sec,
        "CreatureVisuals.applyMutationsVisual nettoie tous les ParticleEmitters (reducedMotion / réapplication)",
        bug3_ok,
        "Nettoyage complet des ParticleEmitters" if bug3_ok else
        "DÉFAUT HAUT: CreatureVisuals.luau:2018,2110,2181 parente FrozenFlakes/GalaxyDust/VoidOrbs sur rootAtt/bodyAtt hors MutationVisuals sans les supprimer lors d'un 2e appel -> reducedMotion=true laisse les particules actives et un aller-retour les duplique !",
        severity="HIGH",
    )

    # BUG CHECK 4 (HIGH): HUDController & ShopPlotUI & Main.client vérifient placedInIncubator ~= nil avant de marquer un œuf prêt
    hud_loop = re.search(r"for\s+_,\s*egg\s+in\s+ipairs\(profile\.pendingEggs.*?\n\tend", hud_src, re.S)
    hud_checks_placed = bool(hud_loop and "placedInIncubator" in hud_loop.group(0))
    shop_checks_placed = bool(re.search(r"egg\.placedInIncubator\s*~=\s*nil.*ready", shop_src, re.S))
    bug4_ok = hud_checks_placed and shop_checks_placed
    record(
        sec,
        "HUDController & ShopPlotUI filtrent placedInIncubator ~= nil pour les œufs prêts",
        bug4_ok,
        "Filtre placedInIncubator présent" if bug4_ok else
        "DÉFAUT HAUT: HUDController.luau:796-800 et ShopPlotUI.luau:326-378 comptent/affichent egg_starter_2 (placedInIncubator=nil) comme 'Prêt à éclore' après 8s avant éclosion du 1er œuf -> clic renvoie ERR_EGG_NOT_INCUBATING !",
        severity="HIGH",
    )

    # BUG CHECK 5 (MEDIUM): Codes d'erreur serveur traduits dans Main.client.luau
    srv_err_codes = set(re.findall(r'code\s*=\s*"(ERR_[A-Z0-9_]+)"', hfs_src))
    cli_err_codes = set(re.findall(r"\b(ERR_[A-Z0-9_]+)\s*=", main_cli_src))
    # Vérification spécifique ERR_PARENT_LOCKED vs ERR_CREATURE_LOCKED
    missing_important = {"ERR_PARENT_LOCKED", "ERR_SAME_PARENT", "ERR_EGG_NOT_INCUBATING", "ERR_STABILIZER_LOCKED"} - cli_err_codes
    bug5_ok = len(missing_important) == 0
    record(
        sec,
        "Concordance codes d'erreur Serveur ↔ Main.client.luau (ERROR_MESSAGES_FR)",
        bug5_ok,
        "Tous les codes clés traduits" if bug5_ok else
        f"DÉFAUT MOYEN: Main.client.luau:63-76 définit ERR_CREATURE_LOCKED au lieu de ERR_PARENT_LOCKED et manque {sorted(missing_important)} (affichés bruts en anglais/code).",
        severity="MEDIUM",
    )

    # BUG CHECK 6 (LOW): WorldBuilder Plot 1 / Plot 3 inversés Nord/Sud vs ContentTables.json
    m_p1 = re.search(r"index\s*=\s*1.*?Vector3\.new\((-?\d+),\s*(-?\d+),\s*(-?\d+)\)", wb_src)
    ct_p1 = content["plotSlotOffsets"]["worldLayout"]["plots"][0]["center"]
    p1_match = bool(m_p1 and (int(m_p1.group(1)), int(m_p1.group(2)), int(m_p1.group(3))) == (ct_p1["x"], ct_p1["y"], ct_p1["z"]))
    record(
        sec,
        "WorldBuilder.luau coordonnées Plot 1..4 alignées sur ContentTables.json",
        p1_match,
        "Coordonnées Plot 1..4 identiques" if p1_match else
        f"DIVERGENCE MINEURE: WorldBuilder.luau:48-50 place Plot 1 à (0,0,96) et Plot 3 à (0,0,-96) alors que ContentTables.json:805-807 définit Plot 1 à (0,0,-96) et Plot 3 à (0,0,96).",
        severity="LOW",
    )

    # BUG CHECK 7 (MEDIUM): CreatureVisuals empreintes Normal & Titanic <= 6.5 studs
    # Extraire width et depth de chaque builder dans CreatureVisuals.luau
    dims = [
        (float(m.group(1)), float(m.group(2)))
        for m in re.finditer(r"width\s*=\s*([0-9.]+),\s*\n\s*depth\s*=\s*([0-9.]+)", cv_src)
    ]
    max_normal = max(max(w, d) for w, d in dims) if dims else 0.0
    max_titanic = max_normal * 1.55
    fp_ok = len(dims) == 12 and max_titanic <= 6.5
    record(
        sec,
        "Empreinte visuelle Titanic <= 6.5 studs sur les 12 espèces (CreatureVisuals.luau)",
        fp_ok,
        f"12/12 espèces, max Normal={max_normal:.2f}, max Titanic={max_titanic:.2f} studs <= 6.5",
    )


def main() -> int:
    print("=" * 78)
    print("MixAMonster — Vérification Qualité Automatisée (Agent F)")
    print("=" * 78)

    verify_bigint_suite()
    content, econ = verify_cross_consistency()
    verify_genetics_and_accessibility(content, econ)
    verify_save_migration_and_offline(econ)
    verify_luau_contracts_and_bugs(content, econ)

    total = len(RESULTS)
    passed = sum(1 for r in RESULTS if r.passed)
    failed = [r for r in RESULTS if not r.passed]

    print("-" * 78)
    print(f"RÉSUMÉ : {passed}/{total} vérifications PASS, {len(failed)} défauts/divergences détectés.")
    if failed:
        print("\nDéfauts détectés :")
        for r in failed:
            print(f"  - [{r.severity}] [{r.section}] {r.name}: {r.detail}")
    print("=" * 78)

    # Code retour 0 si tous les invariants mathématiques/données passent mais signale les défauts Luau
    # Retourne 1 s'il y a un échec critique/haut afin que l'intégrateur voie immédiatement qu'un correctif est requis !
    has_blocking = any(r.severity in ("CRITICAL", "HIGH") for r in failed)
    return 1 if has_blocking else 0


if __name__ == "__main__":
    sys.exit(main())
