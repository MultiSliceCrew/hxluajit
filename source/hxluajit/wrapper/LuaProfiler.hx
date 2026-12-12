package hxluajit.wrapper;

#if cpp
import hxluajit.Lua;
import hxluajit.LuaJIT;
import hxluajit.Types;

typedef LuaProfileEntry =
{
	/**
	 * The function, as `name (source:line)`.
	 */
	var key:String;

	var calls:Int;

	/**
	 * Milliseconds spent in the function, including the functions it called.
	 */
	var total:Float;

	/**
	 * Milliseconds spent in the function itself.
	 */
	var self:Float;
}

private typedef Frame =
{
	var key:String;
	var site:String;
	var start:Float;
	var children:Float;
}

/**
 * Times every Lua function a state calls, with call counts, total time and self time.
 * Works with a `LuaState` or with any raw `lua_State` through `attach`.
 * The JIT is turned off while profiling, since LuaJIT does not report calls made from compiled code.
 */
@:cppFileCode('
static void __hxluajit_profile_hook(lua_State *L, lua_Debug *ar)
{
	int ret = ar->event == LUA_HOOKRET;
#ifdef LUA_HOOKTAILRET
	if (ar->event == LUA_HOOKTAILRET)
		ret = 1;
#endif
	if (ar->event != LUA_HOOKCALL && !ret)
		return;
	if (lua_getinfo(L, ret ? "S" : "Sn", ar) == 0)
		return;
	::hxluajit::wrapper::LuaProfiler_obj::hook(::cpp::Pointer< lua_State >(L), !ret, ::String(ar->short_src), ar->linedefined, ::String(!ret && ar->name != NULL ? ar->name : ""));
}
')
@:unreflective
class LuaProfiler
{
	public static inline final REGISTRY_KEY:String = '__hxluajit_profiler';

	static final active:Map<Int, LuaProfiler> = [];

	static var nextId:Int = 1;

	public final id:Int;

	/**
	 * The wrapped state, or null for a raw state given to `attach`.
	 */
	public final state:Null<LuaState>;

	public final label:String;

	var raw:Null<cpp.RawPointer<Lua_State>> = null;

	public var running(default, null):Bool = false;

	/**
	 * Milliseconds since the profiler started, while it runs.
	 */
	public var elapsed(get, never):Float;

	final stats:Map<String, LuaProfileEntry> = [];

	final stack:Array<Frame> = [];

	final depth:Map<String, Int> = [];

	var startedAt:Float = 0;

	var stoppedAt:Float = 0;

	function new(state:Null<LuaState>, label:String)
	{
		id = nextId++;
		this.state = state;
		this.label = label;
	}

	/**
	 * Starts timing a `LuaState`, or returns the profiler that already does.
	 */
	public static function start(state:LuaState):LuaProfiler
	{
		for (profiler in active)
			if (profiler.state == state)
				return profiler;
		final profiler:LuaProfiler = new LuaProfiler(state, 'state ${state.id}');
		profiler.begin();
		return profiler;
	}

	/**
	 * Starts timing a raw `lua_State`. Call `stop` before the state is closed.
	 */
	public static function attach(L:cpp.Pointer<Lua_State>, label:String):LuaProfiler
	{
		final profiler:LuaProfiler = new LuaProfiler(null, label);
		profiler.raw = L.raw;
		profiler.begin();
		return profiler;
	}

	public static function of(state:LuaState):Null<LuaProfiler>
	{
		for (profiler in active)
			if (profiler.state == state)
				return profiler;
		return null;
	}

	public static function list():Array<LuaProfiler>
	{
		return [for (profiler in active) profiler];
	}

	function pointer():Null<cpp.Pointer<Lua_State>>
	{
		if (state != null)
			return state.closed ? null : state.pointer;
		return raw == null ? null : cpp.Pointer.fromRaw(raw);
	}

	public function begin():Void
	{
		final ptr:Null<cpp.Pointer<Lua_State>> = pointer();
		if (running || ptr == null)
			return;
		final L:cpp.RawPointer<Lua_State> = ptr.raw;
		running = true;
		startedAt = haxe.Timer.stamp();
		active.set(id, this);
		Lua.pushnumber(L, id);
		Lua.setfield(L, Lua.REGISTRYINDEX, REGISTRY_KEY);
		if (state != null)
		{
			state.setJit(false);
			state.setProfiling(true);
		}
		else
		{
			LuaJIT.off(L);
			untyped __cpp__('lua_sethook({0}, __hxluajit_profile_hook, LUA_MASKCALL | LUA_MASKRET, 0)', L);
		}
	}

	public function stop():Void
	{
		if (!running)
			return;
		running = false;
		stoppedAt = haxe.Timer.stamp();
		active.remove(id);
		final ptr:Null<cpp.Pointer<Lua_State>> = pointer();
		if (ptr != null)
		{
			final L:cpp.RawPointer<Lua_State> = ptr.raw;
			Lua.pushnil(L);
			Lua.setfield(L, Lua.REGISTRYINDEX, REGISTRY_KEY);
			if (state != null)
			{
				state.setProfiling(false);
				state.setJit(state.timeLimit <= 0);
			}
			else
			{
				untyped __cpp__('lua_sethook({0}, NULL, 0, 0)', L);
				LuaJIT.on(L);
			}
		}
		raw = null;
		depth.clear();
		stack.resize(0);
	}

	public function reset():Void
	{
		stats.clear();
		depth.clear();
		stack.resize(0);
		startedAt = haxe.Timer.stamp();
	}

	/**
	 * The functions sorted by total time, the slowest first.
	 */
	public function entries(?sortBySelf:Bool = false):Array<LuaProfileEntry>
	{
		final list:Array<LuaProfileEntry> = [for (entry in stats) entry];
		list.sort((a, b) ->
		{
			final x:Float = sortBySelf ? a.self : a.total;
			final y:Float = sortBySelf ? b.self : b.total;
			return x < y ? 1 : (x > y ? -1 : 0);
		});
		return list;
	}

	/**
	 * A text table of the slowest functions.
	 */
	public function report(limit:Int = 15, sortBySelf:Bool = false):String
	{
		final list:Array<LuaProfileEntry> = entries(sortBySelf);
		if (list.length == 0)
			return 'no Lua calls recorded';
		final lines:Array<String> = ['Lua profile, ${format(elapsed)} ms' + (running ? ' so far' : '') + ':'];
		for (i in 0...Std.int(Math.min(limit, list.length)))
		{
			final entry:LuaProfileEntry = list[i];
			lines.push('${format(entry.total)} ms total, ${format(entry.self)} ms self, ${entry.calls}x  ${entry.key}');
		}
		if (list.length > limit)
			lines.push('${list.length - limit} more');
		return lines.join('\n');
	}

	function get_elapsed():Float
	{
		return ((running ? haxe.Timer.stamp() : stoppedAt) - startedAt) * 1000;
	}

	@:allow(hxluajit.wrapper.LuaState)
	function depthOfStack():Int
	{
		return stack.length;
	}

	/**
	 * Drops the frames an error skipped, counting them as returning now.
	 */
	@:allow(hxluajit.wrapper.LuaState)
	function unwind(frames:Int):Void
	{
		final now:Float = haxe.Timer.stamp();
		while (stack.length > frames)
			close(stack.pop(), now);
	}

	public static function forget(stateId:Int):Void
	{
		for (profiler in list())
			if (profiler.state != null && profiler.state.id == stateId)
			{
				profiler.running = false;
				active.remove(profiler.id);
			}
	}

	public static function hook(ptr:cpp.Pointer<Lua_State>, call:Bool, source:String, line:Int, name:String):Void
	{
		final L:cpp.RawPointer<Lua_State> = ptr.raw;
		Lua.getfield(L, Lua.REGISTRYINDEX, REGISTRY_KEY);
		final id:Int = Lua.type(L, -1) == Lua.TNUMBER ? Std.int(Lua.tonumber(L, -1)) : 0;
		Lua.pop(L, 1);
		final profiler:Null<LuaProfiler> = active.get(id);
		if (profiler == null)
			return;
		final now:Float = haxe.Timer.stamp();
		final site:String = '($source:$line)';
		if (call)
		{
			final label:String = name.length > 0 ? name : (line == 0 ? 'main chunk' : 'function');
			final key:String = '$label $site';
			profiler.depth.set(key, (profiler.depth.get(key) ?? 0) + 1);
			profiler.stack.push({key: key, site: site, start: now, children: 0});
			return;
		}
		var index:Int = profiler.stack.length - 1;
		while (index >= 0 && profiler.stack[index].site != site)
			index--;
		if (index < 0)
			return;
		while (profiler.stack.length > index)
			profiler.close(profiler.stack.pop(), now);
	}

	function close(frame:Frame, now:Float):Void
	{
		final total:Float = (now - frame.start) * 1000;
		final depthLeft:Int = (depth.get(frame.key) ?? 1) - 1;
		depth.set(frame.key, depthLeft);
		var entry:Null<LuaProfileEntry> = stats.get(frame.key);
		if (entry == null)
		{
			entry = {key: frame.key, calls: 0, total: 0, self: 0};
			stats.set(frame.key, entry);
		}
		entry.calls++;
		if (depthLeft <= 0)
			entry.total += total;
		entry.self += Math.max(0, total - frame.children);
		if (stack.length > 0)
			stack[stack.length - 1].children += total;
	}

	static function format(value:Float):String
	{
		return Std.string(Math.round(value * 100) / 100);
	}
}
#end
