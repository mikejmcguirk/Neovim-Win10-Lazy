return {
    -- dir = "~/Documents/nvim-plugin-dev/farsight.nvim/",
    "mikejmcguirk/farsight.nvim",
    lazy = false,
    init = function()
        vim.g.farsight = {
            csearch = {
                on_start = function()
                    vim.api.nvim_cmd({ cmd = "nohlsearch" })
                end,
            },
            live = {
                on_start = function()
                    vim.api.nvim_cmd({ cmd = "nohlsearch" })
                    require("farsight").csearch.stop_continuation_mode()
                end,
            },
            static = {
                on_start = function()
                    vim.api.nvim_cmd({ cmd = "nohlsearch" })
                    require("farsight").csearch.stop_continuation_mode()
                end,
            },
        }
    end,
}
