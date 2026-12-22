--!strict
-- BigInt.luau
-- Entier arbitraire non signe exact en base 10_000_000 (10^7), little-endian.
-- Conforme a docs/CONTRACTS.md §2 et §7.2.

export type BigInt = {
	limbs: { number },
}

export type SuffixEntry = {
	power: number,
	suffix: string,
	nameFr: string,
}

local BASE = 10_000_000 -- 10^7 ; (BASE - 1)^2 < 10^14 << 2^53 (exact en IEEE-754 double)
local LIMB_DIGITS = 7
local MAX_SAFE_INT = 9_007_199_254_740_991 -- 2^53 - 1
local SAFE_SINGLE_PASS_MAX = 800_000_000 -- 8e8 * 10^7 = 8e15 < 2^53

local BigIntModule = {}

BigIntModule.BASE = BASE

BigIntModule.SUFFIX_TABLE = table.freeze({
	table.freeze({ power = 3, suffix = "K", nameFr = "Millier" }),
	table.freeze({ power = 6, suffix = "M", nameFr = "Million" }),
	table.freeze({ power = 9, suffix = "B", nameFr = "Milliard" }),
	table.freeze({ power = 12, suffix = "T", nameFr = "Billion" }),
	table.freeze({ power = 15, suffix = "Qa", nameFr = "Quadrillion" }),
	table.freeze({ power = 18, suffix = "Qi", nameFr = "Quintillion" }),
	table.freeze({ power = 21, suffix = "Sx", nameFr = "Sextillion" }),
	table.freeze({ power = 24, suffix = "Sp", nameFr = "Septillion" }),
	table.freeze({ power = 27, suffix = "Oc", nameFr = "Octillion" }),
	table.freeze({ power = 30, suffix = "No", nameFr = "Nonillion" }),
	table.freeze({ power = 33, suffix = "Dc", nameFr = "Décillion" }),
	table.freeze({ power = 36, suffix = "Ud", nameFr = "Undécillion" }),
	table.freeze({ power = 39, suffix = "Dd", nameFr = "Duodécillion" }),
	table.freeze({ power = 42, suffix = "Td", nameFr = "Trédécillion" }),
	table.freeze({ power = 45, suffix = "Qad", nameFr = "Quattuordécillion" }),
	table.freeze({ power = 48, suffix = "Qid", nameFr = "Quindécillion" }),
	table.freeze({ power = 51, suffix = "Sxd", nameFr = "Sexdécillion" }),
	table.freeze({ power = 54, suffix = "Spd", nameFr = "Septendécillion" }),
	table.freeze({ power = 57, suffix = "Ocd", nameFr = "Octodécillion" }),
	table.freeze({ power = 60, suffix = "Nod", nameFr = "Novemdécillion" }),
	table.freeze({ power = 63, suffix = "Vg", nameFr = "Vigintillion" }),
}) :: { SuffixEntry }

local SUFFIX_BY_POWER: { [number]: string } = {}
for _, entry in ipairs(BigIntModule.SUFFIX_TABLE) do
	SUFFIX_BY_POWER[entry.power] = entry.suffix
end

local function makeNormalized(limbs: { number }): BigInt
	local n = #limbs
	while n > 1 and limbs[n] == 0 do
		limbs[n] = nil
		n -= 1
	end
	if n == 0 then
		limbs[1] = 0
	end
	return { limbs = limbs }
end

local function isValidBigInt(v: any): boolean
	if typeof(v) ~= "table" then
		return false
	end
	local limbs = (v :: any).limbs
	if typeof(limbs) ~= "table" or #limbs < 1 then
		return false
	end
	return true
end

local function assertBigInt(v: any, argName: string): BigInt
	if not isValidBigInt(v) then
		error("BigInt: argument invalide '" .. argName .. "'")
	end
	return v :: BigInt
end

local function isFiniteNonNegInt(n: any): boolean
	if typeof(n) ~= "number" then
		return false
	end
	if n ~= n or n == math.huge or n == -math.huge then
		return false
	end
	if n < 0 or n > MAX_SAFE_INT then
		return false
	end
	return math.floor(n) == n
end

function BigIntModule.zero(): BigInt
	return { limbs = { 0 } }
end

