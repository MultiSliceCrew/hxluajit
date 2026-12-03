package hxluajit.wrapper;

using StringTools;

typedef LuaErrorInfo =
{
	var source:Null<String>;
	var line:Int;
	var message:String;
}

class LuaError
{
	static final LOCATION:EReg = ~/^(?:\[string "(.*?)"\]|@?([^:\n]+)):(\d+):\s*(.*)$/s;

	public static function parse(error:String):LuaErrorInfo
	{
		var text:String = error == null ? '' : error.trim();
		if (LOCATION.match(text))
		{
			var source:Null<String> = LOCATION.matched(1);
			if (source == null)
				source = LOCATION.matched(2);
			var line:Null<Int> = Std.parseInt(LOCATION.matched(3));
			return {source: source, line: line == null ? 0 : line, message: LOCATION.matched(4)};
		}
		return {source: null, line: 0, message: text};
	}

	public static function context(code:String, line:Int, radius:Int = 1):String
	{
		if (code == null || line <= 0)
			return '';
		var lines:Array<String> = code.replace('\r\n', '\n').split('\n');
		if (line > lines.length)
			return '';
		var first:Int = Std.int(Math.max(1, line - radius));
		var last:Int = Std.int(Math.min(lines.length, line + radius));
		var width:Int = Std.string(last).length;
		var out:Array<String> = [];
		for (i in first...last + 1)
		{
			var number:String = Std.string(i).lpad(' ', width);
			out.push((i == line ? '> ' : '  ') + number + ' | ' + lines[i - 1].replace('\t', '  '));
		}
		return out.join('\n');
	}

	public static function format(error:String, ?code:String, ?sourceName:String, radius:Int = 1):String
	{
		var firstLine:String = error == null ? '' : error.split('\n')[0];
		var info:LuaErrorInfo = parse(firstLine);
		if (code == null || info.line <= 0)
			return error;
		if (sourceName != null && info.source != null && !sameSource(info.source, sourceName))
			return error;
		var snippet:String = context(code, info.line, radius);
		return snippet.length == 0 ? error : error + '\n' + snippet;
	}

	public static function sameSource(a:String, b:String):Bool
	{
		var left:String = normalize(a);
		var right:String = normalize(b);
		return left == right || left.endsWith('/' + right) || right.endsWith('/' + left);
	}

	static function normalize(value:String):String
	{
		var result:String = value.replace('\\', '/');
		if (result.startsWith('@'))
			result = result.substr(1);
		if (result.startsWith('...'))
			result = result.substr(3);
		return result;
	}
}
