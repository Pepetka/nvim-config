local M = {}

---@return TabBuffersReviews
function M.new()
  ---@type table<integer, TabBuffersReviewRecord>
  local records = {}
  local registry = {}
  ---@cast registry TabBuffersReviews

  function registry.get(tab)
    local record = records[tab]
    return record and record.view or nil
  end

  function registry.observe(tab, view, original)
    local previous = records[tab]
    local record = { view = view, original = original, owned = original ~= true }
    if previous then
      record.original, record.owned = previous.original, previous.owned
    end
    records[tab] = record
    return original ~= true
  end

  function registry.close(tab, view, current)
    local record = records[tab]
    if not record or record.view ~= view then
      return false, current
    end
    records[tab] = nil
    if record.owned and current == true then
      return true, record.original
    end
    return false, current
  end

  function registry.prune(valid)
    for tab in pairs(records) do
      if not valid(tab) then
        records[tab] = nil
      end
    end
  end

  return registry
end

---@param tabs integer[]
---@param previous? integer
---@param find_window fun(tab: integer): integer?
---@return integer?
function M.destination_window(tabs, previous, find_window)
  local win = previous and find_window(previous)
  if win then
    return win
  end
  for _, tab in ipairs(tabs) do
    if tab ~= previous then
      win = find_window(tab)
      if win then
        return win
      end
    end
  end
end

return M
