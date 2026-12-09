local gherkin = require("cucumber.gherkin")
local i18n = require("cucumber.i18n")

describe("Internationalization (i18n)", function()
  it("parses features in all 9 built-in dialects", function()
    local samples = {
      {
        code = "en",
        src = [[
Ability: English aliases
  Example: Alias example
    Given a starting state
    When an action happens
    Then an outcome occurs
]],
        first_primary = "Given",
      },
      {
        code = "fr",
        src = [[# language: fr
Fonctionnalité: Français
  Scénario: Saluer
    Soit un utilisateur
    Quand il parle
    Alors il dit bonjour
]],
        first_primary = "Given",
      },
      {
        code = "de",
        src = [[# language: de
Funktionalität: Deutsch
  Szenario: Begrüßung
    Angenommen ein Benutzer
    Wenn er spricht
    Dann sagt er hallo
]],
        first_primary = "Given",
      },
      {
        code = "es",
        src = [[# language: es
Característica: Español
  Escenario: Saludar
    Dado un usuario
    Cuando habla
    Entonces dice hola
]],
        first_primary = "Given",
      },
      {
        code = "pt",
        src = [[# language: pt
Funcionalidade: Português
  Cenário: Cumprimentar
    Dado um usuário
    Quando ele fala
    Então ele diz olá
]],
        first_primary = "Given",
      },
      {
        code = "ja",
        src = [[# language: ja
機能: 日本語
  シナリオ: 挨拶
    前提ユーザーがいる
    もし話しかける
    ならば挨拶を返す
]],
        first_primary = "Given",
      },
      {
        code = "zh-CN",
        src = [[# language: zh-CN
功能: 中文
  场景: 问候
    假如一个用户
    当他说话
    那么他问好
]],
        first_primary = "Given",
      },
      {
        code = "ru",
        src = [[# language: ru
Функция: Русский
  Сценарий: Приветствие
    Дано пользователь
    Когда он говорит
    Тогда он здоровается
]],
        first_primary = "Given",
      },
      {
        code = "th",
        src = [[# language: th
โครงหลัก: ภาษาไทย
  เหตุการณ์: ทักทาย
    กำหนดให้ มีผู้ใช้
    เมื่อ เขาทักทาย
    ดังนั้น เขาพูดว่าสวัสดี
]],
        first_primary = "Given",
      },
    }

    for _, sample in ipairs(samples) do
      local feature = assert(gherkin.parse(sample.src, sample.code .. ".feature"))
      equal(#feature.scenarios, 1)
      equal(feature.scenarios[1].steps[1].primary_keyword, sample.first_primary)
      equal(feature.scenarios[1].steps[2].primary_keyword, "When")
      equal(feature.scenarios[1].steps[3].primary_keyword, "Then")
    end
  end)

  it("registers custom dialects and validates arguments", function()
    i18n.register("x-custom", {
      feature = { "Story" },
      rule = { "Rule" },
      background = { "Setup" },
      scenario = { "Case" },
      scenario_outline = { "Template" },
      examples = { "Cases" },
      given = { "Assume " },
      when = { "Perform " },
      then_ = { "Expect " },
      and_ = { "Also " },
      but = { "Except " },
    })

    local feature = assert(gherkin.parse(
      [[# language: x-custom
Story: Custom dialect
  Case: Works
    Assume a condition
    Perform an action
    Expect a result
]],
      "custom.feature"
    ))
    equal(feature.name, "Custom dialect")
    equal(feature.scenarios[1].steps[1].primary_keyword, "Given")
    equal(feature.scenarios[1].steps[3].primary_keyword, "Then")

    local ok1 = pcall(i18n.register, "", {})
    equal(ok1, false)
    local ok2 = pcall(i18n.register, "bad", "not-a-table")
    equal(ok2, false)
  end)
end)
