local api = vim.api
local set = vim.keymap.set

---@type string[]
local langs = {
    -- Update built-ins
    "c",
    "lua",
    "markdown",
    "markdown_inline",
    "query",
    "vim",
    "vimdoc",
    -- Others
    "bash",
    "c_sharp",
    "css",
    "diff",
    "git_rebase",
    "gitattributes",
    "gitcommit",
    "gitignore",
    "go",
    "html",
    "javascript",
    "json",
    "odin",
    "perl",
    "python",
    "rust",
    "sql",
    "typescript",
    "typst",
    -- "tmux", -- Errors on things that are correct
}

local fts = vim.deepcopy(langs) ---@type string[]
fts[#fts + 1] = "sh"

---@return integer
local function get_vpos()
    local vregion = require("nvim-tools._tools_misc").region_from_positions(".", "v", "v", false)
    local vregionpos4 = require("nvim-tools._tools_range").from_region(vregion)
    vregionpos4[2] = math.max(vregionpos4[2] - 1, 0)
    vregionpos4[4] = math.max(vregionpos4[4] - 1, 0)

    local row, col = unpack(api.nvim_win_get_cursor(0))
    local start = row == vregionpos4[1] and col == vregionpos4[2] and -1 or 0 ---@type integer
    local fin = row == vregionpos4[3] and col == vregionpos4[4] and 1 or 0 ---@type integer

    local sum = start + fin
    return sum
end

-- LOW: PR: It would be useful if the Text Object maps set a prior context mark if they moved far
-- enough.

---@param ev vim.api.keyset.create_autocmd.callback_args
---@return nil
local function map_objects(ev)
    ---@type {[1]: string, [2]:string }[]
    local select_maps = {
        { "is", "@assignment.rhs" },
        { "as", "@assignment.outer" },
        { "iS", "@assignment.lhs" },
        { "aS", "@assignment.inner" },
        { "if", "@call.inner" }, -- From minimal init
        { "af", "@call.outer" },
        { "i/", "@comment.inner" }, -- :h [/
        { "a/", "@comment.outer" },
        -- Because [d]d is diagnostic jump, this mapping sacrifices:
        -- - Conditional move
        -- - id/ad text objects for diagnostics
        -- - (d)d for diagnostic swap
        -- However, the above use cases are niche, whereas the keymap real estate savings is
        -- non-trivial.
        { "id", "@conditional.inner" }, -- From minimal init
        { "ad", "@conditional.outer" },
        { "im", "@function.inner" }, -- :h [m
        { "am", "@function.outer" },
        { "io", "@loop.inner" }, -- From minimal init
        { "ao", "@loop.outer" },
        { "i,", "@parameter.inner" },
        { "a,", "@parameter.outer" },
        { "i.", "@return.inner" },
        { "a.", "@return.outer" },
        -- Custom object
        { "i#", "@preproc.inner" }, -- :h [#
        { "a#", "@preproc.outer" },
    }

    local select = require("nvim-treesitter-textobjects.select")
    for _, m in pairs(select_maps) do
        set({ "x", "o" }, m[1], function()
            select.select_textobject(m[2], "textobjects")
        end, { buf = ev.buf })
    end

    ---@type {[1]:string, [2]:string, [3]:string }[]
    local move_maps = {
        { "[s", "]s", "@assignment.outer" },
        { "[f", "]f", "@call.outer" },
        { "[/", "]/", "@comment.outer" },
        -- { "[d", "]d", "@conditional.outer" }, -- Overwrites diagnostic jumping
        { "[m", "]m", "@function.outer" },
        { "[o", "]o", "@loop.outer" },
        { "[,", "],", "@parameter.inner" },
        { "[.", "].", "@return.outer" },
        -- Custom objects
        { "[#", "]#", "@preproc.outer" },
        { '["', ']"', "@string.inner" },
    }
    -- MID: Some of these maps, like [m]m, should also zz.
    -- Needs to be dependent on mode, function, and if it does scroll. Like doing zz for something
    -- in the same window might be dis-orienting.

    local move = require("nvim-treesitter-textobjects.move")
    for _, m in pairs(move_maps) do
        set({ "n", "o" }, m[1], function()
            move.goto_previous_start(m[3], "textobjects")
        end, { buf = ev.buf })

        set("n", m[2], function()
            move.goto_next_start(m[3], "textobjects")
        end, { buf = ev.buf })

        set("o", m[2], function()
            move.goto_next_end(m[3], "textobjects")
        end, { buf = ev.buf })

        set({ "x" }, m[1], function()
            local first_vpos = get_vpos() ---@type integer
            if first_vpos < 1 then
                move.goto_previous_start(m[3], "textobjects")
                return
            end

            local cur_start = api.nvim_win_get_cursor(0)
            move.goto_previous_end(m[3], "textobjects")
            local next_vpos = get_vpos()
            if next_vpos == -1 then
                api.nvim_win_set_cursor(0, cur_start)
                move.goto_previous_start(m[3], "textobjects")
            end
        end, { buf = ev.buf })

        set("x", m[2], function()
            local start_vpos = get_vpos() ---@type integer
            if start_vpos > -1 then
                move.goto_next_end(m[3], "textobjects")
                return
            end

            local cur_start = api.nvim_win_get_cursor(0)
            move.goto_next_start(m[3], "textobjects")
            local fin_vpos = get_vpos()
            if fin_vpos == 1 then
                api.nvim_win_set_cursor(0, cur_start)
                move.goto_next_end(m[3], "textobjects")
            end
        end, { buf = ev.buf })
    end

    ---@type { [1]:string, [2]:string, [3]:string }[]
    local swap_maps = {
        { "(s", ")s", "@assignment.rhs" },
        { "(f", ")f", "@call.outer" },
        { "(/", ")/", "@comment.outer" },
        { "(d", ")d", "@conditional.outer" },
        { "(m", ")m", "@function.outer" },
        { "(o", ")o", "@loop.outer" },
        { "(,", "),", "@parameter.inner" }, -- Outer can break commas if swapped at end
        { "(.", ").", "@return.outer" },
        -- Custom objects
        { "(#", ")#", "@preproc.outer" },
        { '("', ')"', "@string.outer" },
    }
    -- MID: Try to define custom conditional swaps so that the inner condition is what can be
    -- swapped, also try to define the selections so that left and right can be selected
    -- individually. Last attempt at doing this did not work. Treesitter quries are nasty.
    -- MID: Should be able to use (d/)d to swap elements of a Lua ternary.

    set({ "n" }, "(", "<nop>", { buf = ev.buf })
    set({ "n" }, ")", "<nop>", { buf = ev.buf })
    local swap = require("nvim-treesitter-textobjects.swap")
    for _, m in pairs(swap_maps) do
        set("n", m[1], function()
            swap.swap_previous(m[3], "textobjects")
        end, { buf = ev.buf })

        set("n", m[2], function()
            swap.swap_next(m[3], "textobjects")
        end, { buf = ev.buf })
    end
end

---@param ev vim.api.keyset.create_autocmd.callback_args
---@return nil
local function map_climber(ev)
    local sel_prev = { buf = ev.buf, desc = "Select previous node" }
    set({ "n", "x", "o" }, "[n", "<Plug>(treeclimber-select-previous)", sel_prev)
    local sel_next = { buf = ev.buf, desc = "Select the next node" }
    set({ "n", "x" }, "]n", "<Plug>(treeclimber-select-next)", sel_next)
    local sel_forward_end = { buf = ev.buf, desc = "Select forward and move to node end" }
    set({ "o" }, "]n", "<Plug>(treeclimber-select-forward-end)", sel_forward_end)

    local grow_back = { buf = ev.buf, desc = "Grow selection backward" }
    set({ "n", "x", "o" }, "[N", "<Plug>(treeclimber-select-grow-backward)", grow_back)
    local grow_forward = { buf = ev.buf, desc = "Grow selection forward" }
    set({ "n", "x", "o" }, "]N", "<Plug>(treeclimber-select-grow-forward)", grow_forward)

    -- PR: I would be good to have shrink backward and shrink forward maps. Would put them on
    -- alt
    -- PR: Would be useful to have a "sibling fill" map. Would, for example, select all
    -- neightboring function parameters. Would put on iE

    local sel_cur = { buf = ev.buf, desc = "Select child node" }
    set({ "x", "o" }, "in", "<Plug>(treeclimber-select-shrink)", sel_cur)
    local sel_exp = { buf = ev.buf, desc = "Select parent node (around)" }
    set({ "x", "o" }, "an", "<Plug>(treeclimber-select-expand)", sel_exp)
end

return {
    {
        "nvim-treesitter/nvim-treesitter",
        -- LOW: Unsure why this still has to be set manually even though it's the default
        branch = "main",
        build = ":TSUpdate",
        config = function()
            require("nvim-treesitter").install(langs)
            api.nvim_create_autocmd({ "FileType" }, {
                group = api.nvim_create_augroup("mjm.nvim-treesitter.start", {}),
                pattern = fts,
                callback = function(ev)
                    local buf = ev.buf
                    vim.treesitter.start(buf)
                    local expr = "v:lua.require'nvim-treesitter'.indentexpr()"
                    api.nvim_set_option_value("indentexpr", expr, { buf = buf })
                    -- MID: Does not work for whatever reason.
                    -- api.nvim_set_option_value("indentexpr", function()
                    --     ts.indentexpr()
                    -- end, { buf = buf })
                end,
            })
        end,
    },
    {
        "nvim-treesitter/nvim-treesitter-textobjects",
        branch = "main",
        init = function()
            require("nvim-treesitter-textobjects").setup({
                select = { lookahead = true, include_surrounding_whitespace = false },
                move = { set_jumps = false },
            })

            api.nvim_create_autocmd("FileType", {
                group = api.nvim_create_augroup("mjm-ts-objects-map", {}),
                pattern = fts,
                callback = map_objects,
            })
        end,
    },
    {
        "nvim-treesitter/nvim-treesitter-context",
        init = function()
            require("treesitter-context").setup({
                enable = true,
                separator = "─",
            })

            -- MAYBE: Disable rnu in context windows?
            set("n", "<leader>tc", "<cmd>TSContext toggle<cr>")
        end,
    },
    {
        -- MID: Plugin enter errors when trying to grow selection in markdown. Unsure if this is
        -- a treeclimber or Neovim issue
        -- Can test by comparing Nvim's built-in selection.
        "Dkendal/nvim-treeclimber",
        init = function()
            -- Treeclimber's default hl mixing errors on my colorscheme. I think this is because I
            -- use transparent bgs. Prevent it from running with an empty function.
            api.nvim_set_var("treeclimber", { highlight = function() end })

            api.nvim_set_hl(0, "TreeClimberParent", { link = "Search" })
            api.nvim_set_hl(0, "TreeClimberParentStart", { link = "Search" })
            -- While the fg in here shows in the Visual highlight region if it overlaps, the
            -- colorscheme does not blend well with the green bg.
            api.nvim_set_hl(0, "TreeClimberSibling", { fg = "#FFF0E0", bg = "#3F7046" })
            api.nvim_set_hl(0, "TreeClimberSiblingBoundary", { fg = "#FFF0E0", bg = "#3F7046" })

            api.nvim_create_autocmd("FileType", {
                group = api.nvim_create_augroup("mjm-map-climber", {}),
                pattern = fts,
                callback = map_climber,
            })
        end,
    },
}

-- MAYBE: https://github.com/romus204/tree-sitter-manager.nvim
-- MAYBE: https://github.com/arborist-ts/arborist.nvim
-- WASM based ts parsers
