package hxluajit.wrapper;

#if cpp
private enum WaitKind
{
	Seconds(until:Float);
	Frames(left:Int);
	Condition(check:LuaFunction);
	Signal(name:String);
	Ready;
}

private class Task
{
	public final id:Int;
	public final coroutine:LuaCoroutine;
	public var wait:WaitKind = Ready;
	public var resumeArgs:Array<Dynamic> = [];
	public var paused:Bool = false;
	public var tag:Null<String>;

	public function new(id:Int, coroutine:LuaCoroutine, ?tag:String)
	{
		this.id = id;
		this.coroutine = coroutine;
		this.tag = tag;
	}
}

@:unreflective
class LuaScheduler
{
	public static final PRELUDE:String = 'function wait(seconds) return coroutine.yield("wait", seconds or 0) end '
		+ 'function waitFrames(frames) return coroutine.yield("frames", frames or 1) end '
		+ 'function waitUntil(check) return coroutine.yield("until", check) end '
		+ 'function waitSignal(name) return coroutine.yield("signal", name) end';

	public final state:LuaState;

	public var time(default, null):Float = 0;

	public var timeScale:Float = 1;

	public var paused:Bool = false;

	public var count(get, never):Int;

	final tasks:Array<Task> = [];

	var nextId:Int = 1;

	public function new(state:LuaState, installGlobals:Bool = true)
	{
		this.state = state;
		if (!installGlobals)
			return;
		state.doString(PRELUDE, 'scheduler');
		state.addCallback('startCoroutine', function(args:Array<Dynamic>):Dynamic
		{
			final fn:Dynamic = args.length > 0 ? args[0] : null;
			if (!Std.isOfType(fn, LuaFunction))
				return -1;
			return start(fn, args.slice(1));
		});
		state.addCallback('stopCoroutine', function(args:Array<Dynamic>):Dynamic
		{
			return args.length > 0 && stop(Std.int(args[0]));
		});
		state.addCallback('emitSignal', function(args:Array<Dynamic>):Dynamic
		{
			return args.length > 0 ? emit(Std.string(args[0]), args.slice(1)) : 0;
		});
	}

	public function start(fn:LuaFunction, ?args:Array<Dynamic>, ?tag:String):Int
	{
		final coroutine:Null<LuaCoroutine> = LuaCoroutine.fromFunction(fn);
		return coroutine == null ? -1 : run(coroutine, args, tag);
	}

	public function startGlobal(name:String, ?args:Array<Dynamic>, ?tag:String):Int
	{
		final coroutine:Null<LuaCoroutine> = LuaCoroutine.fromGlobal(state, name);
		return coroutine == null ? -1 : run(coroutine, args, tag);
	}

	public function run(coroutine:LuaCoroutine, ?args:Array<Dynamic>, ?tag:String):Int
	{
		final task = new Task(nextId++, coroutine, tag);
		tasks.push(task);
		step(task, args ?? []);
		return task.coroutine.alive ? task.id : 0;
	}

	public function update(elapsed:Float):Void
	{
		if (paused || state.closed)
			return;
		time += elapsed * timeScale;
		for (task in tasks.copy())
		{
			if (task.paused || !task.coroutine.alive)
				continue;
			final ready:Bool = switch (task.wait)
			{
				case Seconds(until): time >= until;
				case Frames(left):
					task.wait = Frames(left - 1);
					left - 1 <= 0;
				case Condition(check): check.alive && truthy(check.call());
				case Signal(_): false;
				case Ready: true;
			}
			if (ready)
			{
				if (task.wait.match(Condition(_)))
					switch (task.wait)
					{
						case Condition(check): check.release();
						default:
					}
				final args = task.resumeArgs;
				task.resumeArgs = [];
				step(task, args);
			}
		}
		cleanup();
	}

	public function emit(name:String, ?args:Array<Dynamic>):Int
	{
		var woken:Int = 0;
		for (task in tasks.copy())
		{
			switch (task.wait)
			{
				case Signal(wanted) if (wanted == name && task.coroutine.alive && !task.paused):
					woken++;
					step(task, args ?? []);
				default:
			}
		}
		cleanup();
		return woken;
	}

	public function stop(id:Int):Bool
	{
		for (task in tasks)
		{
			if (task.id != id)
				continue;
			task.coroutine.kill();
			cleanup();
			return true;
		}
		return false;
	}

	public function stopTag(tag:String):Int
	{
		var stopped:Int = 0;
		for (task in tasks)
		{
			if (task.tag != tag)
				continue;
			task.coroutine.kill();
			stopped++;
		}
		cleanup();
		return stopped;
	}

	public function setPaused(id:Int, value:Bool):Bool
	{
		for (task in tasks)
		{
			if (task.id != id)
				continue;
			task.paused = value;
			return true;
		}
		return false;
	}

	public function isRunning(id:Int):Bool
	{
		for (task in tasks)
			if (task.id == id)
				return task.coroutine.alive;
		return false;
	}

	public function clear():Void
	{
		for (task in tasks)
			task.coroutine.kill();
		tasks.resize(0);
	}

	function step(task:Task, args:Array<Dynamic>):Void
	{
		final values:Array<Dynamic> = task.coroutine.resume(args);
		if (!task.coroutine.alive)
			return;
		final kind:String = values.length > 0 && Std.isOfType(values[0], String) ? values[0] : '';
		final value:Dynamic = values.length > 1 ? values[1] : null;
		task.wait = switch (kind)
		{
			case 'wait': Seconds(time + (Std.isOfType(value, Float) || Std.isOfType(value, Int) ? (value : Float) : 0));
			case 'frames': Frames(Std.isOfType(value, Int) || Std.isOfType(value, Float) ? Std.int(value) : 1);
			case 'until' if (Std.isOfType(value, LuaFunction)): Condition(value);
			case 'signal': Signal(Std.string(value));
			default: Frames(1);
		}
	}

	function cleanup():Void
	{
		var i:Int = tasks.length;
		while (i-- > 0)
			if (!tasks[i].coroutine.alive)
				tasks.splice(i, 1);
	}

	inline function get_count():Int
	{
		return tasks.length;
	}

	static function truthy(value:Dynamic):Bool
	{
		return value != null && value != false;
	}
}
#end
