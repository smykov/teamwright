"""tw-dashboard-page.py - the HTML of the owner's progress page (module of tw-dashboard.py).

One file: inline CSS, charts as SVG and plain rows, no script, nothing from the network. Every
text that comes from the repository goes through `esc`. Headings are fixed templates chosen by the
numbers; the words are in STRINGS, one table per language, English where a language has none.
"""
import datetime as dt
import math

ROLE_COLOURS = ("#3987e5", "#d95926", "#199e70", "#c98500", "#7f97ae")
MAX_ROWS = 12

STRINGS = {
    "en": {
        "months": "January February March April May June July August September October November December".split(),
        "s_ok": "On time", "s_mid": "At risk", "s_bad": "Probably late", "s_none": "No assessment",
        "h_stage": "{stage}: due {day}", "h_left": "{stage}: {n} of {m} tasks left", "h_ready": "{stage}: every task is done",
        "ready_note": "docs/plan.md does not call it delivered yet.", "no_date": "The plan has no target date for it.",
        "bad_date": "The plan's target \u201c{text}\u201d is not a date the page can compare with.",
        "p85_stage": "With 85 % probability it is done by {day}, if the team works on it first.", "p85_steady": "Without new tasks in it: by {day}.",
        "stage_no_tasks": "Not in the forecast: requirements without tasks ({frs}).", "previous": "Delivered before it: {stage}.",
        "unmarked": "All tasks are done, but the plan does not say delivered: {list}.",
        "q_held": "What holds it", "held_by": "{status}. {n} more tasks wait for it down the chain.", "held0": "No task of it waits for another",
        "q_need": "What is needed from you now", "need0": "Nothing for this stage", "need_none": "Nothing", "q_news": "New this week",
        "news0": "No requirement was completed", "news_tasks": "Tasks closed: {n}", "news_day": "{fr}, completed {day}",
        "left": "Left until this stage is done: {n} of {m} tasks", "outside": "It also depends on open tasks outside it: {n}.",
        "written": "Written, waits for a check", "working": "In work or blocked", "chain": "The longest chain", "c_you": "waits for you", "c_after": "waits for {task}",
        "will": "What will work", "r_works": "works", "r_none": "no tasks", "r_spec": "linked only through a spec", "r_todo": "not started", "r_written": "waits for a check", "r_work": "in work",
        "team": "For the team: {n}", "team0": "Nothing for the team to put right", "w_chain": "Now: the chain starts with it", "w_stage": "For this stage", "w_later": "Not for this stage",
        "backlog": "The whole backlog", "b_open": "open tasks: {n}", "b_split": "In this stage: {near}. In other stages: {other}. Additions to delivered stages: {after}. In no stage: {none}. A week ago {was} tasks were open.",
        "improve": "Additions to delivered stages", "l_all": "Whole backlog: {text}", "partial": "not enough data", "plan": "All plan stages",
        "coming": "Later, for you: {n}", "x_coming": "{what} ({task})", "q_choice": "To be on time", "opt_date": "Move the date to {day}",
        "opt_less": "Or take {n} tasks out of the stage: then by {day}", "opt_none": "No task can leave the stage without breaking it", "opt_same": "Taking out the {n} tasks that could leave does not bring it on time",
        "one_chain": "{n} of its {m} remaining tasks go strictly one after another: working on more at once does not shorten that part.",
        "stage_out": "{stage} is out", "h_unsure": "Too uncertain to give a date for the whole backlog",
        "why_spread": "The 50 % and the 85 % dates are {n} days apart.", "why_moved": "The date moved by {n} days in a week.",
        "growing": "More comes in than goes out: {a} tasks added in a week, {b} closed.", "is_out": "Delivered", "additions": "additions: {n}",
        "title": "Project progress", "date": "{d} {m}", "date_year": "{d} {m} {y}", "point": ".", "money": "${v}",
        "data": "{project}. Snapshot of {day}, {time} UTC, commit {head}.", "dirty": "{n} uncommitted files are included.",
        "gh_off": "GitHub was not checked.", "paused": "Work is paused.",
        "h_p85": "All planned tasks are done by {day} with 85 % probability",
        "h_finished": "All planned tasks are done: {done} of {scope}", "h_none": "{done} of {scope} tasks are done",
        "h_empty": "No tasks yet",
        "lead_done": "{done} of {scope} tasks are done.", "lead_target": "The target {day} is met in {p} % of the runs.",
        "lead_weeks": "Too little history for a forecast: {n} of {m} complete weeks.",
        "lead_tasks": "Too few done tasks for a forecast: {n} of {m}.",
        "lead_diverges": "No date can be given: the scope grows about as fast as the work is closed.",
        "lead_unplanned": "Not in the forecast: requirements without tasks ({frs}). They move the date further.",
        "lead_spec": "The spec tool lists {n} more items without a task; they are not counted here.",
        "lead_released": "The first release went out on {day}.",
        "ok": "good", "mid": "attention", "bad": "bad", "none": "no data",
        "schedule": "Schedule", "flow": "Flow", "quality": "Quality", "decisions": "Decisions",
        "l_share": "The target is met in {p} % of the runs, good from 85 %", "l_no_target": "No target date is set",
        "l_short": "Too few done tasks to judge", "l_finished": "Everything planned is done",
        "l_diverges": "The scope grows as fast as the work is closed", "l_idle": "Nothing is in work",
        "l_waits": "{task} is written and has waited {n} days for its check", "waits_check": "waits for its check: {n} days",
        "q_running": "running {n}", "q_halted": "stopped {n}", "q_queued": "queued {n}", "q_written": "waiting for a check {n}", "q_finished": "finished {n}",
        "l_history": "Too little history for a forecast", "l_halted": "Stopped chains in the autonomous queue: {n}",
        "l_running": "The autonomous queue is working on tasks: {n}", "l_queued": "Queued, but nothing is running: {n}",
        "l_blind": "GitHub was not checked: the autonomous queue may be working or stopped",
        "l_oldest": "{task} in work for {n} days, usual limit {u}",
        "l_pass": "Accepted first time: {p} %, good from {ok} %", "l_grew": "Open review findings: {a}, were {b}; Medium or higher without a decision: {m}",
        "l_dec0": "Nothing waits for you", "l_dec": "One decision holds up to {n} tasks, limit {m}", "l_dec_free": "Waiting for you: {n}, no other task is held",
        "changed": "What changed since {day}", "c_closed": "Tasks closed: {n}", "c_added": "Tasks added: {n}",
        "c_stuck": "Newly stuck: {n}", "c_later": "The date moved {n} days later", "c_sooner": "The date moved {n} days sooner",
        "c_same": "The date did not move", "c_was": "It was {day}", "c_nothing": "No task was closed or added", "more": "and {n} more",
        "waits": "Waiting for you: {n}", "waits0": "Nothing waits for your decision", "answer": "Answer with {cmd}",
        "holds": "holds tasks: {n}", "postponed": "Postponed by your decision: {list}",
        "k_question": "Question", "k_escalated": "The reviewer stopped, your choice is needed", "k_acceptance": "Accept or send back",
        "k_blocked": "Blocked", "k_held": "Held", "k_tree": "Working tree", "k_stopped": "The autonomous chain stopped",
        "k_failed": "A stage of the chain failed", "k_stalled": "The chain died, set the label again",
        "k_open-pr": "The chain finished: open the pull request and merge it", "k_merge": "A pull request waits", "k_follow-up": "Review findings without a decision",
        "k_degraded": "Checked without the context tool", "k_handoff": "A stage stopped with a question",
        "k_not-ready": "In the queue, but not ready", "k_refused": "A stage refuses the task",
        "burn_grow": "The scope is growing: {a} new tasks in {w} weeks", "burn_flat": "The scope is steady",
        "burn_less": "The scope shrank by {a} tasks in {w} weeks",
        "burn_steady": "With no new tasks, 85 % of the runs end by {day}.",
        "burn_note": "{runs} runs over the pace and the scope growth of the last {w} complete weeks. It assumes the coming weeks look like these; it promises nothing.",
        "scope": "Scope", "closed": "Done", "today": "today", "as_table": "The same numbers as a table", "week_to": "Week to",
        "burn_alt": "Done tasks and total scope by week",
        "age_own": "Stuck tasks: {n}, waiting for you: {o}", "age_ok": "Nothing is stuck", "age_none": "How long the tasks have been in work",
        "age_empty": "No task is in work", "own": "Waits for you", "agents": "With the agents",
        "age_line": "White line: {u} days, 85 % of the tasks are done within it", "age_noline": "Too few done tasks to say what is usual",
        "days": "{n} days", "stuck": "stuck",
        "stages": "Plan stages and what already works", "in_work": "In work or blocked", "todo": "Not started", "of": "{a} of {b}",
        "works": "Works: {list}", "works0": "No requirement is complete yet", "no_tasks": "{frs}: no tasks",
        "unlinked": "not linked to tasks", "by_ids": "Counted by the tasks the plan names", "by_spec": "Linked only through a spec, not judged: {frs}",
        "works_note": "A requirement works when a task that names it is done and no task that names it, or whose spec does, is open. A task can count in several stages.",
        "lost_specs": "The design_ref of these open tasks names a file that is not there, so what they change is not known: {list}.", "no_stages": "No stages in docs/plan.md",
        "details": "Details", "sprint": "Sprint {n}", "sprint_sum": "tasks left: {n}", "no_sprint": "No active sprint",
        "queue_sum": "autonomous queue: {list}", "t_task": "Task", "t_state": "Status", "t_queue": "Queue", "t_block": "In the way", "nothing": "nothing",
        "p_blocked": "blocked", "p_verify": "verification failed", "p_depends": "waits for {x}", "p_overlap": "same files as {x}",
        "p_chain": "the chain stopped", "p_ci": "CI is red", "p_owner": "your decision",
        "q_note": "Tasks done in the last 4 weeks ({new}) against the 4 weeks before ({old}). Accepted first time: at most one review round, and neither review nor acceptance sent the task back. Open findings at Medium or higher without a decision: {m}.",
        "q_sum_none": "too few tasks to compare", "q_sum_same": "no change beyond chance", "q_sum": "changed: {list}",
        "metric": "Measure", "was": "Before", "is": "Now", "result": "Result",
        "better": "better", "worse": "worse", "chance": "within chance", "few": "too few tasks", "grow": "growing", "fall": "falling", "same": "same",
        "first_pass": "Accepted first time", "cycle": "Days per task, median", "cost": "Cost per task, median", "follow": "Open review findings",
        "roles": "Agent roles", "roles_note": "How many tasks the next stage did not send back because of this role. A role is compared only with itself: the roles do different work, so there are no places.",
        "roles_none": "The task-validator and the technical-writer have no such data.",
        "problem-investigator": "Investigator", "test-writer": "Test writer", "developer": "Developer", "code-reviewer": "Reviewer",
        "task-validator": "Validator", "technical-writer": "Technical writer", "other": "Other",
        "money_h": "Cost by role", "money_sum": "{v} in 4 weeks, known for {a} of {b} tasks", "money_none": "no data in the journal",
        "money_note": "Tokens at list prices, from the hook journal; on a subscription this is not a bill. The main session is not included.",
        "sources": "Sources and limits", "src": "Tasks, stages and questions: docs/tasks, docs/plan.md, docs/open-questions.md. Dates: status transitions in git. DEFERRED tasks ({n}) are not counted. The gates were not run for this page.",
        "src_missing": "Not read: {list}.", "s_hooks": "hook journal", "s_transcripts": "session transcripts", "s_github": "GitHub", "s_metrics": "metrics",
    },
    "ru": {
        "months": "января февраля марта апреля мая июня июля августа сентября октября ноября декабря".split(),
        "s_ok": "Успеваем", "s_mid": "Под угрозой", "s_bad": "Скорее не успеваем", "s_none": "Оценки нет",
        "h_stage": "{stage}: срок {day}", "h_left": "{stage}: осталось задач {n} из {m}", "h_ready": "{stage}: все задачи закрыты",
        "ready_note": "В docs/plan.md этап ещё не отмечен как выпущенный.", "no_date": "Срок этапа в плане не задан.",
        "bad_date": "Срок в плане, «{text}», не дата: сравнить с ним нельзя.",
        "p85_stage": "С вероятностью 85 % этап будет готов не позже {day}, если сначала делать его.", "p85_steady": "Без новых задач в нём: не позже {day}.",
        "stage_no_tasks": "В прогноз не вошли требования без задач ({frs}).", "previous": "До него вышел этап «{stage}».",
        "unmarked": "Все задачи закрыты, но в плане выпуск не отмечен: {list}.",
        "q_held": "Что держит этап", "held_by": "{status}. По цепочке за ней ждут ещё задачи: {n}.", "held0": "Ни одна задача этапа не ждёт другую",
        "q_need": "Что нужно от вас сейчас", "need0": "Для этого этапа ничего", "need_none": "Ничего", "q_news": "Новое за неделю",
        "news0": "Новых готовых требований нет", "news_tasks": "Закрыто задач: {n}", "news_day": "{fr}, готово {day}",
        "left": "До готовности этапа осталось задач: {n} из {m}", "outside": "Этап зависит и от открытых задач вне его: {n}.",
        "written": "Код готов, ждёт проверки", "working": "В работе или заблокировано", "chain": "Самая длинная цепочка", "c_you": "ждёт вас", "c_after": "ждёт {task}",
        "will": "Что будет работать", "r_works": "работает", "r_none": "нет задач", "r_spec": "связано только через спецификацию", "r_todo": "не начато", "r_written": "ждёт проверки", "r_work": "в работе",
        "team": "Для команды: {n}", "team0": "Команде исправлять нечего", "w_chain": "Нужно сейчас: с этого начинается цепочка", "w_stage": "Нужно для этого этапа", "w_later": "Не для этого этапа",
        "backlog": "Весь бэклог", "b_open": "открыто задач: {n}", "b_split": "В этом этапе: {near}. В других этапах: {other}. Дополнения к вышедшим этапам: {after}. Ни в одном этапе: {none}. Неделю назад было открыто: {was}.",
        "improve": "Дополнения к вышедшим этапам", "l_all": "Весь бэклог: {text}", "partial": "мало данных", "plan": "Все этапы плана",
        "coming": "Позже понадобитесь вы: {n}", "x_coming": "{what} ({task})", "q_choice": "Чтобы успеть", "opt_date": "Перенести срок на {day}",
        "opt_less": "Или вынести из этапа задачи ({n}): тогда не позже {day}", "opt_none": "Вынести из этапа нечего: остальное зависит друг от друга или уже начато", "opt_same": "Если вынести задачи, без которых этап возможен ({n}), срок всё равно не выдержать",
        "one_chain": "Строго друг за другом идут {n} из {m} оставшихся задач: параллельная работа эту часть не ускорит.",
        "stage_out": "Вышел этап «{stage}»", "h_unsure": "Срок всего бэклога слишком неопределённый, чтобы его называть",
        "why_spread": "Между датами на 50 % и 85 % {n} дн.", "why_moved": "За неделю дата сдвинулась на {n} дн.",
        "growing": "Задач приходит больше, чем закрывается: за неделю добавлено {a}, закрыто {b}.", "is_out": "Вышел", "additions": "дополнений: {n}",
        "title": "Прогресс проекта", "point": ",",
        "data": "{project}. Снимок: {day}, {time} UTC, коммит {head}.", "dirty": "Учтены незакоммиченные файлы: {n}.",
        "gh_off": "GitHub не проверен.", "paused": "Работа на паузе.",
        "h_p85": "Все запланированные задачи с вероятностью 85 % будут готовы не позже {day}",
        "h_finished": "Все запланированные задачи готовы: {done} из {scope}", "h_none": "Готово задач: {done} из {scope}",
        "h_empty": "Задач пока нет",
        "lead_done": "Готово задач: {done} из {scope}.", "lead_target": "К цели {day} успеваем в {p} % случаев.",
        "lead_weeks": "Для прогноза мало истории: полных недель {n} из {m}.",
        "lead_tasks": "Для прогноза мало готовых задач: {n} из {m}.",
        "lead_diverges": "Назвать дату нельзя: объём растёт почти так же быстро, как закрываются задачи.",
        "lead_unplanned": "В прогноз не вошли требования без задач ({frs}): с ними срок сдвинется дальше.",
        "lead_spec": "В списках спецификаций есть ещё пункты без задач ({n}), здесь они не учтены.",
        "lead_released": "Первый релиз вышел {day}.",
        "ok": "хорошо", "mid": "внимание", "bad": "плохо", "none": "нет данных",
        "schedule": "Срок", "flow": "Поток", "quality": "Качество", "decisions": "Решения",
        "l_share": "Шанс успеть к сроку: {p} %, хорошо от 85 %", "l_no_target": "Целевая дата не задана",
        "l_short": "Мало готовых задач, чтобы судить", "l_finished": "Всё запланированное готово",
        "l_diverges": "Объём растёт так же быстро, как закрываются задачи", "l_idle": "В работе ничего нет",
        "l_waits": "{task}: код готов и ждёт проверки {n} дн.", "waits_check": "ждёт проверки: {n} дн.",
        "q_running": "работает {n}", "q_halted": "остановлено {n}", "q_queued": "ждёт запуска {n}", "q_written": "ждёт проверки {n}", "q_finished": "закончено {n}",
        "l_history": "Мало истории для прогноза", "l_halted": "В автономной очереди остановилось цепочек: {n}",
        "l_running": "Автономная очередь работает, задач: {n}", "l_queued": "В очереди задач: {n}, но ничего не запущено",
        "l_blind": "GitHub не проверен: очередь может работать или стоять",
        "l_oldest": "{task} в работе {n} дн., обычный предел {u}",
        "l_pass": "Принято с первого раза: {p} %, хорошо от {ok} %", "l_grew": "Открытых замечаний ревью: {a}, было {b}; важных без решения: {m}",
        "l_dec0": "Вас ничего не ждёт", "l_dec": "Одно решение держит задач: {n}, предел {m}", "l_dec_free": "Ждут вас: {n}, другие задачи не стоят",
        "changed": "Что изменилось с {day}", "c_closed": "Закрыто задач: {n}", "c_added": "Добавлено задач: {n}",
        "c_stuck": "Застряло задач: {n}", "c_later": "Срок сдвинулся на {n} дн. позже", "c_sooner": "Срок сдвинулся на {n} дн. раньше",
        "c_same": "Срок не изменился", "c_was": "Было не позже {day}", "c_nothing": "Задачи не закрывались и не добавлялись", "more": "и ещё {n}",
        "waits": "Ждут вашего решения: {n}", "waits0": "Вашего решения ничего не ждёт", "answer": "Ответить: {cmd}",
        "holds": "держит задач: {n}", "postponed": "Отложено по вашему решению: {list}",
        "k_question": "Вопрос", "k_escalated": "Ревьюер остановился, нужен ваш выбор", "k_acceptance": "Принять или вернуть",
        "k_blocked": "Заблокирована", "k_held": "Отложена", "k_tree": "Рабочее дерево", "k_stopped": "Автономная цепочка остановилась",
        "k_failed": "Этап цепочки завершился ошибкой", "k_stalled": "Цепочка оборвалась, поставьте метку заново",
        "k_open-pr": "Цепочка закончила: откройте pull request и влейте его", "k_merge": "Ждёт pull request", "k_follow-up": "Замечания ревью без решения",
        "k_degraded": "Проверено без context tool", "k_handoff": "Этап остановился с вопросом",
        "k_not-ready": "В очереди, но не готова", "k_refused": "Этап отказывается от задачи",
        "burn_grow": "Объём растёт: новых задач {a}, недель {w}", "burn_flat": "Объём не меняется",
        "burn_less": "Объём сократился: задач {a}, недель {w}",
        "burn_steady": "Без новых задач 85 % прогонов заканчиваются к {day}.",
        "burn_note": "Прогонов: {runs}, по темпу и росту объёма за последние полные недели ({w}). Прогноз считает, что дальше будет так же, и не обещает срок.",
        "scope": "Объём", "closed": "Готово", "today": "сегодня", "as_table": "Те же числа таблицей", "week_to": "Неделя до",
        "burn_alt": "Готовые задачи и общий объём по неделям",
        "age_own": "Застряло задач: {n}, из них ждут вас: {o}", "age_ok": "Застрявших задач нет", "age_none": "Сколько задачи находятся в работе",
        "age_empty": "В работе ничего нет", "own": "Ждёт вас", "agents": "В работе у агентов",
        "age_line": "Белая черта: {u} дн., за них закрываются 85 % задач", "age_noline": "Готовых задач мало, обычный срок неизвестен",
        "days": "{n} дн.", "stuck": "застряла",
        "stages": "Этапы плана и что уже работает", "in_work": "В работе или заблокировано", "todo": "Не начато", "of": "{a} из {b}",
        "works": "Работает: {list}", "works0": "Готовых требований пока нет", "no_tasks": "{frs}: нет задач",
        "unlinked": "не связан с задачами", "by_ids": "Посчитано по задачам, названным в плане", "by_spec": "Связаны только через спецификацию, вывода нет: {frs}",
        "works_note": "Требование работает, когда закрыта задача, где оно названо, и нет открытых задач, где названо оно само или где на него ссылается их спецификация. Одна задача может входить в несколько этапов.",
        "lost_specs": "У этих открытых задач design_ref указывает на файл, которого нет, поэтому неизвестно, что они меняют: {list}.", "no_stages": "В docs/plan.md нет этапов",
        "details": "Подробности", "sprint": "Спринт {n}", "sprint_sum": "осталось задач: {n}", "no_sprint": "Активного спринта нет",
        "queue_sum": "автономная очередь: {list}", "t_task": "Задача", "t_state": "Статус", "t_queue": "Очередь", "t_block": "Что мешает", "nothing": "ничего",
        "p_blocked": "заблокирована", "p_verify": "проверка не пройдена", "p_depends": "ждёт {x}", "p_overlap": "те же файлы, что у {x}",
        "p_chain": "цепочка остановилась", "p_ci": "CI красный", "p_owner": "ваше решение",
        "q_note": "Задачи, закрытые за последние 4 недели ({new}), против предыдущих 4 недель ({old}). Принято с первого раза: не больше одного раунда ревью, и ни ревью, ни приёмка не вернули задачу. Открытых замечаний уровня Medium и выше без решения: {m}.",
        "q_sum_none": "мало задач для сравнения", "q_sum_same": "всё в пределах случайного", "q_sum": "изменилось: {list}",
        "metric": "Показатель", "was": "Было", "is": "Стало", "result": "Вывод",
        "better": "лучше", "worse": "хуже", "chance": "в пределах случайного", "few": "мало задач", "grow": "растут", "fall": "убывают", "same": "без изменений",
        "first_pass": "Принято с первого раза", "cycle": "Дней на задачу, медиана", "cost": "Стоимость задачи, медиана", "follow": "Открытые замечания ревью",
        "roles": "Роли агентов", "roles_note": "Сколько задач следующий этап не вернул из-за этой роли. Роль сравнивается только с собой: роли делают разную работу, поэтому мест здесь нет.",
        "roles_none": "Для валидатора и технического писателя таких данных нет.",
        "problem-investigator": "Аналитик", "test-writer": "Автор тестов", "developer": "Разработчик", "code-reviewer": "Ревьюер",
        "task-validator": "Валидатор", "technical-writer": "Технический писатель", "other": "Остальные",
        "money_h": "Стоимость по ролям", "money_sum": "{v} за 4 недели, известно для {a} задач из {b}", "money_none": "в журнале нет данных",
        "money_note": "Токены по прайс-листу, из журнала хуков; при подписке это не счёт. Основная сессия не входит.",
        "sources": "Источники и ограничения", "src": "Задачи, этапы и вопросы: docs/tasks, docs/plan.md, docs/open-questions.md. Даты: переходы статусов в git. Задачи DEFERRED ({n}) не учтены. Проверки gate для этой страницы не запускались.",
        "src_missing": "Не прочитано: {list}.", "s_hooks": "журнал хуков", "s_transcripts": "транскрипты сессий", "s_github": "GitHub", "s_metrics": "метрики",
    },
}

