package hxluajit.wrapper;

#if cpp
import hxluajit.Types;

@:cppFileCode('
#include <time.h>

static double __hxluajit_watch_limit = 0;
static double __hxluajit_watch_spent = 0;
static double __hxluajit_watch_last = 0;

static double __hxluajit_watch_now()
{
#if defined(HX_WINDOWS)
	return (double) clock() / CLOCKS_PER_SEC;
#else
	struct timespec now;
	clock_gettime(CLOCK_MONOTONIC, &now);
	return now.tv_sec + now.tv_nsec / 1e9;
#endif
}

static void __hxluajit_watch_hook(lua_State *L, lua_Debug *ar)
{
	if (__hxluajit_watch_limit <= 0) return;
	double now = __hxluajit_watch_now();
	double passed = now - __hxluajit_watch_last;
	__hxluajit_watch_last = now;
	__hxluajit_watch_spent += passed > 0.05 ? 0.05 : passed;
	if (__hxluajit_watch_spent < __hxluajit_watch_limit) return;
	__hxluajit_watch_spent = 0;
	luaL_error(L, "stopped after %d seconds, this looks like a loop that never ends", (int) (__hxluajit_watch_limit + 0.5));
}
')
class LuaWatchdog
{
	static var depth:Int = 0;

	public static var active(get, never):Bool;

	static function get_active():Bool
		return depth > 0;

	public static function start(ptr:cpp.Pointer<Lua_State>, seconds:Float):Void
	{
		final L:cpp.RawPointer<Lua_State> = ptr.raw;
		if (depth++ == 0)
		{
			untyped __cpp__('__hxluajit_watch_limit = {0}', seconds);
			untyped __cpp__('__hxluajit_watch_spent = 0');
			untyped __cpp__('__hxluajit_watch_last = __hxluajit_watch_now()');
		}
		untyped __cpp__('luaJIT_setmode({0}, 0, LUAJIT_MODE_ENGINE | LUAJIT_MODE_OFF)', L);
		untyped __cpp__('lua_sethook({0}, __hxluajit_watch_hook, LUA_MASKCOUNT, 100000)', L);
	}

	public static function stop(ptr:cpp.Pointer<Lua_State>, jit:Bool = true):Void
	{
		final L:cpp.RawPointer<Lua_State> = ptr.raw;
		if (depth > 0 && --depth == 0)
			untyped __cpp__('__hxluajit_watch_limit = 0');
		untyped __cpp__('lua_sethook({0}, NULL, 0, 0)', L);
		if (jit)
			untyped __cpp__('luaJIT_setmode({0}, 0, LUAJIT_MODE_ENGINE | LUAJIT_MODE_ON)', L);
	}
}
#end
