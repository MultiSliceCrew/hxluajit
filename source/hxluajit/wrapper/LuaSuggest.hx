package hxluajit.wrapper;

using StringTools;

class LuaSuggest
{
	static final MISSING:EReg = ~/attempt to (?:call|index|perform arithmetic on|concatenate|compare)[^']*(?:global|field|method|upvalue|local) '([^']+)' \(a nil value\)/;

	public static function missingName(error:String):Null<String>
	{
		if (error == null || !MISSING.match(error))
			return null;
		return MISSING.matched(1);
	}

	public static function distance(a:String, b:String):Int
	{
		if (a == b)
			return 0;
		var before:Array<Int> = [];
		var previous:Array<Int> = [for (i in 0...b.length + 1) i];
		for (i in 0...a.length)
		{
			var current:Array<Int> = [i + 1];
			for (j in 0...b.length)
			{
				var cost:Int = a.charCodeAt(i) == b.charCodeAt(j) ? 0 : 1;
				var best:Int = Std.int(Math.min(Math.min(previous[j + 1] + 1, current[j] + 1), previous[j] + cost));
				if (i > 0 && j > 0 && a.charCodeAt(i) == b.charCodeAt(j - 1) && a.charCodeAt(i - 1) == b.charCodeAt(j))
					best = Std.int(Math.min(best, before[j - 1] + 1));
				current.push(best);
			}
			before = previous;
			previous = current;
		}
		return previous[b.length];
	}

	public static function closest(name:String, names:Iterable<String>):Null<String>
	{
		if (name == null || name.length < 3)
			return null;
		var wanted:String = name.toLowerCase();
		var limit:Int = Std.int(Math.max(1, Math.floor(name.length / 4)));
		var best:Null<String> = null;
		var bestDistance:Int = limit + 1;
		for (candidate in names)
		{
			if (candidate == name || Math.abs(candidate.length - name.length) > limit)
				continue;
			var lower:String = candidate.toLowerCase();
			var score:Int = lower == wanted ? 0 : distance(wanted, lower);
			if (score < bestDistance)
			{
				bestDistance = score;
				best = candidate;
			}
		}
		return best;
	}

	public static function explain(error:String, names:Iterable<String>):String
	{
		var name:Null<String> = missingName(error);
		if (name == null)
			return error;
		var found:Null<String> = closest(name, names);
		if (found == null)
			return error;
		var line:Int = error.indexOf('\n');
		var first:String = line < 0 ? error : error.substr(0, line);
		return first + ", did you mean '" + found + "'?" + (line < 0 ? '' : error.substr(line));
	}
}