CSS = """
:root{color-scheme:dark;--bg:#0a2540;--deep:#071b30;--line:#2b4a6b;--ink:#fff;--soft:#b9cde0;--done:#8fd3ff;--work:#3f86bd;--todo:#29496a;--bad:#ff7a9e;--ok:#5fd6a0;--mid:#ffd166}
*{box-sizing:border-box;min-width:0}
body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.5 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;overflow-x:clip;overflow-wrap:break-word}
header,section{padding:clamp(24px,3.4vw,48px) max(5vw,16px)}
header>*,section>*{max-width:1180px;margin-inline:auto}
.deep{background:var(--deep)}
h1{font-size:clamp(28px,4.2vw,44px);line-height:1.1;font-weight:600;margin:0 auto 12px;text-wrap:balance}
h2{font-size:23px;line-height:1.25;font-weight:600;margin:0 auto 8px}
p{margin:0 auto 12px}ul,ol{list-style:none;padding:0;margin-block:0}
small,.note,.key,th{color:var(--soft);font-size:14px;font-weight:400}small{display:block}
.top{border-bottom:1px solid var(--line);padding-bottom:12px;margin-bottom:22px}
.lamps li{display:grid;grid-template-columns:34px minmax(0,1fr);gap:0 12px}.lamps svg{width:34px;height:34px}
b{font-weight:600}
.state{display:flex;gap:12px;align-items:center;margin-bottom:10px;font-weight:600}.state svg{width:26px;height:26px;flex:none}
dl{display:grid;grid-template-columns:230px minmax(0,1fr);margin-block:26px 0}dt,dd{margin:0;padding:15px 0;border-top:1px solid var(--line)}dt{color:var(--soft)}dd b{display:block}
.bar{display:flex;gap:2px;height:22px;margin-block:14px 8px}.bar i{border-radius:3px}.half{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:28px clamp(28px,5vw,64px);margin-top:26px}
.pairs li{display:flex;justify-content:space-between;gap:20px;padding:12px 0;border-top:1px solid var(--line)}.pairs li>:last-child{flex:none;max-width:45%;color:var(--soft);text-align:right}.pairs li>.warn{color:var(--bad)}
summary svg{width:16px;height:16px;margin-left:10px;vertical-align:-2px}h3{font-size:18px;font-weight:600;margin:18px 0 6px}
.two{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1.7fr);gap:clamp(28px,5vw,72px)}
.list li{display:flex;flex-wrap:wrap;justify-content:space-between;gap:2px 24px;padding:13px 0;border-top:1px solid var(--line)}
.list li>div{flex:1 1 260px}.warn{color:var(--bad);font-weight:600}
.key{display:flex;flex-wrap:wrap;gap:6px 20px}.key i,.pie i{display:inline-block;flex:none;width:12px;height:12px;border-radius:3px;margin-right:7px}
.row{display:grid;grid-template-columns:280px minmax(0,1fr) 170px;gap:4px 18px;align-items:center;margin-top:14px}
.track{position:relative;height:18px;display:flex;gap:2px}.track i{height:100%;border-radius:0 3px 3px 0}
.track u{position:absolute;top:-6px;bottom:-6px;width:2px;background:var(--ink)}
.burn{display:block;width:100%;height:auto;margin-top:12px}.burn text{font:13px system-ui,sans-serif;fill:var(--soft)}.burn .big{font-size:15px;font-weight:600;fill:var(--ink)}
.narrow{display:none}
table{width:100%;border-collapse:collapse}th{text-align:left}th,td{padding:10px 14px 10px 0;border-bottom:1px solid var(--line);vertical-align:top}
.n{text-align:right;font-variant-numeric:tabular-nums}.scroll{overflow-x:auto}
details{border-top:1px solid var(--line)}summary{cursor:pointer;padding-block:14px;font-size:18px}summary span{color:var(--soft);font-size:15px;margin-left:10px}
details>:last-child{margin-bottom:24px}:focus-visible{outline:2px solid var(--done);outline-offset:3px}
.pie{max-width:420px}.pie svg{width:170px;height:170px}.pie li{display:flex;align-items:baseline;padding:3px 0}.pie li span{margin-left:auto}
@media(max-width:900px){.two{grid-template-columns:minmax(0,1fr)}.two>:last-child{order:-1}}
@media(max-width:760px){.half,dl{grid-template-columns:minmax(0,1fr)}dt{padding-bottom:0}dd{border:0;padding-top:2px}}
@media(max-width:700px){.row{grid-template-columns:minmax(0,1fr)}.wide{display:none}.narrow{display:block}table{font-size:14px}}
@media print{body{-webkit-print-color-adjust:exact;print-color-adjust:exact}}
"""

