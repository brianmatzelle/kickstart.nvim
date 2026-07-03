-- trace.nvim — nvim front-end for trace-ide.
-- Local plugin: point lazy at the checkout under ~/projects/active/trace-ide.
-- The Python trace-ide-mcp server (registered as the `trace_ide` MCP server)
-- owns ~/.trace-ide/trace.json; this plugin reads it and updates live.
return {
  dir = vim.fn.expand '~/projects/active/trace-ide/trace.nvim',
  name = 'trace.nvim',
  event = 'VeryLazy', -- arm the watcher at startup so traces auto-open
  cmd = { 'Trace', 'TraceOpen', 'TraceClose', 'TraceNext', 'TracePrev', 'TraceRefresh' },
  keys = {
    { '<leader>tt', '<cmd>Trace<cr>', desc = '[T]oggle [T]race sidebar' },
  },
  opts = { side = 'right', width = 44, auto_open = true },
  config = function(_, o)
    require('trace').setup(o)
  end,
}
