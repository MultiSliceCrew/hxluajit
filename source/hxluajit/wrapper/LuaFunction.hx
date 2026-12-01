package hxluajit.wrapper;

#if cpp
import hxluajit.Lua;
import hxluajit.LuaL;
import hxluajit.Types;

class LuaFunction
{
	public final stateId:Int;

	public var ref(default, null):Int;

	public var released(get, never):Bool;

	@:allow(hxluajit.wrapper.LuaConverter)
	function new(stateId:Int, ref:Int)
	{
		this.stateId = stateId;
		this.ref = ref;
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
		final L:cpp.RawPointer<Lua_State> = owner.pointer;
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

	public function push(L:cpp.RawPointer<Lua_State>):Void
	{
		if (released || !alive)
		{
			Lua.pushnil(L);
			return;
		}
		Lua.rawgeti(L, Lua.REGISTRYINDEX, ref);
	}

	public function release():Void
	{
		if (released)
			return;
		final owner:Null<LuaState> = LuaState.byId(stateId);
		if (owner != null && !owner.closed)
			LuaL.unref(owner.pointer, Lua.REGISTRYINDEX, ref);
		ref = LuaL.NOREF;
	}

	public function toFunction():Dynamic
	{
		return Reflect.makeVarArgs(args -> call(args));
	}
}
#end
