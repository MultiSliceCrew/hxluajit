package hxluajit.wrapper;

#if cpp
/**
 * Adds a `json` library to a Lua state: `json.encode(value, pretty)` and `json.decode(text)`, done in Haxe.
 * Tables with keys `1..n` become arrays, other tables become objects.
 */
@:unreflective
class LuaJson
{
	public static function install(state:LuaState, name:String = 'json'):Void
	{
		state.addCallback('__hxluajit_json_encode', function(args:Array<Dynamic>):Dynamic
		{
			final pretty:Bool = args.length > 1 && args[1] == true;
			return haxe.Json.stringify(args[0], null, pretty ? '  ' : null);
		});
		state.addCallback('__hxluajit_json_decode', function(args:Array<Dynamic>):Dynamic
		{
			if (args.length == 0 || !Std.isOfType(args[0], String))
				throw 'bad argument #1 to \'decode\' (string expected)';
			return haxe.Json.parse(args[0]);
		});
		state.doString('local encode, decode = __hxluajit_json_encode, __hxluajit_json_decode; '
			+ '__hxluajit_json_encode = nil; __hxluajit_json_decode = nil; '
			+ name + ' = ' + name + ' or {}; ' + name + '.encode = encode; ' + name + '.decode = decode', 'json');
	}
}
#end
