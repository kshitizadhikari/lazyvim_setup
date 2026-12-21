-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- Put the server socket in the terminal title so i3's alt+q
-- (~/.config/i3/scripts/smart-kill.sh) can ask this Neovim to :confirm qa
-- instead of killing the window with unsaved changes.
vim.opt.title = true
vim.opt.titlestring = "%t - nvim [" .. vim.v.servername .. "]"
