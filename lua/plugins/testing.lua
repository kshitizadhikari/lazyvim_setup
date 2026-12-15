-- JS/TS test adapters for neotest (test.core extra). Each one only activates in
-- projects that depend on its runner, so both can stay enabled.
--   <leader>tt run file   <leader>tr run nearest   <leader>td debug nearest
--   <leader>ts summary    <leader>to output
return {
  {
    "nvim-neotest/neotest",
    optional = true,
    dependencies = {
      "nvim-neotest/neotest-jest",
      "marilari88/neotest-vitest",
    },
    opts = {
      adapters = {
        ["neotest-jest"] = {},
        ["neotest-vitest"] = {},
      },
    },
  },
}