function BigIntModule.tryParse(s: any): (BigInt?, string?)
	if typeof(s) ~= "string" then
		return nil, "NOT_A_STRING"
	end
	local len = #s
	if len == 0 then
		return nil, "EMPTY_STRING"
	end
	if not string.match(s, "^[0-9]+$") then
		return nil, "INVALID_CHARACTERS"
	end
	-- Supprimer les zeros en tete tout en gardant un unique "0"
	local firstNonZero = string.find(s, "[1-9]")
	if not firstNonZero then
		return BigIntModule.zero(), nil
	end
	local clean = if firstNonZero > 1 then string.sub(s, firstNonZero) else s
	local limbs: { number } = {}
	local idx = #clean
	local outIdx = 1
	while idx > 0 do
		local startIdx = idx - LIMB_DIGITS + 1
		if startIdx < 1 then
			startIdx = 1
		end
		local chunk = string.sub(clean, startIdx, idx)
		local val = tonumber(chunk)
		if not val then
			return nil, "PARSE_ERROR"
		end
		limbs[outIdx] = val
		outIdx += 1
		idx = startIdx - 1
	end
	return makeNormalized(limbs), nil
end

function BigIntModule.fromString(s: string): BigInt
	local parsed, err = BigIntModule.tryParse(s)
	if not parsed then
		error("BigInt.fromString: entree invalide (" .. tostring(err) .. "): " .. tostring(s))
	end
	return parsed
end

function BigIntModule.fromNumber(n: number): BigInt
	if not isFiniteNonNegInt(n) then
		error("BigInt.fromNumber: entier non negatif fini <= 2^53-1 requis, recu: " .. tostring(n))
	end
	if n == 0 then
		return BigIntModule.zero()
	end
	local limbs: { number } = {}
	local rem = n
	local idx = 1
	while rem > 0 do
		local limb = rem % BASE
		limbs[idx] = limb
		rem = (rem - limb) / BASE
		idx += 1
	end
	return makeNormalized(limbs)
end

function BigIntModule.toString(a: BigInt): string
	local v = assertBigInt(a, "a")
	local limbs = v.limbs
	local n = #limbs
	if n == 1 and limbs[1] == 0 then
		return "0"
	end
	local parts = table.create(n)
	parts[1] = tostring(limbs[n])
	local outIdx = 2
	for i = n - 1, 1, -1 do
		parts[outIdx] = string.format("%07d", limbs[i])
		outIdx += 1
	end
	return table.concat(parts)
end

function BigIntModule.compare(a: BigInt, b: BigInt): number
	local va = assertBigInt(a, "a")
	local vb = assertBigInt(b, "b")
	local la = va.limbs
	local lb = vb.limbs
	local na = #la
	local nb = #lb
	if na ~= nb then
		return if na > nb then 1 else -1
	end
	for i = na, 1, -1 do
		local da = la[i]
		local db = lb[i]
		if da ~= db then
			return if da > db then 1 else -1
		end
	end
	return 0
end

function BigIntModule.gte(a: BigInt, b: BigInt): boolean
	return BigIntModule.compare(a, b) >= 0
end

function BigIntModule.gt(a: BigInt, b: BigInt): boolean
	return BigIntModule.compare(a, b) > 0
end

function BigIntModule.lt(a: BigInt, b: BigInt): boolean
	return BigIntModule.compare(a, b) < 0
end

function BigIntModule.eq(a: BigInt, b: BigInt): boolean
	return BigIntModule.compare(a, b) == 0
end

function BigIntModule.isZero(a: BigInt): boolean
	local va = assertBigInt(a, "a")
	return #va.limbs == 1 and va.limbs[1] == 0
end

function BigIntModule.add(a: BigInt, b: BigInt): BigInt
	local va = assertBigInt(a, "a")
	local vb = assertBigInt(b, "b")
	local la = va.limbs
	local lb = vb.limbs
	local na = #la
	local nb = #lb
	local maxLen = if na >= nb then na else nb
	local out = table.create(maxLen + 1)
	local carry = 0
	for i = 1, maxLen do
		local sum = (la[i] or 0) + (lb[i] or 0) + carry
		if sum >= BASE then
			out[i] = sum - BASE
			carry = 1
		else
			out[i] = sum
			carry = 0
		end
	end
	if carry > 0 then
		out[maxLen + 1] = carry
	end
	return makeNormalized(out)
end

function BigIntModule.sub(a: BigInt, b: BigInt): BigInt
	local va = assertBigInt(a, "a")
	local vb = assertBigInt(b, "b")
	if BigIntModule.compare(va, vb) < 0 then
		error("BigInt.sub: soustraction negative interdite")
	end
	local la = va.limbs
	local lb = vb.limbs
	local na = #la
	local out = table.create(na)
	local borrow = 0
	for i = 1, na do
		local diff = la[i] - (lb[i] or 0) - borrow
		if diff < 0 then
			out[i] = diff + BASE
			borrow = 1
		else
			out[i] = diff
			borrow = 0
		end
	end
	return makeNormalized(out)
end

