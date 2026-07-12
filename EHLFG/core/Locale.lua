-- EHLFG locale loader: L[] resolves in the active locale, falling back to enUS,
-- falling back to the key itself (so a missing string is visible, never an error).

local enUS = EHLFG.locales.enUS

local function buildL(code)
    local active = (code and EHLFG.locales[code]) or {}
    return setmetatable(active, {
        __index = function(_, key)
            return enUS[key] or key
        end,
    })
end

function EHLFG.SetLocale(code)
    EHLFG.L = buildL(code)
end

-- initial: explicit override from DB (may not be loaded yet) or client locale
EHLFG.SetLocale((EHLFGDB and EHLFGDB.locale) or GetLocale())
