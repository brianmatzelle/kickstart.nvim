-- In-buffer Markdown rendering: headings, bold/italic, lists, tables, quotes
-- and code blocks are drawn in place, and the raw markup comes back on the
-- cursor line / in insert mode so editing is unaffected.
--
--   <leader>tm  toggle rendering for the current buffer
--
-- Icons follow vim.g.have_nerd_font: without a Nerd Font, only plain Unicode
-- glyphs are used.

local nerd = vim.g.have_nerd_font

return {
  'MeanderingProgrammer/render-markdown.nvim',
  dependencies = { 'nvim-treesitter/nvim-treesitter', 'echasnovski/mini.nvim' },
  ft = { 'markdown' },
  keys = {
    { '<leader>tm', '<cmd>RenderMarkdown buf_toggle<cr>', desc = '[T]oggle [M]arkdown rendering' },
  },
  ---@module 'render-markdown'
  ---@type render.md.UserConfig
  opts = {
    -- No LaTeX-to-text converter installed; vimtex handles real LaTeX.
    latex = { enabled = false },
    heading = {
      icons = nerd and nil or { '◉ ', '○ ', '◆ ', '◇ ', '▸ ', '▹ ' },
      sign = false,
    },
    code = {
      sign = false,
      language_icon = nerd,
      width = 'block',
      right_pad = 1,
    },
    checkbox = nerd and {} or {
      unchecked = { icon = '☐ ' },
      checked = { icon = '☑ ' },
    },
    link = nerd and {} or {
      image = '',
      email = '',
      hyperlink = '',
      wiki = { icon = '' },
      custom = {},
    },
  },
}
