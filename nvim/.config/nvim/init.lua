-- Neovim — cała konfiguracja w jednym pliku (Nvim >= 0.12)

-- Leader musi być ustawiony przed mapowaniami
vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- ============================== Settings ==============================
local opt = vim.opt

vim.cmd.colorscheme("habamax")
vim.cmd.highlight({ "Normal", "guibg=NONE" })
vim.cmd.highlight({ "Normal", "ctermbg=NONE" })

opt.number = true
opt.relativenumber = true
opt.clipboard = "unnamedplus"
opt.hlsearch = false
opt.tabstop = 4
opt.shiftwidth = 4
opt.expandtab = true
opt.undofile = true
opt.scrolloff = 16
opt.signcolumn = "yes"

-- ============================== Keymaps ==============================
vim.keymap.set("v", "K", ":m '<-2<CR>gv=gv", { noremap = true, silent = true, desc = "Przenieś linie w górę" })
vim.keymap.set("v", "J", ":m '>+1<CR>gv=gv", { noremap = true, silent = true, desc = "Przenieś linie w dół" })
vim.keymap.set("n", "n", "nzzzv", { desc = "Następny wynik (wyśrodkowany)" })
vim.keymap.set("n", "N", "Nzzzv", { desc = "Poprzedni wynik (wyśrodkowany)" })
vim.keymap.set("n", "<C-d>", "<C-d>zz", { desc = "Pół strony w dół (wyśrodkowane)" })
vim.keymap.set("n", "<C-u>", "<C-u>zz", { desc = "Pół strony w górę (wyśrodkowane)" })
vim.keymap.set("n", "<C-j>", "<C-w>j", { desc = "Okno poniżej" })
vim.keymap.set("n", "<C-k>", "<C-w>k", { desc = "Okno powyżej" })
vim.keymap.set("n", "<C-h>", "<C-w>h", { desc = "Okno po lewej" })
vim.keymap.set("n", "<C-l>", "<C-w>l", { desc = "Okno po prawej" })
vim.keymap.set("n", "<leader>f", function() vim.lsp.buf.format({ async = true }) end, { desc = "Formatuj bufor" })
vim.keymap.set("n", "<leader>fj", ":%!jq .<CR>", { desc = "Formatuj bufor (jq)" })
vim.keymap.set("n", "<leader>q", vim.diagnostic.setloclist, { desc = "Diagnostyka (quickfix)" })
vim.keymap.set("x", "<leader>p", '"_dP', { desc = "Wklej bez nadpisywania rejestru" })

-- Podwójny Esc zamyka Neovim, gdy jedynym „prawdziwym” buforem (plik lub oil) jest
-- niezmieniony bieżący bufor; terminale/fzf z działającymi procesami blokują wyjście
vim.keymap.set("n", "<Esc><Esc>", function()
    local real = {}
    for _, b in ipairs(vim.fn.getbufinfo()) do
        if b.loaded then
            local bt = vim.bo[b.bufnr].buftype
            if bt == "terminal" or bt == "prompt" then return end
            if vim.bo[b.bufnr].modified then return end
            -- oil trzyma swój bufor jako unlisted, więc liczymy też po filetype
            if b.listed or vim.bo[b.bufnr].filetype == "oil" then
                table.insert(real, b)
            end
        end
    end
    if #real ~= 1 then return end
    if real[1].bufnr ~= vim.api.nvim_get_current_buf() then return end
    vim.cmd("quit")
end, { silent = true, desc = "Zamknij nvim (jeden czysty bufor)" })

-- Wbudowany terminal w dolnym podziale
local term_buf = nil
local prev_win = nil
vim.keymap.set("n", "<leader>t", function()
    prev_win = vim.api.nvim_get_current_win()
    vim.cmd("botright split")
    if term_buf and vim.api.nvim_buf_is_valid(term_buf) then
        vim.api.nvim_win_set_buf(0, term_buf)
    else
        vim.cmd("terminal")
        term_buf = vim.api.nvim_get_current_buf()
        vim.keymap.set({ "n", "t" }, "<Esc><Esc>", function()
            vim.cmd("close")
            if prev_win and vim.api.nvim_win_is_valid(prev_win) then
                vim.api.nvim_set_current_win(prev_win)
            end
        end, { buffer = term_buf, silent = true, nowait = true, desc = "Wyjdź z terminala" })
    end
    vim.cmd("startinsert")
end, { desc = "Terminal" })

-- ============================== Plugins ==============================
vim.pack.add({
    { src = "https://github.com/nvim-treesitter/nvim-treesitter", branch = "main", build = ":TSUpdate" },
    "https://www.github.com/neovim/nvim-lspconfig",
    "https://github.com/mason-org/mason.nvim",
    "https://github.com/mason-org/mason-lspconfig.nvim",
    "https://github.com/folke/which-key.nvim",
    "https://github.com/nvim-tree/nvim-web-devicons", -- ikonki plików w oil
    "https://github.com/stevearc/oil.nvim",
    "https://github.com/ibhagwan/fzf-lua",
    "https://github.com/tpope/vim-fugitive",
    -- UŻYWANY: pager gita (git/.gitconfig) renderuje nim kolory ANSI, np. `git tr`
    "https://github.com/powerman/vim-plugin-AnsiEsc",
    "https://github.com/MeanderingProgrammer/render-markdown.nvim",
})

