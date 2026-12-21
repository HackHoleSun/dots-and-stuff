-- import null-ls plugin safely
local setup, null_ls = pcall(require, "null-ls")
if not setup then
    return
end

local formatting = null_ls.builtins.formatting

-- to setup format on save
local augroup = vim.api.nvim_create_augroup("LspFormatting", {})

null_ls.setup({
    debug = true,
    sources = {
        formatting.stylua.with({
            extra_args = { "--indent-type", "Spaces" },
        }),
        formatting.pint,
        formatting.blade_formatter.with({
            extra_args = {
                "--wrap",
                "200",
            },
        }),
        formatting.prettier.with({
            filetypes = { "html", "css", "json" },
            extra_args = {
                "--html-whitespace-sensitivity",
                "ignore",
            },
        }),
        formatting.ktlint.with({
            args = function(params)
                return { "--format", "--stdin", "--log-level=none", "--stdin-path=" .. params.bufname }
            end,
        }),
    },
    -- configure format on save
    on_attach = function(current_client, bufnr)
        if current_client:supports_method("textDocument/formatting") then
            vim.api.nvim_clear_autocmds({ group = augroup, buffer = bufnr })
            vim.api.nvim_create_autocmd("BufWritePre", {
                group = augroup,
                buffer = bufnr,
                callback = function()
                    vim.lsp.buf.format({
                        filter = function(client)
                            --  only use null-ls for formatting instead of lsp server
                            return client.name == "null-ls"
                        end,
                        bufnr = bufnr,
                        timeout_ms = 20000,
                    })
                end,
            })
        end
    end,
})

local ktlint_ns = vim.api.nvim_create_namespace("ktlint")

local function run_ktlint(bufnr)
    local bufname = vim.api.nvim_buf_get_name(bufnr)
    local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)

    vim.system(
        { "ktlint", "--reporter=json", "--log-level=none", "--stdin", "--stdin-path=" .. bufname },
        { stdin = table.concat(lines, "\n") },
        function(result)
            local ok, parsed = pcall(vim.json.decode, result.stderr)
            if not ok or not parsed then return end

            local diags = {}
            for _, file_output in ipairs(parsed) do
                for _, err in ipairs(file_output.errors or {}) do
                    table.insert(diags, {
                        lnum = err.line - 1,
                        col = (err.column or 1) - 1,
                        message = err.message,
                        severity = vim.diagnostic.severity.WARN,
                        source = "ktlint",
                    })
                end
            end

            vim.schedule(function()
                vim.diagnostic.set(ktlint_ns, bufnr, diags)
            end)
        end
    )
end

vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost" }, {
    pattern = "*.kt",
    callback = function(args)
        run_ktlint(args.buf)
    end,
})