SHAPES = {"ok": '<circle cx="17" cy="17" r="14" fill="var(--ok)"/>',
          "mid": '<path d="M17 3 32 30H2Z" fill="var(--mid)"/>',
          "bad": '<path d="M11 3h12l8 8v12l-8 8H11l-8-8V11Z" fill="var(--bad)"/>',
          "none": '<circle cx="17" cy="17" r="13" fill="none" stroke="var(--soft)" stroke-width="2" stroke-dasharray="4 4"/>'}


class Words:
    def __init__(self, lang, esc):
        self.table, self.esc = dict(STRINGS["en"], **STRINGS.get(lang, {})), esc

    def __call__(self, key, **kw):
        """The phrase with its values escaped."""
        return self.table[key].format(**{k: self.esc(v) for k, v in kw.items()})

    def day(self, d, year=False):
        return self("date_year" if year else "date", d=d.day, m=self.table["months"][d.month - 1], y=d.year)

    def num(self, v):
        text = "%.1f" % v
        return (text[:-2] if text.endswith(".0") else text).replace(".", self.table["point"])

    def usd(self, v):
        text = "%.2f" % v if v < 10 else "%.0f" % v
        return self("money", v=text.replace(".", self.table["point"]))


def table(heads, rows, num=()):
    cell = lambda tag, i, c: "<%s%s>%s</%s>" % (tag, ' class="n"' if i in num else "", c, tag)  # noqa: E731
    line = lambda tag, r: "<tr>%s</tr>" % "".join(cell(tag, i, c) for i, c in enumerate(r))  # noqa: E731
    return '<div class="scroll"><table>%s%s</table></div>' % (line("th", heads), "".join(line("td", r) for r in rows))


