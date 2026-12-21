local api = vim.api
local set = vim.keymap.set

local function setup_harpoon()
    local harpoon = require("harpoon")

    -- NOTE: The navigation functionality has been removed from here. This should be done using the
    -- " mark saved in the Shada file
    harpoon:setup({
        settings = {
            save_on_toggle = true,
            sync_on_ui_close = true,
            menu = { height = 10 },
        },
        -- Using custom selection since the built-in uses bufload
        default = {
            select = function(list_item, list, opts)
                local logger = require("harpoon.logger")
                logger:log("custom#select", list_item, list.name, opts)

                if not list_item then
                    api.nvim_echo({ { "nil list_item", "ErrorMsg" } }, true, {})
                    return
                end

                local ntb = require("nvim-tools._tools_buf")
                local bufname = list_item.value
                local bufnr = ntb.bufname_to_bufnr(bufname)
                if bufnr == 0 then
                    local msg = "Unable to add bufnr for " .. bufname
                    api.nvim_echo({ { msg, "ErrorMsg" } }, true, {})
                    return
                end

                -- Get here since open_buf resolves 0 win numbers
                local cur_win = api.nvim_get_current_win()
                local cur_buf = api.nvim_win_get_buf(cur_win)
                if cur_buf == bufnr then
                    api.nvim_echo({ { "Already in " .. bufname } }, true, {})
                    return
                end

                -- TODO: Why does doing edit here work but doing edit manually doesn't display
                -- relative line numbers?
                -- TODO: Find a permanent solution for this.
                -- vim.cmd.buffer(bufnr)
                vim.cmd("edit " .. bufname)
                vim.cmd("norm! zv")

                local extensions = require("harpoon.extensions")
                extensions.extensions:emit(extensions.event_names.NAVIGATE, {
                    buffer = bufnr,
                })
            end,
        },
    })

    set("n", "<leader>ad", function()
        harpoon:list():add()
    end)

    set("n", "<leader>aa", function()
        harpoon.ui:toggle_quick_menu(harpoon:list(), { height_in_lines = 10 })
    end)

    local mark = 10
    for _ = 1, 10 do
        local this_mark = mark -- 10, 1, 2, 3, 4, 5, 6, 7, 8, 9
        local mod_mark = this_mark % 10 -- 0, 1, 2, 3, 4, 5, 6, 7, 8, 9

        set("n", "'" .. mod_mark, function()
            local open_mark = function()
                return harpoon:list():select(this_mark)
            end

            local ok, result = pcall(open_mark)
            if not ok then
                local chunk = { result or "Unknown error opening harpoon mark", "ErrorMsg" }
                api.nvim_echo({ chunk }, true, { err = true })
            end
        end)

        set("n", "<leader>" .. mod_mark, function()
            print("Use '" .. mod_mark)
        end)

        mark = mod_mark + 1
    end

    set("n", "<leader>ar", function()
        require("mjm.utils").harpoon_rm_buf({ buf = api.nvim_get_current_buf() })
    end)
end

return {
    "ThePrimeagen/harpoon",
    branch = "harpoon2",
    dependencies = { "nvim-lua/plenary.nvim" },
    lazy = false,
    config = function()
        setup_harpoon()
    end,
}

-- FUTURE: No work on this unless it is a significant blocker
-- https://github.com/neovim/neovim/issues/32546 - Data storage
