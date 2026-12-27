local helpers = { checks = 0 }

function helpers.eq(actual, expected, msg)
  helpers.checks = helpers.checks + 1
  if actual ~= expected then
    error(string.format("%s: expected %s, got %s", msg, vim.inspect(expected), vim.inspect(actual)), 2)
  end
end

function helpers.check(cond, msg)
  helpers.checks = helpers.checks + 1
  if not cond then
    error(string.format("%s: check failed", msg), 2)
  end
end

local function deep_equal(a, b)
  if a == b then
    return true
  end
  if type(a) ~= "table" or type(b) ~= "table" then
    return false
  end
  for k, v in pairs(a) do
    if not deep_equal(v, b[k]) then
      return false
    end
  end
  for k in pairs(b) do
    if a[k] == nil then
      return false
    end
  end
  return true
end

function helpers.eq_deep(actual, expected, msg)
  helpers.checks = helpers.checks + 1
  if not deep_equal(actual, expected) then
    error(string.format("%s: expected %s, got %s", msg, vim.inspect(expected), vim.inspect(actual)), 2)
  end
end

function helpers.contains(haystack, needle, msg)
  helpers.checks = helpers.checks + 1
  if type(haystack) ~= "string" or not haystack:find(needle, 1, true) then
    error(string.format("%s: %q not found in %s", msg, needle, vim.inspect(haystack)), 2)
  end
end

function helpers.no_errors(fn, msg)
  helpers.checks = helpers.checks + 1
  local ok, err = pcall(fn)
  if not ok then
    error(string.format("%s: unexpected error: %s", msg, tostring(err)), 2)
  end
end

-- Picker on_tab tests replace vim.bo with a fake; keep the real one to restore.
helpers.real_bo = vim.bo

return helpers
