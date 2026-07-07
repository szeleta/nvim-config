-- 画像プレビューはwikilink-preview.lua側の自前ロジック（固定枠でアスペクト比を保って表示）に
-- 一本化したため、snacks.nvim組み込みのdoc hover機能は無効のままにしておく
-- (doc.enabled = trueにすると、wikilink-preview.luaと同時に反応して二重描画になる)

---@type LazySpec
return {
  "folke/snacks.nvim",
  opts = {
    image = {
      doc = {
        enabled = false,
      },
    },
  },
}
