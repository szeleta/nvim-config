-- ![[...]] / [[...]] リンクにカーソルが乗ったら、リンク先の該当セクションを自前で抜き出して
-- Snacks.winでフローティング表示する。
-- markdown-oxideのHeading Previewはサブ見出し(##など)の手前で打ち切ってしまうため使わず、
-- 「同レベル以上の次の見出しまで」を自分で判定して本文全体を拾う。

local function find_vault_root(document_path)
  local obsidian_dir = vim.fs.find(".obsidian", {
    path = vim.fn.fnamemodify(document_path, ":h"),
    upward = true,
    type = "directory",
  })[1]
  return obsidian_dir and vim.fn.fnamemodify(obsidian_dir, ":h") or vim.fn.fnamemodify(document_path, ":h")
end

local function resolve_link_path(document_path, filepath)
  if filepath == "" then return document_path end
  if filepath:sub(1, 1) == "/" then return vim.uv.fs_stat(filepath) and filepath or nil end

  local vault_root = find_vault_root(document_path)
  local document_dir = vim.fn.fnamemodify(document_path, ":h")
  local candidates = {
    vault_root .. "/" .. filepath,
    vault_root .. "/" .. filepath .. ".md",
    document_dir .. "/" .. filepath,
    document_dir .. "/" .. filepath .. ".md",
  }
  for _, candidate in ipairs(candidates) do
    if vim.uv.fs_stat(candidate) then return candidate end
  end
  return nil
end

local IMAGE_EXTENSIONS =
  { png = true, jpg = true, jpeg = true, gif = true, webp = true, bmp = true, svg = true, avif = true }

-- 一部の環境ではターミナルのセルピクセルサイズ(TIOCGWINSZのxpixel/ypixel)が0で返ってきて、
-- snacks.nvimの画像アスペクト比計算が0除算でNaN化し表示が崩れる。0のときだけ妥当な既定値に補正する。
local terminal_size_patched = false
local function ensure_terminal_size_patched()
  if terminal_size_patched then return end
  terminal_size_patched = true
  local ok, terminal = pcall(require, "snacks.image.terminal")
  if not ok then return end
  local original_size = terminal.size
  terminal.size = function()
    local size = original_size()
    if not size.cell_width or size.cell_width == 0 then size.cell_width = 9 end
    if not size.cell_height or size.cell_height == 0 then size.cell_height = 18 end
    return size
  end
end

local function get_wikilink_at_cursor()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2]
  local search_start = 1
  while true do
    local s, e, inner = line:find("%[%[(.-)%]%]", search_start)
    if not s then return nil end
    if col >= s - 1 and col <= e - 1 then return inner end
    search_start = e + 1
  end
end

-- 見出しheadingから、次に現れる「同レベル以上」の見出しの直前までを抜き出す
-- (##などのサブ見出しはレベルが深い=#の数が多いので、次の見出しとして扱わずそのまま含める)
local function extract_section(lines, heading)
  if not heading or heading == "" then return lines end

  local target_level, start_idx
  for i, l in ipairs(lines) do
    local hashes, text = l:match("^(#+)%s+(.*)$")
    if hashes and vim.trim(text) == heading then
      target_level = #hashes
      start_idx = i
      break
    end
  end
  if not start_idx then return nil end

  local end_idx = #lines
  for i = start_idx + 1, #lines do
    local hashes = lines[i]:match("^(#+)%s")
    if hashes and #hashes <= target_level then
      end_idx = i - 1
      break
    end
  end
  local section = {}
  for i = start_idx, end_idx do
    section[#section + 1] = lines[i]
  end
  return section
end

local active_win
local active_placement

local function close_active()
  if active_placement then
    active_placement:close()
    active_placement = nil
  end
  if active_win and active_win:valid() then active_win:close() end
  active_win = nil
end

local function watch_close(extra_close)
  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "InsertEnter", "BufLeave" }, {
    once = true,
    callback = function()
      if extra_close then extra_close() end
      close_active()
    end,
  })
end

-- render_fallback (WezTermなどplaceholder非対応端末向けの経路)は常に
-- 「ウィンドウの左上」に画像を描画する仕様で、ウィンドウより小さく描くと
-- 中央寄せができず偏って見える。そのため枠自体を画像のアスペクト比に
-- 合わせたサイズ(画面の60%を上限)にして、枠=画像ぴったりにする
local function show_image_preview(resolved)
  ensure_terminal_size_patched()

  local max_width = math.floor(vim.o.columns * 0.6)
  local max_height = math.floor(vim.o.lines * 0.6)
  local fit = Snacks.image.util.fit(resolved, { width = max_width, height = max_height })

  -- render_fallback側の描画位置計算が微妙にずれ、画像が枠の上にはみ出て
  -- 見えることがあるため、上下に余白を持たせて確実に枠内に収める
  local margin = 3

  active_win = Snacks.win({
    width = fit.width,
    height = fit.height + margin,
    border = "rounded",
    enter = false,
    bo = { buftype = "nofile" },
  })

  -- Snacks.win自身が非同期に位置を再計算するため、同期的にrowを書き換えても
  -- 上書きされて効かない。vim.scheduleで確実に後段で上方向に余白を寄せる
  vim.schedule(function()
    if not (active_win and active_win:valid()) then return end
    local cfg = vim.api.nvim_win_get_config(active_win.win)
    vim.api.nvim_win_set_config(active_win.win, { relative = cfg.relative, row = cfg.row - margin, col = cfg.col })
  end)

  active_placement = Snacks.image.placement.new(active_win.buf, resolved, {
    width = fit.width,
    height = fit.height,
  })

  watch_close()
end

local function show_preview()
  if active_win and active_win:valid() then return end

  local inner = get_wikilink_at_cursor()
  if not inner then return end

  local target = inner:match("^([^|]+)") or inner
  local filepath, heading = target:match("^([^#]*)#(.*)$")
  if not filepath then
    filepath = target
    heading = nil
  end
  if heading and heading:sub(1, 1) == "^" then return end -- ブロック参照(^blockid)は非対応

  local document_path = vim.api.nvim_buf_get_name(0)
  local resolved = resolve_link_path(document_path, filepath)
  if not resolved then return end

  local ext = resolved:match("%.([%w]+)$")
  if ext and IMAGE_EXTENSIONS[ext:lower()] then return show_image_preview(resolved) end

  local ok, lines = pcall(vim.fn.readfile, resolved)
  if not ok then return end

  local section = extract_section(lines, heading and vim.trim(heading) or nil)
  if not section or vim.tbl_isempty(section) then return end

  active_win = Snacks.win({
    text = section,
    width = 0.6,
    height = 0.6,
    border = "rounded",
    ft = "markdown",
    enter = false,
    -- linebreakは既定のbreakatに"/"が含まれるため、パスの/直後で折り返される。
    -- 折り返し自体はwrapで行い、linebreakは切っておく
    wo = { wrap = true, linebreak = false, conceallevel = 2 },
  })
  -- Snacks.winのft optionは既存filetypeを上書きしないため、render-markdown.nvimなど
  -- filetype==markdownを条件に動くプラグインを効かせるにはここで明示的に設定し直す必要がある
  vim.bo[active_win.buf].filetype = "markdown"
  watch_close()
end

---@type LazySpec
return {
  "AstroNvim/astrocore",
  opts = {
    autocmds = {
      wikilink_hover_preview = {
        {
          event = "CursorHold",
          pattern = "*.md",
          desc = "[[wikilink]]にカーソルが乗ったら中身をプレビュー表示する",
          callback = function() show_preview() end,
        },
      },
    },
  },
}
