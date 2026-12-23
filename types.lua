---@meta

---@type fun(pattern: string, fn: function)
Given = nil
---@type fun(pattern: string, fn: function)
When = nil
---@type fun(pattern: string, fn: function)
Then = nil
---@type fun(pattern: string, fn: function)
And = nil
---@type fun(pattern: string, fn: function)
But = nil
---@type fun(tag_expr: string|function, fn?: function)
Before = nil
---@type fun(tag_expr: string|function, fn?: function)
After = nil
---@type fun(fn: function)
BeforeAll = nil
---@type fun(fn: function)
AfterAll = nil
---@type fun(tag_expr: string|function, fn?: function)
BeforeStep = nil
---@type fun(tag_expr: string|function, fn?: function)
AfterStep = nil
---@type fun(tag_expr: string|function, fn?: function)
Around = nil
---@type fun(message?: string)
Pending = nil
---@type any
World = nil
---@type fun(spec: any)
ParameterType = nil
---@type fun(pattern: string, fn: function)
DefineStep = nil
---@type fun(fn?: function)
SetWorldConstructor = nil
---@type fun(name: string, fn: function)
describe = nil
---@type fun(name: string, fn: function)
it = nil
---@type fun(actual: any, expected: any, message?: string)
equal = nil
---@type fun(message: string)
fail = nil