def short(f, w):
    """Why there is no date."""
    if f["why"] == "short":
        return [w(k, n=n, m=m) for k, n, m in (("lead_weeks", f["weeks"], 8), ("lead_tasks", f["done"], 10)) if n < m]
    return [w("lead_diverges")] if f["why"] == "diverges" else []


def headline(d, w):
    f, year = d["forecast"], lambda x: w.day(x, x.year != d["today"].year)
    if not d["scope"]:
        h = w("h_empty")
    elif d["unsure"]:
        h = w("h_unsure")
    elif f.get("p85"):
        h = w("h_p85", day=year(f["p85"]))
    else:
        h = w("h_finished" if f["why"] == "finished" else "h_none", done=d["done"], scope=d["scope"])
    lead = []
    if d["released"]:
        lead.append(w("lead_released", day=d["released"]))
    u, c = d["unsure"], d["changes"]
    if u:
        most = max(u, key=u.get)
        lead.append(w("why_" + most, n=u[most]))
    if f.get("p85"):
        lead.append(w("lead_done", done=d["done"], scope=d["scope"]))
        if f["target_share"] is not None:
            lead.append(w("lead_target", day=year(d["target"]), p=round(100 * f["target_share"])))
    elif d["scope"]:
        lead += short(f, w)
    if len(c["added"]) > len(c["closed"]):
        lead.append(w("growing", a=len(c["added"]), b=len(c["closed"])))
    if d["unplanned"]:
        lead.append(w("lead_unplanned", frs=some(d["unplanned"], 6, w)))
    if d["spec_items"]:
        lead.append(w("lead_spec", n=d["spec_items"]))
    return h, " ".join(lead)


