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

static void __hxluajit_hook(lua_State *L, lua_Debug *ar)
{
	if (::hxluajit::wrapper::LuaState_obj::timedOut())
		luaL_error(L, "the script ran for too long");
}
')
class LuaState
{
	public static final SANDBOX:String = 'os.execute = nil; os.remove = nil; os.rename = nil; os.exit = nil; os.tmpname = nil; io.popen = nil; '
		+ 'package.loadlib = nil; package.cpath = ""; '
		+ 'if package.loaders then package.loaders[3] = nil; package.loaders[4] = nil end; '
		+ 'if package.searchers then package.searchers[3] = nil; package.searchers[4] = nil end; '
		+ 'debug = nil; dofile = nil; loadfile = nil; ffi = nil; package.preload.ffi = nil; package.loaded.ffi = nil; '
		+ 'local open = io.open; io.open = function(path, mode) mode = mode or "r"; '
		+ 'if string.find(mode, "[wa+]") then return nil, "writing files is not allowed" end; return open(path, mode) end; io.output = nil';

	static final states:Map<Int, LuaState> = [];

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

	var L:Null<cpp.RawPointer<Lua_State>>;

	final callbacks:Array<Array<Dynamic>->Dynamic> = [];

	final callbackIndices:Map<String, Int> = [];

	public function new(openLibraries:Bool = true, sandboxed:Bool = false)
	{
		id = nextId++;
		states.set(id, this);
		L = LuaL.newstate();
		if (openLibraries)
			LuaL.openlibs(L);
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

	public var pointer(get, never):Null<cpp.RawPointer<Lua_State>>;

	inline function get_pointer():Null<cpp.RawPointer<Lua_State>>
	{
		return L;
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
		Lua.pushnumber(L, index);
		Lua.pushnumber(L, id);
		untyped __cpp__('lua_pushcclosure({0}, __hxluajit_dispatch, 2)', L);
		Lua.setglobal(L, name);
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
			untyped __cpp__('lua_sethook({0}, __hxluajit_hook, LUA_MASKCOUNT, 10000)', L);
		}
		final status:Int = Lua.pcall(L, argCount, resultCount, 0);
		if (timeLimit > 0)
		{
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
