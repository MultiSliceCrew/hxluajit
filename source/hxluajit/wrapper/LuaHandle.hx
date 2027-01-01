package hxluajit.wrapper;

#if cpp
import hxluajit.LuaL;
import hxluajit.Types;

@:headerCode('#include <atomic>')
@:cppFileCode('
namespace
{
	struct LostReference
	{
		int owner;
		int reference;
		LostReference *next;
	};

	std::atomic<LostReference *> lostReferences(nullptr);

	void giveBack(LostReference *first, LostReference *last)
	{
		LostReference *head = lostReferences.load(std::memory_order_relaxed);
		do
			last->next = head;
		while (!lostReferences.compare_exchange_weak(head, first, std::memory_order_release, std::memory_order_relaxed));
	}

	void referenceLost(::Dynamic object)
	{
		::hxluajit::wrapper::LuaHandle_obj *handle = (::hxluajit::wrapper::LuaHandle_obj *)object.mPtr;
		if (handle->ref < 0)
			return;
		LostReference *lost = (LostReference *)malloc(sizeof(LostReference));
		if (lost == NULL)
			return;
		lost->owner = handle->owner;
		lost->reference = handle->ref;
		giveBack(lost, lost);
	}
}
')
@:unreflective
class LuaHandle
{
	static var owners:Int = 0;

	public final owner:Int;

	public var ref(default, null):Int;

	public var released(get, never):Bool;

	public function new(owner:Int, ref:Int)
	{
		this.owner = owner;
		this.ref = ref;
		if (ref >= 0)
			watch(this);
	}

	static function watch(handle:LuaHandle):Void
	{
		untyped __cpp__('_hx_set_finalizer({0}, referenceLost)', handle);
	}

	public static function newOwner():Int
	{
		return ++owners;
	}

	inline function get_released():Bool
	{
		return ref == LuaL.NOREF;
	}

	public extern inline function release(L:cpp.RawPointer<Lua_State>):Void
	{
		releaseIn(cpp.Pointer.fromRaw(L));
	}

	public static extern inline function collect(owner:Int, L:cpp.RawPointer<Lua_State>):Int
	{
		return collectIn(owner, cpp.Pointer.fromRaw(L));
	}

	function releaseIn(state:cpp.Pointer<Lua_State>):Void
	{
		if (released)
			return;
		if (state != null)
			LuaL.unref(state.raw, Lua.REGISTRYINDEX, ref);
		ref = LuaL.NOREF;
	}

	static function collectIn(owner:Int, state:cpp.Pointer<Lua_State>):Int
	{
		var count:Int = 0;
		untyped __cpp__('
		if (lostReferences.load(std::memory_order_relaxed) == NULL)
			return 0;
		LostReference *list = lostReferences.exchange(nullptr, std::memory_order_acquire);
		LostReference *first = NULL;
		LostReference *last = NULL;
		while (list != NULL)
		{
			LostReference *next = list->next;
			if (list->owner == {0})
			{
				if ({1}.ptr != NULL)
					luaL_unref({1}.ptr, LUA_REGISTRYINDEX, list->reference);
				free(list);
				{2}++;
			}
			else
			{
				if (last == NULL)
					last = list;
				list->next = first;
				first = list;
			}
			list = next;
		}
		if (first != NULL)
			giveBack(first, last)', owner, state, count);
		return count;
	}
}
#end
