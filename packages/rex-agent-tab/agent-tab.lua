-- agent-tab: cmd+t opens a tab with an agent pane beside a shell pane, both in
-- the focused pane's directory. Resolve the launcher on the pane's host,
-- since the Mac app can run this action for a remote session.
local M = {}

local function focused_cwd(ctx)
  local proc = assert(rex.block.call("com.superlogical.terminal", "process", {
    block_id = assert(ctx.block_id, "Focus a terminal pane first"),
  }))
  return assert(proc.foreground and proc.foreground.cwd, "Rex couldn't read the focused process's working directory")
end

function M.setup()
  rex.action({
    name = "agent_tab",
    title = "New Agent and Shell Tab",
    run = function(ctx)
      local cwd = focused_cwd(ctx)
      local function pane(command)
        return rex.layout.block({
          flavor = "com.superlogical.terminal.shell",
          options = { cwd = cwd, command = command },
        })
      end
      local tab = assert(rex.session.new_window({ layout = pane() }))
      local shell = tab.block_ids[1]
      assert(rex.session.zoom_block({ block_id = shell, zoom = true }))
      local agent = assert(rex.session.new_split({
        anchor_id = shell,
        direction = "horizontal",
        side = "before",
        focus = false,
        layout = pane({ "sh", "-c", 'exec "$HOME/.local/bin/rex-agent-tab" "$@"', "rex-agent-tab", shell, tab.window_id }),
      }))
      tab.block_ids = { agent.block_ids[1], shell }
      -- Select silently accepts an unseen ID. A mark-read RPC waits for it in the Mac app's tab list.
      local read_tab = { window_id = tab.window_id, unread = false }
      if ctx.origin == "key" or ctx.origin == "palette" then
        local ready, err = rex.call("client.perform", {
          client_id = ctx.client_id,
          session_id = ctx.session_id,
          action = "client.tab.unread",
          args = read_tab,
          timeout_ms = 6000,
        })
        if not ready then
          rex.log("warn", "Couldn't confirm the new tab reached the app: " .. tostring(err))
        end
      else
        rex.client.queue("client.tab.unread", read_tab)
      end
      rex.client.queue("session.select", { session_id = ctx.session_id, window_id = tab.window_id })
      rex.client.queue("pane.focus", { direction = "right", wrap = false })
      return tab
    end,
  })
  rex.bind("cmd+t", "agent_tab")
end

return M
