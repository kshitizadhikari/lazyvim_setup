-- Workaround: render-markdown can read a stale treesitter tree while conform
-- formats on save (conform's vim.wait lets scheduled renders run mid-format),
-- which makes get_node_text throw "Index out of bounds". Skip the bad read
-- instead of erroring; the next render redraws correctly.
return {
  "MeanderingProgrammer/render-markdown.nvim",
  opts = function(_, opts)
    local Node = require("render-markdown.lib.node")
    if not Node._safe_patched then
      local get_node_text = vim.treesitter.get_node_text
      local orig_new = Node.new
      Node.new = function(buf, node)
        local saved = vim.treesitter.get_node_text
        vim.treesitter.get_node_text = function(...)
          local ok, text = pcall(get_node_text, ...)
          return ok and text or ""
        end
        local ok, res = pcall(orig_new, buf, node)
        vim.treesitter.get_node_text = saved
        if not ok then
          error(res, 0)
        end
        return res
      end
      Node._safe_patched = true
    end
    return opts
  end,
}
