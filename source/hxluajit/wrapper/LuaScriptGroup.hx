package hxluajit.wrapper;

#if cpp
@:unreflective
class LuaScriptGroup
{
	public final scripts:Array<LuaState> = [];

	public var sandboxed:Bool;

	public var timeLimit:Float = 0;

	public var onError:Null<(script:LuaState, message:String) -> Void> = null;

	public var onPrint:Null<(script:LuaState, text:String) -> Void> = null;

	final names:Map<Int, String> = [];

	final globals:Map<String, Dynamic> = [];

	final callbacks:Map<String, Array<Dynamic>->Dynamic> = [];

	public function new(sandboxed:Bool = false)
	{
		this.sandboxed = sandboxed;
	}

	public function create(?name:String):LuaState
	{
		final script = new LuaState(true, sandboxed);
		add(script, name);
		return script;
	}

	public function loadFile(path:String):Null<LuaState>
	{
		final script = create(path);
		if (script.doFile(path))
			return script;
		remove(script, true);
		return null;
	}

	public function loadString(code:String, ?name:String):Null<LuaState>
	{
		final script = create(name);
		if (script.doString(code, name))
			return script;
		remove(script, true);
		return null;
	}

	public function add(script:LuaState, ?name:String):LuaState
	{
		if (scripts.indexOf(script) >= 0)
			return script;
		scripts.push(script);
		if (name != null)
			names.set(script.id, name);
		if (timeLimit > 0)
			script.timeLimit = timeLimit;
		script.onError = message -> if (onError != null) onError(script, message);
		script.onPrint = text -> if (onPrint != null) onPrint(script, text) else Sys.println(text);
		for (key => value in globals)
			script.set(key, value);
		for (key => callback in callbacks)
			script.addCallback(key, callback);
		return script;
	}

	public function remove(script:LuaState, close:Bool = true):Bool
	{
		if (!scripts.remove(script))
			return false;
		names.remove(script.id);
		if (close)
			script.close();
		return true;
	}

	public function nameOf(script:LuaState):Null<String>
	{
		return names.get(script.id);
	}

	public function find(name:String):Null<LuaState>
	{
		for (script in scripts)
			if (names.get(script.id) == name)
				return script;
		return null;
	}

	public function set(name:String, value:Dynamic):Void
	{
		globals.set(name, value);
		for (script in alive())
			script.set(name, value);
	}

	public function addCallback(name:String, callback:Array<Dynamic>->Dynamic):Void
	{
		callbacks.set(name, callback);
		for (script in alive())
			script.addCallback(name, callback);
	}

	public function call(name:String, ?args:Array<Dynamic>):Array<Dynamic>
	{
		return [for (script in alive()) if (script.hasFunction(name)) script.call(name, args)];
	}

	public function callUntil(name:String, stopValue:Dynamic, ?args:Array<Dynamic>, ?ignoreValue:Dynamic):Dynamic
	{
		var last:Dynamic = ignoreValue;
		for (script in alive())
		{
			if (!script.hasFunction(name))
				continue;
			final result:Dynamic = script.call(name, args);
			if (result == null || result == ignoreValue)
				continue;
			last = result;
			if (result == stopValue)
				return result;
		}
		return last;
	}

	public function any(name:String, ?args:Array<Dynamic>):Bool
	{
		for (result in call(name, args))
			if (result == true)
				return true;
		return false;
	}

	public function hasFunction(name:String):Bool
	{
		for (script in alive())
			if (script.hasFunction(name))
				return true;
		return false;
	}

	public function memoryKB():Float
	{
		var total:Float = 0;
		for (script in alive())
			total += script.memoryKB();
		return total;
	}

	public function collect():Void
	{
		for (script in alive())
			script.collect();
	}

	public function closeAll():Void
	{
		for (script in scripts)
			if (!script.closed)
				script.close();
		scripts.resize(0);
		names.clear();
	}

	function alive():Array<LuaState>
	{
		var i:Int = scripts.length;
		while (i-- > 0)
		{
			if (!scripts[i].closed)
				continue;
			names.remove(scripts[i].id);
			scripts.splice(i, 1);
		}
		return scripts.copy();
	}
}
#end
