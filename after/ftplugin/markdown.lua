-- calloutだけをデフォルトで折りたたむ（見出しのfoldとは独立させる）
-- astroui.foldingは見出し単位のsection foldをネストして扱うため、
-- foldlevelで深さ制御すると`##`など見出しまで畳まれてしまう。
-- そのためcalloutの行範囲だけを対象にした専用foldexprを使う。

local function get_callout_ranges(bufnr)
  local ok, parser = pcall(vim.treesitter.get_parser, bufnr, "markdown")
  if not ok or not parser then return {} end
  local root = parser:parse()[1]:root()
  local query = vim.treesitter.query.parse("markdown", "(block_quote) @callout")
  local ranges = {}
  for _, node in query:iter_captures(root, bufnr, 0, -1) do
    local start_row, _, end_row, end_col = node:range()
    if end_col == 0 then end_row = end_row - 1 end
    table.insert(ranges, { start_row + 1, end_row + 1 })
  end
  return ranges
end

local cache = {}

_G.__callout_foldexpr = function()
  local bufnr = vim.api.nvim_get_current_buf()
  local tick = vim.api.nvim_buf_get_changedtick(bufnr)
  if not cache[bufnr] or cache[bufnr].tick ~= tick then
    cache[bufnr] = { tick = tick, ranges = get_callout_ranges(bufnr) }
  end

  local lnum = vim.v.lnum
  for _, r in ipairs(cache[bufnr].ranges) do
    if lnum == r[1] then return ">1" end
    if lnum > r[1] and lnum <= r[2] then return "1" end
  end
  return "0"
end

vim.wo.foldmethod = "expr"
vim.wo.foldexpr = "v:lua.__callout_foldexpr()"
vim.wo.foldlevel = 0
