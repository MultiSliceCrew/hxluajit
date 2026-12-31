package hxluajit.wrapper;

#if cpp
import hxluajit.Lua;
import hxluajit.LuaJIT;
import hxluajit.LuaL;
import hxluajit.Types;

@:cppFileCode('
static int __hxluajit_dispatch(lua_State *L)
{
	const int results = ::hxluajit::wrapper::LuaState_obj::dispatch(::cpp::Pointer< lua_State >(L));
	return results < 0 ? luaL_error(L, "the script was closed") : results;
}

static int __hxluajit_slot_gc(lua_State *L)
{
	const int *slot = (const int *)lua_touserdata(L, 1);
	if (slot != NULL)
		::hxluajit::wrapper::LuaState_obj::freeSlot(slot[0], slot[1]);
	return 0;
}

static void __hxluajit_push_slot(lua_State *L, int owner, int index)
{
	lua_pushnumber(L, index);
	lua_pushnumber(L, owner);
	int *slot = (int *)lua_newuserdata(L, sizeof(int) * 2);
	slot[0] = owner;
	slot[1] = index;
	if (luaL_newmetatable(L, "hxluajit.slot"))
	{
		lua_pushcfunction(L, __hxluajit_slot_gc);
		lua_setfield(L, -2, "__gc");
	}
	lua_setmetatable(L, -2);
	lua_pushcclosure(L, __hxluajit_dispatch, 3);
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
		if (::hxluajit::wrapper::LuaState_obj::overMemory(lua_gc(L, LUA_GCCOUNT, 0)))
		{
			lua_gc(L, LUA_GCCOLLECT, 0);
			if (::hxluajit::wrapper::LuaState_obj::overMemory(lua_gc(L, LUA_GCCOUNT, 0)))
				luaL_error(L, "the script used too much memory");
		}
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
		+ 'if string.find(mode, "[wa+]") then return nil, "writing files is not allowed" end; return open(path, mode) end; io.output = nil; '
		+ 'string.dump = nil; '
		+ 'local rawLoad, rawLoadString = load, loadstring; '
		+ 'local function checkText(text) if type(text) == "string" and string.byte(text, 1) == 27 then return nil, "binary chunks are not allowed" end return text end; '
		+ 'load = function(chunk, name, ...) if type(chunk) == "function" then local parts = {}; while true do local piece = chunk(); '
		+ 'if piece == nil or piece == "" then break end; parts[#parts + 1] = piece end; chunk = table.concat(parts) end; '
		+ 'local text, problem = checkText(chunk); if not text then return nil, problem end; return rawLoadString(text, name) end; '
		+ 'loadstring = function(text, name) local checked, problem = checkText(text); if not checked then return nil, problem end; return rawLoadString(text, name) end';

	public static inline final REGISTRY_KEY:String = '__hxluajit_id';

	static final states:Map<Int, LuaState> = [];

	public static function byId(id:Int):Null<LuaState>
	{
		return states.get(id);
	}

	public var traceback:Bool = true;

	public var onPrint:Null<String->Void> = null;

	static var deadline:Float = -1;

	public final id:Int;

	public var closed(default, null):Bool = false;

	public var lastError(default, null):Null<String> = null;

	public var timeLimit(default, set):Float = 0;

	function set_timeLimit(value:Float):Float
	{
		timeLimit = value;
		if (!closed)
			setJit(!limited());
		return value;
	}

	/**
	 * Stops calls once the script uses more than this many kilobytes, after one full collection.
	 * `0` turns it off. Like `timeLimit`, it turns the JIT off while it is set.
	 */
	public var memoryLimitKB(default, set):Int = 0;

	function set_memoryLimitKB(value:Int):Int
	{
		memoryLimitKB = value < 0 ? 0 : value;
		if (!closed)
			setJit(!limited());
		return memoryLimitKB;
	}

	inline function limited():Bool
	{
		return timeLimit > 0 || memoryLimitKB > 0;
	}

	static var memoryCeiling:Int = 0;

	public static function overMemory(kilobytes:Int):Bool
	{
		return memoryCeiling > 0 && kilobytes > memoryCeiling;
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
			if (!closed)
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

	final freeSlots:Array<Int> = [];

	var running:Int = 0;

	public var callbackCount(get, never):Int;

	function get_callbackCount():Int
	{
		return callbacks.length - freeSlots.length;
	}

	public static function freeSlot(owner:Int, index:Int):Void
	{
		final state:Null<LuaState> = states.get(owner);
		if (state == null || state.callbacks[index] == null)
			return;
		state.callbacks[index] = null;
		state.freeSlots.push(index);
	}

	public function new(openLibraries:Bool = true, sandboxed:Bool = false)
	{
		id = LuaHandle.newOwner();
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
		if (owner == null || owner.closed || index < 0 || index >= owner.callbacks.length || owner.callbacks[index] == null)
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
			untyped __cpp__('luaL_where({0}, 1)', state);
			final location:String = LuaStrings.read(state, -1) ?? '';
			Lua.pop(state, 1);
			if (owner.closed)
				return -1;
			owner.report(location + Std.string(e));
			return owner.closed ? -1 : 0;
		}
		if (owner.closed)
			return -1;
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

	/**
	 * Gives Lua a Haxe class: its static fields and methods, `Name.new(...)` or `Name(...)` to make an instance,
	 * and every instance works like an object from `setObject`.
	 */
	public function setClass(name:String, cls:Class<Dynamic>):Void
	{
		setObject(name, cls);
	}

	/**
	 * Like `addCallback`, but checks the arguments first and reports an error that points at the script line,
	 * such as `bad argument #2 to 'setScale' (number expected, got string)`. Types are Lua type names:
	 * `number`, `integer`, `string`, `boolean`, `table`, `function`, `object` or `any`, with a `?` in front for optional ones.
	 */
	public function addTypedCallback(name:String, types:Array<String>, callback:Array<Dynamic>->Dynamic):Void
	{
		addCallback(name, function(args:Array<Dynamic>):Dynamic
		{
			for (i in 0...types.length)
			{
				var expected:String = types[i];
				final optional:Bool = expected.charAt(0) == '?';
				if (optional)
					expected = expected.substr(1);
				final value:Dynamic = i < args.length ? args[i] : null;
				if (value == null)
				{
					if (optional || expected == 'any')
						continue;
					throw 'bad argument #${i + 1} to \'$name\' ($expected expected, got no value)';
				}
				final actual:String = typeName(value);
				final matches:Bool = switch (expected)
				{
					case 'any': true;
					case 'integer': actual == 'number' && Math.floor(value) == value;
					case 'object': actual == 'object' || actual == 'table';
					default: actual == expected;
				}
				if (!matches)
					throw 'bad argument #${i + 1} to \'$name\' ($expected expected, got $actual)';
			}
			return callback(args);
		});
	}

	static function typeName(value:Dynamic):String
	{
		if (value == null)
			return 'nil';
		if (Std.isOfType(value, Bool))
			return 'boolean';
		if (Std.isOfType(value, Int) || Std.isOfType(value, Float))
			return 'number';
		if (Std.isOfType(value, String))
			return 'string';
		if (Std.isOfType(value, LuaFunction) || Reflect.isFunction(value))
			return 'function';
		if (Std.isOfType(value, Array) || (Reflect.isObject(value) && Type.getClass(value) == null))
			return 'table';
		return 'object';
	}

	/**
	 * Compiles `code` to LuaJIT bytecode without running it. Returns null on a syntax error, with the error in `lastError`.
	 */
	public function compile(code:String, ?chunkName:String):Null<haxe.io.Bytes>
	{
		if (closed)
			return null;
		final error:Array<String> = [];
		final bytes:Null<haxe.io.Bytes> = LuaBytecode.compile(L, code, '=' + (chunkName ?? 'chunk'), error);
		if (bytes == null)
			report(error[0] ?? 'could not compile');
		return bytes;
	}

	/**
	 * Runs bytecode made by `compile`. Only run bytecode this game compiled itself: crafted bytecode can break out of
	 * the sandbox, which is why sandboxed scripts can not load binary chunks.
	 */
	public function doBytecode(bytes:haxe.io.Bytes, ?chunkName:String):Bool
	{
		if (closed || bytes == null || bytes.length == 0)
			return false;
		if (LuaBytecode.load(L, bytes, '=' + (chunkName ?? 'chunk')) != Lua.OK)
		{
			report(popString());
			return false;
		}
		return protectedCall(0, 0);
	}

	/**
	 * Runs `code` through a bytecode cache in `cacheFolder`, so the next launch skips parsing and compiling it.
	 * Keep `cacheFolder` somewhere scripts and mods can not write.
	 */
	public function doStringCached(code:String, ?chunkName:String, cacheFolder:String):Bool
	{
		if (closed)
			return false;
		if (LuaBytecode.loadCached(L, code, '=' + (chunkName ?? 'chunk'), cacheFolder) != Lua.OK)
		{
			report(popString());
			return false;
		}
		return protectedCall(0, 0);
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
			index = takeSlot(callback);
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
		final index:Int = owner.takeSlot(callback);
		untyped __cpp__('__hxluajit_push_slot({0}, {1}, {2})', ptr.raw, owner.id, index);
	}

	function takeSlot(callback:Array<Dynamic>->Dynamic):Int
	{
		final free:Null<Int> = freeSlots.pop();
		if (free != null)
		{
			callbacks[free] = callback;
			return free;
		}
		callbacks.push(callback);
		return callbacks.length - 1;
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
		if (running > 0)
			return;
		dispose();
	}

	function dispose():Void
	{
		LuaProfiler.forget(id);
		final state = L;
		L = null;
		if (state != null)
		{
			LuaHandle.collect(id, null);
			Lua.close(state);
		}
		states.remove(id);
	}

	function protectedCall(argCount:Int, resultCount:Int):Bool
	{
		final previous:Float = deadline;
		final previousCeiling:Int = memoryCeiling;
		enter();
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
		if (!leave(previous, previousCeiling))
			return false;
		if (status != Lua.OK)
		{
			report(popString());
			return false;
		}
		return true;
	}

	function enter():Void
	{
		LuaHandle.collect(id, L);
		running++;
		if (!limited())
			return;
		deadline = timeLimit > 0 ? haxe.Timer.stamp() + timeLimit : -1;
		memoryCeiling = memoryLimitKB;
		if (!profiling)
			untyped __cpp__('lua_sethook({0}, __hxluajit_hook, LUA_MASKCOUNT, 10000)', L);
	}

	function leave(previousDeadline:Float, previousCeiling:Int):Bool
	{
		running--;
		if (limited())
		{
			if (profiling)
				untyped __cpp__('lua_sethook({0}, __hxluajit_hook, LUA_MASKCALL | LUA_MASKRET, 0)', L);
			else if (running == 0)
				untyped __cpp__('lua_sethook({0}, NULL, 0, 0)', L);
			deadline = previousDeadline;
			memoryCeiling = previousCeiling;
		}
		if (!closed)
			return true;
		if (running == 0)
			dispose();
		return false;
	}

	function popString():String
	{
		final text:String = LuaStrings.read(L, -1) ?? 'unknown error';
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
