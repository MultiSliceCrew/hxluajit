package hxluajit.wrapper;

#if cpp
import hxluajit.Lua;
import hxluajit.LuaL;
import hxluajit.Types;

@:cppFileCode('
#define HXLUAJIT_OBJECT_META "hxluajit.object"

static int __hxluajit_object_index(lua_State *L)
{
	return ::hxluajit::wrapper::LuaObject_obj::index(::cpp::Pointer< lua_State >(L));
}

static int __hxluajit_object_newindex(lua_State *L)
{
	return ::hxluajit::wrapper::LuaObject_obj::newIndex(::cpp::Pointer< lua_State >(L));
}

static int __hxluajit_object_tostring(lua_State *L)
{
	return ::hxluajit::wrapper::LuaObject_obj::toString(::cpp::Pointer< lua_State >(L));
}

static int __hxluajit_object_gc(lua_State *L)
{
	return ::hxluajit::wrapper::LuaObject_obj::collect(::cpp::Pointer< lua_State >(L));
}

static int __hxluajit_object_eq(lua_State *L)
{
	return ::hxluajit::wrapper::LuaObject_obj::equals(::cpp::Pointer< lua_State >(L));
}

static int __hxluajit_object_len(lua_State *L)
{
	return ::hxluajit::wrapper::LuaObject_obj::length(::cpp::Pointer< lua_State >(L));
}

static int __hxluajit_object_call(lua_State *L)
{
	return ::hxluajit::wrapper::LuaObject_obj::invoke(::cpp::Pointer< lua_State >(L));
}

static int __hxluajit_object_method(lua_State *L)
{
	return ::hxluajit::wrapper::LuaObject_obj::method(::cpp::Pointer< lua_State >(L));
}

static int __hxluajit_object_id(lua_State *L, int index)
{
	void *data = lua_touserdata(L, index);
	if (data == NULL || !lua_getmetatable(L, index))
		return -1;
	luaL_getmetatable(L, HXLUAJIT_OBJECT_META);
	int same = lua_rawequal(L, -1, -2);
	lua_pop(L, 2);
	return same ? *((int *)data) : -1;
}

static void __hxluajit_object_cache(lua_State *L)
{
	lua_getfield(L, LUA_REGISTRYINDEX, "hxluajit.objects");
	if (lua_istable(L, -1))
		return;
	lua_pop(L, 1);
	lua_newtable(L);
	lua_newtable(L);
	lua_pushstring(L, "v");
	lua_setfield(L, -2, "__mode");
	lua_setmetatable(L, -2);
	lua_pushvalue(L, -1);
	lua_setfield(L, LUA_REGISTRYINDEX, "hxluajit.objects");
}

static int __hxluajit_object_state(lua_State *L)
{
	static int last = 0;
	lua_getfield(L, LUA_REGISTRYINDEX, "hxluajit.state");
	int state = (int)lua_tonumber(L, -1);
	lua_pop(L, 1);
	if (state != 0)
		return state;
	state = ++last;
	lua_pushnumber(L, state);
	lua_setfield(L, LUA_REGISTRYINDEX, "hxluajit.state");
	return state;
}

static bool __hxluajit_object_find(lua_State *L, int id)
{
	__hxluajit_object_cache(L);
	lua_rawgeti(L, -1, id);
	lua_remove(L, -2);
	if (lua_type(L, -1) == LUA_TUSERDATA)
		return true;
	lua_pop(L, 1);
	return false;
}

static void __hxluajit_object_new(lua_State *L, int id)
{
	int *slot = (int *)lua_newuserdata(L, sizeof(int));
	*slot = id;
	if (luaL_newmetatable(L, HXLUAJIT_OBJECT_META))
	{
		lua_pushcfunction(L, __hxluajit_object_index);
		lua_setfield(L, -2, "__index");
		lua_pushcfunction(L, __hxluajit_object_newindex);
		lua_setfield(L, -2, "__newindex");
		lua_pushcfunction(L, __hxluajit_object_tostring);
		lua_setfield(L, -2, "__tostring");
		lua_pushcfunction(L, __hxluajit_object_gc);
		lua_setfield(L, -2, "__gc");
		lua_pushcfunction(L, __hxluajit_object_eq);
		lua_setfield(L, -2, "__eq");
		lua_pushcfunction(L, __hxluajit_object_len);
		lua_setfield(L, -2, "__len");
		lua_pushcfunction(L, __hxluajit_object_call);
		lua_setfield(L, -2, "__call");
		lua_pushstring(L, "hxobject");
		lua_setfield(L, -2, "__metatable");
	}
	lua_setmetatable(L, -2);
	__hxluajit_object_cache(L);
	lua_pushvalue(L, -2);
	lua_rawseti(L, -2, id);
	lua_pop(L, 1);
}

static void __hxluajit_object_push_method(lua_State *L, int id, const char *name)
{
	lua_pushnumber(L, id);
	lua_pushstring(L, name);
	lua_pushcclosure(L, __hxluajit_object_method, 2);
}
')
@:unreflective
class LuaObject
{
	public static var pushHandler:Null<(cpp.Pointer<Lua_State>, Dynamic) -> Void> = null;

	public static var readHandler:Null<(cpp.Pointer<Lua_State>, Int) -> Dynamic> = null;

	public static var onError:Null<String->Void> = null;

	public static var canRead:Null<(Dynamic, String) -> Bool> = null;

	public static var canWrite:Null<(Dynamic, String) -> Bool> = null;

	public static var blockedFields:Array<String> = ['__class__', '__super__', '__meta__'];

	public static var live(get, never):Int;

	static final objects:Map<Int, Dynamic> = [];

	static final known:Map<Int, LuaKnownObjects> = [];

	static final homes:Map<Int, Int> = [];

	static var count:Int = 0;

	static var nextId:Int = 1;

	static function get_live():Int
	{
		return count;
	}

	public static function wrap(object:Dynamic):LuaObjectRef
	{
		return new LuaObjectRef(object);
	}

	public static function shouldProxy(value:Dynamic):Bool
	{
		if (value == null || Std.isOfType(value, String) || Std.isOfType(value, Bool) || Std.isOfType(value, Float) || Std.isOfType(value, Int))
			return false;
		if (Std.isOfType(value, LuaFunction) || Reflect.isFunction(value))
			return false;
		if (Std.isOfType(value, Array))
			return true;
		return Type.getClass(value) != null;
	}

	public static function push(L:cpp.RawPointer<Lua_State>, object:Dynamic):Void
	{
		if (object == null)
		{
			Lua.pushnil(L);
			return;
		}
		final state:Int = untyped __cpp__('__hxluajit_object_state({0})', L);
		var list:Null<LuaKnownObjects> = known.get(state);
		if (list == null)
			known.set(state, list = new LuaKnownObjects());
		final identified:Bool = !Reflect.isFunction(object);
		if (identified)
		{
			final existing:Null<Int> = list.ids.get(object);
			if (existing != null && (untyped __cpp__('__hxluajit_object_find({0}, {1})', L, existing) : Bool))
				return;
		}
		final id:Int = nextId++;
		objects.set(id, object);
		if (identified)
		{
			list.ids.set(object, id);
			list.size++;
			homes.set(id, state);
		}
		count++;
		untyped __cpp__('__hxluajit_object_new({0}, {1})', L, id);
	}

	public static function idAt(L:cpp.RawPointer<Lua_State>, index:Int):Int
	{
		if (Lua.type(L, index) != Lua.TUSERDATA)
			return -1;
		return untyped __cpp__('__hxluajit_object_id({0}, {1})', L, index);
	}

	public static function isObject(L:cpp.RawPointer<Lua_State>, index:Int):Bool
	{
		return idAt(L, index) >= 0;
	}

	public static function toHaxe(L:cpp.RawPointer<Lua_State>, index:Int):Dynamic
	{
		final id:Int = idAt(L, index);
		return id < 0 ? null : objects.get(id);
	}

	public static function clear():Void
	{
		objects.clear();
		known.clear();
		homes.clear();
		count = 0;
	}

	static function pushValue(L:cpp.RawPointer<Lua_State>, value:Dynamic):Void
	{
		if (Std.isOfType(value, LuaObjectRef))
		{
			push(L, (cast value : LuaObjectRef).object);
			return;
		}
		if (shouldProxy(value))
		{
			push(L, value);
			return;
		}
		if (pushHandler != null)
			pushHandler(cpp.Pointer.fromRaw(L), value);
		else
			LuaConverter.push(L, value);
	}

	static function readValue(L:cpp.RawPointer<Lua_State>, index:Int):Dynamic
	{
		final id:Int = idAt(L, index);
		if (id >= 0)
			return objects.get(id);
		return readHandler != null ? readHandler(cpp.Pointer.fromRaw(L), index) : LuaConverter.toHaxe(L, index);
	}

	static function fail(message:String):Int
	{
		if (onError != null)
			onError(message);
		return 0;
	}

	static function keyAt(L:cpp.RawPointer<Lua_State>, index:Int):Null<String>
	{
		final type:Int = Lua.type(L, index);
		if (type == Lua.TSTRING)
			return LuaStrings.read(L, index);
		if (type == Lua.TNUMBER)
			return Std.string(Std.int(Lua.tonumber(L, index)));
		return null;
	}

	static function allowed(object:Dynamic, field:String, write:Bool):Bool
	{
		if (blockedFields.indexOf(field) != -1)
			return false;
		final check = write ? canWrite : canRead;
		return check == null || check(object, field);
	}

	public static function index(ptr:cpp.Pointer<Lua_State>):Int
	{
		final L:cpp.RawPointer<Lua_State> = ptr.raw;
		final id:Int = idAt(L, 1);
		final object:Dynamic = objects.get(id);
		final key:Null<String> = keyAt(L, 2);
		if (object == null || key == null)
			return 0;
		try
		{
			if (Std.isOfType(object, Array) && Lua.type(L, 2) == Lua.TNUMBER)
			{
				final array:Array<Dynamic> = object;
				pushValue(L, array[Std.int(Lua.tonumber(L, 2)) - 1]);
				return 1;
			}
			if (!allowed(object, key, false))
				return 0;
			if (key == 'new' && Std.isOfType(object, Class))
			{
				untyped __cpp__('__hxluajit_object_push_method({0}, {1}, {2}.utf8_str())', L, id, key);
				return 1;
			}
			if (Std.isOfType(object, Array) && key == 'length')
			{
				Lua.pushinteger(L, (object : Array<Dynamic>).length);
				return 1;
			}
			final value:Dynamic = Reflect.getProperty(object, key);
			if (Reflect.isFunction(value))
			{
				untyped __cpp__('__hxluajit_object_push_method({0}, {1}, {2}.utf8_str())', L, id, key);
				return 1;
			}
			pushValue(L, value);
			return 1;
		}
		catch (e:Dynamic)
		{
			return fail('cannot read $key: $e');
		}
	}

	public static function newIndex(ptr:cpp.Pointer<Lua_State>):Int
	{
		final L:cpp.RawPointer<Lua_State> = ptr.raw;
		final object:Dynamic = objects.get(idAt(L, 1));
		final key:Null<String> = keyAt(L, 2);
		if (object == null || key == null)
			return 0;
		try
		{
			final value:Dynamic = readValue(L, 3);
			if (Std.isOfType(object, Array) && Lua.type(L, 2) == Lua.TNUMBER)
			{
				(object : Array<Dynamic>)[Std.int(Lua.tonumber(L, 2)) - 1] = value;
				return 0;
			}
			if (!allowed(object, key, true))
				return fail('cannot write $key');
			Reflect.setProperty(object, key, value);
		}
		catch (e:Dynamic)
		{
			return fail('cannot write $key: $e');
		}
		return 0;
	}

	public static function method(ptr:cpp.Pointer<Lua_State>):Int
	{
		final L:cpp.RawPointer<Lua_State> = ptr.raw;
		final id:Int = Std.int(Lua.tonumber(L, Lua.upvalueindex(1)));
		final name:String = Lua.tostring(L, Lua.upvalueindex(2)).toString();
		final object:Dynamic = objects.get(id);
		if (object == null)
			return fail('$name: the object is gone');
		final top:Int = Lua.gettop(L);
		var first:Int = 1;
		if (top >= 1 && readValue(L, 1) == object)
			first = 2;
		final args:Array<Dynamic> = [for (i in first...top + 1) readValue(L, i)];
		try
		{
			if (name == 'new' && Std.isOfType(object, Class))
			{
				pushValue(L, Type.createInstance(object, args));
				return 1;
			}
			final fn:Dynamic = Reflect.getProperty(object, name);
			final result:Dynamic = Reflect.callMethod(object, fn, args);
			pushValue(L, result);
			return 1;
		}
		catch (e:Dynamic)
		{
			return fail('$name: $e');
		}
	}

	public static function invoke(ptr:cpp.Pointer<Lua_State>):Int
	{
		final L:cpp.RawPointer<Lua_State> = ptr.raw;
		final object:Dynamic = objects.get(idAt(L, 1));
		final top:Int = Lua.gettop(L);
		final args:Array<Dynamic> = [for (i in 2...top + 1) readValue(L, i)];
		if (object != null && Std.isOfType(object, Class))
		{
			try
			{
				pushValue(L, Type.createInstance(object, args));
				return 1;
			}
			catch (e:Dynamic)
			{
				return fail('cannot create ${Type.getClassName(object)}: $e');
			}
		}
		if (object == null || !Reflect.isFunction(object))
			return fail('the object cannot be called');
		try
		{
			pushValue(L, Reflect.callMethod(null, object, args));
			return 1;
		}
		catch (e:Dynamic)
		{
			return fail('call failed: $e');
		}
	}

	public static function toString(ptr:cpp.Pointer<Lua_State>):Int
	{
		final L:cpp.RawPointer<Lua_State> = ptr.raw;
		final object:Dynamic = objects.get(idAt(L, 1));
		var text:String = 'null';
		try
		{
			final cls = Type.getClass(object);
			text = cls != null ? Type.getClassName(cls) + ': ' + Std.string(object) : Std.string(object);
		}
		catch (e:Dynamic) {}
		Lua.pushstring(L, text);
		return 1;
	}

	public static function collect(ptr:cpp.Pointer<Lua_State>):Int
	{
		final id:Int = idAt(ptr.raw, 1);
		if (id < 0 || !objects.exists(id))
			return 0;
		final home:Null<Int> = homes.get(id);
		if (home != null)
		{
			final list:Null<LuaKnownObjects> = known.get(home);
			final object:Dynamic = objects.get(id);
			if (list != null)
			{
				if (list.ids.get(object) == id)
					list.ids.remove(object);
				if (--list.size <= 0)
					known.remove(home);
			}
			homes.remove(id);
		}
		objects.remove(id);
		count--;
		return 0;
	}

	public static function equals(ptr:cpp.Pointer<Lua_State>):Int
	{
		final L:cpp.RawPointer<Lua_State> = ptr.raw;
		final a:Dynamic = objects.get(idAt(L, 1));
		final b:Dynamic = objects.get(idAt(L, 2));
		Lua.pushboolean(L, a != null && a == b ? 1 : 0);
		return 1;
	}

	public static function length(ptr:cpp.Pointer<Lua_State>):Int
	{
		final L:cpp.RawPointer<Lua_State> = ptr.raw;
		final object:Dynamic = objects.get(idAt(L, 1));
		var size:Int = 0;
		if (Std.isOfType(object, Array))
			size = (object : Array<Dynamic>).length;
		else if (object != null)
		{
			final value:Dynamic = Reflect.getProperty(object, 'length');
			if (Std.isOfType(value, Int))
				size = value;
		}
		Lua.pushinteger(L, size);
		return 1;
	}
}

private class LuaKnownObjects
{
	public final ids:haxe.ds.ObjectMap<Dynamic, Int> = new haxe.ds.ObjectMap();

	public var size:Int = 0;

	public function new() {}
}

class LuaObjectRef
{
	public final object:Dynamic;

	public function new(object:Dynamic)
	{
		this.object = object;
	}
}
#end
