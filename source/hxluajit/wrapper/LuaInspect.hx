package hxluajit.wrapper;

#if cpp
/**
 * Formats values that came from Lua as readable Lua-like text, for consoles and logs.
 */
@:unreflective
class LuaInspect
{
	public static var maxItems:Int = 30;

	public static function format(value:Dynamic, depth:Int = 3):String
	{
		return write(value, depth, '');
	}

	/**
	 * Formats the values returned by `LuaState.eval`, separated by commas.
	 */
	public static function formatAll(values:Null<Array<Dynamic>>, depth:Int = 3):String
	{
		if (values == null || values.length == 0)
			return 'nil';
		return [for (value in values) format(value, depth)].join(', ');
	}

	static function write(value:Dynamic, depth:Int, indent:String):String
	{
		if (value == null)
			return 'nil';
		if (Std.isOfType(value, String))
			return '"' + StringTools.replace(StringTools.replace(value, '\\', '\\\\'), '"', '\\"') + '"';
		if (Std.isOfType(value, Bool) || Std.isOfType(value, Int) || Std.isOfType(value, Float))
			return Std.string(value);
		if (Std.isOfType(value, LuaFunction))
			return 'function';
		if (Std.isOfType(value, Array))
		{
			final list:Array<Dynamic> = value;
			if (list.length == 0)
				return '{}';
			if (depth <= 0)
				return '{...${list.length}}';
			final inner:String = indent + '  ';
			final parts:Array<String> = [];
			for (i in 0...Std.int(Math.min(list.length, maxItems)))
				parts.push(inner + write(list[i], depth - 1, inner));
			if (list.length > maxItems)
				parts.push(inner + '... ${list.length - maxItems} more');
			return '{\n' + parts.join(',\n') + '\n' + indent + '}';
		}
		if (Reflect.isObject(value) && Type.getClass(value) == null)
		{
			final fields:Array<String> = Reflect.fields(value);
			if (fields.length == 0)
				return '{}';
			if (depth <= 0)
				return '{...}';
			fields.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
			final inner:String = indent + '  ';
			final parts:Array<String> = [];
			for (i in 0...Std.int(Math.min(fields.length, maxItems)))
			{
				final field:String = fields[i];
				final key:String = ~/^[A-Za-z_][A-Za-z0-9_]*$/.match(field) ? field : '["$field"]';
				parts.push(inner + key + ' = ' + write(Reflect.field(value, field), depth - 1, inner));
			}
			if (fields.length > maxItems)
				parts.push(inner + '... ${fields.length - maxItems} more');
			return '{\n' + parts.join(',\n') + '\n' + indent + '}';
		}
		return Std.string(value);
	}
}
#end
