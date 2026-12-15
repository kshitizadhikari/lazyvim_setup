-- After f/F/t/T, repeat with f/F/t/T only. Flash's default also uses ; and ,
-- which would swallow ";" (our "right" key) right after a search.
return {
  "folke/flash.nvim",
  opts = {
    modes = {
      char = {
        keys = { "f", "F", "t", "T" },
      },
    },
  },
}
