package hxluajit.wrapper;

#if cpp
import hxluajit.Types;

@:cppFileCode('
#include <stdio.h>
#include <string.h>

static int __hxluajit_trace_locals = 1;
static int __hxluajit_trace_max = 12;

static void __hxluajit_trace_value(lua_State *L, int index, luaL_Buffer *out)
{
	char text[96];
	switch (lua_type(L, index))
	{
		case LUA_TNIL: luaL_addstring(out, "nil"); return;
		case LUA_TBOOLEAN: luaL_addstring(out, lua_toboolean(L, index) ? "true" : "false"); return;
		case LUA_TNUMBER: snprintf(text, sizeof(text), "%.14g", lua_tonumber(L, index)); luaL_addstring(out, text); return;
		case LUA_TSTRING:
		{
			size_t length = 0;
			const char *value = lua_tolstring(L, index, &length);
			luaL_addchar(out, 34);
			for (size_t i = 0; i < length && i < 40; i++)
				luaL_addchar(out, (unsigned char) value[i] < 32 ? 32 : value[i]);
			if (length > 40) luaL_addstring(out, "...");
			luaL_addchar(out, 34);
			return;
		}
		case LUA_TTABLE: snprintf(text, sizeof(text), "table (%d items)", (int) lua_objlen(L, index)); luaL_addstring(out, text); return;
		default: luaL_addstring(out, lua_typename(L, lua_type(L, index))); return;
	}
}

static int __hxluajit_trace(lua_State *L)
{
	const char *message = lua_tostring(L, 1);
	if (message == NULL)
	{
		if (luaL_callmeta(L, 1, "__tostring") && lua_type(L, -1) == LUA_TSTRING) message = lua_tostring(L, -1);
		else message = lua_pushfstring(L, "(error object is a %s value)", luaL_typename(L, 1));
	}
	luaL_traceback(L, L, message, 1);
	if (!__hxluajit_trace_locals) return 1;
	int trace = lua_gettop(L);
	lua_Debug ar;
	memset(&ar, 0, sizeof(ar));
	for (int level = 1; lua_getstack(L, level, &ar); level++)
	{
		lua_getinfo(L, "Sl", &ar);
		if (ar.what == NULL || strcmp(ar.what, "C") == 0) continue;
		if (!lua_checkstack(L, LUA_MINSTACK + 8)) break;
		int count = 0;
		luaL_Buffer out;
		lua_newtable(L);
		int seen = lua_gettop(L);
		for (int i = 1; count < __hxluajit_trace_max; i++)
		{
			const char *name = lua_getlocal(L, &ar, i);
			if (name == NULL) break;
			if (name[0] != 40)
			{
				count++;
				lua_newtable(L);
				lua_pushstring(L, name);
				lua_rawseti(L, -2, 1);
				lua_pushvalue(L, -2);
				lua_rawseti(L, -2, 2);
				lua_rawseti(L, seen, count);
			}
			lua_pop(L, 1);
		}
		if (count > 0)
		{
			lua_pushstring(L, "\\nlocals: ");
			int text = lua_gettop(L);
			for (int i = 1; i <= count; i++)
			{
				lua_rawgeti(L, seen, i);
				lua_rawgeti(L, -1, 1);
				lua_rawgeti(L, -2, 2);
				int value = lua_gettop(L);
				luaL_buffinit(L, &out);
				luaL_addstring(&out, i == 1 ? "" : ", ");
				luaL_addstring(&out, lua_tostring(L, value - 1));
				luaL_addstring(&out, " = ");
				__hxluajit_trace_value(L, value, &out);
				luaL_pushresult(&out);
				lua_pushvalue(L, text);
				lua_insert(L, -2);
				lua_concat(L, 2);
				lua_replace(L, text);
				lua_settop(L, text);
			}
			lua_pushvalue(L, trace);
			lua_insert(L, -2);
			lua_concat(L, 2);
			return 1;
		}
		break;
	}
	lua_settop(L, trace);
	return 1;
}
')
class LuaTrace
{
	public static var locals(default, set):Bool = true;

	public static var maxLocals(default, set):Int = 12;

	static function set_locals(value:Bool):Bool
	{
		untyped __cpp__('__hxluajit_trace_locals = {0} ? 1 : 0', value);
		return locals = value;
	}

	static function set_maxLocals(value:Int):Int
	{
		untyped __cpp__('__hxluajit_trace_max = {0}', value);
		return maxLocals = value;
	}

	public static function call(ptr:cpp.Pointer<Lua_State>, argCount:Int, resultCount:Int):Int
	{
		final L:cpp.RawPointer<Lua_State> = ptr.raw;
		final handler:Int = Lua.gettop(L) - argCount;
		untyped __cpp__('lua_pushcfunction({0}, __hxluajit_trace)', L);
		Lua.insert(L, handler);
		final status:Int = Lua.pcall(L, argCount, resultCount, handler);
		Lua.remove(L, handler);
		return status;
	}
}
#end
