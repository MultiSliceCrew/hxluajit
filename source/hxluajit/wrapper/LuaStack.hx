package hxluajit.wrapper;

#if cpp
import hxluajit.Lua;
import hxluajit.Types;

@:unreflective
class LuaStack
{
	public static function typeName(L:cpp.RawPointer<Lua_State>, index:Int):String
	{
		var name:cpp.ConstCharStar = Lua.typename(L, Lua.type(L, index));
		return name == null ? 'unknown' : name.toString();
	}

	public static function describe(L:cpp.RawPointer<Lua_State>, index:Int):String
	{
		var type:Int = Lua.type(L, index);
		if (type == Lua.TNIL)
			return 'nil';
		if (type == Lua.TBOOLEAN)
			return Lua.toboolean(L, index) != 0 ? 'true' : 'false';
		if (type == Lua.TNUMBER)
			return Std.string(Lua.tonumber(L, index));
		if (type == Lua.TSTRING)
		{
			var value:cpp.ConstCharStar = Lua.tostring(L, index);
			var text:String = value == null ? '' : value.toString();
			return '"' + (text.length > 40 ? text.substr(0, 40) + '...' : text) + '"';
		}
		if (type == Lua.TTABLE)
			return 'table(' + Std.int(cast Lua.objlen(L, index)) + ')';
		return typeName(L, index);
	}

	public static function dump(L:cpp.RawPointer<Lua_State>):String
	{
		var top:Int = Lua.gettop(L);
		if (top == 0)
			return '(empty)';
		var lines:Array<String> = [];
		for (i in 1...top + 1)
			lines.push('[' + i + '] ' + describe(L, i));
		return lines.join('\n');
	}

	public static inline function size(L:cpp.RawPointer<Lua_State>):Int
	{
		return Lua.gettop(L);
	}

	public static function reset(L:cpp.RawPointer<Lua_State>, top:Int = 0):Void
	{
		Lua.settop(L, top);
	}
}
#end
