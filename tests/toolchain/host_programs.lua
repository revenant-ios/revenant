function attempt(program, arguments)
    local raised
    local output = try { function ()
        return (os.iorunv(program, arguments))
    end, catch { function (errors)
        raised = tostring(errors)
    end } }
    return output ~= nil, output or raised
end

function swiftc(arguments)
    return attempt("xcrun", table.join({"swiftc"}, arguments))
end

function output(name, program, arguments, found)
    local built, errors = swiftc(table.join({"-o", program}, arguments))
    if not built then
        table.insert(found, "the sample does not compile with " .. name .. ": " .. errors)
        return
    end
    local ran, printed = attempt(program)
    if not ran then
        table.insert(found, "the sample does not run with " .. name .. ": " .. printed)
        return
    end
    return printed
end

local function difference(ours, apple)
    local one, other = ours:split("\n", {strict = true}), apple:split("\n", {strict = true})
    local lines = {}
    for index = 1, math.max(#one, #other) do
        if one[index] ~= other[index] then
            table.insert(lines, "ours:  " .. (one[index] or "") .. "\nApple: " .. (other[index] or ""))
        end
    end
    return table.concat(lines, "\n")
end

function same_output(opt, found)
    local apple = output("Apple's " .. opt.framework, path.join(opt.scratch, "apple"), opt.sources, found)
    for index, program in ipairs(opt.programs) do
        local ours = output(program.name, path.join(opt.scratch, "ours" .. index), table.join(program.flags, opt.sources), found)
        if apple and ours and ours ~= apple then
            table.insert(found, "the sample prints a different result with " .. program.name .. " than with Apple's "
                .. opt.framework .. ":\n" .. difference(ours, apple))
        end
    end
end

function refused(name, flags, samples, forms, found)
    for _, form in ipairs(forms) do
        local compiled, errors = swiftc(table.join({"-typecheck"}, flags, path.join(samples, "unsupported", form.file)))
        if compiled then
            table.insert(found, form.file .. " compiles with " .. name .. ", and it is a form the plugin does not support")
        elseif not errors:find(form.names, 1, true) then
            table.insert(found, form.file .. " is refused without naming the form (" .. form.names .. "): " .. errors)
        end
    end
end
