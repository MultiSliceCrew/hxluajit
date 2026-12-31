package hxluajit.wrapper;

#if cpp
import hxluajit.Types;

@:unreflective
class LuaStrings
{
	public static function read(L:cpp.RawPointer<Lua_State>, index:Int):Null<String>
	{
		var result:Null<String> = null;
		untyped __cpp__('size_t length = 0; const char *text = lua_tolstring({0}, {1}, &length); if (text != NULL) {2} = ::String::create(text, (int)length)', L, index,
			result);
		return result;
	}

	public static function push(L:cpp.RawPointer<Lua_State>, value:Null<String>):Void
	{
		if (value == null)
		{
			Lua.pushnil(L);
			return;
		}
		untyped __cpp__('hx::strbuf buffer; int length = 0; const char *text = {1}.utf8_str(&buffer, false, &length); lua_pushlstring({0}, text, (size_t)length)', L,
			value);
	}

	public static function readBytes(L:cpp.RawPointer<Lua_State>, index:Int):Null<haxe.io.Bytes>
	{
		var length:Int = -1;
		untyped __cpp__('size_t size = 0; if (lua_tolstring({0}, {1}, &size) != NULL) {2} = (int)size', L, index, length);
		if (length < 0)
			return null;
		final bytes:haxe.io.Bytes = haxe.io.Bytes.alloc(length);
		if (length > 0)
			untyped __cpp__('memcpy(&{2}->b[0], lua_tolstring({0}, {1}, NULL), {3})', L, index, bytes, length);
		return bytes;
	}

	public static function pushBytes(L:cpp.RawPointer<Lua_State>, bytes:haxe.io.Bytes, offset:Int = 0, length:Int = -1):Void
	{
		if (length < 0)
			length = bytes.length - offset;
		if (offset < 0 || length < 0 || offset + length > bytes.length)
			throw 'out of bounds';
		if (length == 0)
			untyped __cpp__('lua_pushlstring({0}, "", 0)', L);
		else
			untyped __cpp__('lua_pushlstring({0}, (const char *)&{1}->b[{2}], {3})', L, bytes, offset, length);
	}
}
#end
