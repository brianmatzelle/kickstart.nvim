-- LaTeX without leaving the terminal.
--
-- vimtex drives latexmk; snacks.image draws the compiled PDF in a split using
-- the kitty graphics protocol, which Ghostty speaks natively. No Skim, no
-- second window. tmux swallows the graphics escapes unless `allow-passthrough`
-- is on -- that lives in dotfiles/tmux/work.tmux.conf.
--
-- Buffer-local maps in .tex files (maplocalleader is <space>, same as leader):
--   <leader>ll  start/stop continuous compilation   <leader>lk  stop compiler
--   <leader>lv  toggle the PDF preview split        <leader>le  error list
--   <leader>lr  force a re-render                   <leader>lc  clean aux files
--                                                   <leader>lt  table of contents
--
-- Tradeoff vs Skim: no SyncTeX. The preview is a rendered page image, so there
-- is no click-to-source, and no jump-from-source-to-page.

local Preview = {}

local state = { buf = nil, win = nil, pdf = nil }

--- Where vimtex actually put the PDF. Asking vimtex instead of guessing means
--- `out_dir`, $VIMTEX_OUTPUT_DIRECTORY and a project-local .latexmkrc all work
--- without reimplementing the lookup. vimtex returns '' until the file exists,
--- which doubles as our "not built yet" check.
local function pdf_path(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  local ok, out = pcall(vim.api.nvim_buf_call, buf, function()
    return vim.fn.eval "b:vimtex.compiler.get_file('pdf')"
  end)
  if ok and type(out) == 'string' and out ~= '' then
    return out
  end
end

--- snacks keys its conversion cache on the source *path* alone
--- (`sha256(src .. page)` in snacks/image/convert.lua) and skips any step whose
--- output file already exists. Rebuilding the PDF in place would therefore keep
--- redisplaying the previous render, so drop its cache entries first.
local function drop_cached_renders(pdf)
  local cache = vim.fn.stdpath 'cache' .. '/snacks/image'
  local ok, image = pcall(require, 'snacks.image')
  if ok and image.config and image.config.cache then
    cache = image.config.cache
  end
  -- Cache files are `<hash>-<basename>.<ext>` plus `.info` siblings; the
  -- basename is sanitised to word chars and dots, so it is glob-safe.
  local base = vim.fn.fnamemodify(pdf, ':t:r'):gsub('[^%w%.]+', '-')
  for _, f in ipairs(vim.fn.glob(cache .. '/*-' .. base .. '.*', true, true)) do
    vim.fn.delete(f)
  end
end

local function preview_open()
  return state.win ~= nil and vim.api.nvim_win_is_valid(state.win)
end

local function draw(pdf)
  drop_cached_renders(pdf)
  require('snacks.image').buf.attach(state.buf, { src = pdf })
end

function Preview.open(opts)
  opts = opts or {}
  local pdf = pdf_path()
  if not pdf then
    vim.notify('No PDF yet -- compile with <leader>ll', vim.log.levels.WARN, { title = 'LaTeX' })
    return
  end
  state.pdf = pdf

  if not (state.buf and vim.api.nvim_buf_is_valid(state.buf)) then
    state.buf = vim.api.nvim_create_buf(false, true)
    vim.bo[state.buf].bufhidden = 'hide'
    pcall(vim.api.nvim_buf_set_name, state.buf, 'texpreview://' .. vim.fs.basename(pdf))
    vim.keymap.set('n', 'q', Preview.close, { buffer = state.buf, desc = 'Close PDF preview' })
    vim.keymap.set('n', 'R', Preview.refresh, { buffer = state.buf, desc = 'Re-render PDF' })
  end

  if not preview_open() then
    local from = vim.api.nvim_get_current_win()
    vim.cmd 'botright vsplit'
    state.win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(state.win, state.buf)
    vim.wo[state.win].winfixwidth = true
    if not opts.focus then
      vim.api.nvim_set_current_win(from)
    end
  end

  draw(pdf)
end

function Preview.close()
  if preview_open() then
    vim.api.nvim_win_close(state.win, true)
  end
  state.win = nil
end

function Preview.toggle()
  if preview_open() then
    Preview.close()
  else
    Preview.open()
  end
end

--- Re-render whatever the preview is showing. `pdf` lets the compile hook point
--- the preview at the project that was just built.
function Preview.refresh(pdf)
  if not preview_open() then
    return
  end
  pdf = type(pdf) == 'string' and pdf or state.pdf
  if pdf and vim.fn.filereadable(pdf) == 1 then
    state.pdf = pdf
    draw(pdf)
  end
end

return {
  {
    'folke/snacks.nvim',
    priority = 1000,
    lazy = false,
    opts = {
      image = {
        enabled = true,
        -- The default pdf args include `-trim`, which crops the page margins
        -- off. For proofreading a document's layout the margins are the point,
        -- so render the full page instead.
        convert = {
          magick = {
            pdf = { '-density', 192, '{src}[{page}]', '-background', 'white', '-alpha', 'remove' },
          },
        },
        -- Inline math rendering shells out to pdflatex per expression, which is
        -- a lot of churn while editing. Images referenced in docs still render.
        math = { enabled = false },
      },
    },
  },

  {
    'lervag/vimtex',
    lazy = false, -- vimtex explicitly recommends against lazy-loading
    init = function()
      -- We do our own viewing, in-buffer. Without this vimtex would still try
      -- to hand the PDF to an external reader.
      vim.g.vimtex_view_enabled = 0
      vim.g.vimtex_view_automatic = 0

      vim.g.vimtex_compiler_method = 'latexmk'
      vim.g.vimtex_compiler_latexmk = {
        -- Left empty on purpose: a project's .latexmkrc `$out_dir` takes
        -- priority and vimtex reads it, so per-project build dirs work without
        -- forcing a build/ directory on every LaTeX file you ever open.
        out_dir = '',
        callback = 1,
        continuous = 1,
        executable = 'latexmk',
        options = {
          '-verbose',
          '-file-line-error',
          '-synctex=1',
          '-interaction=nonstopmode',
        },
      }

      -- Overfull hbox warnings are constant in a dense one-page document; let
      -- errors open the quickfix list, but not warnings.
      vim.g.vimtex_quickfix_open_on_warning = 0
    end,
    config = function()
      vim.api.nvim_create_autocmd('FileType', {
        pattern = 'tex',
        group = vim.api.nvim_create_augroup('tex-preview-maps', { clear = true }),
        desc = 'In-buffer PDF preview maps',
        callback = function(ev)
          local map = function(lhs, rhs, desc)
            vim.keymap.set('n', lhs, rhs, { buffer = ev.buf, desc = desc })
          end
          map('<localleader>lv', function()
            Preview.toggle()
          end, 'LaTeX: toggle PDF preview')
          map('<localleader>lr', function()
            Preview.refresh()
          end, 'LaTeX: re-render PDF preview')
        end,
      })

      vim.api.nvim_create_autocmd('User', {
        pattern = 'VimtexEventCompileSuccess',
        group = vim.api.nvim_create_augroup('tex-preview-refresh', { clear = true }),
        desc = 'Re-render the PDF preview after a successful build',
        callback = function(ev)
          local pdf = pdf_path(ev.buf)
          -- latexmk has only just released the file; give the write a moment to
          -- land before ImageMagick reads it.
          vim.defer_fn(function()
            Preview.refresh(pdf)
          end, 150)
        end,
      })

      vim.api.nvim_create_user_command('TexPreview', function()
        Preview.open { focus = true }
      end, { desc = 'Open the compiled PDF in a split' })
    end,
  },
}