def some(names, n, w):
    return ", ".join(names[:n]) + (" " + w("more", n=len(names) - n) if len(names) > n else "")


def signals(d, w):
    """{signal: what it says}."""
    x = d["lights"]
    f = x["schedule"]
    text = {"schedule": w("l_share", p=round(100 * f["share"])) if "share" in f else w("l_" + f["why"])}
    f = x["flow"]
    late = "oldest" in f and f["state"] == "mid" and f["oldest"]["waits"] is not None and not f["oldest"]["stuck"]
    text["flow"] = w("l_waits", task=f["oldest"]["task"], n=f["oldest"]["waits"]) if late else w("l_oldest", task=f["oldest"]["task"], n=f["oldest"]["days"], u=w.num(d["usual"])) \
        if "oldest" in f else w("l_" + f["why"], n=f.get("n", 0))
    f = x["quality"]
    said = [w("l_pass", p=round(f["pct"]), ok=d["settings"]["first_pass_ok"]) if "pct" in f else w("l_short")]
    if f["grew"]:
        said.append(w("l_grew", a=d["follow_ups"]["after"], b=d["follow_ups"]["before"], m=d["follow_ups"]["undecided"]))
    text["quality"] = ". ".join(said)
    f = x["decisions"]
    text["decisions"] = w("l_dec", n=f["holds"], m=d["settings"]["holds_bad"]) if f["holds"] else \
        w("l_dec_free", n=f["n"]) if f["n"] else w("l_dec0")
    if x["schedule"]["all"] and d["release"]:
        text["schedule"] = w.table["l_all"].format(text=text["schedule"])
    return text


def shape(state):
    return '<svg viewBox="0 0 34 34" aria-hidden="true">%s</svg>' % SHAPES[state]


def first(d, w):
    """The first screen: the nearest stage and its date, what holds it, what the owner does, what is new."""
    r, x, said = d["release"], d["lights"]["schedule"], signals(d, w)["schedule"]
    year = lambda day: w.day(day, day.year != d["today"].year)  # noqa: E731
    state = '<div class="state" data-light="schedule-%s">%s<span>%s. %s</span></div>' % (
        x["state"], shape(x["state"]), w("s_" + x["state"]), said)
    if not r:
        h, lead = headline(d, w)
        held = None
    else:
        lead, f = [], r["forecast"]
        if not r["open"] and not r["no_tasks"]:
            h = w("h_ready", stage=r["stage"])
            lead.append(w("ready_note"))
        else:
            h = w("h_stage", stage=r["stage"], day=year(r["target"])) if r["target"] else \
                w("h_left", stage=r["stage"], n=len(r["open"]), m=r["total"])
            if not r["target"]:
                lead.append(w("bad_date", text=r["target_text"]) if r["target_text"] and not r["target_text"].startswith("<") else w("no_date"))
            if f.get("p85"):
                lead.append(w("p85_stage", day=year(f["p85"])))
                if r["steady"].get("p85") and r["steady"]["p85"] != f["p85"]:
                    lead.append(w("p85_steady", day=year(r["steady"]["p85"])))
            else:
                lead += short(f, w)
            if r["no_tasks"]:
                lead.append(w("stage_no_tasks", frs=some(r["no_tasks"], 6, w)))
        if r["previous"]:
            lead.append(w("previous", stage=r["previous"]))
        if r["unmarked"]:
            lead.append(w("unmarked", list=", ".join(r["unmarked"])))
        lead, c = " ".join(lead), r["chain"]
        held = ("%s %s" % (c[0]["task"], c[0]["title"]), w("held_by", status=in_words(c[0]["status"], w).capitalize(), n=r["behind"])) if len(c) > 1 else None
    rows = []
    if r and r["open"]:
        rows.append((w("q_held"), w.esc(held[0]) if held else w("held0"), held[1] if held else ""))
    if r and x["state"] in ("mid", "bad") and not x["all"] and r["forecast"].get("p85"):
        rows.append((w("q_choice"), w("opt_date", day=year(r["forecast"]["p85"])), less(r, w, year)))
    need = [i for i in ordered(d) if not r or i["when"] != "later"]
    later = r["coming"] if r else []
    after = "%s. %s" % (w("coming", n=len(later)), some([w.table["x_coming"].format(**i) for i in later], 3, w)) if later else ""
    if need:
        lead_, second = item_text(need[0], w)
        rows.append((w("q_need"), lead_, "<br>".join(x_ for x_ in (second + ". " + w("answer", cmd="/teamwright:blockers"), w.esc(after)) if x_)))
    else:
        rows.append((w("q_need"), w("need0" if r else "need_none"), w.esc(after)))
    n = [{"title": w.table["stage_out"].format(stage=s), "fr": ""} for s in d["shipped"]] + d["news"]
    rows.append((w("q_news"), "<br>".join(w.esc(x["title"] or x["fr"]) for x in n[:3]) if n else w("news0"),
                 "; ".join(w("news_day", fr=x["fr"], day=w.day(x["day"])) for x in n[:3] if x["fr"]) if n else
                 w("news_tasks", n=len(d["changes"]["closed"]))))
    return "%s<h1>%s</h1><p>%s</p><dl>%s</dl>" % (state, h, lead, "".join(
        "<dt>%s</dt><dd><b>%s</b>%s</dd>" % (q, a, "<small>%s</small>" % more if more else "") for q, a, more in rows))


def less(r, w, year):
    """The other way to be on time: fewer tasks in the stage."""
    f = r["less"]
    if not r["spare"]:
        return w("opt_none")
    if not f.get("p85") or f["p85"] >= r["forecast"]["p85"]:
        return w("opt_same", n=len(r["spare"]))
    return "%s: %s" % (w("opt_less", n=len(r["spare"]), day=year(f["p85"])),
                       w.esc(some(["%s %s" % (t["task"], t["title"]) for t in r["spare"]], 3, w)))


