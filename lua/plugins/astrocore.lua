-- AstroCore provides a central place to modify mappings, vim options, autocommands, and more!
-- Configuration documentation can be found with `:h astrocore`
-- NOTE: We highly recommend setting up the Lua Language Server (`:LspInstall lua_ls`)
--       as this provides autocomplete and documentation while editing

---@type LazySpec
return {
  "AstroNvim/astrocore",
  ---@type AstroCoreOpts
  opts = {
    -- Configure core features of AstroNvim
    features = {
      large_buf = { size = 1024 * 256, lines = 10000 }, -- set global limits for large files for disabling features like treesitter
      autopairs = true, -- enable autopairs at start
      cmp = true, -- enable completion at start
      diagnostics = { virtual_text = true, virtual_lines = false }, -- diagnostic settings on startup
      highlighturl = true, -- highlight URLs at start
      notifications = true, -- enable notifications at start
    },
    -- Diagnostics configuration (for vim.diagnostics.config({...})) when diagnostics are on
    diagnostics = {
      virtual_text = true,
      underline = true,
    },
    -- passed to `vim.filetype.add`
    filetypes = {
      -- see `:h vim.filetype.add` for usage
      extension = {
        foo = "fooscript",
      },
      filename = {
        [".foorc"] = "fooscript",
      },
      pattern = {
        [".*/etc/foo/.*"] = "fooscript",
      },
    },
    -- Configure autocommands (see `:h astrocore` -> autocmds)
    autocmds = {
      -- 別バッファ（Claude Codeのターミナル等）へ移った時点で編集を自動保存する。
      -- Claude等の外部プロセスも同じファイルを書き換えるため、
      -- バッファが同期しているディスクmtimeを記録し、ズレていたら上書きしない
      autosave_on_leave = {
        {
          event = { "BufReadPost", "BufWritePost", "FileChangedShellPost" },
          desc = "Track the disk mtime this buffer is synced with",
          callback = function(args)
            vim.b[args.buf].autosave_sync = vim.fn.getftime(vim.api.nvim_buf_get_name(args.buf))
          end,
        },
        {
          event = { "FocusGained", "BufEnter" },
          desc = "Pick up external file changes (autoread via checktime)",
          command = "silent! checktime",
        },
        {
          event = { "BufLeave", "FocusLost" },
          desc = "Auto-save modified files when leaving a buffer or losing focus",
          callback = function()
            for _, buf in ipairs(vim.api.nvim_list_bufs()) do
              local name = vim.api.nvim_buf_get_name(buf)
              if
                vim.api.nvim_buf_is_loaded(buf)
                and vim.bo[buf].modified
                and vim.bo[buf].buftype == "" -- 通常のファイルバッファのみ（terminal/nofile等は除外）
                and not vim.bo[buf].readonly
                and vim.fn.filereadable(name) == 1 -- 既存ファイルのみ（新規作成はしない）
              then
                local synced = vim.b[buf].autosave_sync
                if synced and vim.fn.getftime(name) ~= synced then
                  -- バッファ読み込み後にディスク側が更新されている。上書きすると外部の変更が消えるため保存しない
                  vim.notify(
                    ("自動保存を中止: %s がディスク上で変更されています（:e! で読み直すか、手動 :w で上書き）"):format(
                      vim.fn.fnamemodify(name, ":t")
                    ),
                    vim.log.levels.WARN
                  )
                else
                  vim.api.nvim_buf_call(buf, function() vim.cmd "silent! noautocmd write" end)
                  -- noautocmdでBufWritePostが走らないため、同期mtimeをここで更新する
                  vim.b[buf].autosave_sync = vim.fn.getftime(name)
                end
              end
            end
          end,
        },
      },
    },
    -- vim options can be configured here
    options = {
      opt = { -- vim.opt.<key>
        relativenumber = false, -- sets vim.opt.relativenumber
        number = true, -- sets vim.opt.number
        spell = false, -- sets vim.opt.spell
        signcolumn = "yes", -- sets vim.opt.signcolumn to yes
        wrap = true, -- sets vim.opt.wrap
      },
      g = { -- vim.g.<key>
        -- configure global vim variables (vim.g)
        -- NOTE: `mapleader` and `maplocalleader` must be set in the AstroNvim opts or before `lazy.setup`
        -- This can be found in the `lua/lazy_setup.lua` file
      },
    },
    -- Mappings can be configured through AstroCore as well.
    -- NOTE: keycodes follow the casing in the vimdocs. For example, `<Leader>` must be capitalized
    mappings = {
      -- first key is the mode
      n = {
        -- second key is the lefthand side of the map

        -- navigate buffer tabs
        ["]b"] = { function() require("astrocore.buffer").nav(vim.v.count1) end, desc = "Next buffer" },
        ["[b"] = { function() require("astrocore.buffer").nav(-vim.v.count1) end, desc = "Previous buffer" },

        -- mappings seen under group name "Buffer"
        ["<Leader>bd"] = {
          function()
            require("astroui.status.heirline").buffer_picker(
              function(bufnr) require("astrocore.buffer").close(bufnr) end
            )
          end,
          desc = "Close buffer from tabline",
        },

        -- tables with just a `desc` key will be registered with which-key if it's installed
        -- this is useful for naming menus
        -- ["<Leader>b"] = { desc = "Buffers" },

        -- setting a mapping to false will disable it
        -- ["<C-S>"] = false,
      },
    },
  },
}
