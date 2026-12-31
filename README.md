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

`hxluajit.wrapper.LuaConverter` converts between Haxe and Lua values: arrays, anonymous structures, `StringMap`, `IntMap`, numbers, strings, booleans and functions.

### Functions

Lua functions reach Haxe as `hxluajit.wrapper.LuaFunction` references, and Haxe functions can be given to Lua:

```haxe
var onDone:LuaFunction = null;
lua.addCallback('later', args -> onDone = args[0]);
lua.doString('later(function(score) print("done", score) end)');
onDone.call([1200]);
onDone.release();

lua.set('double', (x:Int) -> x * 2);
lua.doString('print(double(21))');
```

- `call(args)` returns the first result and `callMulti(args)` returns all of them.
- A reference keeps the Lua function alive until `release()` is called or the state is closed. `alive` tells if it can still be called. Set `LuaConverter.functionReferences = false` to get `null` instead.
- References can be passed back to the same state, and turn into `nil` in other states.

### More helpers

- `callMulti(name, args)` returns every value a global function returns.
- `getFunction(name)` returns a global function as a `LuaFunction`.
- `setPath('game.player.score', 10)` and `getPath('game.player.score')` read and write nested tables, creating them when needed.
- `addModule(name, value)` and `preload(name, code)` make modules available to `require`.
- `onPrint` receives what scripts print.
- Errors include a stack traceback with the file and line of every call. Set `traceback = false` to get only the message.

### Haxe objects in Lua

`LuaObject` lets scripts use live Haxe objects. Reading and writing fields, calling methods and indexing arrays all go straight to the Haxe object.

```haxe
lua.setObject('player', player);
lua.doString("player.x = 100; player:jump(2); print(player.items[1], #player.items)");
```

- `LuaObject.wrap(object)` marks a value to be sent as an object, from callbacks or `set`.
- Fields that hold other objects or arrays are sent as objects too.
- Objects passed back to Haxe come back as the original object.
- Methods work with both `obj:method()` and `obj.method(obj)`.
- `tostring`, `==`, `#` and calling function objects are supported.
- `canRead`, `canWrite` and `blockedFields` limit what scripts can touch, and `onError` receives errors.
- Set `LuaConverter.objectProxies = true` to send every class instance as an object.
- `pushHandler` and `readHandler` let projects with their own value converter use the same objects.

### Coroutines and waiting

`LuaCoroutine` runs a Lua function as a coroutine: `resume(args)` returns the yielded or returned values, and `status` is `SUSPENDED`, `RUNNING`, `DEAD` or `FAILED`.

`LuaScheduler` drives coroutines from your update loop, so scripts can wait without blocking the game:

```lua
function cutscene()
	playAnim("dad", "hey")
	wait(1.5)
	waitFrames(2)
	local value = waitSignal("dialogueDone")
	waitUntil(function() return songPosition > 12000 end)
end

startCoroutine(function() wait(0.5) print("half a second later") end)
```

```haxe
var scheduler = new LuaScheduler(lua);
scheduler.startGlobal("cutscene");
scheduler.update(elapsed);
scheduler.emit("dialogueDone", [true]);
```

It also has `stop`, `stopTag`, `setPaused`, `isRunning`, `clear`, `timeScale` and the Lua functions `stopCoroutine(id)` and `emitSignal(name, ...)`.

### Script groups

`LuaScriptGroup` keeps many scripts together: `loadFile`, `loadString`, `set` and `addCallback` for every script (also the ones added later), `call` to call a function in all of them, `callUntil` to stop at a value like `"stop"`, `any`, `find` by name, `memoryKB`, `collect` and `closeAll`.

### Eval and inspecting values

`lua.eval(code)` runs a line of Lua and returns every value it returns. Expressions work without `return`, so `lua.eval("health * 2")` and `lua.eval("x = 5")` both work. It returns null on errors, with the message in `lastError`.

`LuaInspect.format(value)` and `LuaInspect.formatAll(values)` turn values from Lua into readable Lua-like text (`{ a = 1, b = { 2, 3 } }`), which is handy for consoles and logs.

### Profiling

`LuaProfiler` times every Lua function a state calls, with call counts, total time (recursion counted once) and self time:

```haxe
var profiler = LuaProfiler.start(lua);
lua.call("onUpdate", [elapsed]);
profiler.stop();
trace(profiler.report(10));
```

`LuaProfiler.attach(cpp.Pointer.fromRaw(rawState), label)` does the same for a raw `lua_State`. While profiling, the JIT is off and `timeLimit` is checked on each function call instead of every 10000 instructions. It also has `entries(sortBySelf)`, `reset`, `elapsed`, `of(state)` and `list()`.

### More in 1.7.0

- `LuaJson.install(state)` adds `json.encode(value, pretty)` and `json.decode(text)`.
- `setClass('Point', Point)` gives Lua a Haxe class: statics, `Point.new(x, y)` and `Point(x, y)`.
- `addTypedCallback(name, ['number', '?string'], fn)` checks the arguments and reports errors such as `script.lua:3: bad argument #1 to 'scale' (number expected, got string)`. Every callback error now starts with the script line.
- `memoryLimitKB` stops a call that keeps using more memory after a full collection, next to `timeLimit`.
- `compile` turns code into LuaJIT bytecode, `doBytecode` runs it, and `doStringCached(code, name, folder)` keeps compiled scripts in a folder so they load faster next time. Keep that folder where mods can not write. `LuaBytecode` does the same on any `lua_State`, with `trimCache` for old files.
- The sandbox now removes `string.dump` and refuses binary chunks in `load` and `loadstring`, since crafted bytecode can escape a sandbox.

### More in 1.8.0

- `LuaTrace.call(ptr, argCount, resultCount)` works like `lua_pcall`, and its errors have the traceback plus a `locals:` line with the variables of the function that failed, for example `locals: x = 3, name = "bf", target = nil`. Set `LuaTrace.locals = false` to leave it out, and `LuaTrace.maxLocals` to change how many are listed.
- `LuaWatchdog.start(ptr, seconds)` and `LuaWatchdog.stop(ptr)` stop loops that never end on any `lua_State`. Only the time spent running Lua counts, so scripts that load many files are not stopped. The JIT is off in between, because compiled loops do not check hooks.
- `LuaSuggest.explain(error, names)` adds `did you mean 'makeLuaSprite'?` to errors about functions that do not exist. `closest` and `distance` are also available.
- `LuaCompat.apply` adds more helpers for scripts:
  - `table.deepcopy`, `merge`, `map`, `filter`, `reduce`, `each`, `reverse`, `slice`, `shuffle`, `count`, `values` and `isEmpty`
  - `string.capitalize`, `padStart`, `padEnd` and `lines`
  - `math.map`, `wrap`, `distance` and `angle`
  - `class(name, parent)` for objects:

```lua
local Animal = class("Animal")
function Animal:init(name) self.name = name end
function Animal:speak() return self.name .. "!" end

local Dog = class("Dog", Animal)
function Dog:init(name) Animal.init(self, name) self.legs = 4 end

local rex = Dog("Rex")
print(rex:speak(), rex:is(Animal), rex)
```

### More in 1.9.0

- Lua functions that reached Haxe free themselves when nothing uses them anymore, so `release()` is only needed to free them right away. Haxe functions given to Lua free themselves too. Both stayed in memory until the script closed.
- Strings keep every byte. They used to end at the first zero. `haxe.io.Bytes` reaches Lua as a string, `Int64` as a number, and `LuaStrings` reads and writes both on any `lua_State`.
- The same Haxe object is always the same value in Lua, so it works as the key of a table and with `rawequal`, and reading `player.scale.x` in a loop no longer makes a new object each time.
- `close()` can be called while the script runs, for example from one of its callbacks. The script stops there and the state is freed when the call ends. It crashed before.
- `timeLimit` and `memoryLimitKB` also stop coroutines, and stay on after a call inside another one.
- `LuaEvents` compiles again, and `events.once` only removes its own handler when the same function was also added with `events.on`.
- `LuaHandle` gives projects with their own wrapper the same references that free themselves: `new LuaHandle(owner, ref)` with an id from `LuaHandle.newOwner()`, and `LuaHandle.collect(owner, state)` before a call.