function BigIntModule.mul(a: BigInt, b: BigInt): BigInt
	local va = assertBigInt(a, "a")
	local vb = assertBigInt(b, "b")
	if BigIntModule.isZero(va) or BigIntModule.isZero(vb) then
		return BigIntModule.zero()
	end
	local la = va.limbs
	local lb = vb.limbs
	local na = #la
	local nb = #lb
	local outLen = na + nb
	local out = table.create(outLen, 0)
	for i = 1, na do
		local ai = la[i]
		if ai ~= 0 then
			local carry = 0
			for j = 1, nb do
				local k = i + j - 1
				local prod = out[k] + ai * lb[j] + carry
				carry = math.floor(prod / BASE)
				out[k] = prod - carry * BASE
			end
			if carry > 0 then
				local k = i + nb
				local s = out[k] + carry
				out[k] = s % BASE
				local c2 = math.floor(s / BASE)
				while c2 > 0 do
					k += 1
					local nextSum = (out[k] or 0) + c2
					out[k] = nextSum % BASE
					c2 = math.floor(nextSum / BASE)
				end
			end
		end
	end
	return makeNormalized(out)
end

function BigIntModule.mulSmall(a: BigInt, n: number): BigInt
	local va = assertBigInt(a, "a")
	if not isFiniteNonNegInt(n) then
		error("BigInt.mulSmall: multiplicateur entier non negatif fini requis, recu: " .. tostring(n))
	end
	if n == 0 or BigIntModule.isZero(va) then
		return BigIntModule.zero()
	end
	if n == 1 then
		local copyLimbs = table.clone(va.limbs)
		return { limbs = copyLimbs }
	end
	if n > SAFE_SINGLE_PASS_MAX then
		return BigIntModule.mul(va, BigIntModule.fromNumber(n))
	end
	local la = va.limbs
	local len = #la
	local out = table.create(len + 2)
	local carry = 0
	for i = 1, len do
		local prod = la[i] * n + carry
		carry = math.floor(prod / BASE)
		out[i] = prod - carry * BASE
	end
	local outIdx = len + 1
	while carry > 0 do
		out[outIdx] = carry % BASE
		carry = math.floor(carry / BASE)
		outIdx += 1
	end
	return makeNormalized(out)
end

-- Division exacte BigInt / small (den <= SAFE_SINGLE_PASS_MAX) -> (quotient, remainder)
local function divModSinglePass(a: BigInt, den: number): (BigInt, number)
	local la = a.limbs
	local len = #la
	local qLimbs = table.create(len, 0)
	local rem = 0
	for i = len, 1, -1 do
		local cur = rem * BASE + la[i]
		local q = math.floor(cur / den)
		rem = cur - q * den
		qLimbs[i] = q
	end
	return makeNormalized(qLimbs), rem
end

-- Division exacte BigInt / BigInt par recherche binaire par chiffre en base BASE -> (quotient, remainder)
local function divModBig(a: BigInt, b: BigInt): (BigInt, BigInt)
	if BigIntModule.isZero(b) then
		error("BigInt: division par zero")
	end
	local cmp = BigIntModule.compare(a, b)
	if cmp < 0 then
		return BigIntModule.zero(), { limbs = table.clone(a.limbs) }
	elseif cmp == 0 then
		return { limbs = { 1 } }, BigIntModule.zero()
	end

	local la = a.limbs
	local len = #la
	local qLimbs = table.create(len, 0)
	local rem = BigIntModule.zero()

	for i = len, 1, -1 do
		-- rem = rem * BASE + la[i]
		if BigIntModule.isZero(rem) then
			rem = { limbs = { la[i] } }
		else
			local rLimbs = rem.limbs
			local rLen = #rLimbs
			local shifted = table.create(rLen + 1)
			shifted[1] = la[i]
			for j = 1, rLen do
				shifted[j + 1] = rLimbs[j]
			end
			rem = makeNormalized(shifted)
		end

		if BigIntModule.compare(rem, b) >= 0 then
			local low = 1
			local high = BASE - 1
			local best = 0
			while low <= high do
				local mid = math.floor((low + high) / 2)
				local prod = BigIntModule.mulSmall(b, mid)
				local c = BigIntModule.compare(prod, rem)
				if c <= 0 then
					best = mid
					low = mid + 1
				else
					high = mid - 1
				end
			end
			if best > 0 then
				qLimbs[i] = best
				rem = BigIntModule.sub(rem, BigIntModule.mulSmall(b, best))
			end
		end
	end

	return makeNormalized(qLimbs), rem
end

function BigIntModule.divMod(a: BigInt, b: BigInt): (BigInt, BigInt)
	local va = assertBigInt(a, "a")
	local vb = assertBigInt(b, "b")
	if #vb.limbs == 1 and vb.limbs[1] > 0 then
		local q, r = divModSinglePass(va, vb.limbs[1])
		return q, { limbs = { r } }
	end
	return divModBig(va, vb)
end

