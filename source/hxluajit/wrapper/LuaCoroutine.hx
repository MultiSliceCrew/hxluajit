package hxluajit.wrapper;

#if cpp
import hxluajit.Lua;
import hxluajit.LuaL;
import hxluajit.Types;

enum abstract LuaCoroutineStatus(Int) to Int
{
	var SUSPENDED = 0;
	var RUNNING = 1;
	var DEAD = 2;
	var FAILED = 3;
}

@:unreflective
class LuaCoroutine
{
	public final stateId:Int;

	public var status(default, null):LuaCoroutineStatus = SUSPENDED;

	public var lastError(default, null):Null<String> = null;

	public var lastValues(default, null):Array<Dynamic> = [];

	public var resumes(default, null):Int = 0;

	public var alive(get, never):Bool;

	var thread:Null<cpp.RawPointer<Lua_State>> = null;

	var ref:Int = LuaL.NOREF;

	public static function fromFunction(fn:LuaFunction):Null<LuaCoroutine>
	{
		final owner:Null<LuaState> = LuaState.byId(fn.stateId);
		if (owner == null || owner.closed || !fn.alive)
			return null;
		final L:cpp.RawPointer<Lua_State> = @:privateAccess owner.L;
		final coroutine = new LuaCoroutine(owner);
		Lua.rawgeti(L, Lua.REGISTRYINDEX, fn.ref);
		coroutine.adopt(L);
		return coroutine;
	}

	public static function fromGlobal(owner:LuaState, name:String):Null<LuaCoroutine>
	{
		if (owner == null || owner.closed)
			return null;
		final L:cpp.RawPointer<Lua_State> = @:privateAccess owner.L;
		Lua.getglobal(L, name);
		if (Lua.type(L, -1) != Lua.TFUNCTION)
		{
			Lua.pop(L, 1);
			return null;
		}
		final coroutine = new LuaCoroutine(owner);
		coroutine.adopt(L);
		return coroutine;
	}

	function new(owner:LuaState)
	{
		stateId = owner.id;
	}

	extern inline function adopt(L:cpp.RawPointer<Lua_State>):Void
	{
		final created:cpp.RawPointer<Lua_State> = Lua.newthread(L);
		ref = LuaL.ref(L, Lua.REGISTRYINDEX);
		Lua.xmove(L, created, 1);
		thread = created;
	}

	public function resume(?args:Array<Dynamic>):Array<Dynamic>
	{
		if (!alive || status == RUNNING)
			return [];
		final owner:Null<LuaState> = LuaState.byId(stateId);
		final T:cpp.RawPointer<Lua_State> = thread;
		final list:Array<Dynamic> = args ?? [];
		for (arg in list)
			LuaConverter.push(T, arg);
		status = RUNNING;
		resumes++;
		@:privateAccess final deadline:Float = LuaState.deadline;
		@:privateAccess final ceiling:Int = LuaState.memoryCeiling;
		@:privateAccess owner.enter();
		final result:Int = Lua.resume(T, list.length);
		@:privateAccess final open:Bool = owner.leave(deadline, ceiling);
		if (!open)
		{
			status = DEAD;
			ref = LuaL.NOREF;
			thread = null;
			return [];
		}
		if (result == Lua.YIELD || result == Lua.OK)
		{
			final top:Int = Lua.gettop(T);
			final values:Array<Dynamic> = [for (i in 1...top + 1) LuaConverter.toHaxe(T, i)];
			Lua.settop(T, 0);
			lastValues = values;
			status = result == Lua.YIELD ? SUSPENDED : DEAD;
			if (status == DEAD)
				release();
			return values;
		}
		lastError = LuaStrings.read(T, -1) ?? 'unknown error in a coroutine';
		Lua.settop(T, 0);
		status = FAILED;
		release();
		if (owner != null)
			@:privateAccess owner.report(lastError);
		return [];
	}

	public function kill():Void
	{
		if (status == DEAD || status == FAILED)
			return;
		status = DEAD;
		release();
	}

	function release():Void
	{
		if (ref == LuaL.NOREF)
			return;
		final owner:Null<LuaState> = LuaState.byId(stateId);
		if (owner != null && !owner.closed)
			LuaL.unref(@:privateAccess owner.L, Lua.REGISTRYINDEX, ref);
		ref = LuaL.NOREF;
		thread = null;
	}

	function get_alive():Bool
	{
		final owner:Null<LuaState> = LuaState.byId(stateId);
		return thread != null && ref != LuaL.NOREF && owner != null && !owner.closed && (status == SUSPENDED || status == RUNNING);
	}
}
#end
