package hxluajit.wrapper;

#if cpp
import hxluajit.Lua;
import hxluajit.LuaL;
import hxluajit.Types;

@:unreflective
class LuaConverter
{
	public static var maxDepth:Int = 16;

	public static var functionReferences:Bool = true;

	public static var objectProxies:Bool = false;

	public static function stateIdOf(L:cpp.RawPointer<Lua_State>):Int
	{
		Lua.getfield(L, Lua.REGISTRYINDEX, LuaState.REGISTRY_KEY);
		final id:Int = Lua.type(L, -1) == Lua.TNUMBER ? Std.int(Lua.tonumber(L, -1)) : 0;
		Lua.pop(L, 1);
		return id;
	}

	public static function toHaxe(L:cpp.RawPointer<Lua_State>, index:Int, depth:Int = 0):Dynamic
	{
		switch (Lua.type(L, index))
		{
			case type if (type == Lua.TBOOLEAN):
				return Lua.toboolean(L, index) != 0;
			case type if (type == Lua.TNUMBER):
				final value:Float = Lua.tonumber(L, index);
				if (value == Math.ffloor(value) && Math.abs(value) <= 2147483647)
					return Std.int(value);
				return value;
			case type if (type == Lua.TSTRING):
				return LuaStrings.read(L, index) ?? '';
			case type if (type == Lua.TTABLE):
				return depth >= maxDepth ? null : tableToHaxe(L, Lua.absindex(L, index), depth);
			case type if (type == Lua.TFUNCTION):
				if (!functionReferences)
					return null;
				final stateId:Int = stateIdOf(L);
				if (stateId == 0)
					return null;
				Lua.pushvalue(L, index);
				return new LuaFunction(stateId, LuaL.ref(L, Lua.REGISTRYINDEX));
			case type if (type == Lua.TUSERDATA):
				return LuaObject.toHaxe(L, index);
			default:
				return null;
		}
	}

	static function tableToHaxe(L:cpp.RawPointer<Lua_State>, index:Int, depth:Int):Dynamic
	{
		final length:Int = Lua.rawlen(L, index);
		var count:Int = 0;
		var isArray:Bool = true;
		Lua.pushnil(L);
		while (Lua.next(L, index) != 0)
		{
			count++;
			if (Lua.type(L, -2) != Lua.TNUMBER)
				isArray = false;
			Lua.pop(L, 1);
		}

		if (isArray && count == length)
		{
			final array:Array<Dynamic> = [];
			for (i in 1...length + 1)
			{
				Lua.rawgeti(L, index, i);
				array.push(toHaxe(L, -1, depth + 1));
				Lua.pop(L, 1);
			}
			return array;
		}

		final object:Dynamic = {};
		Lua.pushnil(L);
		while (Lua.next(L, index) != 0)
		{
			final keyType:Int = Lua.type(L, -2);
			var key:Null<String> = null;
			if (keyType == Lua.TSTRING)
				key = LuaStrings.read(L, -2);
			else if (keyType == Lua.TNUMBER)
			{
				final number:Float = Lua.tonumber(L, -2);
				key = number == Math.ffloor(number) ? Std.string(Std.int(number)) : Std.string(number);
			}
			if (key != null)
				Reflect.setField(object, key, toHaxe(L, -1, depth + 1));
			Lua.pop(L, 1);
		}
		return object;
	}

	public static function push(L:cpp.RawPointer<Lua_State>, value:Dynamic, depth:Int = 0):Void
	{
		if (value == null || depth > maxDepth)
		{
			Lua.pushnil(L);
			return;
		}

		if (Std.isOfType(value, Bool))
		{
			Lua.pushboolean(L, value ? 1 : 0);
			return;
		}

		if (Std.isOfType(value, Int))
		{
			Lua.pushinteger(L, (value : Int));
			return;
		}

		if (Std.isOfType(value, Float))
		{
			Lua.pushnumber(L, (value : Float));
			return;
		}

		if (Std.isOfType(value, String))
		{
			LuaStrings.push(L, (value : String));
			return;
		}

		if (Std.isOfType(value, LuaFunction))
		{
			final reference:LuaFunction = value;
			if (reference.stateId == stateIdOf(L))
				LuaFunction.pushTo(reference, cpp.Pointer.fromRaw(L));
			else
				Lua.pushnil(L);
			return;
		}

		if (Reflect.isFunction(value))
		{
			final owner:Null<LuaState> = LuaState.byId(stateIdOf(L));
			if (owner == null)
				Lua.pushnil(L);
			else
				@:privateAccess LuaState.pushHaxeFunction(owner, cpp.Pointer.fromRaw(L), args -> Reflect.callMethod(null, value, args));
			return;
		}

		if (Std.isOfType(value, Array))
		{
			final array:Array<Dynamic> = value;
			Lua.createtable(L, array.length, 0);
			for (i in 0...array.length)
			{
				push(L, array[i], depth + 1);
				Lua.rawseti(L, -2, i + 1);
			}
			return;
		}

		if (Std.isOfType(value, haxe.ds.StringMap))
		{
			final map:haxe.ds.StringMap<Dynamic> = value;
			Lua.newtable(L);
			for (key => item in map)
			{
				LuaStrings.push(L, key);
				push(L, item, depth + 1);
				Lua.rawset(L, -3);
			}
			return;
		}

		if (Std.isOfType(value, haxe.ds.IntMap))
		{
			final map:haxe.ds.IntMap<Dynamic> = value;
			Lua.newtable(L);
			for (key => item in map)
			{
				push(L, item, depth + 1);
				Lua.rawseti(L, -2, key);
			}
			return;
		}

		if (Reflect.isObject(value) && Type.getClass(value) == null)
		{
			final fields:Array<String> = Reflect.fields(value);
			Lua.createtable(L, 0, fields.length);
			for (field in fields)
			{
				LuaStrings.push(L, field);
				push(L, Reflect.field(value, field), depth + 1);
				Lua.rawset(L, -3);
			}
			return;
		}

		if (Std.isOfType(value, LuaObject.LuaObjectRef))
		{
			LuaObject.push(L, (cast value : LuaObject.LuaObjectRef).object);
			return;
		}

		if (objectProxies && LuaObject.shouldProxy(value))
		{
			LuaObject.push(L, value);
			return;
		}

		if (Std.isOfType(value, haxe.io.Bytes))
		{
			LuaStrings.pushBytes(L, value);
			return;
		}

		if (haxe.Int64.isInt64(value))
		{
			final number:haxe.Int64 = value;
			Lua.pushnumber(L, number.high * 4294967296.0 + (number.low < 0 ? number.low + 4294967296.0 : number.low));
			return;
		}

		LuaStrings.push(L, Std.string(value));
	}
}
#end
