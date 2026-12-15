-- Go debugging with Delve + nvim-dap, written from scratch.
--
-- Replaces every other Go debug entry: nvim-dap-go is disabled and
-- mason-nvim-dap is told not to register its "Delve: ..." configurations.
--
-- Works in any Go project:
--   * cwd is the Go module root (nearest go.mod above the current file)
--   * a .env file is loaded if present (repo root first, module root overrides)
--   * main packages are discovered with `go list`, so cmd/* layouts just work
--
-- Keys (on top of LazyVim's <leader>d* DAP keys):
--   <leader>dc  pick a configuration / continue
--   <leader>dT  debug the Go test under the cursor
--   <leader>db  toggle breakpoint   <leader>du  toggle UI   <leader>dt  terminate

local M = {}

local function dlv_path()
  local mason = vim.fn.stdpath("data") .. "/mason/bin/dlv"
  if vim.fn.executable(mason) == 1 then
    return mason
  end
  if vim.fn.executable("dlv") == 1 then
    return "dlv"
  end
  return vim.fn.expand("~/go/bin/dlv")
end

local function buf_dir()
  local name = vim.api.nvim_buf_get_name(0)
  if name == "" then
    return vim.fn.getcwd()
  end
  return vim.fs.dirname(name)
end

function M.module_root()
  return vim.fs.root(buf_dir(), "go.mod") or vim.fn.getcwd()
end

local function read_dotenv(path, into)
  local file = io.open(path, "r")
  if not file then
    return into
  end
  for line in file:lines() do
    line = line:gsub("\r$", "")
    local key, value = line:match("^%s*export%s+([%w_]+)%s*=%s*(.*)$")
    if not key then
      key, value = line:match("^%s*([%w_]+)%s*=%s*(.*)$")
    end
    if key then
      local quote = value:sub(1, 1)
      if (quote == '"' or quote == "'") and value:sub(-1) == quote and #value >= 2 then
        value = value:sub(2, -2)
      else
        value = value:gsub("%s+#.*$", ""):gsub("%s+$", "")
      end
      into[key] = value
    end
  end
  file:close()
  return into
end

function M.env()
  local root = M.module_root()
  local env = {}
  local repo = vim.fs.root(root, ".git")
  if repo and repo ~= root then
    read_dotenv(repo .. "/.env", env)
  end
  read_dotenv(root .. "/.env", env)
  return env
end

-- All `package main` directories in the module, via `go list`.
local function main_packages(root)
  local res = vim
    .system({ "go", "list", "-f", '{{if eq .Name "main"}}{{.Dir}}{{end}}', "./..." }, { cwd = root, text = true })
    :wait(15000)
  if res.code ~= 0 then
    vim.notify("go list failed:\n" .. (res.stderr or ""), vim.log.levels.ERROR, { title = "Go debug" })
    return {}
  end
  local dirs = {}
  for dir in res.stdout:gmatch("[^\n]+") do
    dirs[#dirs + 1] = dir
  end
  return dirs
end

-- Evaluated by nvim-dap inside a coroutine, so the picker can yield.
local function pick_main_package()
  local dap = require("dap")
  local root = M.module_root()
  local dirs = main_packages(root)
  if #dirs == 0 then
    vim.notify("No main package found in " .. root, vim.log.levels.WARN, { title = "Go debug" })
    return dap.ABORT
  end
  local choice = require("dap.ui").pick_if_many(dirs, "Main package:", function(dir)
    local rel = vim.fs.relpath(root, dir)
    return (rel == "." or rel == nil) and "./ (module root)" or "./" .. rel
  end)
  return choice or dap.ABORT
end

local function ask_args()
  local input = vim.fn.input("Args: ")
  return require("dap.utils").splitstr(input)
end

local function current_package()
  return buf_dir()
end

-- Name of the Test/Benchmark/Fuzz/Example function enclosing the cursor.
local function nearest_test()
  local lnum = vim.api.nvim_win_get_cursor(0)[1]
  local lines = vim.api.nvim_buf_get_lines(0, 0, lnum, false)
  for i = #lines, 1, -1 do
    local name = lines[i]:match("^func%s+((%u%l+)[%w_]*)%s*%(")
    if name then
      local kind = name:match("^(%u%l+)")
      if kind == "Test" or kind == "Benchmark" or kind == "Fuzz" or kind == "Example" then
        return name, kind
      end
    end
  end
end

function M.debug_nearest_test()
  if not vim.api.nvim_buf_get_name(0):match("_test%.go$") then
    return vim.notify("Not a _test.go file", vim.log.levels.WARN, { title = "Go debug" })
  end
  local name, kind = nearest_test()
  if not name then
    return vim.notify("No test function above the cursor", vim.log.levels.WARN, { title = "Go debug" })
  end
  local args = kind == "Benchmark" and { "-test.run", "^$", "-test.bench", "^" .. name .. "$" }
    or { "-test.run", "^" .. name .. "$" }
  require("dap").run({
    type = "go",
    name = "Go: " .. name,
    request = "launch",
    mode = "test",
    program = buf_dir(),
    args = args,
    cwd = M.module_root(),
    env = M.env(),
    outputMode = "remote",
  })
end

function M.setup()
  local dap = require("dap")

  dap.adapters.go = function(callback, config)
    if config.request == "attach" and config.mode == "remote" then
      -- An already-running `dlv --headless --listen=host:port ...` (e.g. in Docker).
      callback({ type = "server", host = config.host, port = config.port })
      return
    end
    callback({
      type = "server",
      port = "${port}",
      executable = {
        command = dlv_path(),
        args = { "dap", "-l", "127.0.0.1:${port}" },
        detached = vim.fn.has("win32") == 0,
      },
      options = { initialize_timeout_sec = 20 },
    })
  end

  local function launch(name, opts)
    return vim.tbl_extend("force", {
      type = "go",
      name = name,
      request = "launch",
      mode = "debug",
      cwd = M.module_root,
      env = M.env,
      outputMode = "remote",
    }, opts)
  end

  -- Assigned, not extended: these are the only Go configurations.
  dap.configurations.go = {
    launch("Go: Debug main package", { program = pick_main_package }),
    launch("Go: Debug main package (with args)", { program = pick_main_package, args = ask_args }),
    launch("Go: Debug current package", { program = current_package }),
    launch("Go: Debug tests in current package", { mode = "test", program = current_package }),
    {
      type = "go",
      name = "Go: Attach to local process",
      request = "attach",
      mode = "local",
      processId = function()
        return require("dap.utils").pick_process({ filter = function(p) return p.name:match("[^/]+$") ~= "dlv" end })
      end,
    },
    {
      type = "go",
      name = "Go: Attach to remote dlv (headless / Docker)",
      request = "attach",
      mode = "remote",
      host = function()
        local host = vim.fn.input("dlv host: ", "127.0.0.1")
        return host ~= "" and host or "127.0.0.1"
      end,
      port = function()
        return tonumber(vim.fn.input("dlv port: ", "2345")) or 2345
      end,
      substitutePath = function()
        local remote = vim.fn.input("Source path inside container (empty = same as local): ", "/app")
        if remote == "" then
          return nil
        end
        return { { from = M.module_root(), to = remote } }
      end,
    },
  }
end

return {
  -- Remove the other sources of Go debug entries.
  { "leoluz/nvim-dap-go", enabled = false },
  {
    "jay-babu/mason-nvim-dap.nvim",
    optional = true,
    opts = {
      ensure_installed = { "delve" },
      handlers = { delve = function() end },
    },
  },

  -- neotest (<leader>td) debugs Go tests through the same adapter, with .env.
  {
    "nvim-neotest/neotest",
    optional = true,
    opts = {
      adapters = {
        ["neotest-golang"] = {
          dap_mode = "manual",
          dap_manual_config = {
            type = "go",
            name = "Neotest: Debug test",
            request = "launch",
            mode = "test",
            outputMode = "remote",
            env = function() return M.env() end,
          },
        },
      },
    },
  },

  {
    "mfussenegger/nvim-dap",
    optional = true,
    keys = {
      { "<leader>dT", function() M.debug_nearest_test() end, ft = "go", desc = "Debug Go Test Under Cursor" },
    },
    -- LazyVim's nvim-dap `config` ignores opts; using an opts function runs our
    -- setup when nvim-dap loads without replacing LazyVim's config.
    opts = function(_, opts)
      M.setup()
      return opts
    end,
  },
}