def in_words(status, w):
    return w("r_todo" if status == "TODO" else "r_written" if status in ("CODE_COMPLETE", "DEPLOYED", "VERIFIED") else "r_work")


def pairs(rows):
    return '<ul class="list pairs">%s</ul>' % "".join("<li><div>%s</div>%s</li>" % (
        a, '<span class="%s">%s</span>' % ("warn" if hot else "soft", b) if b else "") for a, b, hot in rows)


def stage_left(d, w):
    r = d["release"]
    if not r or not r["total"]:
        return ""
    parts = [("done", "var(--done)", r["done"], w("closed")), ("written", "#199e70", r["written"], w("written")),
             ("work", "var(--work)", r["work"] - r["written"], w("working")), ("todo", "var(--todo)", r["todo"], w("todo"))]
    bar = '<div class="bar" aria-hidden="true">%s</div><div class="key">%s</div>' % (
        "".join('<i style="flex:%d;background:%s"></i>' % (n, c) for _, c, n, _t in parts if n),
        "".join('<span><i style="background:%s"></i>%s: %d</span>' % (c, t, n) for _, c, n, t in parts if n))
    mine = {t for i in d["decisions"] if i["holds"] or i["kind"] not in ("degraded", "follow-up", "tree") for t in i["tasks"]}
    chain, before = [], None
    for c in r["chain"]:
        you = c["task"] in mine
        chain.append((w.esc("%s %s" % (c["task"], c["title"])), w("c_you") if you else w("c_after", task=before) if before else in_words(c["status"], w), you))
        before = c["task"]
    cols = []
    if len(chain) > 1:
        cols.append("<div><h2>%s</h2>%s%s</div>" % (w("chain"), pairs(chain[:8]), '<p class="note">%s</p>' % w("more", n=len(chain) - 8) if len(chain) > 8 else ""))
    if r["reqs"]:
        cols.append("<div><h2>%s</h2>%s%s</div>" % (w("will"), pairs([(w.esc(q["title"] or q["fr"]), w(q["state"]), False) for q in r["reqs"][:10]]),
                                                  '<p class="note">%s</p>' % w("more", n=len(r["reqs"]) - 10) if len(r["reqs"]) > 10 else ""))
    return '<section class="deep"><h2>%s</h2>%s%s%s</section>' % (
        w("left", n=len(r["open"]), m=r["total"]), bar, "".join(
            '<p class="note">%s</p>' % t for t in (
                w("outside", n=r["outside"]) if r["outside"] else "",
                w("one_chain", n=len(r["chain"]), m=len(r["scope"])) if len(r["chain"]) > 2 and 2 * len(r["chain"]) >= len(r["scope"]) else "") if t),
        '<div class="half">%s</div>' % "".join(cols) if cols else "")


def changed(d, w):
    c, rows = d["changes"], []
    names = lambda ts: some(["%s %s" % (t["task"], t["title"]) for t in ts], 3, w)  # noqa: E731
    for key in ("closed", "added", "stuck"):
        if c[key]:
            rows.append((w("c_" + key, n=len(c[key])), w.esc(names(c[key]))))
    if not c["closed"] and not c["added"]:
        rows.insert(0, (w("c_nothing"), ""))
    now = d["forecast"].get("p85")
    if now and c["was_p85"] and not d["unsure"]:
        n = (now - c["was_p85"]).days
        rows.append((w("c_later", n=n) if n > 0 else w("c_sooner", n=-n) if n else w("c_same"),
                     w("c_was", day=w.day(c["was_p85"], c["was_p85"].year != d["today"].year)) if n else ""))
    return "<div><h2>%s</h2><ul class=\"list\">%s</ul></div>" % (
        w("changed", day=w.day(c["since"])), "".join("<li><div><b>%s</b><small>%s</small></div></li>" % r for r in rows))


def ordered(d):
    """The owner's items: what the nearest stage needs first."""
    rank = {"chain": 0, "stage": 1, "later": 2}
    return sorted(d["decisions"], key=lambda i: (rank[i.get("when", "later")], -i["holds"]))


def item_text(it, w):
    """(what leads, what follows): the task or the question first, then the kind and the reason."""
    kind, needs = w("k_" + it["kind"]), w.esc(it["need"])
    if it["kind"] == "question":
        return needs, "%s. %s" % (kind, w.esc(it["id"]))
    if it.get("title"):
        name = "" if str(it["title"]).startswith("%s:" % it["id"]) else "%s " % (it["id"] or "")
        return w.esc(name + it["title"]), kind + (": " + needs if it["kind"] in ("blocked", "held", "handoff") else "")
    return (kind, needs) if it["kind"] in ("follow-up", "degraded", "tree") else (needs, kind)


def decisions(d, w):
    items, rows, x = ordered(d), [], d["lights"]["decisions"]
    for it in items[:MAX_ROWS]:
        lead, second = item_text(it, w)
        when = w("w_" + it["when"]) if it.get("when") else ""
        rows.append("<li><div><b>%s</b><small>%s%s</small></div>%s</li>" % (
            lead, second, "<br>" + when if when else "", '<span class="warn">%s</span>' % w("holds", n=it["holds"]) if it["holds"] else ""))
    more = '<p class="note">%s</p>' % w("more", n=len(items) - MAX_ROWS) if len(items) > MAX_ROWS else ""
    later = '<p class="note">%s</p>' % w("postponed", list=some(d["postponed"], 8, w)) if d["postponed"] else ""
    own = '<div data-light="decisions-%s"><h2>%s</h2>%s%s%s</div>' % (
        x["state"], w("waits", n=len(items)) if items else w("waits0"),
        '<ol class="list">%s</ol>' % "".join(rows) if rows else "", more, later)
    team = []
    for it in d["team"][:MAX_ROWS]:
        lead, second = item_text(it, w)
        team.append("<li><div>%s<small>%s</small></div></li>" % (lead, w.esc(it["need"]) if it["kind"] == "not-ready" else second))
    return '<section><div class="half" style="margin-top:0">%s<div><h2>%s</h2><ul class="list">%s</ul></div></div></section>' % (
        own, w("team", n=len(d["team"])) if team else w("team0"), "".join(team))