function BigIntModule.mulDivFloor(a: BigInt, num: number, den: number): BigInt
	local va = assertBigInt(a, "a")
	if not isFiniteNonNegInt(num) then
		error("BigInt.mulDivFloor: numerateur invalide: " .. tostring(num))
	end
	if not isFiniteNonNegInt(den) or den <= 0 then
		error("BigInt.mulDivFloor: denominateur entier > 0 requis: " .. tostring(den))
	end
	if num == 0 or BigIntModule.isZero(va) then
		return BigIntModule.zero()
	end
	if num == den then
		return { limbs = table.clone(va.limbs) }
	end
	local prod = BigIntModule.mulSmall(va, num)
	if den == 1 then
		return prod
	end
	if den <= SAFE_SINGLE_PASS_MAX then
		local q = divModSinglePass(prod, den)
		return q
	end
	local q = divModBig(prod, BigIntModule.fromNumber(den))
	return q
end

function BigIntModule.mulDivCeil(a: BigInt, num: number, den: number): BigInt
	local va = assertBigInt(a, "a")
	if not isFiniteNonNegInt(num) then
		error("BigInt.mulDivCeil: numerateur invalide: " .. tostring(num))
	end
	if not isFiniteNonNegInt(den) or den <= 0 then
		error("BigInt.mulDivCeil: denominateur entier > 0 requis: " .. tostring(den))
	end
	if num == 0 or BigIntModule.isZero(va) then
		return BigIntModule.zero()
	end
	if num == den then
		return { limbs = table.clone(va.limbs) }
	end
	local prod = BigIntModule.mulSmall(va, num)
	if den == 1 then
		return prod
	end
	if den <= SAFE_SINGLE_PASS_MAX then
		local q, r = divModSinglePass(prod, den)
		if r > 0 then
			return BigIntModule.add(q, { limbs = { 1 } })
		end
		return q
	end
	local q, rBig = divModBig(prod, BigIntModule.fromNumber(den))
	if not BigIntModule.isZero(rBig) then
		return BigIntModule.add(q, { limbs = { 1 } })
	end
	return q
end

local function formatMantissa3Sig(top3: number, rem: number): string
	if rem == 0 then
		local whole = math.floor(top3 / 100)
		local frac = top3 % 100
		if frac == 0 then
			return tostring(whole)
		end
		local fracStr = string.format("%02d", frac)
		if string.sub(fracStr, 2, 2) == "0" then
			fracStr = string.sub(fracStr, 1, 1)
		end
		return tostring(whole) .. "." .. fracStr
	elseif rem == 1 then
		local whole = math.floor(top3 / 10)
		local frac = top3 % 10
		if frac == 0 then
			return tostring(whole)
		end
		return tostring(whole) .. "." .. tostring(frac)
	else
		return tostring(top3)
	end
end

local function formatWithTop3AndExp(top3: number, exp: number): string
	if exp >= 66 then
		return formatMantissa3Sig(top3, 0) .. "e" .. tostring(exp)
	end
	local tierExp = math.floor(exp / 3) * 3
	local rem = exp - tierExp
	local suffix = SUFFIX_BY_POWER[tierExp]
	return formatMantissa3Sig(top3, rem) .. " " .. suffix
end

function BigIntModule.formatCompactFloor(a: BigInt): string
	local s = BigIntModule.toString(a)
	local d = #s
	if d <= 3 then
		return s
	end
	local exp = d - 1
	local top3 = tonumber(string.sub(s, 1, 3)) :: number
	return formatWithTop3AndExp(top3, exp)
end

function BigIntModule.formatCompactCeil(a: BigInt): string
	local s = BigIntModule.toString(a)
	local d = #s
	if d <= 3 then
		return s
	end
	local exp = d - 1
	local top3 = tonumber(string.sub(s, 1, 3)) :: number
	local hasRemainder = string.find(s, "[1-9]", 4) ~= nil
	if hasRemainder then
		top3 += 1
		if top3 == 1000 then
			top3 = 100
			exp += 1
		end
	end
	return formatWithTop3AndExp(top3, exp)
end

function BigIntModule.formatExact(a: BigInt): string
	local s = BigIntModule.toString(a)
	local d = #s
	if d <= 24 then
		local firstGroupLen = d % 3
		if firstGroupLen == 0 then
			firstGroupLen = 3
		end
		local parts: { string } = {}
		parts[1] = string.sub(s, 1, firstGroupLen)
		local outIdx = 2
		for i = firstGroupLen + 1, d, 3 do
			parts[outIdx] = string.sub(s, i, i + 2)
			outIdx += 1
		end
		return table.concat(parts, " ")
	end
	local lead = string.sub(s, 1, 1)
	local frac = string.sub(s, 2, 9)
	local tail = string.sub(s, d - 5, d)
	return string.format("%s.%se%d (…%s)", lead, frac, d - 1, tail)
end

return table.freeze(BigIntModule)
