-- VS Code style multi-cursor.
--   <C-d>    add a cursor at the next match of the word / selection
--   <M-d>    skip the next match (VS Code's Ctrl+K Ctrl+D)
--   <C-S-d>  add cursors at every match
--   <Esc>    clear all cursors (only while cursors exist)
return {
  "jake-stewart/multicursor.nvim",
  config = function()
    local mc = require("multicursor-nvim")
    mc.setup()

    local set = vim.keymap.set
    set({ "n", "x" }, "<C-d>", function() mc.matchAddCursor(1) end, { desc = "Add Cursor at Next Match" })
    set({ "n", "x" }, "<M-d>", function() mc.matchSkipCursor(1) end, { desc = "Skip Next Match" })
    set({ "n", "x" }, "<C-S-d>", mc.matchAllAddCursors, { desc = "Add Cursors at All Matches" })

    -- These only apply while there are multiple cursors.
    mc.addKeymapLayer(function(layerSet)
      layerSet("n", "<Esc>", function()
        if not mc.cursorsEnabled() then
          mc.enableCursors()
        else
          mc.clearCursors()
        end
      end)
    end)
  end,
}
