package hxluajit.wrapper;

#if (cpp && sys)
@:unreflective
class LuaHotReload
{
	public var interval:Float = 0.5;
	public var enabled:Bool = true;
	public var preserveGlobal:Null<String> = "state";
	public var onReload:Null<(script:LuaState, path:String) -> Void> = null;
	public var onFailed:Null<(script:LuaState, path:String, error:String) -> Void> = null;

	final watched:Array<{script:LuaState, path:String, stamp:Float, size:Int}> = [];
	var timer:Float = 0;

	public function new() {}

	public function watch(script:LuaState, path:String):Void
	{
		unwatch(script);
		watched.push({script: script, path: path, stamp: modified(path), size: sizeOf(path)});
	}

	public function unwatch(script:LuaState):Bool
	{
		for (entry in watched)
			if (entry.script == script)
			{
				watched.remove(entry);
				return true;
			}
		return false;
	}

	public function clear():Void
	{
		watched.resize(0);
	}

	public var count(get, never):Int;

	function get_count():Int
	{
		return watched.length;
	}

	public function update(elapsed:Float):Int
	{
		if (!enabled || watched.length == 0)
			return 0;
		timer += elapsed;
		if (timer < interval)
			return 0;
		timer = 0;
		return check();
	}

	public function check():Int
	{
		var reloaded = 0;
		for (entry in watched.copy())
		{
			if (entry.script.closed)
			{
				watched.remove(entry);
				continue;
			}
			final stamp = modified(entry.path);
			final size = sizeOf(entry.path);
			if (stamp < 0 || (stamp == entry.stamp && size == entry.size))
				continue;
			entry.stamp = stamp;
			entry.size = size;
			if (reload(entry.script, entry.path))
				reloaded++;
		}
		return reloaded;
	}

	public function reload(script:LuaState, path:String):Bool
	{
		final code = try sys.io.File.getContent(path) catch (_:Dynamic) null;
		if (code == null)
			return false;
		final error = script.checkSyntax(code, '@' + path);
		if (error != null)
		{
			if (onFailed != null)
				onFailed(script, path, error);
			return false;
		}
		if (preserveGlobal != null)
			script.doString('__hxreload_keep = $preserveGlobal', "reload");
		if (script.hasFunction("onBeforeReload"))
			script.call("onBeforeReload");
		if (!script.doString(code, '@' + path))
		{
			if (onFailed != null)
				onFailed(script, path, script.lastError ?? "reload failed");
			return false;
		}
		if (preserveGlobal != null)
			script.doString('if __hxreload_keep ~= nil then $preserveGlobal = __hxreload_keep end __hxreload_keep = nil', "reload");
		if (script.hasFunction("onReload"))
			script.call("onReload", [path]);
		if (onReload != null)
			onReload(script, path);
		return true;
	}

	static function modified(path:String):Float
	{
		try
		{
			return sys.FileSystem.stat(path).mtime.getTime();
		}
		catch (_:Dynamic)
		{
			return -1;
		}
	}

	static function sizeOf(path:String):Int
	{
		try
		{
			return sys.FileSystem.stat(path).size;
		}
		catch (_:Dynamic)
		{
			return -1;
		}
	}
}
#end
