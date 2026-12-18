-- Terminals as regular buffers (they show up as tabs in the tabufline).
--   <leader>tt  jump to the most recent terminal, or create one
--   <leader>tn  always create a new terminal
--   <S-Tab>     (normal or terminal mode, in a terminal buffer) next terminal

local kinds = {
    term = { label = "Terminal", bufs = {}, last = nil, count = 0 },
}

local function valid(buf)
    return buf and vim.api.nvim_buf_is_valid(buf)
end

-- Pick the window to host the terminal: the current one, unless it's a sidebar
-- (nvim-tree etc.), in which case use the first normal non-floating window.
local function target_win()
    local function ok(win)
        local bt = vim.bo[vim.api.nvim_win_get_buf(win)].buftype
        return bt == "" or bt == "terminal"
    end
    local cur = vim.api.nvim_get_current_win()
    if ok(cur) then
        return cur
    end
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.api.nvim_win_get_config(win).relative == "" and ok(win) then
            return win
        end
    end
    return cur
end

-- Switch the current window to the next live buffer of the same kind (wraps around).
local function cycle(kind)
    local live = {}
    for _, b in ipairs(kinds[kind].bufs) do
        if valid(b) then
            table.insert(live, b)
        end
    end
    kinds[kind].bufs = live
    if #live < 2 then
        return
    end
    local cur = vim.api.nvim_get_current_buf()
    for i, b in ipairs(live) do
        if b == cur then
            vim.api.nvim_win_set_buf(0, live[i % #live + 1])
            return
        end
    end
end

local function create(kind)
    local k = kinds[kind]
    vim.api.nvim_set_current_win(target_win())
    vim.cmd("enew")
    local buf = vim.api.nvim_get_current_buf()

    vim.fn.jobstart(k.cmd or { vim.o.shell }, {
        term = true,
        on_exit = function()
            vim.schedule(function()
                if valid(buf) then
                    vim.api.nvim_buf_delete(buf, { force = true })
                end
            end)
        end,
    })

    k.count = k.count + 1
    vim.b[buf].term_default_name = ("%s %d"):format(k.label, k.count)
    pcall(vim.api.nvim_buf_set_name, buf, vim.b[buf].term_default_name)
    table.insert(k.bufs, buf)
    k.last = buf
    vim.b[buf].managed_term = kind

    vim.keymap.set("n", "q", "<cmd>bdelete!<cr>", { buffer = buf, nowait = true, silent = true })
    vim.keymap.set({ "n", "t" }, "<S-Tab>", function() cycle(kind) end, {
        buffer = buf,
        nowait = true,
        silent = true,
        desc = "Next " .. k.label .. " buffer",
    })
    vim.cmd("startinsert")
end

local function open(kind)
    local k = kinds[kind]
    if not valid(k.last) then
        k.last = nil
        for i = #k.bufs, 1, -1 do
            if valid(k.bufs[i]) then
                k.last = k.bufs[i]
                break
            end
        end
    end
    if not k.last then
        return create(kind)
    end

    -- Already visible in this tab? Focus it. Otherwise show it in the target window.
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.api.nvim_win_get_buf(win) == k.last then
            vim.api.nvim_set_current_win(win)
            vim.cmd("startinsert")
            return
        end
    end
    vim.api.nvim_win_set_buf(target_win(), k.last)
    vim.api.nvim_set_current_win(target_win())
    vim.cmd("startinsert")
end

-- Name the buffer (and so its tabufline tab) after the title the program sets via
-- OSC 0/2, e.g. Claude Code's session name. Falls back to "Terminal N" if cleared.
local function set_name(buf, name)
    name = name:gsub("/", "-")
    for i = 1, 20 do
        local candidate = i == 1 and name or ("%s (%d)"):format(name, i)
        if vim.api.nvim_buf_get_name(buf):match("[^/]*$") == candidate then
            return
        end
        if pcall(vim.api.nvim_buf_set_name, buf, candidate) then
            return
        end
    end
end

vim.api.nvim_create_autocmd("TermRequest", {
    group = vim.api.nvim_create_augroup("term-buffers-title", { clear = true }),
    callback = function(args)
        local kind = vim.b[args.buf].managed_term
        if not kind then
            return
        end
        local code, title = args.data.sequence:match("^\27%](%d+);(.*)$")
        if code ~= "0" and code ~= "2" then
            return
        end
        title = vim.trim(title:gsub("[%z\1-\31\127]", ""))
        if title == "" then
            title = vim.b[args.buf].term_default_name
        end
        set_name(args.buf, title)
        vim.cmd("redrawtabline")
    end,
})

-- Track the most recently used buffer per kind, and enter insert mode on arrival.
vim.api.nvim_create_autocmd("BufEnter", {
    group = vim.api.nvim_create_augroup("term-buffers", { clear = true }),
    callback = function(args)
        local kind = vim.b[args.buf].managed_term
        if kind and vim.bo[args.buf].buftype == "terminal" then
            kinds[kind].last = args.buf
            vim.cmd("startinsert")
        end
    end,
})

local map = vim.keymap.set
map("n", "<leader>tt", function() open("term") end, { desc = "Terminal: open / jump to" })
map("n", "<leader>tn", function() create("term") end, { desc = "Terminal: new" })
