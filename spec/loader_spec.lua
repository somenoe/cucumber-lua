local fs = require("cucumber.fs")
local loader = require("cucumber.loader")

describe("Feature and step loader", function()
  it("splits single and multiple line selectors including drive-letter paths", function()
    local p1, l1 = loader.split_lines("features/a.feature")
    equal(p1, "features/a.feature")
    equal(l1, nil)

    local p2, l2 = loader.split_lines("features/a.feature:12")
    equal(p2, "features/a.feature")
    assert(l2)
    equal(l2[1], 12)

    local p3, l3 = loader.split_lines("C:/repo/a.feature:4:18")
    equal(p3, "C:/repo/a.feature")
    assert(l3)
    equal(#l3, 2)
    equal(l3[1], 4)
    equal(l3[2], 18)
  end)

  it("expands @argfiles and reports missing argfiles", function()
    local argfile = "spec/tmp-argfile-" .. tostring(os.time()) .. ".txt"
    local ok, err = pcall(function()
      assert(fs.write_file(argfile, "a.feature:2\n  b.feature:5:9\n"))
      local expanded = assert(loader.expand_argfiles({ "@" .. argfile, "c.feature" }))
      equal(#expanded, 3)
      equal(expanded[1], "a.feature:2")
      equal(expanded[2], "b.feature:5:9")
      equal(expanded[3], "c.feature")

      local missing, merr = loader.expand_argfiles({ "@no-such-argfile-12345.txt" })
      equal(missing, nil)
      assert(merr)
      assert(merr:match("cannot read argfile"))
    end)
    os.remove(argfile)
    if not ok then
      error(err, 0)
    end
  end)

  it("loads support/env.lua before other Lua files and deduplicates paths", function()
    local base = "spec/tmp-loader-" .. tostring(os.time())
    local env_file = base .. "/env.lua"
    local other_file = base .. "/aaa_helper.lua"
    local windows = package.config and package.config:sub(1, 1) == "\\"
    local mkdir_cmd = windows and ('mkdir "' .. base:gsub("/", "\\") .. '" 2>NUL') or ('mkdir -p "' .. base .. '"')
    os.execute(mkdir_cmd)

    local ok, err = pcall(function()
      _G.__loader_order = {}
      assert(fs.write_file(env_file, "_G.__loader_order[#_G.__loader_order + 1] = 'env'\n"))
      assert(fs.write_file(other_file, "_G.__loader_order[#_G.__loader_order + 1] = 'aaa'\n"))

      assert(loader.load_files({ base, env_file }))
      equal(#_G.__loader_order, 2)
      equal(_G.__loader_order[1], "env")
      equal(_G.__loader_order[2], "aaa")

      local bad, berr = loader.load_files({ base .. "/missing" })
      equal(bad, nil)
      assert(berr)
      assert(berr:match("cannot find require path"))
    end)
    _G.__loader_order = nil
    os.remove(env_file)
    os.remove(other_file)
    if windows then
      os.execute('rmdir "' .. base:gsub("/", "\\") .. '" 2>NUL')
    else
      os.execute('rmdir "' .. base .. '" 2>/dev/null')
    end
    if not ok then
      error(err, 0)
    end
  end)

  it("discovers default require paths, feature files, and line filters", function()
    local defaults = loader.default_require_paths({ "features/cucumber_lua.feature:5" })
    assert(#defaults >= 1)

    local files = assert(loader.feature_files({ "features", "features/cucumber_lua.feature" }))
    equal(#files, 1)

    local non_feature, nerr = loader.feature_files({ "spec/runner.lua" })
    equal(non_feature, nil)
    assert(nerr)
    assert(nerr:match("not a feature file"))

    local missing, merr = loader.feature_files({ "missing-path-12345" })
    equal(missing, nil)
    assert(merr)
    assert(merr:match("cannot find feature path"))

    local filters = assert(loader.collect_line_filters({ "a.feature:3", "a.feature:8", "b.feature:2", "b.feature" }))
    assert(filters["a.feature"])
    equal(#filters["a.feature"], 2)
    equal(filters["a.feature"][1], 3)
    equal(filters["a.feature"][2], 8)
    equal(filters["b.feature"], nil)
  end)
end)
