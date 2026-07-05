-- Markdownをバッファ内でインラインレンダリング（見出し・チェックボックス・calloutなど）

---@type LazySpec
return {
  "MeanderingProgrammer/render-markdown.nvim",
  dependencies = { "nvim-treesitter/nvim-treesitter", "nvim-tree/nvim-web-devicons" },
  ft = { "markdown" },
  opts = {
    preset = "obsidian",
  },
}
