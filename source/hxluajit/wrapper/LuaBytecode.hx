package hxluajit.wrapper;

#if cpp
import hxluajit.Lua;
import hxluajit.LuaL;
import hxluajit.Types;

/**
 * LuaJIT bytecode helpers that work on any `lua_State`, including ones not made by `LuaState`.
 * Only load bytecode the game compiled itself: crafted bytecode can break out of a sandbox.
 */
@:cppFileCode('
#include <string>
#include <string.h>

static int __hxluajit_bytecode_writer(lua_State *L, const void *p, size_t size, void *data)
{
	((std::string *)data)->append((const char *)p, size);
	return 0;
}
')
@:unreflective
class LuaBytecode
{
	/**
	 * Compiles `code` and returns its bytecode, or null with the error message in `error[0]` when it does not parse.
	 */
	public static function compile(L:cpp.RawPointer<Lua_State>, code:String, chunkName:String, ?error:Array<String>):Null<haxe.io.Bytes>
	{
		if (LuaL.loadbuffer(L, code, haxe.io.Bytes.ofString(code).length, chunkName) != Lua.OK)
		{
			if (error != null)
				error[0] = popString(L);
			else
				Lua.pop(L, 1);
			return null;
		}
		final bytes:haxe.io.Bytes = dumpTop(L);
		Lua.pop(L, 1);
		return bytes;
	}

	/**
	 * The bytecode of the Lua function on top of the stack, which stays there.
	 */
	public static function dumpTop(L:cpp.RawPointer<Lua_State>):haxe.io.Bytes
	{
		var size:Int = 0;
		untyped __cpp__('std::string __dump; lua_dump({0}, __hxluajit_bytecode_writer, &__dump); {1} = (int)__dump.size()', L, size);
		final bytes:haxe.io.Bytes = haxe.io.Bytes.alloc(size);
		final data = bytes.getData();
		untyped __cpp__('if ({1} > 0) memcpy({0}->getBase(), __dump.data(), {1})', data, size);
		return bytes;
	}

	/**
	 * Loads bytecode as a function on top of the stack. Returns the Lua status, `Lua.OK` when it loaded.
	 */
	public static function load(L:cpp.RawPointer<Lua_State>, bytes:haxe.io.Bytes, chunkName:String):Int
	{
		if (bytes == null || bytes.length == 0)
			return -1;
		final data = bytes.getData();
		return untyped __cpp__('luaL_loadbuffer({0}, (const char *){1}->getBase(), (size_t){2}, {3}.utf8_str())', L, data, bytes.length, chunkName);
	}

	/**
	 * Loads `code` as a function on top of the stack through a bytecode cache in `folder`, keyed by the code,
	 * the chunk name and the LuaJIT build. Returns the Lua status; on a syntax error the message is on the stack,
	 * like `luaL_loadbuffer`. Keep `folder` somewhere scripts and mods can not write.
	 */
	public static function loadCached(L:cpp.RawPointer<Lua_State>, code:String, chunkName:String, folder:String):Int
	{
		#if sys
		final path:String = haxe.io.Path.join([folder, haxe.crypto.Md5.encode(buildKey() + '\n' + chunkName + '\n' + code) + '.ljbc']);
		if (sys.FileSystem.exists(path))
		{
			final cached:Null<haxe.io.Bytes> = try sys.io.File.getBytes(path) catch (_:Dynamic) null;
			if (cached != null && load(L, cached, chunkName) == Lua.OK)
				return Lua.OK;
			if (cached != null)
				Lua.pop(L, 1);
		}
		final status:Int = LuaL.loadbuffer(L, code, haxe.io.Bytes.ofString(code).length, chunkName);
		if (status != Lua.OK)
			return status;
		try
		{
			final bytes:haxe.io.Bytes = dumpTop(L);
			if (!sys.FileSystem.exists(folder))
				sys.FileSystem.createDirectory(folder);
			sys.io.File.saveBytes(path + '.tmp', bytes);
			if (sys.FileSystem.exists(path))
				sys.FileSystem.deleteFile(path);
			sys.FileSystem.rename(path + '.tmp', path);
		}
		catch (_:Dynamic) {}
		return Lua.OK;
		#else
		return LuaL.loadbuffer(L, code, haxe.io.Bytes.ofString(code).length, chunkName);
		#end
	}

	/**
	 * Deletes cached files in `folder` that were not used for `maxAgeDays` days.
	 */
	public static function trimCache(folder:String, maxAgeDays:Float = 30):Int
	{
		var removed:Int = 0;
		#if sys
		if (!sys.FileSystem.exists(folder))
			return 0;
		final oldest:Float = Date.now().getTime() - maxAgeDays * 86400000;
		for (name in sys.FileSystem.readDirectory(folder))
		{
			if (!StringTools.endsWith(name, '.ljbc'))
				continue;
			final path:String = haxe.io.Path.join([folder, name]);
			try
			{
				if (sys.FileSystem.stat(path).mtime.getTime() < oldest)
				{
					sys.FileSystem.deleteFile(path);
					removed++;
				}
			}
			catch (_:Dynamic) {}
		}
		#end
		return removed;
	}

	/**
	 * Text that changes when cached bytecode can no longer be loaded: the LuaJIT version and pointer size.
	 */
	public static function buildKey():String
	{
		final version:cpp.ConstCharStar = untyped __cpp__('LUAJIT_VERSION');
		return version.toString() + ':' + (untyped __cpp__('(int)sizeof(void *)') : Int);
	}

	static function popString(L:cpp.RawPointer<Lua_State>):String
	{
		final value:cpp.ConstCharStar = Lua.tostring(L, -1);
		final text:String = value == null ? 'unknown error' : value.toString();
		Lua.pop(L, 1);
		return text;
	}
}
#end
