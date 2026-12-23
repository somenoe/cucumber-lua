local i18n = {}

local dialects = {
	en = {
		feature = { "Feature", "Business Need", "Ability" },
		rule = { "Rule" },
		background = { "Background" },
		scenario = { "Scenario", "Example" },
		scenario_outline = { "Scenario Outline", "Scenario Template" },
		examples = { "Examples", "Scenarios" },
		given = { "Given " },
		when = { "When " },
		then_ = { "Then " },
		and_ = { "And " },
		but = { "But " },
	},
	fr = {
		feature = { "Fonctionnalité" },
		rule = { "Règle" },
		background = { "Contexte" },
		scenario = { "Scénario", "Exemple" },
		scenario_outline = { "Plan du scénario", "Plan du Scénario" },
		examples = { "Exemples" },
		given = { "Soit ", "Etant donné ", "Étant donné " },
		when = { "Quand ", "Lorsque ", "Lorsqu'" },
		then_ = { "Alors " },
		and_ = { "Et " },
		but = { "Mais " },
	},
	de = {
		feature = { "Funktionalität" },
		rule = { "Regel" },
		background = { "Grundlage" },
		scenario = { "Szenario", "Beispiel" },
		scenario_outline = { "Szenariogrundriss" },
		examples = { "Beispiele" },
		given = { "Gegeben sei ", "Gegeben seien ", "Angenommen " },
		when = { "Wenn " },
		then_ = { "Dann " },
		and_ = { "Und " },
		but = { "Aber " },
	},
	es = {
		feature = { "Característica" },
		rule = { "Regla" },
		background = { "Antecedentes" },
		scenario = { "Escenario", "Ejemplo" },
		scenario_outline = { "Esquema del escenario" },
		examples = { "Ejemplos" },
		given = { "Dado ", "Dada ", "Dados ", "Dadas " },
		when = { "Cuando " },
		then_ = { "Entonces " },
		and_ = { "Y ", "E " },
		but = { "Pero " },
	},
	pt = {
		feature = { "Funcionalidade", "Característica" },
		rule = { "Regra" },
		background = { "Contexto", "Cenário de Fundo", "Cenario de Fundo", "Fundo" },
		scenario = { "Cenário", "Cenario", "Exemplo" },
		scenario_outline = { "Esquema do Cenário", "Esquema do Cenario" },
		examples = { "Exemplos", "Cenários", "Cenarios" },
		given = { "Dado ", "Dada ", "Dados ", "Dadas " },
		when = { "Quando " },
		then_ = { "Então ", "Entao " },
		and_ = { "E " },
		but = { "Mas " },
	},
	ja = {
		feature = { "フィーチャ", "機能" },
		rule = { "ルール" },
		background = { "背景" },
		scenario = { "シナリオ", "サンプル" },
		scenario_outline = {
			"シナリオアウトライン",
			"シナリオテンプレート",
			"テンプレ",
		},
		examples = { "例", "サンプル" },
		given = { "前提" },
		when = { "もし" },
		then_ = { "ならば" },
		and_ = { "かつ" },
		but = { "しかし", "ただし", "但し" },
	},
	["zh-CN"] = {
		feature = { "功能" },
		rule = { "规则" },
		background = { "背景" },
		scenario = { "场景", "剧本" },
		scenario_outline = { "场景大纲", "剧本大纲" },
		examples = { "例子" },
		given = { "假如", "假设", "假定" },
		when = { "当" },
		then_ = { "那么" },
		and_ = { "而且", "并且", "同时" },
		but = { "但是" },
	},
	ru = {
		feature = { "Функция", "Функционал", "Свойство" },
		rule = { "Правило" },
		background = { "Предыстория", "Контекст" },
		scenario = { "Сценарий", "Пример" },
		scenario_outline = { "Структура сценария" },
		examples = { "Примеры" },
		given = { "Допустим ", "Дано ", "Пусть " },
		when = { "Если ", "Когда " },
		then_ = { "То ", "Тогда " },
		and_ = { "И ", "К тому же ", "Также " },
		but = { "Но ", "А " },
	},
	th = {
		feature = {
			"โครงหลัก",
			"ความต้องการทางธุรกิจ",
			"ความสามารถ",
		},
		rule = { "กฏ" },
		background = { "แนวคิด" },
		scenario = { "เหตุการณ์" },
		scenario_outline = {
			"สรุปเหตุการณ์",
			"โครงสร้างของเหตุการณ์",
		},
		examples = {
			"ชุดของตัวอย่าง",
			"ชุดของเหตุการณ์",
		},
		given = { "กำหนดให้ " },
		when = { "เมื่อ " },
		then_ = { "ดังนั้น " },
		and_ = { "และ " },
		but = { "แต่ " },
	},
}

function i18n.get(code)
	return dialects[code or "en"]
end

function i18n.register(code, dialect)
	assert(type(code) == "string" and code ~= "", "language code must be a non-empty string")
	assert(type(dialect) == "table", "dialect must be a table")
	dialects[code] = dialect
end

return i18n