def burn_svg(d, w, width, height, cls):
    pts, f = d["weeks"], {} if d.get("unsure") else d["forecast"]
    first, last = pts[0][0], pts[-1][0]
    end = f.get("p85") or last
    # the forecast takes at most two fifths of the width, or the work done would shrink to a corner
    end = min(end, last + dt.timedelta(days=max((last - first).days * 2 // 3, 7)))
    span = max((end - first).days, 1)
    top = max([p[2] for p in pts] + [1])
    grow = 0
    if f.get("p85"):
        # the dotted scope goes on at the average of the weeks shown, for the eye only
        grow = (pts[-1][2] - pts[max(0, len(pts) - 13)][2]) / max((last - pts[max(0, len(pts) - 13)][0]).days, 1)
    high = lambda day: max(pts[-1][2] + grow * (day - last).days, pts[-1][1])  # noqa: E731
    top = max(top, high(end)) * 1.12
    L, R, T, B = 34, 12, 48 if width > 600 else 66, 30   # narrow: the two labels above take two lines
    x = lambda day: L + (day - first).days / span * (width - L - R)  # noqa: E731
    y = lambda v: height - B - v / top * (height - T - B)  # noqa: E731
    step = next(s for s in (1, 2, 5, 10, 20, 50, 100, 200, 500, 1000, 5000, 10 ** 6) if top / s <= 5)
    o = []
    for v in range(0, int(top) + 1, step):
        o.append('<path d="M%d %.1fH%d" stroke="var(--line)"/><text x="%d" y="%.1f" text-anchor="end">%d</text>'
                 % (L, y(v), width - R, L - 7, y(v) + 4, v))
    path = lambda i: " ".join("%.1f,%.1f" % (x(p[0]), y(p[i])) for p in pts)  # noqa: E731
    o.append('<polygon points="%.1f,%.1f %s %.1f,%.1f" fill="var(--done)"/>' % (x(first), y(0), path(1), x(last), y(0)))
    o.append('<polyline points="%s" fill="none" stroke="#fff" stroke-width="2"/>' % path(2))
    dots = '<path d="M%.1f %.1fL%.1f %.1f" stroke="%s" stroke-width="2" stroke-dasharray="3 5"/>'
    if f.get("p85"):
        a, b = f["p50"], f["p85"]
        if a < end:
            o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="var(--done)" opacity=".3"/>' % (
                x(a), y(high(a)), max(x(min(b, end)) - x(a), 3), y(0) - y(high(a))))
        o.append(dots % (x(last), y(pts[-1][2]), x(end), y(high(end)), "#fff"))
        cut = min(a, end)
        reach = pts[-1][1] + (high(a) - pts[-1][1]) * (cut - last).days / max((a - last).days, 1)
        o.append(dots % (x(last), y(pts[-1][1]), x(cut), y(reach), "var(--done)"))
        o.append('<text class="big" x="%d" y="%d" text-anchor="end">%s</text>' % (
            width - R, T - 34, ", ".join("%d %%: %s" % (p, w.day(when, when.year != d["today"].year)) for p, when in ((50, a), (85, b)))))
        o.append('<path d="M%.1f %dV%.1f" stroke="var(--soft)"/><text x="%.1f" y="%d" text-anchor="end">%s</text>' % (
            x(last), T - 22, y(0), x(last) - 6, T - 12, w("today")))
    o.append('<text class="big" x="%d" y="14">%s: %d → %d</text>' % (L, w("scope"), pts[0][2], pts[-1][2]))
    if y(0) - y(pts[-1][1]) > 60:   # inside the filled area, when it is tall enough to hold it
        o.append('<text class="big" x="%.1f" y="%.1f" text-anchor="end" style="fill:#0a2540;paint-order:stroke;stroke:var(--done);stroke-width:4px">%s: %d</text>'
                 % (x(last) - 6, y(0) - 8, w("closed"), pts[-1][1]))
    o.append('<text x="%d" y="%d">%s</text><text x="%d" y="%d" text-anchor="end">%s</text>' % (
        L, height - 8, w.day(first, first.year != end.year), width - R, height - 8, w.day(end, first.year != end.year)))
    for i, p in enumerate(pts):
        left = x(pts[i - 1][0]) if i else x(first)
        o.append('<rect x="%.1f" y="%d" width="%.1f" height="%d" fill="transparent"><title>%s: %d / %d</title></rect>' % (
            left, T, max(x(p[0]) - left, 2), height - T - B, w.day(p[0]), p[1], p[2]))
    return '<svg class="burn %s" viewBox="0 0 %d %d" role="img" aria-label="%s">%s</svg>' % (
        cls, width, height, w("burn_alt"), "".join(o))


def burn(d, w):
    pts = d["weeks"]
    if not d["scope"] or len(pts) < 3:   # two points are no trend
        return ""
    diff, span = pts[-1][2] - pts[0][2], len(pts) - 1   # the window the chart shows
    head = w("burn_grow", a=diff, w=span) if diff > 0 else w("burn_less", a=-diff, w=span) if diff < 0 else w("burn_flat")
    steady, note = d["steady"].get("p85"), ""
    if d["forecast"].get("p85") and not d["unsure"]:
        note = '<p class="note">%s</p>' % w("burn_note", runs=4000, w=min(12, len(pts) - 1))
    rows = [(w.day(p[0], True), p[1] - (pts[i - 1][1] if i else 0), p[1], p[2]) for i, p in enumerate(pts)]
    return '<h3>%s</h3>%s%s%s%s<details><summary>%s</summary>%s</details>' % (
        head, '<p class="note">%s</p>' % w("burn_steady", day=w.day(steady)) if steady and diff > 0 and not d["unsure"] else "",
        burn_svg(d, w, 1180, 360, "wide"), burn_svg(d, w, 460, 320, "narrow"), note, w("as_table"),
        table([w("week_to"), "+", w("closed"), w("scope")], rows, (1, 2, 3)))


def age(d, w):
    rows, u = d["age"], d["usual"]
    if not rows:
        return w("age_empty"), ""
    stuck = [a for a in rows if a["stuck"]]
    head = w("age_none") if u is None else w("age_own", n=len(stuck), o=sum(a["owner"] for a in stuck)) if stuck else w("age_ok")
    top = max([a["days"] + (a["waits"] or 0) for a in rows] + [u or 0, 1]) * 1.1
    out = []
    for a in rows[:MAX_ROWS]:
        out.append('<div class="row"><div>%s<small>%s</small></div><div class="track"><i style="width:%.1f%%;background:var(--%s)"></i>%s%s</div><div%s>%s%s%s</div></div>' % (
            w.esc("%s %s" % (a["task"], a["title"])), w.esc(a["status"]), max(100 * a["days"] / top, .6), "mid" if a["owner"] else "done",
            '<i style="width:%.1f%%;background:var(--todo)"></i>' % (100 * a["waits"] / top) if a["waits"] else "",
            '<u style="left:%.1f%%"></u>' % (100 * u / top) if u is not None else "",
            ' class="warn"' if a["stuck"] else "", w("days", n=a["days"]), ", " + w("stuck") if a["stuck"] else "",
            "<small>%s</small>" % w("waits_check", n=a["waits"]) if a["waits"] else ""))
    if len(rows) > MAX_ROWS:
        out.append('<p class="note">%s</p>' % w("more", n=len(rows) - MAX_ROWS))
    return head, "%s%s" % (key(
        [("mid", w("own")), ("done", w("agents"))], w("age_line", u=w.num(u)) if u is not None else w("age_noline")), "".join(out))


def key(colours, text=""):
    return '<div class="key">%s%s</div>' % ("".join('<span><i style="background:var(--%s)"></i>%s</span>' % c for c in colours),
                                            "<span>%s</span>" % text if text else "")


def stages(d, w):
    rows = d["stages"]
    if not rows:
        return ""
    top, out = max([s["total"] for s in rows] + [1]), []
    for s in rows:
        done = [("%s %s" % (r["fr"], r["title"])).strip() for r in s["works"]]
        out.append('<div class="row"><div>%s<small>%s</small></div><div class="track">%s</div><div>%s%s</div></div>' % (
            w.esc(s["stage"]), w("is_out") if s["delivered"] else ". ".join([w("works", list=some(done, 4, w))] * bool(done) + [w("by_spec", frs=some(s["by_spec"], 6, w))] * bool(s["by_spec"]))
            or (w("works0") if s["frs"] else w("by_ids") if s["total"] else ""),
            "".join('<i style="width:%.1f%%;background:var(--%s)"></i>' % (100 * s[k] / top, k) for k in ("done", "work", "todo") if s[k]),
            w("additions", n=len(s["open"])) if s["delivered"] else w("of", a=s["done"], b=s["total"]) if s["total"] else w("unlinked"),
            '<div class="warn">%s</div>' % w("no_tasks", frs=some(s["no_tasks"], 6, w)) if s["no_tasks"] else ""))
    return '%s%s<p class="note" style="margin-top:16px">%s</p>' % (
        key([("done", w("closed")), ("work", w("in_work")), ("todo", w("todo"))]), "".join(out),
        w("works_note") + (" " + w("lost_specs", list=some(d["lost_specs"], 8, w)) if d["lost_specs"] else ""))


def fold(title, summary, body, light=None):
    """`light`: (signal, state) shown beside the title."""
    mark = ' data-light="%s-%s"' % light if light else ""
    if not body:
        return '<p class="note"%s>%s</p>' % (mark, ", ".join(x for x in (title, summary) if x))
    return "<details%s><summary>%s%s<span>%s</span></summary>%s</details>" % (
        mark, title, shape(light[1]) if light else "", summary, body)


def sprint(d, w):
    s = d["sprint"]
    said = [w("q_" + k, n=d["queue"][k]) for k in ("running", "halted", "queued", "written", "finished") if d["queue"][k]]
    queue = w("queue_sum", list=", ".join(said)) if said else ""
    if not s:
        return fold(w("no_sprint"), queue, "")
    rows = []
    for t in s["open_tasks"]:
        if t["status"] == "DEFERRED":
            continue
        why = [w("p_" + p["kind"], x=", ".join(t["waits_for"] if p["kind"] == "depends" else t["overlaps"])) +
               (": " + w.esc(t["blocked_on"]) if p["kind"] == "blocked" and t["blocked_on"] else "") for p in t["problems"]]
        rows.append((w.esc("%s %s" % (t["id"], t["title"])), w.esc(t["status"]),
                     w.esc((t["issue"] or {}).get("state") or "—"), "; ".join(why) or w("nothing")))
    return fold(w("sprint", n=s["sprint"]), ", ".join(x for x in (w("sprint_sum", n=s["count"]), queue) if x),
                table([w("t_task"), w("t_state"), w("t_queue"), w("t_block")], rows))


def value(p, side, w):
    v = p[side]
    if not v:
        return "—"
    if p["kind"] == "share":
        return w("of", a=sum(v), b=len(v))
    xs = sorted(v)
    mid = (xs[(len(xs) - 1) // 2] + xs[len(xs) // 2]) / 2
    return w.usd(mid) if p["kind"] == "usd" else w.num(mid)


def compared(pairs, w):
    rows = [(w(p["name"]), value(p, "before", w), value(p, "after", w), w(p["verdict"])) for p in pairs]
    moved = [w(p["name"]) for p in pairs if p["verdict"] in ("better", "worse")]
    said = w("q_sum", list=", ".join(moved)) if moved else \
        w("q_sum_none") if all(p["verdict"] == "few" for p in pairs) else w("q_sum_same")
    return rows, said


def details(d, w):
    heads, win = [w("metric"), w("was"), w("is"), w("result")], d["window"]
    note = '<p class="note">%s</p>' % w("q_note", new=win["new"], old=win["old"], m=d["follow_ups"]["undecided"])
    rows, said = compared(d["quality"], w)
    f = d["follow_ups"]
    if f["after"] is not None:
        trend = "same" if f["before"] is None else "grow" if f["after"] > f["before"] else "fall" if f["after"] < f["before"] else "same"
        rows.append((w("follow"),) + (("—", f["after"], "—") if f["before"] is None else (f["before"], f["after"], w(trend))))
        if trend != "same":
            said += "; %s: %s" % (w("follow"), w(trend))
    r_rows, r_said = compared(d["roles"], w)
    c = d["cost"]
    if c["total"]:
        round_, at, arcs = 2 * math.pi * 60, 0, []
        for (role, v), colour in zip(c["parts"], ROLE_COLOURS):
            size = v / c["total"] * round_
            arcs.append('<circle cx="85" cy="85" r="60" fill="none" stroke="%s" stroke-width="28" stroke-dasharray="%.2f %.2f" stroke-dashoffset="%.2f" transform="rotate(-90 85 85)"/>'
                        % (colour, max(size - 2, .5), round_ - max(size - 2, .5), -at))
            at += size
        name = lambda role: w(role) if role in w.table else w.esc(role)  # noqa: E731
        money = '<div class="pie"><svg viewBox="0 0 170 170" role="img" aria-label="%s">%s</svg><ul>%s</ul></div><p class="note">%s</p>' % (
            w("money_h"), "".join(arcs), "".join('<li><i style="background:%s"></i>%s<span>%s</span></li>' % (colour, name(role), w.usd(v))
                                                 for (role, v), colour in zip(c["parts"], ROLE_COLOURS)), w("money_note"))
        m_said = w("money_sum", v=w.usd(c["total"]), a=c["known"], b=win["new"])
    else:
        money, m_said = '<p class="note">%s</p>' % w("money_note"), w("money_none")
    missing = [w("s_" + k) for k in ("hooks", "transcripts") if d["sources"] and not d["sources"].get(k)]
    if not d["sources"]:
        missing.append(w("s_metrics"))
    if not d["github"].get("checked"):
        missing.append(w("s_github"))
    src = '<p class="note">%s %s</p>%s' % (w("src", n=d["deferred"]), w("src_missing", list=", ".join(missing)) if missing else "",
                                           "".join('<p class="warn">%s</p>' % w.esc(e) for e in d["errors"]))
    x, text = d["lights"], signals(d, w)
    a_head, a_body = age(d, w)
    h, lead = headline(d, w)
    where = d["where"]
    n_open = sum(len(v) for v in where.values())
    # before the first week there is nothing to compare with
    was = d["open_week_ago"]
    backlog = '%s<p class="note">%s</p>%s%s' % (
        "<h3>%s</h3><p>%s</p>" % (h, lead) if d["release"] else "",
        w("b_split", was=was, **{k: len(v) for k, v in where.items()}) if d["stages"] else "", changed(d, w), burn(d, w))
    state = lambda k: "%s. %s" % (w(x[k]["state"]), text[k])  # noqa: E731
    return '<section class="deep"><h2>%s</h2>%s%s%s%s%s%s%s%s%s</section>' % (
        w("details"), fold(w("flow"), state("flow"), "<h3>%s</h3>%s" % (a_head, a_body) if a_body else "", ("flow", x["flow"]["state"])),
        fold(w("backlog"), w("b_open", n=n_open), backlog), fold(w("plan"), "" if d["stages"] else w("no_stages"), stages(d, w)),
        fold(w("improve"), str(len(d["improve"])), pairs([(w.esc("%s %s" % (t["task"], t["title"])), "", False) for t in d["improve"]])) if d["improve"] else "",
        sprint(d, w), fold(w("quality"), state("quality") + "; " + said, note + table(heads, rows, (1, 2)), ("quality", x["quality"]["state"])),
        fold(w("roles"), r_said, '<p class="note">%s</p>%s<p class="note">%s</p>' % (w("roles_note"), table(heads, r_rows, (1, 2)), w("roles_none"))),
        fold(w("money_h"), m_said, money), fold(w("sources"), "", src))


def page(d, lang, mark, esc):
    w = Words(lang, esc)
    top = [w("data", project=d["project"], time=d["time"], day=w.day(d["today"], True), head=(d["git"]["head"] or "—").split(" ")[0])]
    if d["git"]["uncommitted"]:
        top.append(w("dirty", n=d["git"]["uncommitted"]))
    if d["github"].get("applicable") and not d["github"].get("checked"):
        top.append(w("gh_off"))
    if d["paused"]:
        top.append(w("paused"))
    return ('<!doctype html>\n<html lang="%s"><head><meta charset="utf-8">\n%s\n<meta name="viewport" content="width=device-width,initial-scale=1">\n'
            '<title>%s</title>\n<style>%s</style></head><body>\n<header><p class="note top">%s</p>%s</header>\n%s\n%s\n%s\n</body></html>\n' % (
                lang if lang in STRINGS else "en", mark, w("title"), CSS, " ".join(top), first(d, w),
                stage_left(d, w), decisions(d, w), details(d, w)))