-- Serwery LSP: Mason je instaluje i włącza, vim.lsp.enable() łapie je do buforów
local servers = { "clangd", "ols", "bashls", "jdtls", "lua_ls", "kotlin_lsp" }

require("which-key").setup({})
require("mason").setup({})
require("mason-lspconfig").setup({
    ensure_installed = servers,
    automatic_enable = true,
})

-- fzf-lua
do
    local fzf = require("fzf-lua")
    vim.keymap.set("n", "<Leader>ff", function() fzf.files({ cwd = vim.fn.expand("%:p:h") }) end,
        { desc = "FZF: Znajdź pliki (folder aktualnego bufora)" })
    -- rg domyślnie pomija pliki ukryte --hidden to włącza (--glob '!.git/' wyklucza repo gita), a .gitignore nadal jest respektowany
    local rg_opts = "--column --line-number --no-heading --color=always --smart-case --hidden --glob '!.git/'"
    vim.keymap.set("n", "<Leader>fs", function() fzf.live_grep({ rg_opts = rg_opts }) end,
        { desc = "FZF: Szukaj tekstu (ripgrep)" })
end

-- oil: eksplorator plików (domyślny dla `nvim .`)
require("oil").setup({
    columns = { "icon" },
    skip_confirm_for_simple_edits = true,
    view_options = {
        show_hidden = true,
    },
})
vim.keymap.set("n", "<leader>e", function() require("oil").open() end, { desc = "Eksplorator plików (oil)" })

-- Wbudowany undotree z Nvim 0.12
vim.cmd.packadd("nvim.undotree")
vim.keymap.set("n", "<leader>u", function() require("undotree").open() end, { desc = "Undotree" })

-- ============================== LSP ==============================
do
    vim.o.autocomplete = true
    vim.opt.completeopt = { "menuone", "noinsert", "popup", "fuzzy" }

    vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("my.lsp", {}),
        callback = function(ev)
            vim.keymap.set("n", "gd", vim.lsp.buf.definition, { buffer = ev.buf, desc = "Idź do definicji" })
            vim.keymap.set("n", "K", vim.lsp.buf.hover, { buffer = ev.buf, desc = "Dokumentacja (hover)" })
            vim.keymap.set("n", "<Leader>rn", vim.lsp.buf.rename, { buffer = ev.buf, desc = "Zmień nazwę symbolu" })
            vim.keymap.set("n", "grr", function() require("fzf-lua").lsp_references() end,
                { buffer = ev.buf, desc = "Użycia symbolu (fzf)" })
            vim.keymap.set("n", "gri", function() require("fzf-lua").lsp_implementations() end,
                { buffer = ev.buf, desc = "Implementacje (fzf)" })
            local client = assert(vim.lsp.get_client_by_id(ev.data.client_id))
            if client:supports_method("textDocument/completion") then
                vim.lsp.completion.enable(true, client.id, ev.buf, { autotrigger = true })
            end
        end,
    })

    vim.lsp.config("lua_ls", {
        settings = {
            Lua = {
                diagnostics = { globals = { "vim" } },
                telemetry = { enable = false },
            },
        },
    })

    for _, server in ipairs(servers) do
        vim.lsp.enable(server)
    end
end

-- ============================== Treesitter ==============================
do
    local treesitter = require("nvim-treesitter")
    treesitter.setup({})

    -- c, lua, markdown, vim, vimdoc są już wbudowane w dystrybucję Nvim 0.12
    local ensure_installed = {
        "html", "css", "javascript", "json", "bash",
        "odin", "kotlin", "java", "go",
    }

    local config = require("nvim-treesitter.config")
    local to_install = vim.tbl_filter(function(lang)
        return not vim.list_contains(config.get_installed(), lang)
    end, ensure_installed)
    if #to_install > 0 then
        treesitter.install(to_install)
    end

    vim.api.nvim_create_autocmd("FileType", {
        group = vim.api.nvim_create_augroup("TreeSitterConfig", { clear = true }),
        callback = function(args)
            local lang = vim.treesitter.language.get_lang(args.match)
            -- startuj tylko gdy parser faktycznie istnieje (wbudowany lub zainstalowany)
            if lang and #vim.api.nvim_get_runtime_file(("parser/%s.so"):format(lang), true) > 0 then
                vim.treesitter.start(args.buf)
            end
        end,
    })
end

require("render-markdown").setup({
    completions = { lsp = { enabled = true } },
})

-- ============================== Statusline ==============================
require("status_line")

-- ============================== Autocommands ==============================
local default_group = vim.api.nvim_create_augroup("user_config", { clear = true })

vim.api.nvim_create_autocmd("TextYankPost", {
    desc = "Podświetl skopiowany tekst",
    group = default_group,
    callback = function()
        vim.highlight.on_yank()
    end,
})

vim.api.nvim_create_autocmd("BufReadPost", {
    desc = "Wróć do ostatniej pozycji edycji po otwarciu pliku",
    group = default_group,
    callback = function()
        local mark = vim.api.nvim_buf_get_mark(0, '"')
        local lcount = vim.api.nvim_buf_line_count(0)
        local line = mark[1]
        local ft = vim.bo.filetype
        if line > 0 and line <= lcount
            and vim.fn.index({ "commit", "gitrebase", "xxd" }, ft) == -1
            and not vim.o.diff then
            pcall(vim.api.nvim_win_set_cursor, 0, mark)
        end
    end,
})
