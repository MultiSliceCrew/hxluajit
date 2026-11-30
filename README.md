# hxluajit

![](https://img.shields.io/github/repo-size/MAJigsaw77/hxluajit) ![](https://badgen.net/github/open-issues/MAJigsaw77/hxluajit) ![](https://badgen.net/badge/license/MIT/green)

Haxe/hxcpp @:native bindings for [LuaJIT](https://luajit.org/luajit.html).

### Installation

You can install it through `Haxelib`
```bash
haxelib install hxluajit
```
Or through `Git`, if you want the latest updates
```bash
haxelib git hxluajit https://github.com/MAJigsaw77/hxluajit.git
```

### Usage Example

Check out the [Examples Folder](examples/) for examples on how to use this library.

### Licensing

**hxluajit** is made available under the **MIT License**. Check [LICENSE](./LICENSE) for more information.

![](https://avatars.githubusercontent.com/u/11773774?s=200&v=4)

**LuaJIT** is made available under the **MIT License**. Check [LuaJIT's Licence](https://github.com/LuaJIT/LuaJIT/blob/v2.1/COPYRIGHT) for more information.

## MultiSliceCrew additions

### Compatibility helpers

LuaJIT follows the Lua 5.1 API. These helpers bring the most used functions from newer versions:

- `Lua.absindex`, `Lua.isinteger` and `Lua.rawlen`
- `LuaL.len`
- `LuaJIT.on`, `LuaJIT.off` and `LuaJIT.flush`

### LuaState

`hxluajit.wrapper.LuaState` is a ready to use Lua state:

```haxe
import hxluajit.wrapper.LuaState;

final lua = new LuaState(true, true);
lua.onError = message -> Sys.println(message);
lua.addCallback('add', args -> args[0] + args[1]);
lua.set('player', {name: 'bf', health: 2});
lua.doString('function double(x) return add(x, x) end');
trace(lua.call('double', [21]));
lua.close();
```

- The second constructor argument turns on the sandbox, which removes `os.execute`, `io.popen`, `debug`, `ffi`, file writing and native module loading.
- `timeLimit` stops calls that run for longer than the given seconds, so an endless loop in a script does not freeze the game. The JIT is turned off while a limit is set, because compiled code skips the hook that checks the time.
- Callbacks can return `new LuaMulti([a, b])` to return more than one value.
- `memoryKB`, `collect`, `setJit` and `checkSyntax` are also available.

`hxluajit.wrapper.LuaConverter` converts between Haxe and Lua values: arrays, anonymous structures, `StringMap`, `IntMap`, numbers, strings and booleans.
