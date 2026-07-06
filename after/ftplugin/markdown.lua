-- calloutをデフォルトで折りたたむ（見出しのfoldはAstroNvim標準のtreesitter foldに任せる）
-- 以前はfoldexprを丸ごと自前の関数に差し替えていたため、見出し(section)が
-- 常にfoldlevel 0扱いになりfold columnの矢印が消えていた。
-- 正しくは、treesitterのfoldクエリにblock_quoteを追加登録するだけで、
-- 見出しとcalloutが同じ階層構造の中で正しくネストされる。
-- その上でcalloutだけを既定で閉じたいので、foldlevelではなく個別にzcで閉じる。
-- (`:{lnum}foldclose`のようなex-range形式は「範囲内で1階層畳む」動作になり、
--  狙った内側の階層を正確に閉じられなかったため、カーソル移動+`zc`を使う)

vim.treesitter.query.set(
  "markdown",
  "folds",
  [[
([
  (fenced_code_block)
  (indented_code_block)
  (list_item
    (list))
  (section)
  (block_quote)
] @fold
  (#trim! @fold))

(section
  (list) @fold
  (#trim! @fold))
]]
)

local function close_callout_folds(bufnr)
  local ok, parser = pcall(vim.treesitter.get_parser, bufnr, "markdown")
  if not ok or not parser then return end
  local root = parser:parse()[1]:root()
  local query = vim.treesitter.query.parse("markdown", "(block_quote) @callout")

  local win = vim.api.nvim_get_current_win()
  local saved_cursor = vim.api.nvim_win_get_cursor(win)

  for _, node in query:iter_captures(root, bufnr, 0, -1) do
    local start_row = node:range()
    local lnum = start_row + 1
    if vim.fn.foldclosed(lnum) == -1 then
      vim.api.nvim_win_set_cursor(win, { lnum, 0 })
      vim.cmd "normal! zc"
    end
  end

  pcall(vim.api.nvim_win_set_cursor, win, saved_cursor)
end

vim.api.nvim_create_autocmd({ "BufWinEnter", "InsertLeave" }, {
  buffer = 0,
  callback = function() close_callout_folds(0) end,
})
