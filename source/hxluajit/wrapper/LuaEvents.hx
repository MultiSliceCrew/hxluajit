package hxluajit.wrapper;

#if cpp
@:unreflective
class LuaEvents
{
	static final SOURCE:String = "
local handlers = {}
local events = {}

local function add(name, fn, priority, once)
  if type(fn) ~= 'function' then error('events: handler must be a function', 3) end
  local list = handlers[name]
  if list == nil then list = {} handlers[name] = list end
  local entry = { fn = fn, priority = priority or 0, once = once }
  local index = #list + 1
  for i = 1, #list do
    if list[i].priority < entry.priority then index = i break end
  end
  table.insert(list, index, entry)
  return fn
end

function events.on(name, fn, priority) return add(name, fn, priority, false) end
function events.once(name, fn, priority) return add(name, fn, priority, true) end

function events.off(name, fn)
  local list = handlers[name]
  if list == nil then return 0 end
  local removed = 0
  for i = #list, 1, -1 do
    if fn == nil or list[i].fn == fn then table.remove(list, i) removed = removed + 1 end
  end
  if #list == 0 then handlers[name] = nil end
  return removed
end

function events.count(name)
  local list = handlers[name]
  return list and #list or 0
end

function events.clear() handlers = {} end

function events.dispatch(name, ...)
  local list = handlers[name]
  if list == nil then return 0, nil end
  local snapshot = {}
  for i = 1, #list do snapshot[i] = list[i] end
  local called, cancelled = 0, false
  for i = 1, #snapshot do
    local entry = snapshot[i]
    if entry.once then
      for j = #list, 1, -1 do
        if list[j] == entry then table.remove(list, j) end
      end
      if #list == 0 and handlers[name] == list then handlers[name] = nil end
    end
    local result = entry.fn(...)
    called = called + 1
    if result == false then cancelled = true break end
  end
  return called, cancelled
end

function events.emit(name, ...)
  local called, cancelled = events.dispatch(name, ...)
  if __hxevents_forward ~= nil then
    local forwarded = __hxevents_forward(name, ...)
    if forwarded == false then cancelled = true end
  end
  return not cancelled
end

function __hxevents_count(name)
  return events.count(name)
end

function __hxevents_dispatch(name, args)
  local called, cancelled = events.dispatch(name, unpack(args or {}))
  return { called = called, cancelled = cancelled }
end

return events
";

	public var state(default, null):LuaState;
	public var globalName(default, null):String;

	final listeners:Map<String, Array<Array<Dynamic>->Dynamic>> = [];

	public function new(state:LuaState, globalName:String = "events")
	{
		this.state = state;
		this.globalName = globalName;
		state.addCallback("__hxevents_forward", args -> forward(args));
		state.doString(globalName + " = (function()\n" + SOURCE + "\nend)()", "events");
	}

	public function emit(name:String, ?args:Array<Dynamic>):Bool
	{
		if (state.closed)
			return true;
		final result:Dynamic = state.call("__hxevents_dispatch", [name, args ?? []]);
		return result == null || Reflect.field(result, "cancelled") != true;
	}

	public function scriptHandlers(name:String):Int
	{
		final value:Dynamic = state.call("__hxevents_count", [name]);
		return value == null ? 0 : Std.int(value);
	}

	public function on(name:String, listener:Array<Dynamic>->Dynamic):Void
	{
		var list = listeners.get(name);
		if (list == null)
		{
			list = [];
			listeners.set(name, list);
		}
		list.push(listener);
	}

	public function off(name:String, ?listener:Array<Dynamic>->Dynamic):Void
	{
		if (listener == null)
		{
			listeners.remove(name);
			return;
		}
		final list = listeners.get(name);
		if (list != null)
			list.remove(listener);
	}

	function forward(args:Array<Dynamic>):Dynamic
	{
		if (args.length == 0)
			return null;
		final name:String = Std.string(args[0]);
		final list = listeners.get(name);
		if (list == null)
			return null;
		final rest = args.slice(1);
		var cancelled = false;
		for (listener in list.copy())
			if (listener(rest) == false)
				cancelled = true;
		return cancelled ? false : null;
	}
}
#end
