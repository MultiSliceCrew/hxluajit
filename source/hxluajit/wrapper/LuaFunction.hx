package hxluajit.wrapper;

#if cpp
import hxluajit.Lua;
import hxluajit.LuaL;
import hxluajit.Types;

@:unreflective
class LuaFunction
{
	public final stateId:Int;

	public var ref(get, never):Int;

	final handle:LuaHandle;

	inline function get_ref():Int
	{
		return handle.ref;
	}

	public var released(get, never):Bool;

	@:allow(hxluajit.wrapper.LuaConverter)
	function new(stateId:Int, ref:Int)
	{
		this.stateId = stateId;
		handle = new LuaHandle(stateId, ref);
	}

	public var alive(get, never):Bool;

	function get_alive():Bool
	{
		final owner:Null<LuaState> = LuaState.byId(stateId);
		return ref != LuaL.NOREF && owner != null && !owner.closed;
	}

	inline function get_released():Bool
	{
		return ref == LuaL.NOREF;
	}

	public function call(?args:Array<Dynamic>):Dynamic
	{
		final values:Array<Dynamic> = callMulti(args, 1);
		return values.length > 0 ? values[0] : null;
	}

	public function callMulti(?args:Array<Dynamic>, results:Int = -1):Array<Dynamic>
	{
		final owner:Null<LuaState> = LuaState.byId(stateId);
		if (owner == null || owner.closed || released)
			return [];
		final L:cpp.RawPointer<Lua_State> = @:privateAccess owner.L;
		final base:Int = Lua.gettop(L);
		Lua.rawgeti(L, Lua.REGISTRYINDEX, ref);
		final list:Array<Dynamic> = args ?? [];
		for (arg in list)
			LuaConverter.push(L, arg);
		@:privateAccess
		if (!owner.protectedCall(list.length, results < 0 ? Lua.MULTRET : results))
			return [];
		final top:Int = Lua.gettop(L);
		final values:Array<Dynamic> = [for (i in base + 1...top + 1) LuaConverter.toHaxe(L, i)];
		Lua.settop(L, base);
		return values;
	}

	public static function pushTo(fn:LuaFunction, ptr:cpp.Pointer<Lua_State>):Void
	{
		final L:cpp.RawPointer<Lua_State> = ptr.raw;
		if (fn.released || !fn.alive)
		{
			Lua.pushnil(L);
			return;
		}
		Lua.rawgeti(L, Lua.REGISTRYINDEX, fn.ref);
	}

	public function release():Void
	{
		if (released)
			return;
		final owner:Null<LuaState> = LuaState.byId(stateId);
		@:privateAccess handle.release(owner != null && !owner.closed ? owner.L : null);
	}

	public function toFunction():Dynamic
	{
		return Reflect.makeVarArgs(args -> call(args));
	}
}
#end
