package hxluajit.wrapper;

#if cpp
import hxluajit.Lua;
import hxluajit.LuaJIT;
import hxluajit.LuaL;
import hxluajit.Types;

@:cppFileCode('
static int __hxluajit_dispatch(lua_State *L)
{
	return ::hxluajit::wrapper::LuaState_obj::dispatch(::cpp::Pointer< lua_State >(L));
}

static int __hxluajit_traceback(lua_State *L)
{
	const char *message = lua_tostring(L, 1);
	if (message == NULL)
		message = "(error object is not a string)";
	luaL_traceback(L, L, message, 1);
	return 1;
}

static void __hxluajit_hook(lua_State *L, lua_Debug *ar)
{
	if (ar->event == LUA_HOOKCOUNT)
	{
		if (::hxluajit::wrapper::LuaState_obj::timedOut())
			luaL_error(L, "the script ran for too long");
		return;
	}
	int ret = ar->event == LUA_HOOKRET;
#ifdef LUA_HOOKTAILRET
	if (ar->event == LUA_HOOKTAILRET)
		ret = 1;
#endif
	if (ar->event != LUA_HOOKCALL && !ret)
		return;
	if (ar->event == LUA_HOOKCALL && ::hxluajit::wrapper::LuaState_obj::timedOut())
		luaL_error(L, "the script ran for too long");
	if (lua_getinfo(L, ret ? "S" : "Sn", ar) == 0)
		return;
	::hxluajit::wrapper::LuaProfiler_obj::hook(::cpp::Pointer< lua_State >(L), !ret, ::String(ar->short_src), ar->linedefined, ::String(!ret && ar->name != NULL ? ar->name : ""));
}
')
@:unreflective
class LuaState
{
	public static final SANDBOX:String = 'os.execute = nil; os.remove = nil; os.rename = nil; os.exit = nil; os.tmpname = nil; io.popen = nil; '
		+ 'package.loadlib = nil; package.cpath = ""; '
		+ 'if package.loaders then package.loaders[3] = nil; package.loaders[4] = nil end; '
		+ 'if package.searchers then package.searchers[3] = nil; package.searchers[4] = nil end; '
		+ 'debug = nil; dofile = nil; loadfile = nil; ffi = nil; package.preload.ffi = nil; package.loaded.ffi = nil; '
		+ 'local open = io.open; io.open = function(path, mode) mode = mode or "r"; '
		+ 'if string.find(mode, "[wa+]") then return nil, "writing files is not allowed" end; return open(path, mode) end; io.output = nil';

	public static inline final REGISTRY_KEY:String = '__hxluajit_id';

	static final states:Map<Int, LuaState> = [];

	public static function byId(id:Int):Null<LuaState>
	{
		return states.get(id);
	}

	public var traceback:Bool = true;

	public var onPrint:Null<String->Void> = null;

	static var nextId:Int = 1;

	static var deadline:Float = -1;

	public final id:Int;

	public var closed(default, null):Bool = false;

	public var lastError(default, null):Null<String> = null;

	public var timeLimit(default, set):Float = 0;

	function set_timeLimit(value:Float):Float
	{
		timeLimit = value;
		if (!closed)
			setJit(value <= 0);
		return value;
	}

	public var onError:Null<String->Void> = null;

	/**
	 * Whether function calls are being timed by a `LuaProfiler`.
	 */
	public var profiling(default, null):Bool = false;

	@:allow(hxluajit.wrapper.LuaProfiler)
	function setProfiling(enabled:Bool):Void
	{
		profiling = enabled;
		if (closed)
			return;
		if (enabled)
			untyped __cpp__('lua_sethook({0}, __hxluajit_hook, LUA_MASKCALL | LUA_MASKRET, 0)', L);
		else
			untyped __cpp__('lua_sethook({0}, NULL, 0, 0)', L);
	}

	/**
	 * Runs Lua code and returns everything it returns. An expression like `x + 1` is tried as `return x + 1` first.
	 * Returns null when it fails, with the error in `lastError`.
	 */
	public function eval(code:String, ?chunkName:String):Null<Array<Dynamic>>
	{
		if (closed)
			return null;
		final name:String = '=' + (chunkName ?? 'eval');
		final base:Int = Lua.gettop(L);
		final expression:String = 'return ' + code;
		if (LuaL.loadbuffer(L, expression, haxe.io.Bytes.ofString(expression).length, name) != Lua.OK)
		{
			Lua.settop(L, base);
			if (LuaL.loadbuffer(L, code, haxe.io.Bytes.ofString(code).length, name) != Lua.OK)
			{
				report(popString());
				Lua.settop(L, base);
				return null;
			}
		}
		if (!protectedCall(0, Lua.MULTRET))
		{
			Lua.settop(L, base);
			return null;
		}
		final top:Int = Lua.gettop(L);
		final values:Array<Dynamic> = [for (i in base + 1...top + 1) LuaConverter.toHaxe(L, i)];
		Lua.settop(L, base);
		return values;
	}

	var L:Null<cpp.RawPointer<Lua_State>>;

	final callbacks:Array<Array<Dynamic>->Dynamic> = [];

	final callbackIndices:Map<String, Int> = [];

	public function new(openLibraries:Bool = true, sandboxed:Bool = false)
	{
		id = nextId++;
		states.set(id, this);
		L = LuaL.newstate();
		Lua.pushnumber(L, id);
		Lua.setfield(L, Lua.REGISTRYINDEX, REGISTRY_KEY);
		if (openLibraries)
			LuaL.openlibs(L);
		addCallback('print', function(args:Array<Dynamic>):Dynamic
		{
			final text:String = [for (arg in args) Std.string(arg)].join('\t');
			if (onPrint != null)
				onPrint(text);
			else
				Sys.println(text);
			return null;
		});
		if (sandboxed)
			doString(SANDBOX, 'sandbox');
	}

	public static function timedOut():Bool
	{
		return deadline > 0 && haxe.Timer.stamp() > deadline;
	}

	public static function dispatch(ptr:cpp.Pointer<Lua_State>):Int
	{
		final state:cpp.RawPointer<Lua_State> = ptr.raw;
		final index:Int = Std.int(Lua.tonumber(state, Lua.upvalueindex(1)));
		final owner:Null<LuaState> = states.get(Std.int(Lua.tonumber(state, Lua.upvalueindex(2))));
		if (owner == null || owner.closed || index < 0 || index >= owner.callbacks.length)
			return 0;

		final count:Int = Lua.gettop(state);
		final args:Array<Dynamic> = [for (i in 0...count) LuaConverter.toHaxe(state, i + 1)];
		var result:Dynamic = null;
		try
		{
			result = owner.callbacks[index](args);
		}
		catch (e:Dynamic)
		{
			owner.report(Std.string(e));
			return 0;
		}
		if (owner.closed)
			return 0;
		if (Std.isOfType(result, LuaMulti))
		{
			final values:Array<Dynamic> = (cast result : LuaMulti).values;
			for (value in values)
				LuaConverter.push(state, value);
			return values.length;
		}
		LuaConverter.push(state, result);
		return 1;
	}

	public var pointer(get, never):Null<cpp.Pointer<Lua_State>>;

	function get_pointer():Null<cpp.Pointer<Lua_State>>
	{
		return L == null ? null : cpp.Pointer.fromRaw(L);
	}

	public function doString(code:String, ?chunkName:String):Bool
	{
		if (closed)
			return false;
		if (LuaL.loadbuffer(L, code, haxe.io.Bytes.ofString(code).length, '=' + (chunkName ?? 'chunk')) != Lua.OK)
		{
			report(popString());
			return false;
		}
		return protectedCall(0, 0);
	}

	public function doFile(path:String):Bool
	{
		#if sys
		if (!sys.FileSystem.exists(path))
		{
			report('file not found: $path');
			return false;
		}
		return doString(sys.io.File.getContent(path), '@' + path);
		#else
		return false;
		#end
	}

	public function set(name:String, value:Dynamic):Void
	{
		if (closed)
			return;
		LuaConverter.push(L, value);
		Lua.setglobal(L, name);
	}

	public function setObject(name:String, object:Dynamic):Void
	{
		setPath(name, LuaObject.wrap(object));
	}

	public function get(name:String):Dynamic
	{
		if (closed)
			return null;
		Lua.getglobal(L, name);
		final value:Dynamic = LuaConverter.toHaxe(L, -1);
		Lua.pop(L, 1);
		return value;
	}

	public function hasFunction(name:String):Bool
	{
		if (closed)
			return false;
		Lua.getglobal(L, name);
		final result:Bool = Lua.type(L, -1) == Lua.TFUNCTION;
		Lua.pop(L, 1);
		return result;
	}

	public function call(name:String, ?args:Array<Dynamic>):Dynamic
	{
		if (closed)
			return null;
		Lua.getglobal(L, name);
		if (Lua.type(L, -1) != Lua.TFUNCTION)
		{
			Lua.pop(L, 1);
			return null;
		}
		final list:Array<Dynamic> = args ?? [];
		for (arg in list)
			LuaConverter.push(L, arg);
		if (!protectedCall(list.length, 1))
			return null;
		final result:Dynamic = LuaConverter.toHaxe(L, -1);
		Lua.pop(L, 1);
		return result;
	}

	public function addCallback(name:String, callback:Array<Dynamic>->Dynamic):Void
	{
		if (closed)
			return;
		var index:Null<Int> = callbackIndices.get(name);
		if (index == null)
		{
			index = callbacks.length;
			callbacks.push(callback);
			callbackIndices.set(name, index);
		}
		else
			callbacks[index] = callback;
		pushClosure(cpp.Pointer.fromRaw(L), index, id);
		Lua.setglobal(L, name);
	}

	static function pushClosure(ptr:cpp.Pointer<Lua_State>, index:Int, owner:Int):Void
	{
		final state:cpp.RawPointer<Lua_State> = ptr.raw;
		Lua.pushnumber(state, index);
		Lua.pushnumber(state, owner);
		untyped __cpp__('lua_pushcclosure({0}, __hxluajit_dispatch, 2)', state);
	}

	static function pushHaxeFunction(owner:LuaState, ptr:cpp.Pointer<Lua_State>, callback:Array<Dynamic>->Dynamic):Void
	{
		final index:Int = owner.callbacks.length;
		owner.callbacks.push(callback);
		pushClosure(ptr, index, owner.id);
	}

	public function callMulti(name:String, ?args:Array<Dynamic>):Array<Dynamic>
	{
		if (closed)
			return [];
		final base:Int = Lua.gettop(L);
		Lua.getglobal(L, name);
		if (Lua.type(L, -1) != Lua.TFUNCTION)
		{
			Lua.settop(L, base);
			return [];
		}
		final list:Array<Dynamic> = args ?? [];
		for (arg in list)
			LuaConverter.push(L, arg);
		if (!protectedCall(list.length, Lua.MULTRET))
			return [];
		final top:Int = Lua.gettop(L);
		final values:Array<Dynamic> = [for (i in base + 1...top + 1) LuaConverter.toHaxe(L, i)];
		Lua.settop(L, base);
		return values;
	}

	public function getFunction(name:String):Null<LuaFunction>
	{
		final value:Dynamic = get(name);
		return Std.isOfType(value, LuaFunction) ? value : null;
	}

	public function setPath(path:String, value:Dynamic):Void
	{
		if (closed)
			return;
		final parts:Array<String> = path.split('.');
		if (parts.length == 1)
		{
			set(path, value);
			return;
		}
		final base:Int = Lua.gettop(L);
		Lua.getglobal(L, parts[0]);
		if (Lua.type(L, -1) != Lua.TTABLE)
		{
			Lua.pop(L, 1);
			Lua.newtable(L);
			Lua.pushvalue(L, -1);
			Lua.setglobal(L, parts[0]);
		}
		for (i in 1...parts.length - 1)
		{
			Lua.getfield(L, -1, parts[i]);
			if (Lua.type(L, -1) != Lua.TTABLE)
			{
				Lua.pop(L, 1);
				Lua.newtable(L);
				Lua.pushvalue(L, -1);
				Lua.setfield(L, -3, parts[i]);
			}
		}
		LuaConverter.push(L, value);
		Lua.setfield(L, -2, parts[parts.length - 1]);
		Lua.settop(L, base);
	}

	public function getPath(path:String):Dynamic
	{
		if (closed)
			return null;
		final parts:Array<String> = path.split('.');
		final base:Int = Lua.gettop(L);
		Lua.getglobal(L, parts[0]);
		for (i in 1...parts.length)
		{
			if (Lua.type(L, -1) != Lua.TTABLE)
			{
				Lua.settop(L, base);
				return null;
			}
			Lua.getfield(L, -1, parts[i]);
		}
		final value:Dynamic = LuaConverter.toHaxe(L, -1);
		Lua.settop(L, base);
		return value;
	}

	public function addModule(name:String, value:Dynamic):Void
	{
		if (closed)
			return;
		final base:Int = Lua.gettop(L);
		Lua.getglobal(L, 'package');
		if (Lua.type(L, -1) == Lua.TTABLE)
		{
			Lua.getfield(L, -1, 'loaded');
			if (Lua.type(L, -1) == Lua.TTABLE)
			{
				LuaConverter.push(L, value);
				Lua.setfield(L, -2, name);
			}
		}
		Lua.settop(L, base);
	}

	public function preload(name:String, code:String):Bool
	{
		if (closed)
			return false;
		final base:Int = Lua.gettop(L);
		Lua.getglobal(L, 'package');
		if (Lua.type(L, -1) != Lua.TTABLE)
		{
			Lua.settop(L, base);
			return false;
		}
		Lua.getfield(L, -1, 'preload');
		if (Lua.type(L, -1) != Lua.TTABLE)
		{
			Lua.settop(L, base);
			return false;
		}
		if (LuaL.loadbuffer(L, code, haxe.io.Bytes.ofString(code).length, '=' + name) != Lua.OK)
		{
			report(popString());
			Lua.settop(L, base);
			return false;
		}
		Lua.setfield(L, -2, name);
		Lua.settop(L, base);
		return true;
	}

	public function removeCallback(name:String):Void
	{
		if (closed || !callbackIndices.exists(name))
			return;
		Lua.pushnil(L);
		Lua.setglobal(L, name);
	}

	public function memoryKB():Float
	{
		if (closed)
			return 0;
		return Lua.gc(L, Lua.GCCOUNT, 0) + Lua.gc(L, Lua.GCCOUNTB, 0) / 1024;
	}

	public function collect():Void
	{
		if (!closed)
			Lua.gc(L, Lua.GCCOLLECT, 0);
	}

	public function setJit(enabled:Bool):Void
	{
		if (closed)
			return;
		if (enabled)
			LuaJIT.on(L);
		else
			LuaJIT.off(L);
	}

	public function checkSyntax(code:String, ?chunkName:String):Null<String>
	{
		if (closed)
			return 'closed';
		if (LuaL.loadbuffer(L, code, haxe.io.Bytes.ofString(code).length, '=' + (chunkName ?? 'chunk')) != Lua.OK)
			return popString();
		Lua.pop(L, 1);
		return null;
	}

	public function close():Void
	{
		if (closed)
			return;
		closed = true;
		states.remove(id);
		LuaProfiler.forget(id);
		final state = L;
		L = null;
		if (state != null)
			Lua.close(state);
	}

	function protectedCall(argCount:Int, resultCount:Int):Bool
	{
		final previous:Float = deadline;
		if (timeLimit > 0)
		{
			deadline = haxe.Timer.stamp() + timeLimit;
			if (!profiling)
				untyped __cpp__('lua_sethook({0}, __hxluajit_hook, LUA_MASKCOUNT, 10000)', L);
		}
		var handler:Int = 0;
		if (traceback)
		{
			handler = Lua.gettop(L) - argCount;
			untyped __cpp__('lua_pushcfunction({0}, __hxluajit_traceback)', L);
			Lua.insert(L, handler);
		}
		final profiler:Null<LuaProfiler> = profiling ? LuaProfiler.of(this) : null;
		final frames:Int = profiler != null ? profiler.depthOfStack() : 0;
		final status:Int = Lua.pcall(L, argCount, resultCount, handler);
		if (status != Lua.OK && profiler != null)
			profiler.unwind(frames);
		if (handler != 0)
			Lua.remove(L, handler);
		if (timeLimit > 0)
		{
			if (profiling)
				untyped __cpp__('lua_sethook({0}, __hxluajit_hook, LUA_MASKCALL | LUA_MASKRET, 0)', L);
			else
				untyped __cpp__('lua_sethook({0}, NULL, 0, 0)', L);
			deadline = previous;
		}
		if (status != Lua.OK)
		{
			report(popString());
			return false;
		}
		return true;
	}

	function popString():String
	{
		final value:cpp.ConstCharStar = Lua.tostring(L, -1);
		final text:String = value == null ? 'unknown error' : value.toString();
		Lua.pop(L, 1);
		return text;
	}

	function report(message:String):Void
	{
		lastError = message;
		if (onError != null)
			onError(message);
	}
}

class LuaMulti
{
	public final values:Array<Dynamic>;

	public function new(values:Array<Dynamic>)
	{
		this.values = values;
	}
}
#end
