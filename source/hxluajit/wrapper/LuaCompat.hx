package hxluajit.wrapper;

#if cpp
import hxluajit.Lua;
import hxluajit.LuaL;
import hxluajit.Types;

@:unreflective
class LuaCompat
{
	public static final CODE:String = 'unpack = unpack or table.unpack\n'
		+ 'table.unpack = table.unpack or unpack\n'
		+ 'table.pack = table.pack or function(...) return {n = select("#", ...), ...} end\n'
		+ 'math.tointeger = math.tointeger or function(x) if type(x) == "number" and x == math.floor(x) then return x end return nil end\n'
		+ 'math.type = math.type or function(x) if type(x) ~= "number" then return nil end if x == math.floor(x) then return "integer" end return "float" end\n'
		+ 'math.ult = math.ult or function(a, b) if (a >= 0) == (b >= 0) then return a < b end return a >= 0 end\n'
		+ 'math.maxinteger = math.maxinteger or 9007199254740991\n'
		+ 'math.mininteger = math.mininteger or -9007199254740991\n'
		+ 'table.move = table.move or function(a, f, e, t, b) b = b or a if e >= f then if t > f and t <= e then for i = e - f, 0, -1 do b[t + i] = a[f + i] end else for i = 0, e - f do b[t + i] = a[f + i] end end end return b end\n'
		+ 'loadstring = loadstring or load\n'
		+ 'table.getn = table.getn or function(t) return #t end\n'
		+ 'table.maxn = table.maxn or function(t) local n = 0 for k in pairs(t) do if type(k) == "number" and k > n then n = k end end return n end\n'
		+ 'math.pow = math.pow or function(a, b) return a ^ b end\n'
		+ 'math.mod = math.mod or math.fmod\n'
		+ 'math.log10 = math.log10 or function(x) return math.log(x, 10) end\n'
		+ 'math.ldexp = math.ldexp or function(m, e) return m * 2 ^ e end\n'
		+ 'math.cosh = math.cosh or function(x) return (math.exp(x) + math.exp(-x)) / 2 end\n'
		+ 'math.sinh = math.sinh or function(x) return (math.exp(x) - math.exp(-x)) / 2 end\n'
		+ 'math.tanh = math.tanh or function(x) local a, b = math.exp(x), math.exp(-x) return (a - b) / (a + b) end\n'
		+ 'string.gfind = string.gfind or string.gmatch\n'
		+ 'setfenv = setfenv or function(f) return f end\n'
		+ 'getfenv = getfenv or function() return _G end\n'
		+ 'if bit and not bit32 then bit32 = {band = bit.band, bor = bit.bor, bxor = bit.bxor, bnot = bit.bnot, lshift = bit.lshift, rshift = bit.rshift, arshift = bit.arshift, '
		+ 'btest = function(a, b) return bit.band(a, b) ~= 0 end, extract = function(n, f, w) w = w or 1 return bit.band(bit.rshift(n, f), 2 ^ w - 1) end} end\n'
		+ 'if not utf8 then utf8 = {charpattern = "[%z\\1-\\127\\194-\\244][\\128-\\191]*"} '
		+ 'function utf8.char(...) local out = {} for i, c in ipairs({...}) do '
		+ 'if c < 0x80 then out[i] = string.char(c) '
		+ 'elseif c < 0x800 then out[i] = string.char(0xC0 + math.floor(c / 0x40), 0x80 + c % 0x40) '
		+ 'elseif c < 0x10000 then out[i] = string.char(0xE0 + math.floor(c / 0x1000), 0x80 + math.floor(c / 0x40) % 0x40, 0x80 + c % 0x40) '
		+ 'else out[i] = string.char(0xF0 + math.floor(c / 0x40000), 0x80 + math.floor(c / 0x1000) % 0x40, 0x80 + math.floor(c / 0x40) % 0x40, 0x80 + c % 0x40) end end return table.concat(out) end '
		+ 'function utf8.len(s) local n = 0 for _ in string.gmatch(s, utf8.charpattern) do n = n + 1 end return n end '
		+ 'function utf8.codes(s) local i = 1 return function() if i > #s then return nil end local start = i local c = string.byte(s, i) '
		+ 'local size = c < 0x80 and 1 or c < 0xE0 and 2 or c < 0xF0 and 3 or 4 i = i + size return start, utf8.codepoint(s, start) end end '
		+ 'function utf8.codepoint(s, i) i = i or 1 local c = string.byte(s, i) if not c then return nil end '
		+ 'if c < 0x80 then return c elseif c < 0xE0 then return (c - 0xC0) * 0x40 + (string.byte(s, i + 1) - 0x80) '
		+ 'elseif c < 0xF0 then return (c - 0xE0) * 0x1000 + (string.byte(s, i + 1) - 0x80) * 0x40 + (string.byte(s, i + 2) - 0x80) '
		+ 'else return (c - 0xF0) * 0x40000 + (string.byte(s, i + 1) - 0x80) * 0x1000 + (string.byte(s, i + 2) - 0x80) * 0x40 + (string.byte(s, i + 3) - 0x80) end end end\n';

	public static final STRING_EXTRAS:String = 'string.split = string.split or function(s, sep, plain) local out = {} if sep == nil or sep == "" then for i = 1, #s do out[i] = s:sub(i, i) end return out end '
		+ 'local start = 1 while true do local a, b = string.find(s, sep, start, plain ~= false) if not a then table.insert(out, s:sub(start)) break end '
		+ 'table.insert(out, s:sub(start, a - 1)) start = b + 1 end return out end\n'
		+ 'string.trim = string.trim or function(s) return (s:gsub("^%s+", ""):gsub("%s+$$", "")) end\n'
		+ 'string.startsWith = string.startsWith or function(s, prefix) return s:sub(1, #prefix) == prefix end\n'
		+ 'string.endsWith = string.endsWith or function(s, suffix) return suffix == "" or s:sub(-#suffix) == suffix end\n'
		+ 'string.contains = string.contains or function(s, part) return string.find(s, part, 1, true) ~= nil end\n'
		+ 'table.contains = table.contains or function(t, v) for _, x in pairs(t) do if x == v then return true end end return false end\n'
		+ 'table.indexOf = table.indexOf or function(t, v) for i, x in ipairs(t) do if x == v then return i end end return nil end\n'
		+ 'table.keys = table.keys or function(t) local out = {} for k in pairs(t) do table.insert(out, k) end return out end\n'
		+ 'table.copy = table.copy or function(t) local out = {} for k, v in pairs(t) do out[k] = v end return out end\n'
		+ 'math.clamp = math.clamp or function(x, a, b) if x < a then return a end if x > b then return b end return x end\n'
		+ 'math.lerp = math.lerp or function(a, b, t) return a + (b - a) * t end\n'
		+ 'math.round = math.round or function(x) return math.floor(x + 0.5) end\n'
		+ 'math.sign = math.sign or function(x) if x > 0 then return 1 elseif x < 0 then return -1 end return 0 end\n';

	public static function apply(L:cpp.RawPointer<Lua_State>, extras:Bool = true):Bool
	{
		var ok:Bool = run(L, CODE);
		if (extras && !run(L, STRING_EXTRAS))
			ok = false;
		return ok;
	}

	static function run(L:cpp.RawPointer<Lua_State>, code:String):Bool
	{
		if (LuaL.dostring(L, code) == Lua.OK)
			return true;
		Lua.pop(L, 1);
		return false;
	}
}
#end
