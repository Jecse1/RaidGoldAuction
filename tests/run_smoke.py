import os, sys, lupa.lua51 as lupa
lua = lupa.LuaRuntime(unpack_returned_tuples=True)
try:
    lua.eval('function(p, d) return assert(loadfile(p))(d) end')(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'smoke.lua'), sys.argv[1])
except Exception as e:
    print('ERROR', e); sys.exit(1)
