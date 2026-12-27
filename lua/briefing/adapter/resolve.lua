local M = {}

--- Fully resolve all tokens in `raw_text` into plain text by substituting
--- each token's raw string with its resolver's content. Tokens with no
--- resolver are left in place as-is. Shared by adapters that inline
--- everything (terminal, callback). Context is required lazily so test
--- stubs installed in `package.loaded` take effect.
---@param raw_text string
---@param tokens briefing.Token[]
---@param prev_winid? integer
---@return string  fully resolved prompt text
function M.resolve_text(raw_text, tokens, prev_winid)
  local context = require("briefing.context")
  local substitute = require("briefing.context.substitute").substitute
  return substitute(raw_text, tokens, function(token)
    return context.resolve(token, prev_winid)
  end)
end

return M
